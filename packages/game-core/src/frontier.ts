import { WORLD_SIZE } from "./contracts.ts";

/**
 * Offline geographic prototype. IDs are scoped to one world with one immutable
 * seed. Keep v1 reproducible if the generator changes. No date, server ID,
 * discovery order or player data participates in generation.
 */
export const FRONTIER_LIMIT = 1_000_000;
const VERSION = "v1";
const SIZE: 50 = WORLD_SIZE; // Resizing the existing fixture needs an explicit decision about v1.
type Point = { x: number; y: number };
type Direction = "N" | "E" | "S" | "W";
const PASSES = ["roman-causeway", "stepping-stones", "oak-bridge", "ridge-track"] as const;

// These are repeatable traces of the old kingdom. Reserve unique relics and
// named places for authored overlays. Display text can change independently.
const COUNTRY = [
  { terrain: "fen", traces: ["drowned-bell", "reed-chapel", "sunken-milepost"] },
  { terrain: "uplands", traces: ["pendragon-beacon", "cwm-cairn", "ring-fort"] },
  { terrain: "greenwood", traces: ["round-table-carving", "rowan-shrine", "hollow-oak"] },
  { terrain: "riverlands", traces: ["broken-aqueduct", "pilgrim-well", "sword-carving"] },
] as const;

type Crossing = {
  id: string;
  kind: typeof PASSES[number];
  to: Point & { id: string };
  exit: Point;
  entry: Point;
};

export type FrontierRegion = Point & {
  id: string;
  terrain: typeof COUNTRY[number]["terrain"];
  junction: Point & { trace: typeof COUNTRY[number]["traces"][number] };
  crossings: Record<Direction, Crossing | null>;
};

function regionId(x: number, y: number): string {
  return `${VERSION}:${x}:${y}`;
}

// A separate deterministic draw per field. Adding scenery cannot move a road.
function draw(key: string, count: number): number {
  let state = 2166136261;
  for (let i = 0; i < key.length; i++) state = Math.imul(state ^ key.charCodeAt(i), 16777619);
  state = Math.imul(state ^ (state >>> 16), 0x7feb352d);
  state = Math.imul(state ^ (state >>> 15), 0x846ca68b);
  return ((state ^ (state >>> 16)) >>> 0) % count;
}

function inBounds(value: number): boolean {
  return Number.isInteger(value) && Math.abs(value) <= FRONTIER_LIMIT;
}

/**
 * Each junction has a direct road to each non-null exit. The exit and
 * its matching entry occupy adjacent tiles in global coordinates. North is -Y.
 * Coordinates outside the finite atlas have no road. Never wrap the map.
 */
export function generateFrontierRegion(seed: string, x: number, y: number): FrontierRegion {
  if (typeof seed !== "string" || seed.length > 128 || !seed.trim()) throw new RangeError("Invalid frontier seed");
  if (!inBounds(x) || !inBounds(y)) throw new RangeError("Invalid frontier coordinates");
  x = x || 0; // Canonicalize -0 in records as well as IDs.
  y = y || 0;
  const id = regionId(x, y);
  const key = `${seed}|${id}`;
  // Group neighbouring regions into tracts. Floor division keeps tracts west
  // and north of the origin the same width as those to the east and south.
  const tract = regionId(Math.floor(x / 3), Math.floor(y / 3));
  const country = COUNTRY[draw(`${seed}|${tract}:terrain`, COUNTRY.length)];

  function crossing(dx: number, dy: number): Crossing | null {
    const nx = x + dx, ny = y + dy;
    if (!inBounds(nx) || !inBounds(ny)) return null;
    // The western or northern endpoint names the edge from either side.
    const owner = regionId(Math.min(x, nx), Math.min(y, ny));
    const edge = `${owner}:${dx ? "E" : "S"}`;
    const offset = 4 + draw(`${seed}|${edge}:offset`, SIZE - 8);
    const exitBorder = dx < 0 || dy < 0 ? 0 : SIZE - 1;
    const entryBorder = SIZE - 1 - exitBorder;
    return {
      id: edge,
      kind: PASSES[draw(`${seed}|${edge}:kind`, PASSES.length)],
      to: { id: regionId(nx, ny), x: nx, y: ny },
      exit: dx ? { x: exitBorder, y: offset } : { x: offset, y: exitBorder },
      entry: dx ? { x: entryBorder, y: offset } : { x: offset, y: entryBorder },
    };
  }

  return {
    id, x, y, terrain: country.terrain,
    junction: {
      x: 15 + draw(`${key}:east`, SIZE - 30),
      y: 15 + draw(`${key}:south`, SIZE - 30),
      trace: country.traces[draw(`${key}:trace`, country.traces.length)],
    },
    crossings: { N: crossing(0, -1), E: crossing(1, 0), S: crossing(0, 1), W: crossing(-1, 0) },
  };
}

/** Junction to junction, with both local frames explicit at the seam. */
export function previewFrontierRoad(seed: string, x: number, y: number, direction: Direction) {
  const from = generateFrontierRegion(seed, x, y);
  if (typeof direction !== "string" || !Object.hasOwn(from.crossings, direction)) {
    throw new RangeError("Invalid frontier direction");
  }
  const crossing = from.crossings[direction];
  if (!crossing) return null;
  const to = generateFrontierRegion(seed, crossing.to.x, crossing.to.y);
  return {
    id: crossing.id,
    kind: crossing.kind,
    waypoints: [
      { regionId: from.id, ...from.junction },
      { regionId: from.id, ...crossing.exit },
      { regionId: to.id, ...crossing.entry },
      { regionId: to.id, ...to.junction },
    ],
  };
}
