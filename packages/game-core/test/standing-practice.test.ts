import test from "node:test";
import assert from "node:assert/strict";
import { resolvePracticeSiege } from "../src/practice-siege.ts";
import {
  startStandingPractice as supper, advanceStandingPractice as advance, readStandingReplay as read,
  type StandingOrder, type StandingPractice,
} from "../src/standing-practice.ts";

const times = { supperMs: 100, bellMs: 200, dawnMs: 300 };
const nextDay = times.dawnMs + 86_400_000;
const watch = supper({ ...times, wave: 1 });
const gate: StandingOrder = { version: 1, wave: 1, orderId: 7, post: "guardGate" };
const restore = (state: StandingPractice): StandingPractice => JSON.parse(JSON.stringify(state));
const seal = () => advance(watch, times.bellMs - 1, gate).state;
const report = () => advance(seal(), times.dawnMs).state;

for (const wave of [1, 2] as const) {
  for (const post of ["guardGate", "holdKeep"] as const) {
    test(`wave ${wave} ${post} survives a missed bell, missed dawn and restart with the same ordered events`, () => {
      const start = supper({ ...times, wave });
      const order = { ...gate, wave, post };
      const accepted = advance(start, times.bellMs - 1, order);
      assert.equal(accepted.refusal, null);
      const sealed = accepted.state;
      assert.deepEqual(sealed.seal?.order, order);
      assert.equal(sealed.seal?.acceptedMs, times.bellMs - 1);
      assert.equal(start.seal, null);
      const locked = advance(sealed, times.bellMs).state;
      const waiting = advance(locked, times.dawnMs - 1).state;
      assert.equal(read(waiting, order.orderId), null);
      const attended = advance(waiting, times.dawnMs).state;
      const missed = advance(restore(sealed), nextDay).state;
      const fromBell = advance(restore(locked), nextDay).state;
      assert.deepEqual(missed, fromBell);
      assert.deepEqual(missed, { ...attended, clockMs: nextDay });
      const record = read(restore(missed), order.orderId)!;
      assert.equal(record.resolvedMs, times.dawnMs);
      assert.deepEqual(record.result, resolvePracticeSiege(sealed.seal!.plan));
      assert.deepEqual(record.result.validated, sealed.seal!.plan);
      const held = wave === 1 ? post === "holdKeep" : post === "guardGate";
      assert.equal(record.result.outcome, held ? "defenderWin" : "attackerWin");
      assert.equal(record.result.defenderCasualties.total, held ? (wave === 1 ? 30 : 7) : 43);
      assert.equal(read(missed, order.orderId + 1), null);
      assert.equal(sealed.replay, null);
    });
  }
}

test("an empty watch closes at the bell without creating a default order or replay", () => {
  assert.ok(advance(watch, times.bellMs - 1, gate).state.seal);
  for (const now of [times.bellMs, times.bellMs + 1, times.dawnMs, nextDay]) {
    const late = advance(watch, now, gate);
    assert.equal(late.refusal, "TOO_LATE");
    assert.equal(late.state.seal, null);
    assert.equal(advance(restore(late.state), nextDay).state.replay, null);
  }
});

test("a lost seal reply is repeatable but neither a new order nor an edited retry can replace it", () => {
  const offer = { ...gate };
  const saved = advance(watch, times.supperMs, offer).state;
  offer.post = "holdKeep";
  assert.deepEqual(saved.seal?.order, gate);
  assert.equal(advance(saved, times.supperMs + 1, offer).refusal, "ORDER_CONFLICT");
  const change = { ...offer, orderId: 8 };
  assert.equal(advance(saved, times.bellMs - 1, change).refusal, "SEALED");
  assert.equal(advance(saved, times.bellMs, change).refusal, "TOO_LATE");
  const arrivedLate = advance(restore(saved), nextDay, change);
  assert.equal(arrivedLate.refusal, "TOO_LATE");
  assert.equal(arrivedLate.state.replay?.result.validated.defensePlan, "guardGate");
  const recovered = advance(restore(saved), nextDay, gate);
  assert.equal(recovered.refusal, null);
  assert.deepEqual(recovered.state, arrivedLate.state);
  assert.deepEqual(recovered.state.seal, saved.seal);
  assert.deepEqual(advance(restore(recovered.state), nextDay, gate), recovered);
});

test("duplicate dawn reads preserve the archived wording without resolving the battle again", () => {
  // An older telling can carry different prose. A second resolver call
  // would replace that prose with today's text even if the winner matched.
  const old = restore(report());
  const result = old.replay!.result;
  result.reasons[0] = result.phaseEvents[0].text = "The first arrows struck at dawn.";
  const duplicate = advance(restore(old), times.dawnMs).state;
  assert.deepEqual(duplicate, old);
  const reread = advance(restore(duplicate), nextDay).state;
  assert.deepEqual(reread.replay, old.replay);
  const view = read(reread, gate.orderId)!;
  assert.deepEqual(view, old.replay);
  view.result.phaseEvents.length = 0;
  view.result.validated.routes.riders[0].x = 99;
  assert.deepEqual(read(reread, gate.orderId), old.replay);
});

test("unknown versions, extra order fields and mismatched waves cannot seal an order", () => {
  for (const change of [
    { version: 2 }, { orderId: 0 }, { orderId: 1.5 }, { orderId: Number.MAX_SAFE_INTEGER + 1 },
    { wave: 2 }, { post: "towerCrossfire" }, { post: "toString" }, { routes: {} },
  ]) {
    assert.throws(() => advance(watch, times.supperMs, { ...gate, ...change } as StandingOrder), RangeError);
  }
  assert.equal(watch.seal, null);
});

test("an inconsistent save is refused, including a missing replay after dawn", () => {
  const reject = (edit: (state: StandingPractice) => void) => {
    const saved = restore(report());
    edit(saved);
    assert.throws(() => advance(saved, nextDay), RangeError);
    assert.throws(() => read(saved, gate.orderId), RangeError);
  };
  reject(s => { s.version = 2 as 1; });
  reject(s => { s.wave = 2; });
  reject(s => { s.seal!.order.version = 2 as 1; });
  reject(s => { s.seal!.acceptedMs = s.bellMs; });
  reject(s => { s.seal!.plan.routes.riders[0].x++; });
  reject(s => { s.seal!.plan.defensePlan = "holdKeep"; });
  reject(s => { s.seal = null; });
  reject(s => { s.clockMs = s.dawnMs - 1; });
  reject(s => { s.replay = null; });
  reject(s => { s.replay!.version = 2 as 1; });
  reject(s => { s.replay!.orderId++; });
  reject(s => { s.replay!.resolvedMs++; });
  reject(s => { s.replay!.result.outcome = "defenderWin"; });
  reject(s => { s.replay!.result.validated.defensePlan = "holdKeep"; });
  reject(s => { s.replay!.result.phaseEvents.pop(); });
  reject(s => { s.replay!.result.phaseEvents.pop(); s.replay!.result.reasons.pop(); });
  reject(s => { s.replay!.result.attackerCasualties.total++; });
  reject(s => { s.replay!.result.attackerSurvivors.riders++; });
  reject(s => { s.replay!.result.fixedForces.attacker.riders++; });
  reject(s => { s.replay!.result.fixedForces.defender.gate++; });
  reject(s => { s.replay!.result.defenderCasualties.gate++; });
  reject(s => { s.replay!.result.phaseEvents[0].casualties++; });
  reject(s => { s.replay!.result.phaseEvents[0].casualties = -1; });
  reject(s => { s.replay!.result.phaseEvents[0].position = { x: 101, y: 34 }; });
});

test("the story clock is integral and ordered even across a restart", () => {
  for (const change of [
    { supperMs: -1 }, { bellMs: 199.5 }, { dawnMs: Infinity }, { bellMs: times.supperMs },
    { bellMs: times.dawnMs }, { dawnMs: 0 }, { dawnMs: Number.MAX_SAFE_INTEGER + 1 },
  ]) assert.throws(() => supper({ ...times, ...change, wave: 1 }), RangeError);
  for (const now of [times.bellMs - 2, NaN, Infinity, 200.5]) {
    assert.throws(() => advance(restore(seal()), now), RangeError);
  }
});
