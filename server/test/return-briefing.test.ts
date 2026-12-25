import assert from "node:assert/strict";
import { copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { addArmies, armyUnitCount, emptyArmy, makeCommandEnvelope, type MarchStatus } from "../../packages/game-core/src/index.ts";
import { SharedWorldStore } from "../src/store.ts";

const start = Date.parse("2026-12-25T08:00:00.413Z");
const iso = (ms: number) => new Date(ms).toISOString();
const rider = { robloxUserId: 881001, displayName: "Rider" };
const rival = { robloxUserId: 881002, displayName: "Rival" };
const witness = { robloxUserId: 881003, displayName: "Witness" };

for (const outcome of ["home", "rerouted", "lost"]) test(`private return report survives an offline restart: ${outcome}`, (t) => {
  const dir = mkdtempSync(join(tmpdir(), "return-briefing-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  // Compress the legs so no whole resource is produced during this test.
  let now = start;
  const leg = 5000;
  const open = (file: string) => new SharedWorldStore(join(dir, file), {
    now: () => new Date(now), devSeedArmy: { scout: 2, axe: 24 },
    marchDurationMs: 1000, returnDurationMs: leg, autoResolveMs: 3000,
  });
  const store = open("watching");
  const owner = store.linkRobloxPlayer(rider).player;
  const enemy = store.linkRobloxPlayer(rival).player;
  const other = store.linkRobloxPlayer(witness).player;
  const home = store.getSnapshot(owner).kingdom.capitalVillageId;
  const target = store.getSnapshot(enemy).kingdom.capitalVillageId;
  function launch(kind: "scout" | "attack") {
    const view = store.getSnapshot(owner);
    const army = kind === "scout" ? { ...emptyArmy(), scout: 2 } : { ...emptyArmy(), axe: 20 };
    const result = store.applyCommand(owner, makeCommandEnvelope({
      actorPlayerId: owner.id, worldId: view.world.id, expectedWorldVersion: view.snapshotVersion,
      commandId: kind, issuedAt: view.serverTime,
      command: { type: "march.launch", payload: { fromVillageId: home, targetVillageId: target, kind, army } },
    }));
    assert.equal(result.type, "command.accepted");
    return result.payload.march!;
  }
  const before = (() => {
    try {
      // Vary the cargo so swapped resources or a wood-only check are visible.
      store.db.prepare("UPDATE local_villages SET resources_json = ? WHERE id = ?")
        .run(JSON.stringify({ wood: outcome === "rerouted" ? 0 : 60, stone: 104, iron: 8 }), target);
      const scout = launch("scout");
      now = Date.parse(scout.arrivesAt) + leg;
      const scouted = store.getSnapshot(owner);
      const homeName = scouted.world.villages.find((v) => v.id === home)!.name;
      assert.equal(scouted.notifications[0].message, `2 troops returned to ${homeName}.`);
      const attack = launch("attack");
      now = Date.parse(attack.arrivesAt) + store.autoResolveMs;
      store.materializeDueJobs();
      // Change only the intervening ownership. The actual battle provides
      // the survivors, cargo, private reports and scheduled return.
      if (outcome !== "home") {
        store.db.prepare("UPDATE local_villages SET kingdom_id = ?, is_capital = 0 WHERE id = ?").run(enemy.kingdomId, home);
        if (outcome === "lost") {
          store.db.prepare("UPDATE local_kingdoms SET alive = 0 WHERE id = ?").run(owner.kingdomId);
        } else {
          const fallback = scouted.world.villages.find((v) => ![owner, enemy, other].some((p) => p.kingdomId === v.kingdomId))!;
          store.db.prepare("UPDATE local_villages SET kingdom_id = ?, is_capital = 1 WHERE id = ?").run(owner.kingdomId, fallback.id);
          store.db.prepare("UPDATE local_kingdoms SET capital_village_id = ? WHERE id = ?").run(fallback.id, owner.kingdomId);
        }
      }
      return { view: store.getSnapshot(owner), captured: store.getSnapshot(enemy).world.villages.find((v) => v.id === home)! };
    } finally { store.close(); }
  })();
  copyFileSync(join(dir, "watching"), join(dir, "away"));
  const { view } = before;
  const march = view.marches.find((m) => m.status === "returning")!;
  const { wood, stone, iron } = march.loot;
  assert.ok(wood + stone + iron > 0);
  const count = armyUnitCount(march.army);
  const gate = Date.parse(march.arrivesAt);
  const finish = outcome === "rerouted" ? gate + leg : gate;
  const destination = view.world.villages.find((v) => v.id === view.kingdom.capitalVillageId)!;
  const messages = outcome === "rerouted"
    ? [`Home has fallen. ${count} troops are returning to ${destination.name} instead.`] : [];
  messages.push(outcome === "lost"
    ? `${count} returning troops and their carried resources were lost: your realm holds no settlement.`
    : `${count} troops returned to ${destination.name}. Delivered ${wood} wood, ${stone} stone and ${iron} iron.`);

  function reconnect(file: string, at: number) {
    now = at;
    const current = open(file);
    try {
      // A different account can wake up the server first.
      const visible = [rival, witness, rider].map((account) => current.getSnapshot(current.linkRobloxPlayer(account).player));
      const result = visible[2];
      const notices = result.notifications.filter((n) => !view.notifications.some((old) => old.id === n.id)).reverse();
      const events = (id: string) => current.readEvents(view.world.id, view.snapshotVersion, id);
      for (const foreign of visible.slice(0, 2)) {
        assert.deepEqual(events(foreign.kingdom.id), []);
        assert.ok(!foreign.marches.some((m) => m.id === march.id));
        assert.ok(!foreign.notifications.some((n) => notices.some((own) => own.id === n.id || own.message === n.message)));
      }
      if (outcome !== "home") {
        const captured = visible[0].world.villages.find((v) => v.id === home)!;
        assert.deepEqual(captured.resources, before.captured.resources);
        assert.deepEqual(captured.army, before.captured.army);
      }
      const status = result.marches.find((m) => m.id === march.id)!;
      assert.equal(status.status, at >= finish ? "complete" : "returning");
      if (outcome === "rerouted" && at >= gate) {
        assert.equal(status.departedAt, iso(gate));
        assert.equal(status.arrivesAt, iso(finish));
        assert.deepEqual(status.loot, march.loot);
      }
      const expected = messages.slice(0, at < gate ? 0 : at < finish ? 1 : messages.length);
      assert.deepEqual(notices.map((n) => n.message), expected);
      assert.deepEqual(events(owner.kingdomId).map((e) => (e.payload as { message: string }).message), expected);
      notices.forEach((n, i) => {
        assert.equal(n.kind, "march");
        assert.equal(n.createdAt, iso(i === 0 ? gate : finish));
      });
      if (outcome !== "lost") {
        const received = result.world.villages.find((v) => v.id === destination.id)!;
        const stock = destination.resources;
        assert.deepEqual(received.resources, at < finish ? stock : { wood: stock.wood + wood, stone: stock.stone + stone, iron: stock.iron + iron });
        assert.deepEqual(received.army, at < finish ? destination.army : addArmies(destination.army, march.army));
      } else assert.deepEqual(result.villageEconomy, []);
      return notices;
    } finally { current.close(); }
  }
  reconnect("watching", gate - 1);
  reconnect("watching", gate);
  if (finish > gate) {
    reconnect("watching", finish - 1);
    reconnect("watching", finish);
  }
  const late = reconnect("away", finish + 1000);
  assert.deepEqual(reconnect("away", finish + 2000), late, "reconnect must preserve report identities");
});

test("recent history cannot evict any active order or reveal a rival's orders", (t) => {
  const store = new SharedWorldStore(":memory:", { now: () => new Date(start) });
  t.after(() => store.close());
  const owner = store.linkRobloxPlayer(rider).player;
  const enemy = store.linkRobloxPlayer(rival).player;
  const view = store.getSnapshot(owner);
  const target = store.getSnapshot(enemy).kingdom.capitalVillageId;
  const insert = store.db.prepare(`INSERT INTO local_marches
    (id, world_id, kingdom_id, from_village_id, target_village_id, kind, status, army_json, departed_at, arrives_at)
    VALUES (?, ?, ?, ?, ?, 'attack', ?, ?, ?, ?)`);
  const add = (id: string, status: MarchStatus, time: number,
    arrival = status === "complete" || status === "awaiting_battle" ? time + 1 : 1000) => insert.run(
    id, view.world.id, owner.kingdomId, view.kingdom.capitalVillageId, target, status,
    JSON.stringify({ ...emptyArmy(), axe: 1 }), iso(start + time), iso(start + arrival),
  );
  add("riding", "outbound", -500);
  add("waiting", "awaiting_battle", -400);
  add("coming", "returning", -300);
  const ids = () => store.getSnapshot(owner).marches.map((m) => m.id);
  add("older", "complete", -350);
  assert.deepEqual(ids(), ["coming", "older", "waiting", "riding"]);
  const recent = Array.from({ length: 30 }, (_, i) => `recent-${i}`);
  recent.forEach((id, i) => add(id, "complete", -100 - i));
  assert.deepEqual(ids(), [...recent, "coming", "waiting", "riding"]);
  const more = Array.from({ length: 30 }, (_, i) => `column-${i}`);
  more.forEach((id, i) => add(id, "outbound", -600 - i));
  assert.deepEqual(ids(), [...recent, "coming", "waiting", "riding", ...more]);
  // The longest trip finished last. Retain it in history by arrival,
  // but keep the full list sorted by departure for existing readers.
  add("just-arrived", "complete", -950, -1);
  assert.deepEqual(ids(), [...recent.slice(0, 29), "coming", "waiting", "riding", ...more, "just-arrived"]);
  assert.deepEqual(store.getSnapshot(enemy).marches, []);
});

test("equal-time private receipts keep the latest settlements, regardless of notification UUID", (t) => {
  const store = new SharedWorldStore(":memory:", { now: () => new Date(start) });
  t.after(() => store.close());
  const owner = store.linkRobloxPlayer(rider).player;
  const enemy = store.linkRobloxPlayer(rival).player;
  const worldId = store.getSnapshot(owner).world.id;
  const insert = store.db.prepare(`INSERT INTO local_kingdom_notifications
    (id, world_id, kingdom_id, kind, message, created_at) VALUES (?, ?, ?, 'march', ?, ?)`);
  const ids = Array.from({ length: 13 }, (_, i) => `receipt-${String(13 - i).padStart(2, "0")}`);
  for (const id of ids) insert.run(id, worldId, owner.kingdomId, id, iso(start));
  insert.run("backfilled", worldId, owner.kingdomId, "Older settlement", iso(start - 1));
  insert.run("other", worldId, enemy.kingdomId, "Other realm", iso(start));
  const expected = ids.slice(-12).reverse();
  assert.deepEqual(store.getSnapshot(owner).notifications.map((n) => n.id), expected);
  assert.deepEqual(store.getSnapshot(enemy).notifications.map((n) => n.id), ["other"]);
  assert.deepEqual(store.getSnapshot(owner).notifications.map((n) => n.id), expected);
});
