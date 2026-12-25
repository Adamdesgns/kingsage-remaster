import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import test from "node:test";
import { emptyArmy } from "../../packages/game-core/src/index.ts";
import { SharedWorldStore } from "../src/store.ts";

const dropRoutes = `
  DROP INDEX idx_watched_approaches;
  ALTER TABLE local_marches DROP COLUMN route;
  ALTER TABLE local_marches DROP COLUMN spotted_at;
  ALTER TABLE local_marches DROP COLUMN return_from_fraction;
`;

// The original two feature branches both wrote migration 13. Check real
// in-flight data, including a ledger entry that means different things.
for (const history of ["base", "roads", "horses"] as const) {
  test(`upgrade from ${history} preserves deadlines, garrison, herd and original migration dates across two starts`, (t) => {
    const directory = mkdtempSync(join(tmpdir(), "saltmarsh-upgrade-"));
    const original = "2026-09-04T12:00:00.000Z";
    let now = Date.parse(original);
    const open = () => new SharedWorldStore(join(directory, "world.sqlite"), {
      now: () => new Date(now), devSeedArmy: { scout: 1, axe: 17 },
    });
    let store = open();
    t.after(() => { store.close(); rmSync(directory, { recursive: true, force: true }); });
    const { player } = store.linkRobloxPlayer({ robloxUserId: 82141, displayName: "Rider" });
    const { player: rival } = store.linkRobloxPlayer({ robloxUserId: 82142, displayName: "Keeper" });
    const first = store.getSnapshot(player);
    const fromVillageId = first.kingdom.capitalVillageId;
    const targetVillageId = store.getSnapshot(rival).kingdom.capitalVillageId;
    const scout = store.launchVillageMarch(first.world.id, player.kingdomId, {
      fromVillageId, targetVillageId, kind: "scout", army: { ...emptyArmy(), scout: 1 },
    });
    assert.equal(scout.type, "command.accepted");
    now = Date.parse(scout.payload.march!.arrivesAt);
    store.materializeDueJobs();
    const attack = store.launchVillageMarch(first.world.id, player.kingdomId, {
      fromVillageId, targetVillageId, kind: "attack", route: "woods", army: { ...emptyArmy(), axe: 12 },
    });
    assert.equal(attack.type, "command.accepted");
    const order = attack.payload.march!;
    const deadlines = () => store.db.prepare("SELECT id, departed_at, arrives_at, army_json FROM local_marches ORDER BY id").all();
    const before = deadlines();
    const sighting = store.db.prepare("SELECT spotted_at FROM local_marches WHERE id = ?").get(order.id)!.spotted_at;
    store.db.prepare("UPDATE local_villages SET horses=4, horses_fraction=0.625, horses_at=? WHERE id=?").run(original, fromVillageId);

    // Recreate only the columns and ledger of the selected branch in this
    // private test file. Neither migration may depend on an empty world.
    if (history !== "roads") store.db.exec(dropRoutes);
    if (history !== "horses") store.db.exec("ALTER TABLE local_villages DROP COLUMN horses_fraction");
    store.db.exec("DELETE FROM local_schema_migrations WHERE version = 14");
    if (history === "base") store.db.exec("DELETE FROM local_schema_migrations WHERE version = 13");

    const upgraded = new Date(now + 1).toISOString();
    for (let spin = 0; spin < 2; spin++) {
      store.close();
      now += 1;
      store = open();
      assert.deepEqual(deadlines(), before);
      const ledger = store.db.prepare("SELECT version, applied_at FROM local_schema_migrations WHERE version IN (13, 14) ORDER BY version").all();
      assert.deepEqual(ledger.map((row) => [row.version, row.applied_at]), [
        [13, history === "roads" ? original : upgraded],
        [14, history === "horses" ? original : upgraded],
      ]);
      const herd = store.db.prepare("SELECT horses, horses_fraction, horses_at, army_json FROM local_villages WHERE id = ?").get(fromVillageId)!;
      assert.equal(herd.horses, 4);
      assert.equal(herd.horses_fraction, history === "horses" ? 0.625 : 0);
      assert.equal(herd.horses_at, original);
      assert.equal(JSON.parse(String(herd.army_json)).axe, 5);
      const march = store.db.prepare("SELECT route, spotted_at, return_from_fraction FROM local_marches WHERE id = ?").get(order.id)!;
      assert.equal(march.route, history === "roads" ? "woods" : null);
      assert.equal(march.spotted_at, history === "roads" ? sighting : null);
      assert.equal(march.return_from_fraction, null);
      assert.ok(store.db.prepare("SELECT 1 FROM sqlite_master WHERE type='index' AND name='idx_watched_approaches'").get());
      assert.deepEqual(store.db.prepare("PRAGMA foreign_key_check").all(), []);
      assert.equal(store.db.prepare("PRAGMA integrity_check").get()!.integrity_check, "ok");
    }
  });
}

test("a failed upgrade rolls back the entire schema and ledger, then the same file can retry", (t) => {
  const directory = mkdtempSync(join(tmpdir(), "saltmarsh-rollback-"));
  const file = join(directory, "world.sqlite");
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const old = new SharedWorldStore(file);
  try {
    old.db.exec(dropRoutes);
    old.db.exec(`
      ALTER TABLE local_villages DROP COLUMN horses_fraction;
      DELETE FROM local_schema_migrations WHERE version IN (13, 14);
      UPDATE local_villages SET horses = 7;
      CREATE TRIGGER refuse_upgrade BEFORE INSERT ON local_schema_migrations
      WHEN NEW.version = 14 BEGIN SELECT RAISE(ABORT, 'test interruption'); END;
    `);
  } finally { old.close(); }

  assert.throws(() => new SharedWorldStore(file), /test interruption/);
  const check = new DatabaseSync(file);
  try {
    assert.deepEqual(check.prepare("SELECT version FROM local_schema_migrations WHERE version IN (13, 14)").all(), []);
    const marches = check.prepare("PRAGMA table_info(local_marches)").all();
    assert.ok(!marches.some((c) => ["route", "spotted_at", "return_from_fraction"].includes(String(c.name))));
    assert.ok(!check.prepare("PRAGMA table_info(local_villages)").all().some((c) => c.name === "horses_fraction"));
    assert.equal(check.prepare("SELECT 1 FROM sqlite_master WHERE name='idx_watched_approaches'").get(), undefined);
    check.exec("DROP TRIGGER refuse_upgrade");
  } finally { check.close(); }

  const recovered = new SharedWorldStore(file);
  try {
    assert.equal(recovered.db.prepare("SELECT count(*) AS n FROM local_schema_migrations WHERE version IN (13, 14)").get()!.n, 2);
    const village = recovered.db.prepare("SELECT horses, horses_fraction FROM local_villages LIMIT 1").get()!;
    assert.equal(village.horses, 7);
    assert.equal(village.horses_fraction, 0);
    assert.ok(recovered.db.prepare("SELECT 1 FROM sqlite_master WHERE name='idx_watched_approaches'").get());
  } finally { recovered.close(); }
});
