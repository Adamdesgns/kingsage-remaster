import assert from "node:assert/strict";
import test from "node:test";
import { addArmies } from "../src/warfare.ts";
import { openEscort, escortAction, readEscort } from "../src/escort-rehearsal.ts";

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
