// Offline only. Follow an explicit short itinerary in the generated atlas.
// This has no connection to a live village, transfer, watch report or award.
import { WORLD_SIZE, type Army, type AttackRoute } from "./contracts.ts";
import { generateFrontierRegion, type FrontierRegion } from "./frontier.ts";
import { armyUnitCount, attackSchedule, distanceBetween, isValidArmy } from "./warfare.ts";

export const MAX_FRONTIER_CROSSINGS = 8;
type Direction = keyof FrontierRegion["crossings"];
type Crossing = NonNullable<FrontierRegion["crossings"][Direction]>;
type Point = { x: number; y: number };
type Tile = Point & {
  regionId: string;
  global: Point;
  trace?: FrontierRegion["junction"]["trace"];
};
type Segment = {
  from: Tile;
  to: Tile;
  distance: number;
  crossing: Pick<Crossing, "id" | "kind"> | null;
};

export type FrontierJourney = {
  version: 1;
  route: AttackRoute;
  departedMs: number;
  arrivesMs: number;
  distance: number;
  legs: Array<Segment & { startsMs: number; endsMs: number }>;
};

const reverse: Record<Direction, Direction> = { N: "S", S: "N", E: "W", W: "E" };

function tile(region: FrontierRegion, point: Point): Tile {
  return {
    ...point,
    regionId: region.id,
    global: { x: region.x * WORLD_SIZE + point.x, y: region.y * WORLD_SIZE + point.y },
  };
}

function samePoint(a: Point, b: Point): boolean {
  return a.x === b.x && a.y === b.y;
}

/** Crossings are one tile long in the atlas, even when local 49 becomes 0. */
export function planFrontierTravel(input: {
  seed: string;
  origin: Point;
  directions: readonly Direction[];
  army: Army;
  route: AttackRoute;
  departedMs: number;
}): FrontierJourney {
  const { seed, origin, directions, army, route, departedMs } = input;
  if (!Array.isArray(directions) || directions.length < 1 || directions.length > MAX_FRONTIER_CROSSINGS) {
    throw new RangeError(`Choose 1 to ${MAX_FRONTIER_CROSSINGS} frontier crossings`);
  }
  if (!origin) throw new RangeError("Invalid frontier coordinates");
  if (!Number.isSafeInteger(departedMs) || departedMs < 0) throw new RangeError("Invalid departure");
  if (route !== "road" && route !== "woods") throw new RangeError("Invalid travel pace");
  const count = army && isValidArmy(army) ? armyUnitCount(army) : 0;
  if (count < 1 || !Number.isSafeInteger(count)) {
    throw new RangeError("Supply a valid escort");
  }

  let here = generateFrontierRegion(seed, origin.x, origin.y);
  const path: Segment[] = [];
  function append(from: Tile, to: Tile, crossing: Segment["crossing"] = null) {
    path.push({ from, to, distance: distanceBetween(from.global, to.global), crossing });
  }
  for (let i = 0; i < directions.length; i++) {
    const direction: Direction = directions[i];
    if (typeof direction !== "string" || !Object.hasOwn(reverse, direction)) throw new RangeError("Invalid frontier direction");
    const crossing = here.crossings[direction];
    if (!crossing) throw new RangeError("The frontier ends before the next crossing");
    const next = generateFrontierRegion(seed, crossing.to.x, crossing.to.y);
    const back = next.crossings[reverse[direction]];
    const exit = tile(here, crossing.exit);
    const entry = tile(next, crossing.entry);
    if (!back || back.id !== crossing.id || back.kind !== crossing.kind ||
        crossing.to.id !== next.id || back.to.id !== here.id ||
        !samePoint(back.exit, crossing.entry) || !samePoint(back.entry, crossing.exit) ||
        distanceBetween(exit.global, entry.global) !== 1) {
      throw new Error("Frontier crossing does not match its neighbor");
    }
    append(tile(here, here.junction), exit);
    append(exit, entry, { id: crossing.id, kind: crossing.kind });
    append(entry, tile(next, next.junction));
    here = next;
  }

  // Sum in a consistent order so reversing a path gives the exact same
  // floating-point length. One march pays the muster time once, never at
  // every border. The two pace options share the same road geometry.
  const distance = path.map((leg) => leg.distance).sort((a, b) => a - b).reduce((sum, length) => sum + length, 0);
  const { travelMs } = attackSchedule(distance, army, route);
  const arrivesMs = departedMs + travelMs;
  if (!Number.isSafeInteger(arrivesMs)) throw new RangeError("Invalid arrival");
  let covered = 0;
  let endsMs = departedMs;
  const legs = path.map((leg, index) => {
    const startsMs = endsMs;
    covered += leg.distance;
    endsMs = index === path.length - 1 ? arrivesMs : departedMs + Math.round(travelMs * covered / distance);
    return { ...leg, startsMs, endsMs };
  });
  return { version: 1, route, distance, departedMs, arrivesMs, legs };
}

/**
 * Read a trusted, saved rehearsal without regenerating terrain, resolving a
 * transfer or replaying ticks. While crossing, the column belongs to the
 * crossing itself. At the exact entry timestamp it is in the next region.
 */
export function sampleFrontierTravel(journey: FrontierJourney, nowMs: number) {
  const { legs, departedMs, arrivesMs } = journey;
  if (!Number.isSafeInteger(nowMs)) throw new RangeError("Invalid clock");
  if (journey.version !== 1 || !Array.isArray(legs) || !legs.length || legs.length > 3 * MAX_FRONTIER_CROSSINGS) {
    throw new RangeError("Invalid frontier itinerary");
  }
  const at = Math.min(arrivesMs, Math.max(departedMs, nowMs));
  let index = 0;
  while (index + 1 < legs.length && at >= legs[index].endsMs) index++;
  const leg = legs[index];
  const along = (at - leg.startsMs) / (leg.endsMs - leg.startsMs);
  const start = leg.from.global;
  const end = leg.to.global;
  return {
    phase: nowMs < departedMs ? "waiting" : nowMs >= arrivesMs ? "arrived" : "travelling",
    legIndex: index,
    fraction: (at - departedMs) / (arrivesMs - departedMs),
    regionId: leg.crossing ? null : leg.from.regionId,
    crossingId: leg.crossing?.id ?? null,
    global: { x: start.x + (end.x - start.x) * along, y: start.y + (end.y - start.y) * along },
  } as const;
}
