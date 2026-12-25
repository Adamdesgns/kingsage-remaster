import test from "node:test";
import assert from "node:assert/strict";
import { addArmies, attackSchedule, distanceBetween } from "../src/warfare.ts";
import { createTwoPlayerWorldFixture } from "../src/fixture.ts";
import { stageFoundingRehearsal, rehearseAdmissions } from "../src/founding-rehearsal.ts";
import { emptyArmy } from "../src/contracts.ts";
import { advanceChallenge, beginChallenge, answerChallenge, reviewChallenge } from "../src/first-war-rehearsal.ts";

const start = 1000;
const deadline = 61_000;
const copy = <T>(value: T): T => JSON.parse(JSON.stringify(value));
function pair() {
  const trial = stageFoundingRehearsal(createTwoPlayerWorldFixture(), [{ x: 1, y: 0, slots: 2 }]);
  const admission = rehearseAdmissions(trial, ["a", "b"], start).state;
  const [a, b] = admission.receipts;
  const left = { city: a.capitalVillageId, route: "road", army: { ...emptyArmy(), spear: 6 } } as const;
  const right = { city: b.capitalVillageId, route: "woods", army: { ...emptyArmy(), lightCavalry: 3 } } as const;
  const state = beginChallenge(admission, "first", [left, right], start, deadline);
  const viewA = reviewChallenge(state, "a")!;
  const viewB = reviewChallenge(state, "b")!;
  const confirmA = { kind: "confirm", terms: viewA.terms } as const;
  const confirmB = { kind: "confirm", terms: viewB.terms } as const;
  return { admission, state, viewA, viewB, confirmA, confirmB, left, right };
}

test("OPEN-21 each protected founder sees the same map but only their own forces and consequences", () => {
  const { state, viewA, viewB, left, right } = pair();
  assert.deepEqual(viewA.terms.map, viewB.terms.map);
  assert.equal(viewA.terms.order.city, left.city);
  assert.equal(viewB.terms.order.city, right.city);
  assert.equal(viewA.terms.order.target, right.city);
  assert.equal(viewB.terms.order.target, left.city);
  assert.equal(viewA.terms.shield, "both end on joint acceptance");
  assert.equal(viewA.terms.intel, "public map only");
  assert.equal(viewA.terms.guard.spear, 6);
  assert.equal(viewB.terms.guard.lightCavalry, 1);
  assert.equal(reviewChallenge(state, "outsider"), null);
  assert.equal(JSON.stringify(viewA).includes("woods"), false);
  assert.equal(JSON.stringify(viewB).includes("road"), false);
  viewA.terms.order.army.spear = 99;
  assert.equal(reviewChallenge(state, "a")!.terms.order.army.spear, 6);
  assert.equal(answerChallenge(state, "a", start, { kind: "confirm", terms: viewA.terms }).refusal, "CHANGED");
});

test("joint acceptance is independent of confirmation order and survives a lost reply", () => {
  const { state, confirmA, confirmB, admission } = pair();
  const first = answerChallenge(state, "a", start + 1, confirmA);
  assert.equal(first.view!.status, "waiting");
  assert.deepEqual(first.state.cities, state.cities);
  assert.equal(first.view!.receipt, null);
  assert.deepEqual(answerChallenge(first.state, "a", start + 1, confirmA).state, first.state);
  const departure = deadline - 1;
  const final = answerChallenge(copy(first.state), "b", departure, confirmB);
  const opposite = answerChallenge(answerChallenge(state, "b", start + 1, confirmB).state, "a", departure, confirmA);
  assert.deepEqual(final.state, opposite.state);
  const distance = distanceBetween(admission.receipts[0].site, admission.receipts[1].site);
  for (const [i, id] of ["a", "b"].entries()) {
    const accepted = answerChallenge(copy(final.state), id, deadline + 1000, i === 0 ? confirmA : confirmB);
    const receipt = accepted.view!.receipt!;
    const city = final.state.cities[i];
    assert.equal(accepted.view!.status, "accepted");
    assert.equal(accepted.refusal, null);
    assert.equal(city.shield, false);
    assert.deepEqual(addArmies(city.army, receipt.army), admission.receipts[i].starter.army);
    assert.equal(receipt.departedMs, departure);
    const timing = attackSchedule(distance, receipt.army, receipt.route);
    assert.equal(receipt.arrivesMs, departure + timing.travelMs);
    assert.equal(receipt.spottedMs, departure + timing.sightingMs);
    assert.equal(receipt.target, final.state.cities[1 - i].city);
    assert.deepEqual(accepted.state.cities, final.state.cities);
    assert.deepEqual(accepted.view, reviewChallenge(final.state, id));
  }
  assert.equal(answerChallenge(final.state, "a", deadline, { kind: "withdraw" }).refusal, "CLOSED");
  assert.ok(admission.receipts.every(r => r.starter.shield.active));
});

test("a withdrawal, expiry or changed city invalidates the entire proposal before any troops leave", () => {
  const { state, confirmA, confirmB } = pair();
  const waiting = answerChallenge(state, "a", start + 1, confirmA).state;
  const cancelled = answerChallenge(waiting, "a", start + 2, { kind: "withdraw" });
  assert.equal(cancelled.view!.status, "withdrawn");
  const late = answerChallenge(copy(waiting), "b", deadline, confirmB);
  assert.equal(late.view!.status, "expired");
  for (const finished of [late, cancelled]) {
    const retry = answerChallenge(finished.state, "b", deadline + 1, confirmB);
    assert.equal(retry.refusal, "CLOSED");
    assert.deepEqual(retry.state.cities, state.cities);
    assert.equal(retry.view!.receipt, null);
  }
  for (const change of ["army", "owner", "siege", "shield"] as const) {
    const saved = copy(waiting);
    const city = saved.cities[0];
    if (change === "army") city.army.spear--;
    if (change === "owner") city.owner = "new";
    if (change === "siege") city.besieged = true;
    if (change === "shield") city.shield = false;
    const rejected = answerChallenge(saved, "b", start + 2, confirmB);
    assert.equal(rejected.view!.status, "invalidated");
    assert.deepEqual(rejected.state.cities, saved.cities);
    assert.equal(rejected.view!.receipt, null);
    if (change === "owner") assert.equal(reviewChallenge(rejected.state, "a"), null);
  }
});

test("foreign replies, stale terms and malformed forces cannot silently confirm the other side", () => {
  const { state, confirmA, confirmB, admission, left, right } = pair();
  const foreign = answerChallenge(state, "outsider", start, confirmA);
  assert.equal(foreign.view, null);
  assert.deepEqual(foreign.state, state);
  for (const terms of [confirmB.terms, { ...confirmA.terms, id: "old" },
      { ...confirmA.terms, shield: "keep" }, { ...confirmA.terms, order: { ...left, target: "other" } }]) {
    const reply = answerChallenge(state, "a", start, { kind: "confirm", terms: terms as typeof confirmA.terms });
    assert.equal(reply.refusal, "CHANGED");
    assert.equal(reply.view!.status, "open");
  }
  const invalid = [emptyArmy(), { ...emptyArmy(), scout: 1 }, { ...emptyArmy(), spear: -1 },
    { ...emptyArmy(), spear: 13 }, { ...emptyArmy(), spear: 1.5 }, { ...left.army, extra: 1 }];
  for (const army of invalid) {
    assert.throws(() => beginChallenge(admission, "test", [{ ...left, army }, right], start, deadline), RangeError);
  }
  assert.throws(() => beginChallenge(admission, "test", [left, left], start, deadline), RangeError);
  assert.throws(() => answerChallenge(state, "a", start - 1, confirmA), RangeError);
  assert.throws(() => answerChallenge(state, "a", start, { kind: "attack" } as never), RangeError);
  assert.deepEqual(state, pair().state);
});

test("a stale confirmation past the deadline cannot keep an expired challenge on the board", () => {
  const { state, confirmA, confirmB } = pair();
  const waiting = answerChallenge(state, "a", start, confirmA).state;
  const stale = answerChallenge(waiting, "b", deadline, confirmA);
  assert.deepEqual(stale.state, advanceChallenge(copy(waiting), deadline));
  assert.deepEqual(advanceChallenge(stale.state, deadline + 1000).cities, state.cities);
  assert.equal(stale.view!.status, "expired");
  assert.equal(stale.refusal, "CHANGED");
  assert.equal(reviewChallenge(stale.state, "a")!.status, "expired");
  assert.deepEqual(stale.state.cities, state.cities);
  assert.equal(answerChallenge(stale.state, "b", deadline, confirmB).refusal, "CLOSED");
});

test("confirm, withdraw and expiry races have one terminal decision and never a partial departure", () => {
  const { state, confirmA, confirmB } = pair();
  for (const at of [start, deadline - 1, deadline]) {
    for (const commands of [
      [["a", confirmA], ["b", confirmB], ["a", { kind: "withdraw" }]],
      [["b", confirmB], ["b", { kind: "withdraw" }], ["a", confirmA]],
      [["a", { kind: "withdraw" }], ["a", confirmA], ["b", confirmB]],
    ] as const) {
      let next = state;
      for (const [owner, intent] of commands) {
        next = answerChallenge(copy(next), owner, at, intent).state;
        const count = next.status === "accepted" ? 2 : 0;
        assert.equal(next.cities.filter(city => !city.shield).length, count);
        assert.equal(next.sides.filter(side => side.receipt).length, count);
        if (!count) assert.deepEqual(next.cities, state.cities);
      }
      assert.equal(next.status, at === deadline ? "expired" : commands[1][1].kind === "withdraw" ||
        commands[0][1].kind === "withdraw" ? "withdrawn" : "accepted");
    }
  }
});
