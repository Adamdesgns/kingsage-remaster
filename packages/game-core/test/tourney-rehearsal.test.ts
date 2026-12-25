import test from "node:test";
import assert from "node:assert/strict";
import { openTourney, visitTourney, tourneyView, TOURNAMENT, tourneyPose } from "../src/tourney-rehearsal.ts";

const start = 1000;
const at = (ms: number) => start + ms;
const restore = <T>(state: T): T => JSON.parse(JSON.stringify(state));
const fresh = () => openTourney(start);
const lower = { kind: "lower" } as const;
const leave = { kind: "leave" } as const;
const ride = (left: number, right: number) => {
  const first = visitTourney(fresh(), "west", at(left), lower);
  return visitTourney(first.state, "east", at(right), lower).state;
};

test("the rails, horses, reins and breakaway lances stay mirrored at every sampled millisecond", () => {
  const course = TOURNAMENT;
  const state = ride(2000, 2000);
  const frame = visitTourney(state, "spectator", at(course.finishMs)).state;
  assert.deepEqual(frame.result?.points, { west: 1, east: 1 });
  for (let ms = 0; ms <= course.finishMs; ms++) {
    const { west, east } = tourneyPose(frame, at(ms));
    assert.equal(west.x + east.x, 0);
    assert.equal(west.z + east.z, 0);
    assert.equal(west.lance.y, east.lance.y);
    assert.equal(west.lance.x + east.lance.x, 0);
    assert.ok(Math.abs(west.z) - course.horseHalfWidth > course.railHalfWidth);
    assert.ok(west.lance.y > course.railHeight);
    assert.ok(Math.abs(west.rein.x - west.x) <= course.reinReach);
    assert.ok(Math.abs(west.rein.z - west.z) <= course.horseHalfWidth);
    assert.ok(Math.hypot(west.lance.x - west.x, west.lance.z - west.z, west.lance.y - course.gripHeight)
      <= course.lanceLength + 1e-8);
    if (ms === course.contactMs) {
      assert.equal(west.lance.x, east.x);
      assert.equal(west.lance.z, east.z);
      assert.equal(west.lance.y, course.targetHeight);
    }
    if (ms > course.contactMs) assert.equal(west.lance.raised, true);
  }
  const end = tourneyPose(frame, at(course.finishMs));
  assert.equal(end.west.x, course.endX);
  assert.equal(end.east.x, -course.endX);
});

test("matched equipment, no input, early and late lowering, exact boundary and swapping lanes", () => {
  const { opensMs, closesMs, contactMs } = TOURNAMENT;
  for (const [ms, point] of [[opensMs - 1, 0], [opensMs, 1], [closesMs - 1, 1], [closesMs, 0], [contactMs - 1, 0]]) {
    const pass = visitTourney(fresh(), "west", at(ms), lower).state;
    const result = visitTourney(pass, "spectator", at(contactMs)).state.result!;
    assert.deepEqual(result.points, { west: point, east: 0 });
    const opposite = visitTourney(fresh(), "east", at(ms), lower).state;
    assert.deepEqual(visitTourney(opposite, "spectator", at(contactMs)).state.result!.points, { east: point, west: 0 });
  }
  const atContact = visitTourney(fresh(), "west", at(contactMs), lower);
  assert.equal(atContact.refusal, "CLOSED");
  assert.deepEqual(atContact.state.result!.points, { west: 0, east: 0 });
  const first = ride(1000, 2000);
  const same = visitTourney(first, "west", at(2100), lower);
  assert.equal(same.refusal, "ALREADY_LOWERED");
  assert.deepEqual(same.state.cues, first.cues);
  assert.equal(tourneyView(first, "spectator").result, null);
  assert.equal(JSON.stringify(tourneyView(first, "spectator")).includes("cues"), false);
  assert.equal(visitTourney(first, "spectator", at(2200), lower).refusal, "SPECTATOR");
});

test("safe exit before contact cancels the pass, after contact it preserves both results", () => {
  const { contactMs, finishMs } = TOURNAMENT;
  const state = ride(1000, 2000);
  const left = visitTourney(restore(state), "east", at(contactMs - 1), leave);
  assert.equal(left.state.status, "cancelled");
  assert.equal(left.state.result, null);
  assert.equal(visitTourney(left.state, "west", at(finishMs), lower).refusal, "CLOSED");
  assert.equal(tourneyView(left.state, "east").present, false);
  const exact = visitTourney(restore(state), "west", at(contactMs), leave).state;
  assert.deepEqual(exact.result?.points, { west: 0, east: 1 });
  assert.equal(tourneyView(exact, "west").present, false);
  const closed = visitTourney(exact, "east", at(finishMs)).state;
  assert.equal(closed.status, "finished");
  const skipped = visitTourney(restore(state), "spectator", at(finishMs)).state;
  assert.deepEqual(skipped.result, closed.result);
  assert.equal(skipped.result!.at, at(contactMs));
  const spectator = visitTourney(state, "spectator", at(2500), leave).state;
  assert.equal(spectator.status, "riding");
  assert.equal(tourneyView(spectator, "spectator").present, false);
  assert.equal(visitTourney(spectator, "west", at(finishMs)).state.status, "finished");
  assert.throws(() => visitTourney(state, "west", at(5)), RangeError);
  assert.throws(() => visitTourney(state, "west", NaN), RangeError);
  assert.throws(() => openTourney(Number.MAX_SAFE_INTEGER), RangeError);
});

test("the spectator keeps both riders and both target marks in view through the run-out", () => {
  const course = TOURNAMENT;
  const state = visitTourney(ride(2000, 2000), "spectator", at(course.finishMs)).state;
  // A raised seat on the sideline, aimed at the center. Check the near
  // and far riders against the rail from the same camera for the whole pass.
  const eyeZ = 28, eyeY = 8;
  for (let ms = 0; ms <= course.finishMs; ms += 10) {
    const pair = tourneyPose(state, at(ms));
    for (const rider of [pair.west, pair.east]) {
      const depth = eyeZ - rider.z;
      assert.ok((Math.abs(rider.x) + 2) / depth < 0.8);
      assert.ok((eyeY - course.gripHeight) / depth < 0.45);
      const railSight = eyeY + (course.targetHeight - eyeY) * (eyeZ / depth);
      if (rider.z < 0) assert.ok(railSight > course.railHeight);
    }
  }
  const first = tourneyView(state, "spectator");
  assert.equal(first.status, "finished");
  first.result!.points.east = 99;
  assert.equal(tourneyView(state, "east").result!.points.east, 1);
});
