import assert from "node:assert/strict";
import test from "node:test";
import { addArmies } from "../src/warfare.ts";
import { planFrontierTravel } from "../src/frontier-travel.ts";
import { openEscort, advanceEscort, escortAction, readEscort } from "../src/escort-rehearsal.ts";

const t = 10_000;
const cutoff = 70_000;
const copy = <T>(state: T): T => JSON.parse(JSON.stringify(state));
const start = () => openEscort(t, cutoff);
const request = { kind: "request", destination: "v1:2:3" } as const;
const rally = { kind: "rally", revision: 1 } as const;
function offered() {
  const asked = escortAction(start(), "rowan", t, request);
  return escortAction(asked.state, "elin", t + 1, rally).state;
}
const accept = (state: ReturnType<typeof start>, rider: "rowan" | "toma") =>
  ({ kind: "confirm", order: readEscort(state, rider)!.order! } as const);

test("a preset reaches only current members who know the crossing, with no chat or private roster", () => {
  const state = offered();
  const beacon = readEscort(state, "elin")!;
  assert.equal(beacon.status, "rally");
  assert.equal(beacon.destination, "v1:2:3");
  assert.equal(beacon.order, null);
  assert.equal(readEscort(state, "stranger"), null);
  assert.equal(readEscort(state, "merlin"), null);
  const rowan = readEscort(state, "rowan")!;
  const toma = readEscort(state, "toma")!;
  assert.equal(rowan.order!.army.axe, 6);
  assert.equal(toma.order!.army.lightCavalry, 1);
  assert.equal(JSON.stringify(rowan).includes("toma"), false);
  assert.equal(JSON.stringify(toma).includes("rowan"), false);
  assert.equal(escortAction(start(), "rowan", t, { ...request, destination: "v1:2:4" }).refusal, "UNKNOWN_ROAD");
  assert.equal(escortAction(start(), "stranger", t, request).refusal, "UNAVAILABLE");
  assert.equal(escortAction(state, "elin", t + 2, accept(state, "toma")).refusal, "UNAVAILABLE");
  assert.deepEqual(state.cities, start().cities);
});

test("each owner commits one escort, the officer cannot spend a force, and a lost reply recovers the same trip", () => {
  const state = offered();
  const a = accept(state, "rowan");
  const b = accept(state, "toma");
  const first = escortAction(state, "rowan", t + 2, a).state;
  assert.deepEqual(first.cities, state.cities);
  assert.equal(readEscort(first, "rowan")!.receipt, null);
  assert.equal(escortAction(first, "rowan", t + 2, b).refusal, "CHANGED");
  const next = escortAction(copy(first), "toma", cutoff - 1, b).state;
  const opposite = escortAction(escortAction(state, "toma", t + 2, b).state, "rowan", cutoff - 1, a).state;
  assert.deepEqual(next, opposite);
  for (const actor of ["rowan", "toma"] as const) {
    const receipt = readEscort(next, actor)!.receipt!;
    assert.equal(receipt.departedMs, cutoff - 1);
    assert.deepEqual(addArmies(receipt.army, next.cities[actor]), state.cities[actor]);
    assert.equal(receipt.arrivesMs, cutoff - 1 + readEscort(state, actor)!.order!.travelMs);
    const retry = escortAction(copy(next), actor, cutoff, actor === "rowan" ? a : b);
    assert.deepEqual(readEscort(retry.state, actor)!.receipt, receipt);
    assert.deepEqual(retry.state.cities, next.cities);
  }
  assert.equal(readEscort(next, "elin")!.receipt, null);
  assert.deepEqual(offered(), state);
});

test("loss of office, a block, a changed guard and an expired rally stop both orders before departure", () => {
  const state = offered();
  const pending = escortAction(state, "rowan", t + 2, accept(state, "rowan")).state;
  const b = accept(state, "toma");
  const revoked = escortAction(pending, "rowan", t + 3, { kind: "revoke" }).state;
  assert.equal(escortAction(revoked, "elin", t + 3, rally).refusal, "FORBIDDEN");
  const blocked = escortAction(pending, "toma", t + 3, { kind: "block" }).state;
  assert.equal(readEscort(blocked, "toma"), null);
  const changed = copy(pending);
  changed.cities.rowan.axe--;
  const cancelled = escortAction(changed, "toma", t + 3, b).state;
  assert.equal(cancelled.status, "cancelled");
  assert.deepEqual(cancelled.cities, changed.cities);
  const late = escortAction(copy(pending), "toma", cutoff, b).state;
  assert.equal(late.status, "expired");
  for (const stopped of [revoked, blocked, late]) {
    const retry = escortAction(copy(stopped), "toma", cutoff + 1, b);
    assert.deepEqual(retry.state.cities, state.cities);
    assert.equal(readEscort(retry.state, "rowan")!.receipt, null);
  }
  assert.throws(() => escortAction(state, "elin", t - 1, rally), RangeError);
  assert.throws(() => openEscort(t, t), RangeError);
});

test("the scout reaches Ring Fort first and the rally stays underway until both escorts arrive", () => {
  const ready = offered();
  const first = escortAction(ready, "toma", t + 2, accept(ready, "toma")).state;
  const sent = escortAction(first, "rowan", t + 3, accept(ready, "rowan")).state;
  const scout = readEscort(sent, "toma")!.receipt!;
  const guard = readEscort(sent, "rowan")!.receipt!;
  assert.ok(scout.arrivesMs < guard.arrivesMs);
  const before = escortAction(copy(sent), "elin", scout.arrivesMs - 1, { kind: "visit" }).state;
  assert.equal(readEscort(before, "toma")!.receipt!.arrivedMs, null);
  const atFort = escortAction(before, "toma", scout.arrivesMs, { kind: "visit" }).state;
  assert.equal(readEscort(atFort, "toma")!.receipt!.arrivedMs, scout.arrivesMs);
  assert.equal(readEscort(atFort, "rowan")!.receipt!.arrivedMs, null);
  assert.equal(readEscort(atFort, "elin")!.status, "departed");
  const full = escortAction(atFort, "elin", guard.arrivesMs, { kind: "visit" }).state;
  assert.equal(readEscort(full, "elin")!.status, "assembled");
  assert.equal(readEscort(full, "rowan")!.receipt!.arrivedMs, guard.arrivesMs);
  const late = escortAction(copy(sent), "rowan", guard.arrivesMs + 86_400_000, accept(ready, "rowan"));
  assert.equal(late.refusal, null);
  assert.deepEqual(late.state, { ...full, clock: guard.arrivesMs + 86_400_000 });
  assert.deepEqual(full.cities, sent.cities);
  assert.equal(readEscort(full, "elin")!.receipt, null);
});

function watch() {
  const initial = openEscort(t, cutoff, 60_000);
  const asked = escortAction(initial, "rowan", t, request).state;
  const ready = escortAction(asked, "elin", t + 1, rally).state;
  const a = accept(ready, "rowan");
  const b = accept(ready, "toma");
  const waiting = escortAction(ready, "rowan", t + 2, a).state;
  const sent = escortAction(waiting, "toma", t + 3, b).state;
  return { initial, ready, waiting, sent, a, b };
}

test("a finite watch starts at assembly and restores both escorts once on their own roads", () => {
  const { initial, sent, a, b } = watch();
  const scout = readEscort(sent, "toma")!.receipt!;
  const guard = readEscort(sent, "rowan")!.receipt!;
  const departure = guard.arrivesMs + 60_000;
  assert.equal(guard.home!.departedMs, departure);
  assert.equal(scout.home!.departedMs, departure);
  assert.equal(guard.home!.arrivesMs, departure + guard.watch!.travelHomeMs);
  assert.equal(scout.home!.arrivesMs, departure + scout.watch!.travelHomeMs);
  assert.ok(scout.home!.arrivesMs < guard.home!.arrivesMs);
  for (const escort of [scout, guard]) {
    const back = planFrontierTravel({
      seed: "gate-b-emberfall", origin: { x: 2, y: 3 }, directions: ["N"],
      army: escort.army, route: "road", departedMs: departure,
    });
    assert.equal(back.legs[0].from.regionId, escort.destination);
    assert.equal(back.legs.at(-1)!.to.regionId, "v1:2:2");
    assert.equal(back.arrivesMs, escort.home!.arrivesMs);
  }
  const waiting = advanceEscort(copy(sent), departure - 1);
  assert.equal(waiting.status, "assembled");
  const going = advanceEscort(copy(waiting), departure);
  assert.equal(going.status, "returning");
  assert.deepEqual(going.cities, sent.cities);
  const first = advanceEscort(copy(going), scout.home!.arrivesMs);
  assert.equal(first.status, "returning");
  assert.deepEqual(first.cities.toma, initial.cities.toma);
  assert.deepEqual(first.cities.rowan, sent.cities.rowan);
  assert.equal(readEscort(first, "toma")!.receipt!.home!.arrivedMs, scout.home!.arrivesMs);
  assert.equal(readEscort(first, "rowan")!.receipt!.home!.arrivedMs, null);
  const full = advanceEscort(copy(first), guard.home!.arrivesMs);
  assert.equal(full.status, "home");
  assert.deepEqual(full.cities, initial.cities);
  assert.deepEqual(advanceEscort(copy(sent), full.clock), full);
  assert.deepEqual(advanceEscort(copy(full), full.clock), full);
  const yesterday = escortAction(copy(sent), "toma", full.clock + 86_400_000, b);
  assert.deepEqual(yesterday.state, { ...full, clock: yesterday.state.clock });
  assert.deepEqual(escortAction(copy(full), "rowan", full.clock, a).state, full);
  assert.equal(readEscort(full, "elin")!.receipt, null);
  assert.equal(readEscort(full, "elin")!.order, null);
  assert.equal(readEscort(full, "outsider"), null);
  assert.equal(readEscort(full, "toma")!.receipt!.army.axe, 0);
  assert.equal(readEscort(full, "rowan")!.receipt!.army.lightCavalry, 0);
});

test("a changed watch requires new consent and an already accepted return survives a block", () => {
  const { initial, waiting, sent, b } = watch();
  const changed = copy(waiting);
  changed.stayMs = 1;
  const stopped = escortAction(changed, "toma", t + 3, b);
  assert.equal(stopped.refusal, "CHANGED");
  assert.equal(stopped.state.status, "cancelled");
  assert.deepEqual(stopped.state.cities, initial.cities);
  const blocked = escortAction(copy(sent), "toma", t + 4, { kind: "block" }).state;
  const home = advanceEscort(copy(blocked), sent.receipts.rowan!.home!.arrivesMs);
  assert.equal(readEscort(home, "toma"), null);
  assert.equal(home.status, "home");
  assert.deepEqual(home.cities, initial.cities);
  for (const bad of [0, -1, 1.5, Number.NaN]) assert.throws(() => openEscort(t, cutoff, bad), RangeError);
});

test("a guard trained while the escort was away is still present after the return", () => {
  const { initial, sent } = watch();
  const before = advanceEscort(sent, sent.receipts.rowan!.home!.arrivesMs - 1);
  before.cities.rowan.spear += 1;
  const home = advanceEscort(copy(before), before.clock + 1);
  assert.equal(home.cities.rowan.axe, initial.cities.rowan.axe);
  assert.equal(home.cities.rowan.spear, initial.cities.rowan.spear + 1);
  assert.deepEqual(advanceEscort(copy(home), home.clock), home);
});
