import test from "node:test";
import assert from "node:assert/strict";
import { addArmies, approachDirection, attackSchedule, distanceBetween, watchWindow } from "../src/warfare.ts";
import { createTwoPlayerWorldFixture } from "../src/fixture.ts";
import { stageFoundingRehearsal, rehearseAdmissions } from "../src/founding-rehearsal.ts";
import { emptyArmy } from "../src/contracts.ts";
import { advanceChallenge, beginChallenge, answerChallenge, readFirstWarMarch, readFirstWarWatch, reviewChallenge } from "../src/first-war-rehearsal.ts";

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

test("a joint departure generates two private warnings at their own sighting times, even after a restart", () => {
  const { state, confirmA, confirmB } = pair();
  const pending = answerChallenge(state, "a", start + 1, confirmA).state;
  const accepted = answerChallenge(copy(pending), "b", start + 2, confirmB).state;
  const departure = copy(accepted);
  for (const [i, viewer] of ["a", "b"].entries()) {
    assert.equal(readFirstWarWatch(advanceChallenge(copy(pending), deadline + 1), viewer), null);
    assert.equal(readFirstWarWatch(pending, viewer), null);
    const opposite = accepted.sides[1 - i].receipt!;
    const own = accepted.sides[i].receipt!;
    const map = accepted.sides[i].terms.map;
    const expected = {
      targetVillageId: own.city, direction: approachDirection(map[1 - i], map[i]),
      ...watchWindow(opposite.arrivesMs), status: "approaching",
    };
    const at = (time: number) => advanceChallenge(copy(accepted), time);
    assert.equal(readFirstWarWatch(at(opposite.spottedMs - 1), viewer), null);
    const spotted = at(opposite.spottedMs);
    const warning = readFirstWarWatch(spotted, viewer)!;
    assert.deepEqual(warning, expected);
    assert.equal(readFirstWarWatch(spotted, "outsider"), null);
    warning.direction = "altered";
    assert.deepEqual(readFirstWarWatch(spotted, viewer), expected);
    assert.deepEqual(readFirstWarWatch(at(opposite.arrivesMs - 1), viewer), expected);
    const contact = { ...expected, status: "at_walls" };
    assert.deepEqual(readFirstWarWatch(at(opposite.arrivesMs), viewer), contact);
    const after = at(opposite.arrivesMs + 86_400_000);
    assert.deepEqual(readFirstWarWatch(after, viewer), contact);
    assert.deepEqual(after.cities, accepted.cities);
    assert.deepEqual(after.sides, accepted.sides);
    assert.deepEqual(readFirstWarWatch(advanceChallenge(copy(spotted), after.clock), viewer), contact);
    const changed = copy(after);
    changed.cities[i].owner = "other";
    assert.equal(readFirstWarWatch(changed, viewer), null);
    assert.equal(readFirstWarWatch(changed, "other"), null);
  }
  assert.deepEqual(accepted, departure);
});

test("receiving the first warning gives no early information about the other incoming column", () => {
  const { state, confirmA, confirmB } = pair();
  const joined = answerChallenge(answerChallenge(state, "b", start + 1, confirmB).state, "a", start + 2, confirmA).state;
  const [road, woods] = joined.sides.map(side => side.receipt!);
  assert.ok(road.spottedMs < woods.spottedMs);
  const first = advanceChallenge(joined, road.spottedMs);
  assert.equal(readFirstWarWatch(first, "b")?.status, "approaching");
  assert.equal(readFirstWarWatch(first, "a"), null);
  assert.equal(readFirstWarWatch(first, "outsider"), null);
  const other = advanceChallenge(copy(first), woods.spottedMs);
  assert.ok(readFirstWarWatch(other, "a"));
  assert.deepEqual(readFirstWarWatch(other, "b"), readFirstWarWatch(advanceChallenge(joined, woods.spottedMs), "b"));
});

test("a turn estimate uses only the visible warning and must beat its earliest edge", () => {
  const { state, confirmA, confirmB } = pair();
  const first = answerChallenge(state, "a", start + 1, confirmA).state;
  assert.equal(readFirstWarMarch(first, "a"), null);
  const joined = answerChallenge(first, "b", start + 2, confirmB).state;
  const [road, woods] = joined.sides.map(side => side.receipt!);
  const before = readFirstWarMarch(advanceChallenge(joined, road.spottedMs - 1), "b")!;
  assert.equal(before.watch, null);
  assert.equal(before.turn!.beatsWarning, null);
  const { earliestMs } = watchWindow(road.arrivesMs);
  const lastSafe = Math.floor((earliestMs + woods.departedMs - 1) / 2);
  assert.ok(lastSafe >= road.spottedMs && lastSafe + 1 < woods.arrivesMs);
  for (const now of [lastSafe, lastSafe + 1]) {
    const projected = readFirstWarMarch(advanceChallenge(copy(joined), now), "b")!;
    assert.equal(projected.status, "outbound");
    assert.equal(projected.turn!.homeMs, now + (now - woods.departedMs));
    assert.equal(projected.turn!.beatsWarning, now === lastSafe);
    assert.equal(projected.watch!.earliestMs, earliestMs);
  }
  assert.equal(readFirstWarMarch(joined, "outsider"), null);
  const contact = advanceChallenge(joined, woods.arrivesMs);
  assert.equal(readFirstWarMarch(contact, "b")!.turn, null);
  assert.equal(readFirstWarMarch(contact, "b")!.status, "at_walls");
  assert.deepEqual(contact.sides, joined.sides);
  assert.deepEqual(contact.cities, joined.cities);
});

test("contact with a different or protected ruler stops at review without redirecting the march", () => {
  const { state, confirmA, confirmB } = pair();
  const joined = answerChallenge(answerChallenge(state, "a", start + 1, confirmA).state, "b", start + 2, confirmB).state;
  const contact = joined.sides[0].receipt!.arrivesMs;
  for (const change of [{ shield: true }, { owner: "replacement" }]) {
    const changed = copy(joined);
    Object.assign(changed.cities[1], change);
    const before = readFirstWarMarch(advanceChallenge(changed, contact - 1), "a")!;
    assert.equal(before.status, "outbound");
    const after = advanceChallenge(copy(changed), contact);
    const result = readFirstWarMarch(after, "a")!;
    assert.equal(result.status, "review_required");
    assert.equal(result.turn, null);
    assert.equal(JSON.stringify(result).includes("replacement"), false);
    assert.equal(readFirstWarMarch(after, "replacement"), null);
    assert.deepEqual(after.cities, changed.cities);
    assert.deepEqual(after.sides, joined.sides);
  }
});
