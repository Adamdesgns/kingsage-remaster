import { applyRealmOfPower, countSurvivesEscort, REALM_OF_POWER_ON_CAPTURE, realmOfPowerRegen } from "./combat.ts";
import { emptyArmy, type AttackRoute } from "./contracts.ts";
import { attackSchedule, distanceBetween, recallSchedule, watchWindow } from "./warfare.ts";

// Arthur's march from the old gate to Saltmarsh. Keep the historical map
// fixed even if the current capital moves or the Freehold changes hands.
const distance = distanceBetween({ x: 19, y: 33 }, { x: 18, y: 44 });
const escort = { ...emptyArmy(), axe: 12 };

function remember(route: AttackRoute) {
  const { travelMs, sightingMs } = attackSchedule(distance, escort, route);
  return Object.freeze({ arrivalMs: travelMs, spottedMs: sightingMs });
}

// Both schedule times and the ferry deadline run from departure. The
// watch starts raising its chain at first sight. These two challenges
// belong only to the memory and do not affect real attacks.
export const MERLIN_MEMORY = Object.freeze({
  version: 1,
  ferryMs: 30_000,
  chainMs: 15_000,
  road: remember("road"),
  woods: remember("woods"),
});

// The Last Light. The bell strikes twelve seconds into a historical raid.
// Merlin can walk this memory back two seconds, one bell at a time. Dates are
// relative to this fixed scene. Never project a real watch or a player ID.
const approach = watchWindow(MERLIN_MEMORY.road.arrivalMs);
function beaconMoment(nowMs: number) {
  const remainingMs = approach.earliestMs - nowMs;
  function column(count: number, departedMs: number) {
    const { elapsedMs, homeMs } = recallSchedule(departedMs, nowMs);
    return Object.freeze({ count, returnMs: elapsedMs, marginMs: approach.earliestMs - homeMs });
  }
  const oak = column(7, 1_000);
  const ash = column(12, -3_000);
  const safest = [oak, ash].filter((column) => column.marginMs > 0).sort((a, b) => b.count - a.count)[0];
  return Object.freeze({
    remainingMs, latestMs: approach.latestMs - nowMs, oak, ash,
    best: safest === ash ? "ash" : safest === oak ? "oak" : "none",
  });
}

export const MERLIN_BEACON = Object.freeze({
  version: 1,
  moments: Object.freeze([12_000, 11_000, 10_000].map(beaconMoment)),
});

// The Count's Seal. Two successful field battles with the same surviving
// escort. Change only the time between them. No village or clock is queried.
function sealMemory() {
  const maximum = 1000;
  const guards = { sent: 3, survived: 2 };
  const counts = countSurvivesEscort(guards) ? 2 : 0;
  const first = applyRealmOfPower({ current: maximum, maximum, survivingCounts: counts, seed: "seal:first" });
  function second(minutes: number) {
    const before = realmOfPowerRegen({ current: first.value, maximum, hours: minutes / 60 });
    const claim = applyRealmOfPower({
      current: before, maximum, survivingCounts: counts - first.countConsumed, seed: "seal:second",
    });
    const newHold = claim.value === 0 ? Math.max(1, Math.round(maximum * REALM_OF_POWER_ON_CAPTURE)) : 0;
    return Object.freeze({ minutes, before, remaining: claim.value, newHold });
  }
  return Object.freeze({
    version: 1, maximum, guards: Object.freeze(guards), counts, spent: first.countConsumed,
    first: first.value, quick: second(1), late: second(60),
  });
}

export const MERLIN_SEAL = sealMemory();
