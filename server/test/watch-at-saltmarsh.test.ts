// A single clock drives the real HTTP envelope, SQLite deadlines, and every
// observer. No player data, accelerated travel, direct combat calls or sleeps.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import {
  addArmies, approachDirection, armyUnitCount, emptyArmy, makeCommandEnvelope, TROOP_ORDER, UNPLANNED_ATTACK_PLAN,
  type GameCommand,
} from "../../packages/game-core/src/index.ts";
import { createWorldHttpServer } from "../src/http.ts";
import { SharedWorldStore, type CommandResult, type SharedWorldSnapshot } from "../src/store.ts";

const A = 97201, D = 97202, O = 97203;
const KEY = "disposable-watch-test";
const spy = { ...emptyArmy(), scout: 1 };
const force = { ...emptyArmy(), axe: 20 };
function home(view: SharedWorldSnapshot) {
  const village = view.world.villages.find(v => v.id === view.kingdom.capitalVillageId);
  assert.ok(village && village.kingdomId === view.kingdom.id);
  return village;
}

test("Watch at Saltmarsh: a late warning, stale report and empty-server siege agree after reverse rejoin", async t => {
  t.mock.timers.enable({ apis: ["Date"], now: Date.parse("2026-12-25T08:00:00.413Z") });
  const advance = (at: number) => { assert.ok(at >= Date.now()); t.mock.timers.setTime(at); };
  const dir = mkdtempSync(join(tmpdir(), "kingsmarch-watch-"));
  const open = () => new SharedWorldStore(join(dir, "world.sqlite"), {
    devSeedArmy: { axe: 24, scout: 1 }, devSeedBuildingLevel: 2,
  });
  let store = open();
  const serve = () => createWorldHttpServer({ store, robloxKey: KEY, materializeIntervalMs: 3_600_000 });
  let app = serve();
  t.after(async () => {
    if (app.server.listening) await app.close();
    store.close();
    rmSync(dir, { recursive: true, force: true });
  });
  const listen = () => new Promise<void>(resolve => app.server.listen(0, "127.0.0.1", resolve));
  await listen();
  async function post<T>(path: string, body: unknown, status = 200): Promise<T> {
    const address = app.server.address();
    assert.ok(address && typeof address !== "string");
    const response = await fetch(`http://127.0.0.1:${address.port}/api/roblox/${path}`, {
      method: "POST", headers: { "content-type": "application/json", "x-kingsage-key": KEY },
      body: JSON.stringify(body),
    });
    const result = await response.json();
    assert.equal(response.status, status, JSON.stringify(result));
    return result as T;
  }
  async function state(...robloxUserIds: number[]) {
    const batch = await post<{ serverTime: string; states: Record<number, SharedWorldSnapshot> }>("state", { robloxUserIds });
    assert.equal(batch.serverTime, new Date().toISOString());
    for (const id of robloxUserIds) {
      const view = batch.states[id];
      assert.equal(view.serverTime, batch.serverTime);
      assert.deepEqual(view.chatMessages, []);
      for (const rival of view.world.kingdoms.filter(k => k.id !== view.kingdom.id)) {
        assert.equal(rival.controllerPlayerId, null);
        assert.ok(TROOP_ORDER.every(unit => rival.troopLevels[unit] === 0));
      }
      if (id !== O) continue;
      for (const privateRows of [view.watchReports, view.scoutReports, view.battleSessions, view.marches,
        view.recruitmentJobs, view.researchJobs, view.notifications]) assert.deepEqual(privateRows, []);
      for (const city of view.world.villages.filter(v => v.kingdomId !== view.kingdom.id)) {
        assert.deepEqual(city.army, emptyArmy());
        assert.deepEqual(city.resources, { wood: 0, stone: 0, iron: 0 });
      }
    }
    return batch.states;
  }
  async function issue(robloxUserId: number, commandId: string, command: GameCommand) {
    const expectedWorldVersion = (await state(robloxUserId))[robloxUserId].snapshotVersion;
    const request = { robloxUserId, commandId, command, expectedWorldVersion };
    const receipt = await post<CommandResult>("commands", request);
    assert.equal(receipt.type, "command.accepted");
    return { request, receipt, ...receipt.payload };
  }
  const link = (robloxUserId: number) => post<{ created: boolean; playerId: string }>("session", {
    robloxUserId, displayName: "Watch" + robloxUserId,
  });
  // Emberfall seats 1 and 5 are the near rivals. Fill two idle seats so
  // neither the map nor a Freehold has to change to get a short PvP trip.
  for (const id of [A, O, 97204, 97205, D]) assert.equal((await link(id)).created, true);
  const initial = await state(A, D, O);
  const origin = home(initial[A]), target = home(initial[D]);
  for (const id of [A, D]) assert.ok(!JSON.stringify(initial[O]).includes(initial[id].player.id));
  // A historical chat row and a completed upgrade must stay private even
  // when all three IDs share the same HTTP response.
  const legacy = store.applyCommand(initial[D].player, makeCommandEnvelope({
    commandId: "old-note", actorPlayerId: initial[D].player.id, worldId: initial[D].world.id,
    expectedWorldVersion: initial[D].snapshotVersion, issuedAt: initial[D].serverTime,
    command: { type: "chat.send", payload: { channelId: "world:" + initial[D].world.id, body: "Old feast notice" } },
  }));
  assert.equal(legacy.type, "command.accepted");
  const research = await issue(D, "study", { type: "kingdom.research.queue",
    payload: { villageId: target.id, troop: "militia", targetLevel: 2 } });
  advance(Date.parse(research.researchJob!.completesAt));
  assert.equal((await state(A, D, O))[D].kingdom.troopLevels.militia, 2);
  const route = { fromVillageId: origin.id, targetVillageId: target.id };
  const scout = await issue(A, "look", { type: "march.launch", payload: { ...route, kind: "scout", army: spy } });
  advance(Date.parse(scout.march!.arrivesAt));
  const scouted = (await state(A))[A];
  const report = scouted.scoutReports[0];
  assert.deepEqual(report.observedArmy, target.army);
  advance(Date.parse(scouted.marches[0].arrivesAt));
  const launch = await issue(A, "ride", { type: "march.launch", payload: {
    ...route, kind: "attack", route: "woods", army: force, plan: UNPLANNED_ATTACK_PLAN,
  } });
  const march = launch.march!;
  const start = Date.parse(march.departedAt), arrival = Date.parse(march.arrivesAt);
  assert.equal(arrival - start, 34_000);
  // The first batched pull just misses a sighting. A normal heartbeat later,
  // only 2.001 seconds remain, even though the simulation gave 12 seconds.
  advance(start + 21_999);
  const before = await state(D, A, O);
  assert.deepEqual(before[D].watchReports, []);
  // One local development batch later, the same march is already in the
  // private window. No faster travel, early detection or extra scout data.
  advance(start + 24_999);
  const preview = await state(A, O, D);
  assert.equal(arrival - Date.now(), 9_001);
  assert.equal(preview[D].snapshotVersion, before[D].snapshotVersion);
  assert.deepEqual(preview[A].watchReports, []);
  assert.ok(!JSON.stringify([preview[D], preview[O]]).includes(march.id));
  advance(start + 31_999);
  const seen = await state(O, D, A);
  assert.equal(seen[D].snapshotVersion, before[D].snapshotVersion);
  assert.equal(arrival - Date.now(), 2001);
  const edge = Math.floor(arrival / 5000) * 5000;
  const warning = { targetVillageId: target.id, direction: approachDirection(origin, target),
    earliestArrival: new Date(edge).toISOString(), latestArrival: new Date(edge + 5000).toISOString() };
  assert.deepEqual(seen[D].watchReports, [{ ...warning, status: "approaching" }]);
  assert.deepEqual(preview[D].watchReports, seen[D].watchReports);
  assert.deepEqual(seen[A].watchReports, []);
  assert.ok(!JSON.stringify([seen[D], seen[O]]).includes(march.id));

  // The lookout leaves. A paid replacement reaches the garrison after
  // contact but before the unattended battle, while everyone is offline.
  await issue(D, "look-back", { type: "march.launch", payload: {
    fromVillageId: target.id, targetVillageId: origin.id, kind: "scout", army: spy,
  } });
  const levy = await issue(D, "levy", { type: "village.recruit.queue",
    payload: { villageId: target.id, troop: "militia", quantity: 1 } });
  const deadline = arrival + store.autoResolveMs;
  assert.ok(Date.parse(levy.recruitmentJob!.completesAt) > arrival && Date.parse(levy.recruitmentJob!.completesAt) < deadline);
  advance(arrival);
  const contact = await state(A, D, O);
  assert.deepEqual(contact[D].watchReports, [{ ...warning, status: "at_walls" }]);
  assert.deepEqual(contact[A].scoutReports, [report]);
  assert.equal(home(contact[D]).army.scout, 0);
  const openOrder = { robloxUserId: A, commandId: "take-field", expectedWorldVersion: contact[A].snapshotVersion,
    command: { type: "battle.open", payload: {
      marchId: march.id, targetVillageVersion: report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN,
    } } };
  const stale = await post<CommandResult>("commands", openOrder, 409);
  assert.equal(stale.type, "command.rejected");
  assert.equal(stale.payload.code, "STALE_SCOUT_REPORT");
  assert.deepEqual((await state(A))[A].battleSessions, []);

  async function restart(at: number, order: number[]) {
    await app.close();
    store.close();
    advance(at);
    store = open();
    const events = store.materializeDueJobs(); // no HTTP listener or player present
    app = serve();
    await listen();
    const views: Record<number, SharedWorldSnapshot> = {};
    for (const id of order) {
      const linked = await link(id);
      assert.equal(linked.created, false);
      assert.equal(linked.playerId, initial[id].player.id);
      views[id] = (await state(id))[id];
    }
    assert.deepEqual(store.materializeDueJobs(), []);
    assert.deepEqual(await post("commands", launch.request), launch.receipt);
    assert.deepEqual(await post("commands", levy.request), levy.receipt);
    assert.deepEqual(await post("commands", openOrder, 409), stale);
    return { views, events };
  }
  const { views, events } = await restart(deadline, [O, D, A]);
  assert.equal(events.filter(e => e.type === "battle.resolved").length, 1);
  assert.deepEqual(views[D].watchReports, []);
  assert.equal(views[A].battleSessions.length, 1);
  const [battle] = views[A].battleSessions;
  assert.deepEqual(views[D].battleSessions, [battle]);
  assert.equal(battle.marchId, march.id);
  assert.equal(Date.parse(battle.resolvedAt!), deadline);
  assert.deepEqual(battle.defenderArmy, addArmies(target.army, { ...emptyArmy(), militia: 1 }));
  assert.ok(battle.outcome && battle.settlement);
  const { outcome, settlement } = battle;
  assert.equal(outcome.winner, "attacker");
  assert.deepEqual(settlement.claim, { kind: "held", countsSpent: 0 });
  assert.deepEqual(addArmies(home(views[A]).army, force), origin.army);
  assert.deepEqual(addArmies(outcome.attackerCasualties, outcome.attackerSurvivors), force);
  assert.deepEqual(addArmies(home(views[D]).army, addArmies(outcome.defenderCasualties, outcome.yielded)), battle.defenderArmy);
  const returning = views[A].marches.find(m => m.id === march.id)!;
  assert.equal(returning.status, "returning");
  assert.deepEqual(returning.army, addArmies(outcome.attackerSurvivors, outcome.yielded));
  assert.equal(settlement.returning, armyUnitCount(returning.army));
  assert.equal(settlement.returnDue, returning.arrivesAt);
  assert.deepEqual(returning.loot, outcome.loot);
  assert.ok(outcome.loot.wood > 0);
  const notices = [A, D].map(id => views[id].notifications.filter(n => n.kind === "battle"));
  assert.deepEqual(notices.map(rows => rows.length), [1, 1]);
  assert.notEqual(notices[0][0].message, notices[1][0].message);
  assert.ok(!JSON.stringify(views[O]).includes(battle.id));
  const back = Date.parse(returning.arrivesAt);
  const delivered = await restart(back, [A, D, O]);
  assert.equal(delivered.events.filter(e => e.type === "march.completed").length, 1);
  const final = delivered.views;
  assert.equal(final[A].marches.find(m => m.id === march.id)?.status, "complete");
  assert.deepEqual(home(final[A]).army, addArmies(home(views[A]).army, returning.army));
  assert.deepEqual(home(final[D]).army, home(views[D]).army);
  for (const k of ["wood", "stone", "iron"] as const) {
    assert.equal(home(final[A]).resources[k], home(final[O]).resources[k] + outcome.loot[k]);
  }
  assert.deepEqual(await restart(back, [O, D, A]), { views: final, events: [] });
});
