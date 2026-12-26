// Real travel times and three Roblox identities sharing one persistent world.
// The clock advances without sleeping. Only the test armies are seeded.
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test, { type TestContext } from "node:test";
import {
  addArmies, approachDirection, distanceBetween, emptyArmy, marchDurationSeconds, UNPLANNED_ATTACK_PLAN,
} from "../../packages/game-core/src/index.ts";
import { createWorldHttpServer } from "../src/http.ts";
import { createRateLimiter, type RateLimiter } from "../src/rate-limit.ts";
import { SharedWorldStore, type CommandResult, type SharedWorldSnapshot } from "../src/store.ts";

const KEY = "saltmarsh-local-test-only";
const ATTACKER = 870001;
const DEFENDER = 870002;
const NEIGHBOR = 870003;
const RAID = { ...emptyArmy(), axe: 20 };

function capital(snapshot: SharedWorldSnapshot) {
  const village = snapshot.world.villages.find((v) => v.id === snapshot.kingdom.capitalVillageId);
  assert.ok(village);
  return village;
}

async function scoutedWorld(t: TestContext, commandRateLimit?: RateLimiter) {
  const directory = mkdtempSync(join(tmpdir(), "saltmarsh-"));
  let now = Date.parse("2026-09-01T06:00:00.413Z"); // Deliberately off the five-second boundary.
  const open = () => new SharedWorldStore(join(directory, "world.sqlite"), {
    now: () => new Date(now), devSeedArmy: { axe: 24, scout: 1 },
  });
  let store = open();
  const serve = () => createWorldHttpServer({ store, robloxKey: KEY, commandRateLimit });
  let app = serve();
  t.after(async () => {
    await app.close();
    store.close();
    rmSync(directory, { recursive: true, force: true });
  });
  const listen = () => new Promise<void>((resolve) => app.server.listen(0, "127.0.0.1", resolve));
  await listen();

  async function post<T>(path: string, body: unknown, status = 200): Promise<T> {
    const address = app.server.address();
    assert.ok(address && typeof address !== "string");
    const response = await fetch(`http://127.0.0.1:${address.port}/api/roblox/${path}`, {
      method: "POST",
      headers: { "content-type": "application/json", "x-kingsage-key": KEY },
      body: JSON.stringify(body),
    });
    const result = await response.json();
    assert.equal(response.status, status, JSON.stringify(result));
    return result as T;
  }
  async function state(...robloxUserIds: number[]): Promise<Record<number, SharedWorldSnapshot>> {
    return (await post<{ states: Record<number, SharedWorldSnapshot> }>("state", { robloxUserIds })).states;
  }
  for (const robloxUserId of [ATTACKER, DEFENDER, NEIGHBOR]) {
    await post("session", { robloxUserId, displayName: `Player${robloxUserId}` });
  }
  const initial = await state(ATTACKER, DEFENDER);
  const home = capital(initial[ATTACKER]);
  const target = capital(initial[DEFENDER]);
  const endpoints = { fromVillageId: home.id, targetVillageId: target.id };
  const scout = await send({
    robloxUserId: ATTACKER, commandId: "scout", expectedWorldVersion: initial[ATTACKER].snapshotVersion,
    command: { type: "march.launch", payload: { ...endpoints, kind: "scout", army: { ...emptyArmy(), scout: 1 } } },
  });
  now = Date.parse(scout.arrivesAt);
  const scouted = await state(ATTACKER, DEFENDER);
  assert.equal(scouted[ATTACKER].scoutReports[0].targetVillageId, target.id);
  assert.deepEqual(scouted[DEFENDER].watchReports, [], "spies do not raise an attack warning");
  now = Date.parse(scouted[ATTACKER].marches[0].arrivesAt); // Wait for the spy to come home.
  const ready = (await state(ATTACKER))[ATTACKER];

  function attack(route?: string) {
    return {
      robloxUserId: ATTACKER, commandId: `raid-${route ?? "default"}`, expectedWorldVersion: ready.snapshotVersion,
      command: { type: "march.launch", payload: { ...endpoints, kind: "attack", army: RAID, route } },
    };
  }
  async function accepted(request: unknown) {
    const result = await post<CommandResult>("commands", request);
    assert.equal(result.type, "command.accepted");
    return result.payload;
  }
  async function send(request: unknown) {
    const { march } = await accepted(request);
    assert.ok(march);
    return march;
  }
  async function restartOffline(at: number) {
    await app.close();
    store.close();
    now = at;
    store = open();
    // Exercise the same scheduler as the idle world before accepting any HTTP request.
    const events = store.materializeDueJobs();
    app = serve();
    await listen();
    return events;
  }
  return {
    home, target, state, attack, send, accepted, post, restartOffline, autoResolveMs: store.autoResolveMs,
    roadSeconds: marchDurationSeconds(distanceBetween(home, target), "attack", RAID),
    setTime: (at: number) => { now = at; },
    invalidRoute: () => post<CommandResult>("commands", attack("shortcut"), 409),
  };
}

test("a lost launch reply at the command limit still returns the original receipt, even after restart", async (t) => {
  // The scout and this launch consume both tokens. Keep the bucket empty
  // across a database reopen so a limiter reset cannot hide a lost reply.
  const limit = createRateLimiter({ limit: 2, windowMs: 60_000, now: () => 0 });
  const w = await scoutedWorld(t, limit);
  const request = w.attack("woods");
  const original = await w.accepted(request);
  assert.ok(original.march);
  assert.deepEqual(await w.accepted(request), original);
  await w.restartOffline(Date.parse(original.march.departedAt) + 1000);
  assert.deepEqual(await w.accepted(request), original);
  const view = (await w.state(ATTACKER))[ATTACKER];
  assert.equal(view.snapshotVersion, original.worldVersion);
  assert.deepEqual(view.marches.filter(m => m.kind === "attack"), [original.march]);
  assert.deepEqual(addArmies(capital(view).army, RAID), w.home.army);
  // Both read tokens are gone too. This is an uncertain transport reply,
  // never a definitive command.rejected for an order already accepted.
  const exhausted = await w.post<{ error: { code: string } }>("commands", request, 429);
  assert.equal(exhausted.error.code, "RATE_LIMITED");
  assert.ok(!("payload" in exhausted));
  assert.deepEqual(await w.post("commands", { ...request, commandId: "new-wave" }, 429), exhausted);
});

test("an ID collision is not acceptance even before the player reaches the limit", async (t) => {
  const w = await scoutedWorld(t);
  const order = w.attack("woods");
  const original = await w.accepted(order);
  for (const robloxUserId of [ATTACKER + 0.5, String(ATTACKER)]) {
    const invalid = await w.post("commands", { ...order, robloxUserId }, 400);
    assert.ok(!("payload" in (invalid as object)), "malformed identity cannot be coerced to a receipt owner");
  }
  const changed = { ...w.attack("road"), commandId: order.commandId };
  const refusal = await w.post<CommandResult>("commands", changed, 409);
  assert.equal(refusal.type, "command.rejected");
  assert.equal(refusal.payload.code, "INVALID_COMMAND");
  // Reordering JSON keys and regenerating the HTTP timestamp are legitimate.
  assert.deepEqual(await w.accepted({ ...order, command: { payload: order.command.payload, type: order.command.type } }), original);
  const foreign = await w.post<CommandResult>("commands", { ...order, robloxUserId: NEIGHBOR }, 409);
  assert.equal(foreign.type, "command.rejected");
  assert.equal(foreign.payload.code, "FORBIDDEN");
  assert.ok(!("march" in foreign.payload));
});

test("receipt recovery cannot launch a changed order, leak another ruler's result or turn practice into a live reply", async (t) => {
  const limiter = createRateLimiter({ limit: 2, windowMs: 60_000, now: () => 0 });
  const w = await scoutedWorld(t, limiter);
  const order = w.attack("woods");
  const original = await w.accepted(order);
  const changed = { ...w.attack("road"), commandId: order.commandId };
  const denied = await w.post<CommandResult>("commands", changed, 429);
  assert.equal(denied.type, "command.rejected");
  assert.equal(denied.payload.code, "RATE_LIMITED");
  assert.deepEqual(await w.post("commands", { ...order, expectedWorldVersion: original.worldVersion }, 429), denied);
  assert.deepEqual(await w.post("commands", { ...order, command: { type: "practice.siege.resolve" } }, 429), denied);
  for (let i = 0; i < 2; i++) assert.equal(limiter.allow(`cmd:${NEIGHBOR}`), true);
  const foreign = { ...order, robloxUserId: NEIGHBOR };
  assert.deepEqual(await w.post("commands", foreign, 429), denied);
  assert.deepEqual(await w.post("commands", { ...foreign, commandId: "absent" }, 429),
    { ...denied, payload: { ...denied.payload, commandId: "absent" } });
  const views = await w.state(ATTACKER, NEIGHBOR);
  assert.equal(views[ATTACKER].snapshotVersion, original.worldVersion);
  assert.deepEqual(views[NEIGHBOR].marches, []);
});

test("a lost recall reply keeps its one original homecoming time when the bucket empties", async (t) => {
  const w = await scoutedWorld(t, createRateLimiter({ limit: 3, windowMs: 60_000, now: () => 0 }));
  const march = await w.send(w.attack("road"));
  const start = Date.parse(march.departedAt);
  w.setTime(start + 5000);
  const request = {
    robloxUserId: ATTACKER, commandId: "turn", expectedWorldVersion: (await w.state(ATTACKER))[ATTACKER].snapshotVersion,
    command: { type: "march.cancel", payload: { marchId: march.id } },
  };
  const turn = await w.accepted(request);
  assert.ok(turn.march);
  w.setTime(start + 6000);
  assert.deepEqual(await w.accepted(request), turn);
  assert.equal(Date.parse(turn.march.arrivesAt), start + 10000);
  w.setTime(start + 10000);
  assert.deepEqual(capital((await w.state(ATTACKER))[ATTACKER]).army, w.home.army);
});

test("the default road warns only the defender at one quarter distance and never reveals the army", async (t) => {
  const w = await scoutedWorld(t);
  const refused = await w.invalidRoute();
  assert.equal(refused.type, "command.rejected");
  assert.equal(refused.payload.code, "INVALID_ROUTE");
  const march = await w.send(w.attack());
  assert.equal(march.route, "road");
  const arrival = Date.parse(march.arrivesAt);
  const departure = Date.parse(march.departedAt);
  assert.equal(arrival - departure, w.roadSeconds * 1000);
  const sighted = departure + (arrival - departure) / 4;
  w.setTime(sighted - 1);
  assert.deepEqual((await w.state(DEFENDER))[DEFENDER].watchReports, []);
  w.setTime(sighted);
  const views = await w.state(NEIGHBOR, DEFENDER, ATTACKER);
  const earliest = Math.floor(arrival / 5000) * 5000;
  const warning = {
    targetVillageId: w.target.id, direction: approachDirection(w.home, w.target), status: "approaching",
    earliestArrival: new Date(earliest).toISOString(), latestArrival: new Date(earliest + 5000).toISOString(),
  };
  assert.deepEqual(views[DEFENDER].watchReports, [warning], "exact public fields only");
  assert.deepEqual(views[DEFENDER].marches, []);
  assert.deepEqual(views[ATTACKER].watchReports, []);
  assert.deepEqual(views[NEIGHBOR].watchReports, []);
  assert.deepEqual(views[NEIGHBOR].marches, []);
  w.setTime(arrival);
  assert.deepEqual((await w.state(DEFENDER))[DEFENDER].watchReports, [{ ...warning, status: "at_walls" }]);
});

test("the woods delay detection, then recall clears the warning and returns exactly the troops sent", async (t) => {
  const w = await scoutedWorld(t);
  const march = await w.send(w.attack("woods"));
  const start = Date.parse(march.departedAt);
  const duration = Date.parse(march.arrivesAt) - start;
  assert.equal(duration, Math.ceil(w.roadSeconds * 1.35) * 1000);
  await w.restartOffline(start + duration * 0.30);
  assert.deepEqual((await w.state(DEFENDER))[DEFENDER].watchReports, []);
  const elapsed = Math.floor(duration * 0.85);
  w.setTime(start + elapsed);
  const views = await w.state(DEFENDER, ATTACKER);
  assert.equal(views[DEFENDER].watchReports[0].status, "approaching");
  assert.deepEqual(views[ATTACKER].marches.find((m) => m.id === march.id), march, "saved route survives restart");
  const remaining = capital(views[ATTACKER]).army;
  assert.deepEqual(addArmies(remaining, RAID), w.home.army);
  await w.send({
    robloxUserId: ATTACKER, commandId: "turn", expectedWorldVersion: views[ATTACKER].snapshotVersion,
    command: { type: "march.cancel", payload: { marchId: march.id } },
  });
  const recalled = await w.state(ATTACKER, DEFENDER);
  assert.deepEqual(recalled[DEFENDER].watchReports, []);
  const returning = recalled[ATTACKER].marches.find((m) => m.id === march.id);
  assert.equal(returning?.status, "returning");
  assert.equal(returning.route, "woods");
  assert.equal(returning.returnFromFraction, elapsed / duration);
  const homeAt = start + 2 * elapsed;
  assert.equal(Date.parse(returning.arrivesAt), homeAt);
  w.setTime(homeAt - 1);
  assert.deepEqual(capital((await w.state(ATTACKER))[ATTACKER]).army, remaining);
  w.setTime(homeAt);
  assert.deepEqual(capital((await w.state(ATTACKER))[ATTACKER]).army, w.home.army);
});

test("an offline siege survives a restart and replay, resolving and delivering its loot exactly once", async (t) => {
  const w = await scoutedWorld(t);
  const request = w.attack("woods");
  const march = await w.send(request);
  const events = await w.restartOffline(Date.parse(march.arrivesAt) + w.autoResolveMs + 1);
  assert.equal(events.filter((e) => e.type === "battle.resolved").length, 1);
  assert.deepEqual(await w.send(request), march, "lost acknowledgement replays the original launch");
  const views = await w.state(ATTACKER, DEFENDER, NEIGHBOR);
  assert.deepEqual(views[DEFENDER].watchReports, []);
  assert.deepEqual(views[NEIGHBOR].battleSessions, []);
  const battles = views[ATTACKER].battleSessions;
  assert.equal(battles.length, 1);
  assert.deepEqual(views[DEFENDER].battleSessions, battles);
  const outcome = battles[0].outcome;
  assert.ok(outcome && outcome.loot.wood > 0);
  const returns = views[ATTACKER].marches.filter((m) => m.kind === "return");
  assert.equal(returns.length, 1);
  assert.equal(returns[0].id, march.id);
  assert.equal(returns[0].route, "woods");
  assert.deepEqual(returns[0].loot, outcome.loot);
  assert.deepEqual(returns[0].army, addArmies(outcome.attackerSurvivors, outcome.yielded));

  const homeEvents = await w.restartOffline(Date.parse(returns[0].arrivesAt));
  assert.equal(homeEvents.filter((e) => e.type === "march.completed").length, 1);
  await w.send(request);
  const final = await w.state(ATTACKER, DEFENDER, NEIGHBOR);
  assert.deepEqual(final[ATTACKER].battleSessions, battles);
  const home = capital(final[ATTACKER]);
  assert.deepEqual(home.army, addArmies(capital(views[ATTACKER]).army, returns[0].army));
  // All three capitals produce at the same rate. The idle neighbor controls for passive income.
  for (const resource of ["wood", "stone", "iron"] as const) {
    const baseline = capital(final[NEIGHBOR]).resources[resource];
    assert.equal(home.resources[resource], baseline + outcome.loot[resource]);
    assert.equal(capital(final[DEFENDER]).resources[resource], baseline - outcome.loot[resource]);
  }
});

test("recalling on the first watch report saves the gate against the road raid but misses the wooded raid", async (t) => {
  async function defend(route: "road" | "woods") {
    const w = await scoutedWorld(t);
    async function order(robloxUserId: number, commandId: string, type: string, payload: unknown) {
      const expectedWorldVersion = (await w.state(robloxUserId))[robloxUserId].snapshotVersion;
      return w.accepted({ robloxUserId, commandId, expectedWorldVersion, command: { type, payload } });
    }
    const outbound = { fromVillageId: w.target.id, targetVillageId: w.home.id };
    const inbound = { fromVillageId: w.home.id, targetVillageId: w.target.id };
    const spy = { kind: "scout", army: { ...emptyArmy(), scout: 1 } };
    const intel = await order(DEFENDER, "intel", "march.launch", { ...outbound, ...spy });
    w.setTime(Date.parse(intel.march!.arrivesAt));
    const patrol = await order(DEFENDER, "patrol", "march.launch", { ...outbound, kind: "attack", army: RAID, route: "woods" });
    const raid = await order(ATTACKER, "raid", "march.launch", { ...inbound, kind: "attack", army: { ...emptyArmy(), axe: 3 }, route });
    const start = Date.parse(raid.march!.departedAt);
    const arrival = Date.parse(raid.march!.arrivesAt);

    // Same ten-second heartbeat, same response. Refresh the attacker's intel after 20s
    // so battle.open has a real report of whoever now guards the gate.
    let recalled = false;
    for (let elapsed = 10_000; start + elapsed < arrival; elapsed += 10_000) {
      w.setTime(start + elapsed);
      const defender = (await w.state(DEFENDER))[DEFENDER];
      if (!recalled && defender.watchReports.length) {
        await order(DEFENDER, "recall", "march.cancel", { marchId: patrol.march!.id });
        recalled = true;
      }
      if (elapsed === 20_000) await order(ATTACKER, "refresh", "march.launch", { ...inbound, ...spy });
    }
    assert.ok(recalled, "both defenders acted on a real warning");
    w.setTime(arrival);
    const report = (await w.state(ATTACKER))[ATTACKER].scoutReports[0];
    const opened = await order(ATTACKER, "open", "battle.open", {
      marchId: raid.march!.id, targetVillageVersion: report.targetVillageVersion, plan: UNPLANNED_ATTACK_PLAN,
    });
    const result = await order(ATTACKER, "fight", "battle.resolve", { battleId: opened.battle!.id });
    return { axesAtGate: opened.battle!.defenderArmy.axe, winner: result.battle!.outcome!.winner };
  }

  assert.deepEqual(await defend("road"), { axesAtGate: 24, winner: "defender" });
  assert.deepEqual(await defend("woods"), { axesAtGate: 4, winner: "attacker" });
});

test("an in-flight pre-0013 order keeps its deadline and garrison across migration and another boot", (t) => {
  const directory = mkdtempSync(join(tmpdir(), "old-marches-"));
  const file = join(directory, "world.sqlite");
  let now = Date.parse("2026-09-01T06:00:00Z");
  const open = () => new SharedWorldStore(file, { now: () => new Date(now), devSeedArmy: { scout: 1, axe: 24 } });
  let store = open();
  t.after(() => {
    store.close();
    rmSync(directory, { recursive: true, force: true });
  });
  const { player } = store.linkRobloxPlayer({ robloxUserId: ATTACKER, displayName: "Roadwatch" });
  const { player: rival } = store.linkRobloxPlayer({ robloxUserId: DEFENDER, displayName: "Gatewatch" });
  const first = store.getSnapshot(player);
  const destination = { fromVillageId: capital(first).id, targetVillageId: capital(store.getSnapshot(rival)).id };
  const scout = store.launchVillageMarch(first.world.id, player.kingdomId, {
    ...destination, kind: "scout", army: { ...emptyArmy(), scout: 1 },
  });
  assert.equal(scout.type, "command.accepted");
  now = Date.parse(scout.payload.march!.arrivesAt);
  store.materializeDueJobs();
  const attack = store.launchVillageMarch(first.world.id, player.kingdomId, { ...destination, kind: "attack", army: RAID });
  assert.equal(attack.type, "command.accepted");
  const order = attack.payload.march!;
  // Recreate the original local_marches shape only in this throwaway database.
  store.db.exec(`
    DROP INDEX idx_watched_approaches;
    ALTER TABLE local_marches DROP COLUMN spotted_at;
    ALTER TABLE local_marches DROP COLUMN route;
    ALTER TABLE local_marches DROP COLUMN return_from_fraction;
    DELETE FROM local_schema_migrations WHERE version = 13;
  `);
  for (let i = 0; i < 2; i++) {
    store.close();
    store = open();
    const snapshot = store.getSnapshot(player);
    const saved = snapshot.marches.find((m) => m.id === order.id)!;
    assert.equal(saved.arrivesAt, order.arrivesAt);
    assert.equal(saved.route, undefined);
    assert.equal(capital(snapshot).army.axe, 4);
    assert.deepEqual(store.getSnapshot(rival).watchReports, []);
  }
  now = Date.parse(order.arrivesAt) + store.autoResolveMs;
  const result = store.getSnapshot(player).battleSessions;
  assert.equal(result.length, 1);
  assert.equal(result[0].status, "resolved");
});
