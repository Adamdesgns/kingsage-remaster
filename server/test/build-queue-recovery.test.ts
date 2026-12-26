// The same closed SQLite save is run with and without readers. A waiting
// order must spend exactly once at the first eligible millisecond in either.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { type TestContext } from "node:test";
import {
  buildingCost, buildingDurationSeconds, emptyArmy, makeCommandEnvelope,
  productionPerHour, storageCapacity, UNPLANNED_ATTACK_PLAN, type BuildingType, type GameCommand,
} from "../../packages/game-core/src/index.ts";
import { SharedWorldStore, type SessionPlayer } from "../src/store.ts";

const START = Date.parse("2026-12-25T08:00:00.413Z");
const HOUR = 3_600_000;
const iso = (elapsed: number) => new Date(START + elapsed).toISOString();

function issue(store: SharedWorldStore, player: SessionPlayer, commandId: string, command: GameCommand) {
  const view = store.getSnapshot(player);
  const request = makeCommandEnvelope({
    actorPlayerId: player.id, worldId: view.world.id, expectedWorldVersion: view.snapshotVersion,
    commandId, command, issuedAt: view.serverTime,
  });
  const receipt = store.applyCommand(player, request);
  assert.equal(receipt.type, "command.accepted");
  return { request, receipt };
}

function jobs(store: SharedWorldStore, id: string) {
  return store.db.prepare(`
    SELECT started_at, completes_at, status FROM local_construction_jobs WHERE village_id = ? ORDER BY rowid
  `).all(id);
}

test("restarting without readers catches both income thresholds and uses the upgraded rate on the next job", (t) => {
  const root = mkdtempSync(join(tmpdir(), "waiting-queue-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  let elapsed = 0;
  const open = (path: string) => new SharedWorldStore(join(root, path), { now: () => new Date(START + elapsed) });
  const store = open("save");
  const { player } = store.linkRobloxPlayer({ robloxUserId: 847001, displayName: "Quartermaster" });
  const id = store.getSnapshot(player).kingdom.capitalVillageId;
  const build = { type: "village.build.queue", payload: { villageId: id, building: "timber" } } as const;
  const held = (() => {
    try {
      issue(store, player, "guard", { type: "village.recruit.queue", payload: { villageId: id, troop: "spear", quantity: 23 } });
      const orders = [issue(store, player, "first", build), issue(store, player, "second", build)];
      assert.deepEqual(jobs(store, id).map((j) => j.status), ["waiting", "waiting"]);
      const neighbor = store.linkRobloxPlayer({ robloxUserId: 847002, displayName: "Neighbor" }).player;
      const pending = store.getSnapshot(player);
      assert.deepEqual(pending.constructionJobs, []);
      assert.deepEqual(pending.waitingConstructionJobs, orders.map(({ receipt }, index) => ({
        id: receipt.payload.constructionJob!.id, villageId: id, building: "timber",
        targetLevel: index + 2, position: index + 1, cost: buildingCost("timber", index + 1),
      })));
      assert.deepEqual(pending.villageEconomy[0].buildQuotes.timber, { targetLevel: 4, cost: buildingCost("timber", 3) });
      const other = store.getSnapshot(neighbor);
      assert.deepEqual(other.waitingConstructionJobs, []);
      assert.deepEqual(other.villageEconomy.map((e) => e.villageId), [other.kingdom.capitalVillageId]);
      assert.deepEqual(other.villageEconomy[0].buildQuotes.timber, { targetLevel: 2, cost: buildingCost("timber", 1) });
      return orders;
    } finally { store.close(); }
  })();

  // 23 Squires leave 50 wood. The first 25 wood at level 1 start Timber 2.
  // Fractional progress during construction carries into the Timber 3 wait.
  const cost1 = buildingCost("timber", 1).wood, cost2 = buildingCost("timber", 2).wood;
  const ready = Math.ceil((cost1 - 50) * HOUR / productionPerHour(1));
  const done = ready + buildingDurationSeconds("timber", 1, 1) * 1000;
  const second = done + Math.ceil(((cost1 + cost2 - 50) * HOUR - done * productionPerHour(1)) / productionPerHour(2));
  const finished = second + buildingDurationSeconds("timber", 2, 1) * 1000;
  function recover(label: string, steps: number[]) {
    copyFileSync(join(root, "save"), join(root, label));
    const observations = [];
    for (const at of steps) {
      elapsed = at;
      const current = open(label);
      try {
        for (const { request, receipt } of held) assert.deepEqual(current.applyCommand(player, request), receipt);
        const view = current.getSnapshot(player);
        const village = view.world.villages.find((v) => v.id === id)!;
        observations.push({
          active: view.constructionJobs, waiting: view.waitingConstructionJobs,
          work: jobs(current, id), stock: village.resources, timber: village.buildings.timber, squires: village.army.spear,
          completed: view.notifications.filter((n) => n.kind === "construction").length,
        });
        assert.deepEqual(current.materializeDueJobs(), []);
      } finally { current.close(); }
    }
    return observations;
  }
  const [before, funded, midway, near, final] = recover("active", [ready - 1, ready, 2 * HOUR, finished - 1, 6 * HOUR]);
  assert.equal(before.stock.wood, 74);
  assert.equal(before.work[0].status, "waiting");
  assert.equal(funded.stock.wood, 0);
  assert.equal(funded.work[0].status, "queued");
  assert.equal(funded.active[0].id, before.waiting[0].id);
  assert.deepEqual(funded.waiting, [before.waiting[1]]);
  assert.equal(midway.waiting[0].position, 1);
  assert.equal(near.active[0].id, before.waiting[1].id);
  assert.deepEqual(near.waiting, []);
  assert.deepEqual(final.waiting, []);
  assert.deepEqual(final.active, []);
  assert.equal(midway.stock.wood, 35);
  assert.equal(midway.timber, 2);
  assert.equal(near.timber, 2);
  assert.equal(near.work[1].status, "queued");
  assert.equal(final.timber, 3);
  assert.equal(final.squires, 23);
  assert.equal(final.completed, 2);
  assert.deepEqual(final.work.map((j) => [j.started_at, j.completes_at, j.status]), [
    [iso(ready), iso(done), "complete"], [iso(second), iso(finished), "complete"],
  ]);
  assert.deepEqual(recover("late", [2 * HOUR]), [midway]);
  assert.deepEqual(recover("absent", [6 * HOUR, 6 * HOUR]), [final, final]);
});

test("an affordable Timber 3 cannot spend ahead of Timber 2 behind an unfunded keep", (t) => {
  let elapsed = 0;
  const store = new SharedWorldStore(":memory:", { now: () => new Date(START + elapsed) });
  t.after(() => store.close());
  const { player } = store.linkRobloxPlayer({ robloxUserId: 847001, displayName: "Builder" });
  const view = () => store.getSnapshot(player);
  const villageId = view().kingdom.capitalVillageId;
  const home = () => view().world.villages.find((v) => v.id === villageId)!;
  const build = (id: string, building: "hq" | "timber") => issue(store, player, id,
    { type: "village.build.queue", payload: { villageId, building } });

  issue(store, player, "guard", { type: "village.recruit.queue", payload: { villageId, troop: "spear", quantity: 23 } });
  build("keep", "hq");
  build("lower", "timber");
  const price = buildingCost("timber", 2);
  elapsed = Math.ceil((price.wood - home().resources.wood) * HOUR / productionPerHour(1));
  const stock = home().resources;
  assert.ok(stock.wood < buildingCost("hq", 1).wood);
  assert.ok(stock.wood >= price.wood && stock.stone >= price.stone && stock.iron >= price.iron);
  const { request, receipt } = build("higher", "timber");
  assert.deepEqual(home().resources, stock, "a later level was charged before its predecessor");
  assert.deepEqual(view().constructionJobs, []);
  assert.deepEqual(view().waitingConstructionJobs.map((j) => [j.building, j.targetLevel, j.position]),
    [["hq", 2, 1], ["timber", 2, 2], ["timber", 3, 3]]);

  elapsed = 24 * HOUR;
  assert.equal(home().buildings.timber, 3, "the older job rolled back a paid level");
  const [keep, lower, higher] = jobs(store, villageId);
  assert.ok(String(keep.completes_at) <= String(lower.started_at));
  assert.ok(String(lower.completes_at) <= String(higher.started_at));
  assert.equal(higher.status, "complete");
  assert.deepEqual(store.applyCommand(player, request), receipt);
  assert.equal(jobs(store, villageId).length, 3);
});

test("five private construction books agree with the actual Village tab across a day of work", (t) => {
  let minutes = 0, serial = 0;
  const store = new SharedWorldStore(":memory:", { now: () => new Date(START + minutes * 60000) });
  t.after(() => store.close());
  const seats = Array.from({ length: 5 }, (_, i) => store.linkRobloxPlayer({
    robloxUserId: 7403100 + i, displayName: "Craft" + i,
  }).player);
  const books: unknown[] = [];
  function record() {
    for (const seat of seats) {
      const { kingdom, world, constructionJobs, waitingConstructionJobs, villageEconomy } = store.getSnapshot(seat);
      const home = world.villages.find(v => v.id === kingdom.capitalVillageId)!;
      assert.deepEqual(villageEconomy.map(e => e.villageId), [home.id]);
      for (const job of [...constructionJobs, ...waitingConstructionJobs]) assert.equal(job.villageId, home.id);
      books.push({ id: home.id, buildings: home.buildings, resources: home.resources,
        snapshot: { constructionJobs, waitingConstructionJobs, villageEconomy } });
    }
  }
  function submit(seat: SessionPlayer, building: BuildingType) {
    const v = store.getSnapshot(seat);
    const villageId = v.kingdom.capitalVillageId;
    const quote = v.villageEconomy[0].buildQuotes[building];
    const request = makeCommandEnvelope({
      actorPlayerId: seat.id, worldId: v.world.id, expectedWorldVersion: v.snapshotVersion,
      commandId: "bench-" + ++serial, issuedAt: v.serverTime,
      command: { type: "village.build.queue", payload: { villageId, building } },
    });
    const result = store.applyCommand(seat, request);
    assert.deepEqual(store.applyCommand(seat, request), result);
    if ("problem" in quote) {
      assert.equal(result.type, "command.rejected");
      assert.equal(result.payload.message, quote.problem);
    } else {
      assert.equal(result.type, "command.accepted");
      assert.equal(result.payload.constructionJob!.targetLevel, quote.targetLevel);
      assert.deepEqual(quote.cost, buildingCost(building, quote.targetLevel - 1));
    }
  }
  record();
  for (let round = 0; round < 11; round++) {
    submit(seats[0], "timber");
    submit(seats[1], round % 2 ? "quarry" : "timber");
    submit(seats[2], (["farm", "warehouse", "hq", "timber"] as const)[round % 4]);
    submit(seats[3], "wall");
    // The last seat watches without placing any orders.
    record();
  }
  for (minutes of [1, 9, 15, 17, 20, 33, 60, 217, 360, 720, 1440]) record();
  assert.equal(books.length, 115);
  const proof = execFileSync("lune", ["run", "roblox/scripts/client-audit-check.luau", "--quotes"], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input: JSON.stringify(books),
  });
  assert.match(proof, /PASS  1495 owner construction rows/);
});

function raid(t: TestContext, attackers: number) {
  let elapsed = 0;
  const store = new SharedWorldStore(":memory:", {
    now: () => new Date(START + elapsed), devSeedArmy: { scout: 1, axe: 24 },
  });
  t.after(() => store.close());
  const link = (robloxUserId: number) => store.linkRobloxPlayer({ robloxUserId, displayName: "Builder" }).player;
  const player = link(847001), rival = link(847002);
  const origin = store.getSnapshot(player), target = store.getSnapshot(rival);
  const endpoints = { fromVillageId: origin.kingdom.capitalVillageId, targetVillageId: target.kingdom.capitalVillageId };
  const scout = issue(store, player, "spy", { type: "march.launch", payload: { ...endpoints, kind: "scout", army: { ...emptyArmy(), scout: 1 } } });
  elapsed = Date.parse(scout.receipt.payload.march!.arrivesAt) - START;
  const report = store.getSnapshot(player).scoutReports[0];
  const attack = issue(store, player, "army", { type: "march.launch", payload: { ...endpoints, kind: "attack", army: { ...emptyArmy(), axe: attackers } } });
  const march = attack.receipt.payload.march!;
  return { store, player, rival, ...endpoints, march, report, advance(at: number) { elapsed = at; } };
}

test("the same warehouse frees a camp when ordered at crew release or one millisecond earlier", (t) => {
  const week = 7 * 24 * HOUR;
  const directory = mkdtempSync(join(tmpdir(), "warehouse-"));
  t.after(() => rmSync(directory, { recursive: true, force: true }));
  const freeAt = week + buildingDurationSeconds("timber", 7, 1) * 1000;
  const capacity = storageCapacity(1);
  const bill = buildingCost("timber", 8);
  const stores = buildingCost("warehouse", 1);
  assert.ok(bill.stone > capacity && bill.stone <= storageCapacity(2));
  const fundedAt = week + Math.ceil((buildingCost("timber", 7).stone + bill.stone + stores.stone - capacity)
    * HOUR / productionPerHour(1));

  function run(label: string, offset: number, observe: boolean) {
    let at = 0;
    const open = () => new SharedWorldStore(join(directory, label), { now: () => new Date(START + at) });
    let store = open();
    try {
      const { player } = store.linkRobloxPlayer({ robloxUserId: 847001, displayName: "Builder" });
      const view = () => store.getSnapshot(player);
      const villageId = view().kingdom.capitalVillageId;
      const home = () => view().world.villages.find(v => v.id === villageId)!;
      const place = (building: BuildingType, level: number) => issue(store, player, building + level,
        { type: "village.build.queue", payload: { villageId, building } });
      for (let level = 2; level <= 7; level++) place("timber", level);
      at = week;
      assert.equal(home().resources.stone, capacity);
      place("timber", 8);
      const camp = place("timber", 9);
      at = freeAt + offset;
      const before = home().resources;
      const warehouse = place("warehouse", 2);
      if (offset < 0) {
        assert.deepEqual(home().resources, before);
        assert.deepEqual(view().waitingConstructionJobs.map(j => j.building), ["timber", "warehouse"]);
      }
      store.close();
      store = open();
      if (observe) {
        at = freeAt;
        const active = view().constructionJobs[0];
        assert.equal(active?.id, warehouse.receipt.payload.constructionJob!.id);
        assert.equal(active.startedAt, iso(freeAt));
        assert.equal(home().resources.stone, before.stone - stores.stone);
        at = fundedAt - 1;
        assert.equal(home().resources.stone, bill.stone - 1);
        assert.deepEqual(view().constructionJobs, []);
        at = fundedAt;
        assert.equal(view().constructionJobs[0].id, camp.receipt.payload.constructionJob!.id);
        assert.equal(home().resources.stone, 0);
      }
      at = 2 * week;
      const final = home();
      assert.equal(final.buildings.warehouse, 2);
      assert.equal(final.buildings.timber, 9);
      assert.deepEqual(view().waitingConstructionJobs, []);
      assert.deepEqual(store.applyCommand(player, warehouse.request), warehouse.receipt);
      const work = jobs(store, villageId);
      assert.equal(work.length, 9);
      assert.equal(work[7].started_at, iso(fundedAt));
      assert.equal(work[8].started_at, iso(freeAt));
      return { work, stock: final.resources };
    } finally { store.close(); }
  }
  const onTime = run("on-time", 0, true);
  assert.deepEqual(run("early", -1, true), onTime);
  assert.deepEqual(run("no-readers", -1, false), onTime);
});

test("recovery respects a frozen village, the first warehouse and the original head once it fits", (t) => {
  const r = raid(t, 1);
  const villageId = r.targetVillageId;
  const view = () => r.store.getSnapshot(r.rival);
  const village = view().world.villages.find(v => v.id === villageId)!;
  r.store.db.prepare("UPDATE local_villages SET buildings_json = ? WHERE id = ?")
    .run(JSON.stringify({ ...village.buildings, timber: 8 }), villageId);
  r.advance(Date.parse(r.march.arrivesAt) - START);
  const battle = issue(r.store, r.player, "open", {
    type: "battle.open", payload: { marchId: r.march.id, targetVillageVersion: r.report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN },
  }).receipt.payload.battle!;
  const deadline = Date.parse(battle.openedAt) - START + 180_000;
  for (const [index, building] of (["timber", "warehouse", "warehouse"] as const).entries()) {
    issue(r.store, r.rival, "build-" + index, { type: "village.build.queue", payload: { villageId, building } });
  }
  r.advance(deadline - 1);
  assert.equal(view().waitingConstructionJobs.length, 3);
  assert.deepEqual(view().constructionJobs, []);
  assert.deepEqual(r.store.getSnapshot(r.player).waitingConstructionJobs, []);
  r.advance(deadline);
  assert.equal(view().constructionJobs[0]?.targetLevel, 2);
  assert.equal(view().constructionJobs[0].startedAt, iso(deadline));
  r.advance(deadline + HOUR);
  assert.deepEqual(view().constructionJobs, []);
  assert.deepEqual(view().waitingConstructionJobs.map(j => j.targetLevel), [9, 3]);
});

test("warehouse recovery respects request time, payment, prerequisites and banked loot", (t) => {
  let at = 0;
  const store = new SharedWorldStore(":memory:", { now: () => new Date(START + at) });
  t.after(() => store.close());
  const view = store.getSnapshot(store.linkRobloxPlayer({ robloxUserId: 847001, displayName: "Builder" }).player);
  const [poor, later, locked, banked] = view.world.villages;
  const price = buildingCost("warehouse", 1);
  const funded = Math.ceil(price.stone * HOUR / productionPerHour(1));
  for (const v of [poor, later, locked, banked]) {
    const levels = { ...v.buildings, timber: 8, wall: 7, hq: 2, warehouse: 1, quarry: 1, iron: 1 };
    // Banked loot can already cover the over-cap ingredient while
    // ordinary production is still working on the rest of the bill.
    const stone = v === banked ? buildingCost("timber", 8).stone : 0;
    store.db.prepare("UPDATE local_villages SET resources_json = ?, buildings_json = ? WHERE id = ?")
      .run(JSON.stringify({ wood: 0, stone, iron: 0 }), JSON.stringify(levels), v.id);
    for (const building of [v === locked ? "wall" : "timber", "warehouse"] as const)
      assert.equal(store.queueVillageBuild(view.world.id, v.id, building).type, "command.accepted");
    if (v === locked) store.db.prepare("UPDATE local_villages SET buildings_json = ? WHERE id = ?")
      .run(JSON.stringify({ ...levels, hq: 1 }), v.id);
  }
  // A restored save can have a request later than its last economy timestamp.
  store.db.prepare("UPDATE local_construction_jobs SET started_at = ? WHERE village_id = ? AND building = 'warehouse'")
    .run(iso(funded + 1), later.id);
  at = funded - 1;
  store.materializeDueJobs();
  assert.equal(jobs(store, poor.id)[1].status, "waiting");
  at = funded;
  store.materializeDueJobs();
  assert.equal(jobs(store, poor.id)[1].started_at, iso(funded));
  assert.equal(jobs(store, later.id)[1].status, "waiting");
  at += HOUR;
  store.materializeDueJobs();
  assert.equal(jobs(store, later.id)[1].started_at, iso(funded + 1));
  for (const v of [locked, banked]) assert.deepEqual(jobs(store, v.id).map(j => j.status), ["waiting", "waiting"]);
});

test("loot arriving with crew release pays the original head before warehouse recovery", (t) => {
  const r = raid(t, 20);
  const villageId = r.fromVillageId;
  r.advance(Date.parse(r.march.arrivesAt) - START + r.store.autoResolveMs);
  const view = () => r.store.getSnapshot(r.player);
  const home = view().world.villages.find(v => v.id === villageId)!;
  const returning = view().marches.find(m => m.id === r.march.id)!;
  const cap = storageCapacity(1);
  const bill = buildingCost("barracks", 6);
  assert.ok(bill.wood > cap && bill.wood <= cap - buildingCost("farm", 1).wood + returning.loot.wood);
  r.store.db.prepare("UPDATE local_villages SET buildings_json = ?, resources_json = ? WHERE id = ?")
    .run(JSON.stringify({ ...home.buildings, barracks: 6 }), JSON.stringify({ wood: cap, stone: cap, iron: cap }), villageId);
  for (const building of ["farm", "barracks", "warehouse"] as const)
    issue(r.store, r.player, building, { type: "village.build.queue", payload: { villageId, building } });
  r.store.db.prepare("UPDATE local_construction_jobs SET completes_at = ? WHERE village_id = ? AND status = 'queued'")
    .run(returning.arrivesAt, villageId);
  r.advance(Date.parse(returning.arrivesAt) - START);
  const delivered = view();
  assert.equal(delivered.constructionJobs[0].building, "barracks");
  assert.equal(delivered.constructionJobs[0].startedAt, returning.arrivesAt);
  assert.deepEqual(delivered.waitingConstructionJobs.map(j => j.building), ["warehouse"]);
});

test("returned loot funds the waiting job at delivery, even if production alone could not yet pay", (t) => {
  const r = raid(t, 20);
  const id = r.fromVillageId;
  r.store.db.prepare("UPDATE local_villages SET resources_json = ? WHERE id = ?")
    .run(JSON.stringify({ wood: 50, stone: 300, iron: 200 }), id);
  issue(r.store, r.player, "camp", { type: "village.build.queue", payload: { villageId: id, building: "timber" } });
  assert.equal(jobs(r.store, id)[0].status, "waiting");
  r.advance(30 * 60_000);
  const view = r.store.getSnapshot(r.player);
  const returning = view.marches.find((m) => m.id === r.march.id)!;
  assert.equal(returning.status, "complete");
  assert.ok(returning.loot.wood >= 25);
  const [job] = jobs(r.store, id);
  assert.equal(job.started_at, returning.arrivesAt);
  assert.equal(job.status, "complete");
  assert.equal(view.world.villages.find((v) => v.id === id)!.buildings.timber, 2);
});

test("a frozen siege cannot spend its stores, then waiting work starts at the exact unattended resolution", (t) => {
  const r = raid(t, 1);
  const id = r.targetVillageId;
  r.advance(Date.parse(r.march.arrivesAt) - START);
  const battle = issue(r.store, r.player, "open", {
    type: "battle.open", payload: { marchId: r.march.id, targetVillageVersion: r.report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN },
  }).receipt.payload.battle!;
  issue(r.store, r.rival, "camp", { type: "village.build.queue", payload: { villageId: id, building: "timber" } });
  const deadline = Date.parse(battle.openedAt) - START + 180_000;
  r.advance(deadline - 1);
  r.store.materializeDueJobs();
  assert.equal(jobs(r.store, id)[0].status, "waiting");
  const paused = r.store.getSnapshot(r.rival);
  assert.equal(paused.waitingConstructionJobs[0].position, 1);
  assert.equal(paused.waitingConstructionJobs[0].villageId, id);
  assert.deepEqual(r.store.getSnapshot(r.player).waitingConstructionJobs, []);
  r.advance(HOUR);
  const view = r.store.getSnapshot(r.rival);
  assert.equal(view.battleSessions[0].resolvedAt, iso(deadline));
  const [job] = jobs(r.store, id);
  assert.equal(job.started_at, iso(deadline));
  assert.equal(job.status, "complete");
});

test("impossible thresholds do not stall other villages or bypass prerequisites", (t) => {
  let elapsed = 0;
  const store = new SharedWorldStore(":memory:", { now: () => new Date(START + elapsed) });
  t.after(() => store.close());
  const world = store.getSnapshot(store.linkRobloxPlayer({ robloxUserId: 847001, displayName: "Builder" }).player).world;
  const [idle, full, locked, ready] = world.villages;
  for (const v of [idle, full, locked, ready]) {
    const buildings = { ...v.buildings, timber: v === idle ? 0 : v === full ? 9 : 1, hq: 2, wall: 1, quarry: 1, iron: 1, warehouse: 1 };
    store.db.prepare("UPDATE local_villages SET resources_json = ?, buildings_json = ? WHERE id = ?")
      .run(JSON.stringify({ wood: 0, stone: 0, iron: 0 }), JSON.stringify(buildings), v.id);
    assert.equal(store.queueVillageBuild(world.id, v.id, v === locked ? "wall" : "timber").type, "command.accepted");
    if (v === locked) store.db.prepare("UPDATE local_villages SET buildings_json = ? WHERE id = ?")
      .run(JSON.stringify({ ...buildings, hq: 1 }), v.id);
  }
  elapsed = 7 * 24 * HOUR;
  store.materializeDueJobs();
  assert.equal(jobs(store, ready.id)[0].status, "complete");
  for (const v of [idle, full, locked]) assert.equal(jobs(store, v.id)[0].status, "waiting");
  assert.deepEqual(store.materializeDueJobs(), []);

  // A different building can still lift the cap blocking the camp.
  assert.equal(store.queueVillageBuild(world.id, full.id, "warehouse").type, "command.accepted");
  assert.deepEqual(jobs(store, full.id).map((job) => job.status), ["waiting", "queued"]);
});

test("at an exact tie the siege resolves before a newly funded order can move stock", (t) => {
  const r = raid(t, 20);
  const id = r.targetVillageId;
  const deadline = Date.parse(r.march.arrivesAt) - START + r.store.autoResolveMs;
  r.advance(deadline - 1);
  r.store.materializeDueJobs();
  const cost = buildingCost("timber", 1);
  r.store.db.prepare("UPDATE local_villages SET resources_json = ? WHERE id = ?")
    .run(JSON.stringify({ ...cost, wood: cost.wood - 1 }), id);
  r.store.db.prepare("UPDATE local_village_economy SET resource_carry_json = ? WHERE village_id = ?")
    .run(JSON.stringify({ wood: (HOUR - productionPerHour(1)) / HOUR, stone: 0, iron: 0 }), id);
  issue(r.store, r.rival, "camp", { type: "village.build.queue", payload: { villageId: id, building: "timber" } });
  r.advance(deadline);
  const view = r.store.getSnapshot(r.rival);
  const taken = view.battleSessions[0].outcome!.loot.wood;
  assert.ok(taken > 0);
  assert.equal(view.world.villages.find((v) => v.id === id)!.resources.wood, cost.wood - taken);
  assert.equal(jobs(r.store, id)[0].status, "waiting");
});

test("a failure between payment and activation rolls both back before a retry", (t) => {
  let elapsed = 0;
  const store = new SharedWorldStore(":memory:", { now: () => new Date(START + elapsed) });
  t.after(() => store.close());
  const { player } = store.linkRobloxPlayer({ robloxUserId: 847001, displayName: "Builder" });
  const id = store.getSnapshot(player).kingdom.capitalVillageId;
  store.db.prepare("UPDATE local_villages SET resources_json = ? WHERE id = ?")
    .run(JSON.stringify({ wood: 74, stone: 90, iron: 60 }), id);
  issue(store, player, "camp", { type: "village.build.queue", payload: { villageId: id, building: "timber" } });
  const balances = () => store.db.prepare(`
    SELECT v.resources_json, e.last_materialized_at, e.resource_carry_json, v.state_version
    FROM local_villages v JOIN local_village_economy e ON e.village_id = v.id WHERE v.id = ?
  `).get(id)!;
  const before = balances();
  store.db.exec(`
    CREATE TRIGGER fail_start BEFORE UPDATE OF status ON local_construction_jobs
    WHEN OLD.status = 'waiting' AND NEW.status = 'queued' BEGIN SELECT RAISE(ABORT, 'test interruption'); END;
  `);
  elapsed = Math.ceil(HOUR / productionPerHour(1));
  assert.throws(() => store.materializeDueJobs(), /test interruption/);
  assert.deepEqual(balances(), before);
  assert.equal(jobs(store, id)[0].status, "waiting");
  store.db.exec("DROP TRIGGER fail_start");
  store.materializeDueJobs();
  const after = balances();
  assert.deepEqual(JSON.parse(String(after.resources_json)), { wood: 0, stone: 1, iron: 1 });
  assert.equal(jobs(store, id)[0].started_at, iso(elapsed));
  assert.equal(jobs(store, id)[0].status, "queued");
  store.materializeDueJobs();
  assert.deepEqual(balances(), after);
});

test("crew payment on a full delivery restarts only the capped material's production clock", (t) => {
  const r = raid(t, 20);
  const villageId = r.fromVillageId;
  const view = () => r.store.getSnapshot(r.player);
  const home = () => view().world.villages.find(v => v.id === villageId)!;
  r.advance(Date.parse(r.march.arrivesAt) - START + r.store.autoResolveMs);
  const returning = view().marches.find(m => m.id === r.march.id)!;
  const arrival = Date.parse(returning.arrivesAt) - START;
  const camp = buildingCost("barracks", 6);
  const timber = buildingCost("timber", 1);
  const rate = productionPerHour(1);
  const duration = buildingDurationSeconds("barracks", 6, 1) * 1000;
  const needed = Math.floor(duration * rate / HOUR) + 1;
  const stock = {
    wood: camp.wood + timber.wood - needed - returning.loot.wood,
    stone: camp.stone + timber.stone,
    iron: camp.iron + timber.iron,
  };
  // Advance a real raid to the last millisecond. Keep the actual accumulated
  // production fractions. Only the incoming wood crosses the warehouse cap.
  r.advance(arrival - 1);
  assert.ok(stock.wood < storageCapacity(1) && stock.wood + returning.loot.wood > storageCapacity(1));
  r.store.db.prepare("UPDATE local_villages SET buildings_json = ?, resources_json = ? WHERE id = ?")
    .run(JSON.stringify({ ...home().buildings, barracks: 6 }), JSON.stringify(stock), villageId);
  issue(r.store, r.player, "camp", { type: "village.build.queue", payload: { villageId, building: "barracks" } });
  assert.equal(jobs(r.store, villageId)[0].status, "waiting");

  r.advance(arrival);
  const paid = home().resources;
  assert.equal(jobs(r.store, villageId)[0].started_at, returning.arrivesAt);
  assert.equal(paid.wood, stock.wood + returning.loot.wood - camp.wood);
  issue(r.store, r.player, "timber", { type: "village.build.queue", payload: { villageId, building: "timber" } });
  r.advance(arrival + Math.ceil(HOUR / rate) - 1);
  const beforeTick = home().resources;
  const funded = arrival + Math.ceil(needed * HOUR / rate);
  r.advance(funded - 1);
  const beforePayment = home().resources.wood;
  const status = jobs(r.store, villageId)[1].status;
  r.advance(funded);
  assert.equal(home().resources.wood, 0);
  assert.equal(jobs(r.store, villageId)[1].started_at, iso(funded));
  assert.equal(beforePayment, timber.wood - 1);
  assert.equal(status, "waiting");
  assert.deepEqual(beforeTick, { wood: paid.wood, stone: paid.stone + 1, iron: paid.iron + 1 });
});
