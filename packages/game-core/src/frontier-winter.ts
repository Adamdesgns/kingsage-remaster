/** Offline memory only. A forecast changes new quotes, never a saved march. */
import { emptyArmy } from "./contracts.ts";
import { planFrontierTravel, type FrontierJourney } from "./frontier-travel.ts";

const roads = { west: ["W", "S", "S", "E"], center: ["S", "S"], east: ["E", "S", "S", "W"] } as const;
type Road = keyof typeof roads;
type Forecast = { rainMs: number; clearsMs: number };
const stonesId = "v1:2:2:S";
const delayMs = 180_000;
const deadlineMs = 280_000;
const rainMs = 20_000;

/** Check the forecast at entry to these particular stones. Rain starting at
 * entry counts, rain clearing at entry does not. The crossing stays open. */
export function quoteWinterRoad(road: Road, departedMs: number, forecast?: Forecast): FrontierJourney {
  if (typeof road !== "string" || !Object.hasOwn(roads, road)) throw new RangeError("Unknown winter road");
  const journey = planFrontierTravel({
    seed: "gate-b-emberfall", origin: { x: 2, y: 2 }, directions: roads[road],
    army: { ...emptyArmy(), axe: 12 }, route: "road", departedMs,
  });
  if (!forecast) return journey;
  const { rainMs, clearsMs } = forecast;
  if (!Number.isSafeInteger(rainMs) || !Number.isSafeInteger(clearsMs) || rainMs < 0 || clearsMs <= rainMs) {
    throw new RangeError("Invalid flood window");
  }
  const at = journey.legs.findIndex((leg) => leg.crossing?.id === stonesId);
  if (at < 0 || journey.legs[at].startsMs < rainMs || journey.legs[at].startsMs >= clearsMs) return journey;
  const arrivesMs = journey.arrivesMs + delayMs;
  if (!Number.isSafeInteger(arrivesMs)) throw new RangeError("Invalid winter arrival");
  // The rider waits on the near bank. Once released, every remaining leg
  // keeps its original pace and the crossing still occurs exactly once.
  const { from, startsMs } = journey.legs[at];
  return {
    ...journey, arrivesMs,
    legs: [
      ...journey.legs.slice(0, at),
      { from, to: from, distance: 0, crossing: null, startsMs, endsMs: startsMs + delayMs },
      ...journey.legs.slice(at).map((leg) => ({
        ...leg, startsMs: leg.startsMs + delayMs, endsMs: leg.endsMs + delayMs,
      })),
    ],
  };
}

// The forecast in Merlin's scene covers the rest of its 280-second challenge.
function remember(road: Road) {
  return Object.freeze({
    dryMs: quoteWinterRoad(road, 0).arrivesMs,
    wetMs: quoteWinterRoad(road, 0, { rainMs, clearsMs: deadlineMs }).arrivesMs,
  });
}

export const WINTER_MEMORY = Object.freeze({
  version: 1, deadlineMs, rainMs, delayMs,
  routes: Object.freeze({ west: remember("west"), center: remember("center"), east: remember("east") }),
});
