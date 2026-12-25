// Fork one CLOSED save so both exercises use exactly the same kingdoms,
// orders, tie breakers and deadlines. Only the order of the readers changes.
// No sleeps, fake resolution, live database or travel-time overrides.
import assert from "node:assert/strict";
import { copyFileSync, mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { type TestContext } from "node:test";
import {
  addArmies, armyUnitCount, attackSchedule, distanceBetween, emptyArmy, makeCommandEnvelope, marchDurationSeconds,
  troopTrainingDurationSeconds, UNPLANNED_ATTACK_PLAN, type BattleSessionState, type GameCommand, type MarchState,
} from "../../packages/game-core/src/index.ts";
import { SharedWorldStore, type SharedWorldSnapshot } from "../src/store.ts";

const ROAD = 881001, WOODS = 881002, DEFENDER = 881003, NEIGHBOR = 881004;
const players = [ROAD, WOODS, DEFENDER, NEIGHBOR];
const army = { ...emptyArmy(), axe: 20 };
type Launch = Extract<GameCommand, { type: "march.launch" }>["payload"];

function home(snapshot: SharedWorldSnapshot) {
  const village = snapshot.world.villages.find((v) => v.id === snapshot.kingdom.capitalVillageId);
  assert.ok(village && village.kingdomId === snapshot.kingdom.id);
  return village;
}

function state(store: SharedWorldStore, user: number) {
  const player = store.peekRobloxPlayer(user);
  assert.ok(player);
  return store.getSnapshot(player);
}

function send(store: SharedWorldStore, user: number, commandId: string, command: GameCommand) {
  const view = state(store, user);
  const envelope = makeCommandEnvelope({
    commandId, actorPlayerId: view.player.id, worldId: view.world.id,
    expectedWorldVersion: view.snapshotVersion, issuedAt: view.serverTime,
    command,
  });
  const receipt = store.applyCommand(view.player, envelope);
  assert.equal(receipt.type, "command.accepted");
  return { user, envelope, receipt };
}

function launch(store: SharedWorldStore, user: number, payload: Launch) {
  const { envelope, receipt } = send(store, user, `offline-${user}-${payload.kind}`, { type: "march.launch", payload });
  const march = receipt.payload.march;
  assert.ok(march);
  return { user, envelope, receipt, march };
}

test("two raids due together settle once and in the same order after opposite reconnects", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "kingsmarch-raid-recovery-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  let now = Date.parse("2026-12-25T06:02:17.413Z");
  function withStore<T>(file: string, run: (store: SharedWorldStore) => T): T {
    const store = new SharedWorldStore(join(dir, file), {
      now: () => new Date(now), devSeedArmy: { axe: 24, scout: 1 },
    });
    try { return run(store); }
    finally { store.close(); }
  }

  const save = withStore("departed.sqlite", (store) => {
    for (const robloxUserId of players) store.linkRobloxPlayer({ robloxUserId, displayName: `Ruler${robloxUserId}` });
    const defender = state(store, DEFENDER);
    const target = home(defender);
    const raids = ([ROAD, WOODS] as const).map((user) => {
      const origin = home(state(store, user));
      const endpoints = { fromVillageId: origin.id, targetVillageId: target.id };
      const scout = launch(store, user, { ...endpoints, kind: "scout", army: { ...emptyArmy(), scout: 1 } });
      const route: "road" | "woods" = user === ROAD ? "road" : "woods";
      const { travelMs } = attackSchedule(distanceBetween(origin, target), army, route);
      return { user, route, endpoints, travelMs, origin, scout };
    }).sort((a, b) => b.travelMs - a.travelMs);
    now = Math.max(...raids.map(({ scout }) => Date.parse(scout.march.arrivesAt)));
    now = Math.max(...raids.map(({ user }) => {
      const view = state(store, user);
      assert.equal(view.scoutReports[0].targetVillageId, target.id);
      return Date.parse(view.marches[0].arrivesAt);
    }));
    // Stagger departures so actual travel through the woods and along the
    // road delivers both players to the same wall in the same millisecond.
    const arrival = now + raids[0].travelMs;
    const before = state(store, DEFENDER).snapshotVersion;
    const orders = raids.map(({ user, endpoints, origin, route, travelMs }) => {
      now = arrival - travelMs;
      const order = launch(store, user, { ...endpoints, kind: "attack", route, army });
      assert.equal(Date.parse(order.march.arrivesAt), arrival);
      assert.deepEqual(addArmies(home(state(store, user)).army, army), origin.army);
      return { ...order, origin };
    });
    return { orders, arrival, deadline: arrival + store.autoResolveMs, worldId: defender.world.id, target, before };
  });

  function recover(filename: string, order: number[]) {
    copyFileSync(join(dir, "departed.sqlite"), join(dir, filename));
    function reconnect(at: number, file = filename) {
      now = at;
      return withStore(file, (store) => {
        // Separate reads. The first reader actually drives due work, unlike
        // one batched request where the order cannot affect materialization.
        const views: Record<number, SharedWorldSnapshot> = {};
        for (const id of order) views[id] = state(store, id);
        const bystander = views[NEIGHBOR];
        assert.deepEqual(bystander.battleSessions, []);
        assert.deepEqual(bystander.watchReports, []);
        assert.deepEqual(bystander.scoutReports, []);
        assert.deepEqual(bystander.marches, []);
        assert.deepEqual(store.readEvents(save.worldId, save.before, bystander.kingdom.id), []);
        for (const { user, march, receipt, envelope } of save.orders) {
          const view = views[user];
          assert.deepEqual(store.applyCommand(view.player, envelope), receipt, "lost ACK replays the original launch");
          assert.equal(view.marches.filter((row) => row.id === march.id).length, 1);
          assert.deepEqual(view.watchReports, []);
          assert.ok(view.battleSessions.every((battle) => battle.marchId === march.id));
          assert.ok(!JSON.stringify(bystander).includes(march.id), "no private order ID in unrelated snapshots");
          const foreign = bystander.world.villages.find((v) => v.id === march.fromVillageId);
          assert.deepEqual(foreign?.army, emptyArmy());
          assert.deepEqual(foreign?.resources, { wood: 0, stone: 0, iron: 0 });
        }
        assert.deepEqual(views[DEFENDER].marches, []);
        assert.deepEqual(views[DEFENDER].scoutReports, []);
        assert.deepEqual(store.materializeDueJobs(), [], "polling cannot apply the same work twice");
        return { views, events: store.readEvents(save.worldId, save.before) };
      });
    }

    const approaching = reconnect(save.arrival - 1);
    assert.deepEqual(approaching.views[DEFENDER].watchReports.map((report) => report.status), ["approaching", "approaching"]);
    const waiting = reconnect(save.deadline - 1);
    assert.deepEqual(waiting.views[DEFENDER].battleSessions, []);
    assert.deepEqual(waiting.views[DEFENDER].watchReports.map((report) => report.status), ["at_walls", "at_walls"]);
    for (const { user, march } of save.orders) {
      assert.equal(waiting.views[user].marches.find((row) => row.id === march.id)?.status, "awaiting_battle");
      assert.ok(!JSON.stringify(waiting.views[DEFENDER]).includes(march.id));
    }
    const settled = reconnect(save.deadline);
    assert.deepEqual(reconnect(save.deadline + 1).events, settled.events);
    const defender = settled.views[DEFENDER];
    assert.deepEqual(defender.watchReports, []);
    assert.equal(defender.battleSessions.length, 2);
    // Distinct database forks mint distinct battle IDs. Read event order,
    // never the UI's reverse chronological order for equal timestamps.
    const battles = settled.events.filter((event) => event.type === "battle.resolved")
      .map((event) => (event.payload as { battle: BattleSessionState }).battle);
    assert.equal(battles.length, 2);
    assert.deepEqual(battles.map((battle) => battle.marchId), save.orders.map((o) => o.march.id).sort());
    assert.deepEqual(battles[0].defenderArmy, save.target.army);
    assert.ok(battles[0].outcome && battles[1].outcome);
    assert.deepEqual(addArmies(battles[1].defenderArmy, addArmies(battles[0].outcome.defenderCasualties,
      battles[0].outcome.yielded)), save.target.army, "the second attacker meets only the remaining defenders");
    const returns = save.orders.map(({ user, march }) => {
      const view = settled.views[user];
      const battle = battles.find((b) => b.marchId === march.id);
      assert.ok(battle?.outcome);
      assert.deepEqual(view.battleSessions, [battle]);
      assert.deepEqual(defender.battleSessions.find((b) => b.id === battle.id), battle);
      const returning = view.marches.find((row) => row.id === march.id);
      assert.ok(returning && returning.kind === "return" && returning.status === "returning");
      assert.equal(returning.route, march.route);
      assert.deepEqual(battle.settlement?.claim, { kind: "held", countsSpent: 0 });
      assert.equal(battle.settlement?.returnDue, returning.arrivesAt);
      assert.equal(battle.settlement?.returning, armyUnitCount(returning.army));
      assert.deepEqual(returning.army, addArmies(battle.outcome.attackerSurvivors, battle.outcome.yielded));
      assert.deepEqual(returning.loot, battle.outcome.loot);
      assert.ok(returning.loot.wood > 0, "exercise actual loot delivery");
      return { user, returning };
    });
    const homeAt = Math.max(...returns.map(({ returning }) => Date.parse(returning.arrivesAt)));
    const justBefore = reconnect(homeAt - 1);
    const lastReturn = returns.find(({ returning }) => Date.parse(returning.arrivesAt) === homeAt)!;
    assert.equal(justBefore.views[lastReturn.user].marches.find((m) => m.id === lastReturn.returning.id)?.status, "returning");
    const final = reconnect(homeAt);
    assert.deepEqual(reconnect(homeAt), final, "reboot at the same instant cannot duplicate anything");
    for (const kind of ["march.changed", "march.arrived", "battle.started", "battle.resolved", "march.completed"]) {
      assert.equal(final.events.filter((event) => event.type === kind).length, 2, kind);
    }
    const control = home(final.views[NEIGHBOR]);
    const defended = home(final.views[DEFENDER]);
    assert.deepEqual(final.views[DEFENDER].battleSessions, defender.battleSessions);
    assert.equal(defended.id, save.target.id);
    assert.deepEqual(addArmies(defended.army, addArmies(battles[1].outcome.defenderCasualties,
      battles[1].outcome.yielded)), battles[1].defenderArmy);
    for (const { user, returning } of returns) {
      const view = final.views[user];
      assert.equal(view.marches.find((row) => row.id === returning.id)?.status, "complete");
      assert.deepEqual(home(view).army, addArmies(home(settled.views[user]).army, returning.army));
      for (const k of ["wood", "stone", "iron"] as const) {
        assert.equal(home(view).resources[k], control.resources[k] + returning.loot[k]);
        assert.equal(defended.resources[k], control.resources[k] - returns.reduce((sum, r) => sum + r.returning.loot[k], 0));
      }
    }
    // A second copy misses arrival, battle, and delivery altogether. The
    // very first snapshot at the same final time must see the same campaign.
    const horizon = save.deadline + 300_000;
    const history = ({ views, events }: typeof final) => ({
      battles: events.filter((event) => event.type === "battle.resolved").map((event) => {
        const { id, ...battle } = (event.payload as { battle: BattleSessionState }).battle;
        return battle; // a fork creates its own random row ID
      }),
      deliveries: events.filter((event) => event.type === "march.completed").map((event) => {
        const { battleId, ...march } = (event.payload as { march: MarchState }).march;
        return march;
      }),
      holdings: players.map((user) => {
        const { stateVersion, ...holding } = home(views[user]); // passive accrual batches may differ
        return holding;
      }),
      points: players.map((user) => views[user].arena.warVictoryPoints),
    });
    const expected = history(reconnect(horizon));
    const lateFile = "late-" + filename;
    copyFileSync(join(dir, "departed.sqlite"), join(dir, lateFile));
    const late = reconnect(horizon, lateFile);
    assert.equal(late.events.filter((event) => event.type === "march.completed").length, 2);
    assert.deepEqual(history(late), expected);
    return expected;
  }

  const forward = recover("forward.sqlite", players);
  assert.deepEqual(recover("reverse.sqlite", [...players].reverse()), forward);
  assert.deepEqual(recover("defender.sqlite", [DEFENDER, WOODS, ROAD, NEIGHBOR]), forward);
});

test("a scout returns on the committed clock even if the service missed both legs", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "kingsmarch-scout-recovery-"));
  t.after(() => rmSync(dir, { recursive: true, force: true }));
  let now = Date.parse("2026-12-25T10:00:00.123Z");
  const open = () => new SharedWorldStore(join(dir, "world.sqlite"), {
    now: () => new Date(now), devSeedArmy: { scout: 1 },
  });
  let store = open();
  try {
    for (const robloxUserId of [ROAD, DEFENDER]) store.linkRobloxPlayer({ robloxUserId, displayName: "Lookout" });
    const origin = home(state(store, ROAD));
    const target = home(state(store, DEFENDER));
    const scout = launch(store, ROAD, {
      kind: "scout", fromVillageId: origin.id, targetVillageId: target.id, army: { ...emptyArmy(), scout: 1 },
    });
    const homeAt = Date.parse(scout.march.arrivesAt)
      + marchDurationSeconds(distanceBetween(origin, target), "return", scout.march.army) * 1000;
    store.close();
    now = homeAt + 1;
    store = open();
    const view = state(store, ROAD);
    assert.equal(view.scoutReports.length, 1);
    assert.equal(view.scoutReports[0].createdAt, scout.march.arrivesAt);
    assert.equal(view.marches[0].departedAt, scout.march.arrivesAt);
    assert.equal(Date.parse(view.marches[0].arrivesAt), homeAt);
    assert.equal(view.marches[0].status, "complete");
    assert.deepEqual(home(view).army, origin.army);
    assert.deepEqual(state(store, ROAD), view);
  } finally { store.close(); }
});

function singleRaid(t: TestContext) {
  const dir = mkdtempSync(join(tmpdir(), "kingsmarch-wall-recovery-"));
  let now = Date.parse("2026-12-25T12:00:00.123Z");
  const open = () => new SharedWorldStore(join(dir, "world.sqlite"), {
    now: () => new Date(now), devSeedArmy: { scout: 1, axe: 24 },
  });
  let store = open();
  t.after(() => {
    store.close();
    rmSync(dir, { recursive: true, force: true });
  });
  for (const robloxUserId of [ROAD, DEFENDER]) store.linkRobloxPlayer({ robloxUserId, displayName: "Wall Keeper" });
  const target = home(state(store, DEFENDER));
  const endpoints = { fromVillageId: home(state(store, ROAD)).id, targetVillageId: target.id };
  const scout = launch(store, ROAD, { ...endpoints, kind: "scout", army: { ...emptyArmy(), scout: 1 } });
  now = Date.parse(scout.march.arrivesAt);
  const report = state(store, ROAD).scoutReports[0];
  const { march } = launch(store, ROAD, { ...endpoints, kind: "attack", army });
  const arrival = Date.parse(march.arrivesAt);
  return {
    target, march, report, arrival, deadline: arrival + store.autoResolveMs,
    advance(at: number) { assert.ok(at >= now); now = at; },
    restart(at: number) { assert.ok(at >= now); store.close(); now = at; store = open(); },
    view(user: number) { return state(store, user); },
    issue(user: number, command: GameCommand) { return send(store, user, command.type, command).receipt.payload; },
  };
}

test("during an outage recruits reached by the cutoff defend, even one millisecond later they miss it", (t) => {
  for (const offset of [-1, 0, 1]) {
    const raid = singleRaid(t);
    const duration = troopTrainingDurationSeconds("militia", 1, raid.target.buildings) * 1000;
    raid.advance(raid.deadline + offset - duration);
    const order = raid.issue(DEFENDER, {
      type: "village.recruit.queue", payload: { villageId: raid.target.id, troop: "militia", quantity: 1 },
    });
    assert.equal(Date.parse(order.recruitmentJob!.completesAt), raid.deadline + offset);
    raid.restart(raid.deadline + 300_000);
    const view = raid.view(DEFENDER);
    assert.equal(view.battleSessions[0].defenderArmy.militia, offset <= 0 ? 1 : 0);
    assert.equal(view.battleSessions[0].resolvedAt, new Date(raid.deadline).toISOString());
    if (offset > 0) assert.equal(home(view).army.militia, 1, "a later recruit is still in the city");
  }
});

test("a disconnected commander keeps the accepted order, seed and three-minute attendance window", (t) => {
  const raid = singleRaid(t);
  const openedAt = raid.arrival + 1_000;
  raid.advance(openedAt);
  const { battle } = raid.issue(ROAD, {
    type: "battle.open",
    payload: { marchId: raid.march.id, targetVillageVersion: raid.report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN },
  });
  assert.ok(battle && battle.status === "open");
  assert.equal(Date.parse(battle.openedAt), openedAt);
  raid.issue(ROAD, {
    type: "battle.order", payload: { battleId: battle.id, sequence: 1, squad: "vanguard", x: 700, y: 1900, atMs: 0 },
  });
  const cutoff = openedAt + 180_000;
  raid.restart(cutoff - 1);
  assert.equal(raid.view(DEFENDER).battleSessions[0].status, "open");
  raid.restart(cutoff + 300_000);
  const view = raid.view(ROAD);
  assert.equal(view.battleSessions.length, 1);
  const result = view.battleSessions[0];
  assert.equal(result.id, battle.id);
  assert.equal(result.seed, battle.seed);
  assert.equal(result.acceptedOrders, 1);
  assert.equal(result.outcome?.orderBonus, 0.02);
  assert.equal(result.resolvedAt, new Date(cutoff).toISOString());
  assert.equal(view.marches.find((march) => march.id === raid.march.id)?.status, "complete");
});
