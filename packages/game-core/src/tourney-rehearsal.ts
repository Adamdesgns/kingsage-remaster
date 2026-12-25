/** Offline single pass. The two riders carry identical practice equipment.
 * The referee samples their cues at the rail. No personal mount, troop,
 * reward, rank, combat outcome or persistent world order is involved. */
export const TOURNAMENT = {
  opensMs: 1800, closesMs: 2400, contactMs: 4000, finishMs: 7000,
  startX: 18, endX: 12, lane: 1.8, horseHalfWidth: 0.65, railHalfWidth: 0.15,
  railHeight: 1.2, gripHeight: 1.65, targetHeight: 1.65, lanceLength: 3.6, reinReach: 0.85,
} as const;

type Rider = "west" | "east";
type Viewer = Rider | "spectator";
type Action = { kind: "lower" | "leave" };
type Result = { at: number; points: Record<Rider, number> };
type Pass = {
  start: number; clock: number; status: "riding" | "recovery" | "finished" | "cancelled";
  cues: Record<Rider, number | null>; present: Record<Viewer, boolean>; result: Result | null;
};
function time(ms: number) {
  if (!Number.isSafeInteger(ms) || ms < 0) throw new RangeError("Invalid tourney time");
}

export function openTourney(start: number): Pass {
  time(start);
  time(start + TOURNAMENT.finishMs);
  return {
    start, clock: start, status: "riding", cues: { west: null, east: null },
    present: { west: true, east: true, spectator: true }, result: null,
  };
}

function onMark(cue: number | null) {
  return cue !== null && cue >= TOURNAMENT.opensMs && cue < TOURNAMENT.closesMs;
}

/** A reader arriving late still observes the single recorded contact.
 * A departure at the instant of contact comes after the referee's call. */
export function visitTourney(saved: Pass, viewer: Viewer, now: number, action?: Action) {
  time(now);
  time(saved.clock);
  if (now < saved.clock || !["west", "east", "spectator"].includes(viewer)) throw new RangeError("Invalid visit");
  if (action && action.kind !== "lower" && action.kind !== "leave") throw new RangeError("Invalid tourney action");
  const state = structuredClone(saved);
  state.clock = now;
  const elapsed = now - state.start;
  if (state.status === "riding" && elapsed >= TOURNAMENT.contactMs) {
    state.result = {
      at: state.start + TOURNAMENT.contactMs,
      points: { west: Number(onMark(state.cues.west)), east: Number(onMark(state.cues.east)) },
    };
    state.status = "recovery";
  }
  if (state.status === "recovery" && elapsed >= TOURNAMENT.finishMs) state.status = "finished";
  function result(refusal: "CLOSED" | "SPECTATOR" | "ALREADY_LOWERED" | null) {
    return { state, refusal };
  }
  if (!action) return result(null);
  if (action.kind === "leave") {
    state.present[viewer] = false;
    if (viewer !== "spectator" && state.status === "riding") state.status = "cancelled";
    return result(null);
  }
  if (state.status !== "riding" || !state.present[viewer]) return result("CLOSED");
  if (viewer === "spectator") return result("SPECTATOR");
  if (state.cues[viewer] !== null) return result("ALREADY_LOWERED");
  state.cues[viewer] = elapsed;
  return result(null);
}

/** The timed run is symmetric. Riders stop in the run-out and the safety
 * catch lifts the practice lance clear immediately after contact. */
export function tourneyPose(state: Pass, at: number) {
  time(at);
  if (at < state.start || at > state.clock || state.status === "cancelled") throw new RangeError("No recorded pass");
  const spec = TOURNAMENT;
  const elapsed = Math.min(spec.finishMs, at - state.start);
  const approach = Math.min(1, elapsed / spec.contactMs);
  const recovery = Math.max(0, (elapsed - spec.contactMs) / (spec.finishMs - spec.contactMs));
  const position = -spec.startX * (1 - approach) + spec.endX * (1 - (1 - recovery) ** 2);
  function rider(side: Rider) {
    const sign = side === "west" ? 1 : -1;
    const x = position === 0 ? 0 : position * sign, z = spec.lane * sign;
    const cue = state.cues[side];
    const raised = cue === null || elapsed < cue || elapsed > spec.contactMs;
    const reach = raised ? 0 : spec.lanceLength;
    const height = raised ? spec.gripHeight + spec.lanceLength
      : onMark(cue) ? spec.targetHeight : spec.targetHeight + 0.5;
    const extent = Math.sqrt(Math.max(0, reach ** 2 - (height - spec.gripHeight) ** 2));
    return {
      x, z, rein: { x: x + 0.65 * sign, z, y: 1.45 },
      lance: { x, z: z - extent * sign, y: height, raised },
    };
  }
  return { west: rider("west"), east: rider("east") };
}

export function tourneyView(state: Pass, viewer: Viewer) {
  const present = state.present[viewer];
  return {
    present, status: state.status, result: structuredClone(state.result),
    pose: present && state.status !== "cancelled" ? tourneyPose(state, state.clock) : null,
  };
}

/** Three authored decisions for the book, all run through the same referee.
 * The spectator follows the center choice. No controls can invent a point. */
function pennantLesson() {
  const marks = [1000, 2000, 3000];
  const outcomes = marks.map(mark => {
    let state = openTourney(0);
    for (const at of [...new Set([mark, marks[1]])].sort((a, b) => a - b)) {
      if (at === mark) state = visitTourney(state, "west", at, { kind: "lower" }).state;
      if (at === marks[1]) state = visitTourney(state, "east", at, { kind: "lower" }).state;
    }
    const finished = visitTourney(state, "spectator", TOURNAMENT.finishMs).state;
    return finished.result!.points;
  });
  return { version: 1, marks, outcomes, contactMs: TOURNAMENT.contactMs, finishMs: TOURNAMENT.finishMs };
}
export const PENNANT_MEMORY = pennantLesson();
