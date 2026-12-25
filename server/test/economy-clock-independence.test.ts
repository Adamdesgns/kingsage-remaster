import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { type TestContext } from "node:test";
import { storageCapacity } from "../../packages/game-core/src/economy.ts";
import { SharedWorldStore } from "../src/store.ts";

const START = Date.parse("2026-12-25T08:00:00.413Z");
const HOUR = 3_600_000;
const zero = { wood: 0, stone: 0, iron: 0 };

function world(t: TestContext, file = ":memory:") {
  let elapsed = 0;
  const open = () => new SharedWorldStore(file, { now: () => new Date(START + elapsed) });
  let store = open();
  t.after(() => store.close());
  const { player } = store.linkRobloxPlayer({ robloxUserId: 84501, displayName: "Quartermaster" });
  const first = store.getSnapshot(player);
  const id = first.kingdom.capitalVillageId;
  function read(ms: number) {
    elapsed = ms;
    store.materializeDueJobs();
    const row = store.db.prepare(`
      SELECT v.resources_json, e.resource_carry_json FROM local_villages v
      JOIN local_village_economy e ON e.village_id = v.id WHERE v.id = ?
    `).get(id)!;
    return { stock: JSON.parse(String(row.resources_json)), carry: JSON.parse(String(row.resource_carry_json)) };
  }
  return {
    id, worldId: first.world.id, read,
    get store() { return store; },
    reopen() { store.close(); store = open(); },
  };
}

test("ten-second polling, minute polling and offline catch-up agree across the Timber 2 rate change", (t) => {
  function run(intervalMs: number) {
    const w = world(t);
    const build = w.store.queueVillageBuild(w.worldId, w.id, "timber");
    const recruit = w.store.queueVillageRecruit(w.worldId, w.id, "militia", 1);
    assert.equal(build.type, "command.accepted");
    assert.equal(recruit.type, "command.accepted");
    assert.equal(Date.parse(build.payload.constructionJob!.completesAt) - START, 720_000);
    assert.equal(Date.parse(recruit.payload.recruitmentJob!.completesAt) - START, 45_000);
    assert.deepEqual(w.read(0).stock, { wood: 1110, stone: 900, iron: 735 });
    for (let ms = intervalMs; ms < HOUR; ms += intervalMs) w.read(ms);
    return w.read(HOUR);
  }
  // Wood earns 28/h for twelve minutes then 33/h for forty-eight.
  // Both other resources earn 28/h throughout. All three land on whole units.
  const expected = { stock: { wood: 1142, stone: 928, iron: 763 }, carry: zero };
  for (const interval of [10_000, 60_000, HOUR]) assert.deepEqual(run(interval), expected);
});

test("no early grant at the millisecond before seven units, no delayed grant or double tick", (t) => {
  const w = world(t);
  const due = HOUR / 4;
  // This exact saved fraction multiplies back to 251.99999999999997 in
  // binary floating point. A plain floor on reload would drop one tick.
  assert.equal(w.read(9).carry.wood, 252 / HOUR);
  assert.deepEqual(w.read(due - 1).stock, { wood: 1206, stone: 1006, iron: 806 });
  const earned = w.read(due);
  assert.deepEqual(earned, { stock: { wood: 1207, stone: 1007, iron: 807 }, carry: zero });
  assert.deepEqual(w.read(due), earned);
  assert.deepEqual(w.read(due - 1), earned, "an old timestamp cannot rewind the economy");
  const after = w.read(due + 1);
  assert.deepEqual(after.stock, earned.stock);
  assert.deepEqual(after.carry, { wood: 28 / HOUR, stone: 28 / HOUR, iron: 28 / HOUR });
});

test("a legacy fractional save cannot round up to a free unit, and a restart preserves the remaining ticks", (t) => {
  const folder = mkdtempSync(join(tmpdir(), "kingsmarch-carry-"));
  const w = world(t, join(folder, "world.sqlite"));
  t.after(() => rmSync(folder, { recursive: true, force: true }));
  // Just short of a whole unit even after the next millisecond's 28 ticks.
  const legacy = { wood: (HOUR - 28.25) / HOUR, stone: 0.5, iron: 0 };
  w.store.db.prepare("UPDATE local_village_economy SET resource_carry_json = ? WHERE village_id = ?")
    .run(JSON.stringify(legacy), w.id);
  w.reopen();
  assert.deepEqual(w.read(0).carry, legacy);
  const before = w.read(1);
  assert.equal(before.stock.wood, 1200);
  assert.ok(before.carry.wood < 1 && before.carry.wood > 0.99999);
  w.reopen();
  assert.deepEqual(w.read(1), before);
  assert.equal(w.read(2).stock.wood, 1201);
  assert.equal(w.read(HOUR / 8 - 1).stock.stone, 1003);
  assert.equal(w.read(HOUR / 8).stock.stone, 1004);
});

test("reaching capacity discards excess production and carry, then spending restarts the clock", (t) => {
  const w = world(t);
  const cap = storageCapacity(1);
  const stock = { wood: cap, stone: cap, iron: cap };
  w.store.db.prepare("UPDATE local_villages SET resources_json = ? WHERE id = ?")
    .run(JSON.stringify({ ...stock, wood: cap - 1, iron: cap - 1 }), w.id);
  assert.deepEqual(w.read(180_000), { stock, carry: zero }); // 1.4 generated, 1 fits
  const week = 168 * HOUR;
  assert.deepEqual(w.read(week), { stock, carry: zero });
  assert.equal(w.store.queueVillageRecruit(w.worldId, w.id, "militia", 1).type, "command.accepted");
  const spent = { wood: cap - 15, stone: cap - 10, iron: cap - 5 };
  assert.deepEqual(w.read(week).stock, spent);
  assert.deepEqual(w.read(week + 128_571).stock, spent);
  assert.deepEqual(w.read(week + 128_572).stock, { wood: cap - 14, stone: cap - 9, iron: cap - 4 });
});

test("unrelated resource production cannot erase already delivered loot or produce beyond the warehouse", (t) => {
  const w = world(t);
  const cap = storageCapacity(1);
  // A returning column credits its loot in full. Spending can bring the
  // balance back below capacity, but a stone tick must not delete that wood.
  const stock = { wood: cap + 10, stone: cap - 5, iron: cap };
  w.store.db.prepare("UPDATE local_villages SET resources_json = ? WHERE id = ?").run(JSON.stringify(stock), w.id);
  assert.deepEqual(w.read(HOUR).stock, { wood: cap + 10, stone: cap, iron: cap });
  assert.deepEqual(w.read(2 * HOUR).carry, zero);
  assert.equal(w.store.queueVillageRecruit(w.worldId, w.id, "militia", 1).type, "command.accepted");
  assert.equal(w.read(2 * HOUR).stock.wood, cap - 5);
  assert.equal(w.read(2 * HOUR + 128_571).stock.wood, cap - 5);
  assert.equal(w.read(2 * HOUR + 128_572).stock.wood, cap - 4);
});
