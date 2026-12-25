// The same closed SQLite save is run with and without readers. A waiting
// order must spend exactly once at the first eligible millisecond in either.
import assert from "node:assert/strict";
import { copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { type TestContext } from "node:test";
import {
  buildingCost, buildingDurationSeconds, emptyArmy, makeCommandEnvelope,
  productionPerHour, UNPLANNED_ATTACK_PLAN, type GameCommand,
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
      assert.deepEqual(store.getSnapshot(neighbor).waitingConstructionJobs, []);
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
