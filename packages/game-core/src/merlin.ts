import { emptyArmy, type AttackRoute } from "./contracts.ts";
import { attackSchedule, distanceBetween } from "./warfare.ts";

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
