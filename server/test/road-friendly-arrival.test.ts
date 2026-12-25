// Follow-up orders can be perfectly legal at departure and friendly on
// arrival. Exercise the real two-Count conquest against a seeded Freehold.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { type TestContext } from "node:test";
import {
  addArmies, distanceBetween, emptyArmy, makeCommandEnvelope, marchDurationSeconds,
  UNPLANNED_ATTACK_PLAN, type GameCommand, type MarchState,
} from "../../packages/game-core/src/index.ts";
import { SharedWorldStore } from "../src/store.ts";

const force = { ...emptyArmy(), axe: 50, noble: 1 };

function campaign(t: TestContext) {
  const directory = mkdtempSync(join(tmpdir(), "kingsmarch-friendly-"));
  let now = Date.parse("2026-12-25T12:00:00.317Z");
  const open = () => new SharedWorldStore(join(directory, "world.sqlite"), {
    now: () => new Date(now), devSeedArmy: { scout: 1, axe: 300 }, devSeedNobles: 6,
  });
  let store = open();
  t.after(() => { store.close(); rmSync(directory, { recursive: true, force: true }); });
  const { player } = store.linkRobloxPlayer({ robloxUserId: 91301, displayName: "Marshal" });
  const { player: observer } = store.linkRobloxPlayer({ robloxUserId: 91302, displayName: "Neighbor" });
  const view = () => store.getSnapshot(player);
  const opening = view();
  const origin = opening.world.villages.find((v) => v.id === opening.kingdom.capitalVillageId)!;
  const target = opening.world.villages.find((v) => v.id === "village-freehold-1")!;
  const endpoints = { fromVillageId: origin.id, targetVillageId: target.id };
  const issue = (commandId: string, command: GameCommand, actor = player) => {
    const snapshot = store.getSnapshot(actor);
    const envelope = makeCommandEnvelope({
      commandId, command, expectedWorldVersion: snapshot.snapshotVersion,
      worldId: snapshot.world.id, actorPlayerId: actor.id, issuedAt: snapshot.serverTime,
    });
    const receipt = store.applyCommand(actor, envelope);
    assert.equal(receipt.type, "command.accepted", JSON.stringify(receipt));
    return { ...receipt.payload, replay: () => assert.deepEqual(store.applyCommand(actor, envelope), receipt) };
  };
  const launch = (id: string) => {
    const accepted = issue(id, { type: "march.launch", payload: { ...endpoints, kind: "attack", army: force } });
    assert.ok(accepted.march);
    return { march: accepted.march, replay: accepted.replay };
  };
  const advance = (at: number) => { assert.ok(at >= now); now = at; };
  const scout = issue("scout", {
    type: "march.launch", payload: { ...endpoints, kind: "scout", army: { ...emptyArmy(), scout: 1 } },
  }).march!;
  advance(Date.parse(scout.arrivesAt));
  const first = launch("weaken");
  advance(Date.parse(first.march.arrivesAt) + store.autoResolveMs);
  assert.equal(view().kingdom.villagesConquered, 0);
  assert.equal(view().battleSessions[0].outcome?.winner, "attacker");
  // The second successful Count can now capture the village.
  const before = view().snapshotVersion;
  return {
    origin, target, player, observer, advance, issue, view, launch,
    rivalView: () => store.getSnapshot(observer),
    get store() { return store; },
    start: now, grace: store.autoResolveMs,
    restart(at: number) { store.close(); advance(at); store = open(); },
    events: () => store.readEvents(opening.world.id, before),
    publicEvents: () => store.readEvents(opening.world.id, before, observer.kingdomId),
    march: (id: string) => view().marches.find((m) => m.id === id)!,
    home: () => view().world.villages.find((v) => v.id === origin.id)!,
    holding: () => view().world.villages.find((v) => v.id === target.id)!,
    returnMs: marchDurationSeconds(distanceBetween(origin, target), "return", force) * 1000,
  };
}

function assertTurnedBack(march: MarchState, at: number, duration: number) {
  assert.equal(march.status, "returning");
  assert.equal(march.kind, "return");
  assert.equal(march.battleId, null);
  assert.deepEqual(march.army, force, "the Count and the entire escort survive");
  assert.deepEqual(march.loot, { wood: 0, stone: 0, iron: 0 });
  assert.equal(Date.parse(march.departedAt), at);
  assert.equal(Date.parse(march.arrivesAt), at + duration);
}

test("a capture sends waiting waves home and later arrivals turn around without plundering their own village", (t) => {
  const w = campaign(t);
  const capture = w.launch("take");
  const takenAt = Date.parse(capture.march.arrivesAt) + w.grace;
  w.advance(w.start + 1_000);
  const waiting = w.launch("waiting");
  w.advance(w.start + w.grace + 1);
  const later = w.launch("later");
  assert.equal(Date.parse(later.march.arrivesAt), takenAt + 1);
  w.advance(takenAt - 1);
  assert.equal(w.march(waiting.march.id).status, "awaiting_battle");
  assert.equal(w.march(later.march.id).status, "outbound");
  w.restart(takenAt);
  const captured = w.holding();
  assert.equal(captured.kingdomId, w.player.kingdomId);
  assert.equal(w.march(later.march.id).status, "outbound");
  const points = w.view().arena.warVictoryPoints;
  assertTurnedBack(w.march(waiting.march.id), takenAt, w.returnMs);
  w.restart(takenAt + 1);
  assertTurnedBack(w.march(later.march.id), takenAt + 1, w.returnMs);
  assert.equal(w.view().notifications.filter((notice) => notice.message.includes("without a fight")).length, 2);
  assert.equal(w.holding().realmOfPower, captured.realmOfPower);
  assert.deepEqual(w.holding().resources, captured.resources);
  const settleAt = takenAt + w.returnMs;
  w.advance(settleAt - 1);
  const atHome = w.home().army;
  // The conqueror left its slower Count in the captured village.
  assert.equal(w.march(capture.march.id).status, "complete");
  const expected = addArmies(atHome, force);
  w.restart(settleAt);
  assert.deepEqual(w.home().army, expected);
  w.restart(settleAt + 1);
  assert.deepEqual(w.home().army, addArmies(expected, force));
  w.restart(takenAt + w.grace + 300_000);
  waiting.replay();
  later.replay();
  assert.deepEqual(w.home().army, addArmies(expected, force));
  assert.equal(w.view().arena.warVictoryPoints, points);
  assert.equal(w.view().kingdom.villagesConquered, 1);
  assert.equal(w.view().battleSessions.length, 2);
  assert.equal(w.events().filter((e) => e.type === "battle.resolved").length, 1);
  assert.equal(w.events().filter((e) => e.type === "village.conquered").length, 1);
  for (const { march } of [waiting, later]) {
    const ownEvents = w.events().filter((e) => (e.payload as { march?: MarchState }).march?.id === march.id);
    assert.equal(ownEvents.filter((e) => e.type === "march.completed").length, 1);
    assert.ok(!JSON.stringify(w.publicEvents()).includes(march.id));
  }
});

test("equal-deadline waves cannot start a second battle from a stale list of due attacks", (t) => {
  const w = campaign(t);
  const twins = [w.launch("twin-1"), w.launch("twin-2")].sort((a, b) => a.march.id.localeCompare(b.march.id));
  const deadline = Date.parse(twins[0].march.arrivesAt) + w.grace;
  w.restart(deadline);
  assert.equal(w.holding().kingdomId, w.player.kingdomId);
  assert.ok(w.march(twins[0].march.id).battleId);
  assertTurnedBack(w.march(twins[1].march.id), deadline, w.returnMs);
  assert.equal(w.view().battleSessions.length, 2);
  assert.ok(w.view().battleSessions.every((b) => b.attackerKingdomId !== b.defenderKingdomId));
});

test("an attended conquest sends only the new owner's waiting wave back, leaving a rival at the gate", (t) => {
  const w = campaign(t);
  const rival = w.rivalView();
  const rivalHome = rival.world.villages.find((v) => v.id === rival.kingdom.capitalVillageId)!;
  const spy = { ...emptyArmy(), scout: 1 };
  w.issue("fresh-report", {
    type: "march.launch", payload: { kind: "scout", fromVillageId: w.origin.id, targetVillageId: w.target.id, army: spy },
  });
  const rivalScout = w.issue("rival-scout", {
    type: "march.launch", payload: { kind: "scout", fromVillageId: rivalHome.id, targetVillageId: w.target.id, army: spy },
  }, w.observer);
  w.advance(Date.parse(rivalScout.march!.arrivesAt));
  const rivalMarch = w.issue("rival-attack", {
    type: "march.launch", payload: { kind: "attack", fromVillageId: rivalHome.id, targetVillageId: w.target.id, army: force },
  }, w.observer).march!;
  const capture = w.launch("attend");
  const waiting = w.launch("wait");
  const chosenAt = Math.max(Date.parse(capture.march.arrivesAt), Date.parse(rivalMarch.arrivesAt)) + 1;
  w.advance(chosenAt);
  const report = w.view().scoutReports[0];
  const { battle } = w.issue("open", {
    type: "battle.open", payload: { marchId: capture.march.id, targetVillageVersion: report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN },
  });
  assert.ok(battle);
  const command = w.issue("end", { type: "battle.resolve", payload: { battleId: battle.id } });
  assert.equal(command.worldVersion, w.view().snapshotVersion);
  assert.equal(w.holding().kingdomId, w.player.kingdomId);
  assertTurnedBack(w.march(waiting.march.id), chosenAt, w.returnMs);
  assert.equal(w.rivalView().marches.find((m) => m.id === rivalMarch.id)?.status, "awaiting_battle");
  assert.equal(w.view().watchReports[0].status, "at_walls");
  w.restart(Date.parse(rivalMarch.arrivesAt) + w.grace);
  const counter = w.rivalView().battleSessions.find((b) => b.marchId === rivalMarch.id);
  assert.equal(counter?.defenderKingdomId, w.player.kingdomId);
  assert.equal(counter?.attackerKingdomId, w.observer.kingdomId);
});

test("a legacy wave already waiting at its own gate cannot start a battle, even with matching intel", (t) => {
  const w = campaign(t);
  const endpoints = { fromVillageId: w.origin.id, targetVillageId: w.target.id };
  w.issue("new-intel", {
    type: "march.launch", payload: { ...endpoints, kind: "scout", army: { ...emptyArmy(), scout: 1 } },
  });
  const wave = w.launch("legacy-wave");
  const contact = Date.parse(wave.march.arrivesAt);
  w.advance(contact);
  assert.equal(w.march(wave.march.id).status, "awaiting_battle");
  // Recreate just the inconsistent pre-fix state in this disposable save.
  // The attack was legal at launch. The report still matches the empty gate.
  w.store.db.prepare("UPDATE local_villages SET kingdom_id = ?, is_capital = 0 WHERE id = ?")
    .run(w.player.kingdomId, w.target.id);
  w.restart(contact + 1);
  const current = w.view();
  const report = current.scoutReports[0];
  assert.deepEqual(report.observedArmy, w.holding().army);
  assert.equal(report.observedBuildings.wall, w.holding().buildings.wall);
  const attempt = w.store.applyCommand(w.player, makeCommandEnvelope({
    commandId: "legacy-open", actorPlayerId: w.player.id, worldId: current.world.id,
    expectedWorldVersion: current.snapshotVersion, issuedAt: current.serverTime,
    command: { type: "battle.open", payload: {
      marchId: wave.march.id, targetVillageVersion: report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN,
    } },
  }));
  assert.equal(attempt.type, "command.rejected");
  assert.equal(attempt.payload.code, "INVALID_TARGET");
  w.restart(contact + w.grace + 1);
  assertTurnedBack(w.march(wave.march.id), contact + w.grace, w.returnMs);
  assert.deepEqual(w.view().battleSessions, current.battleSessions);
  assert.equal(w.view().arena.warVictoryPoints, current.arena.warVictoryPoints);
});
