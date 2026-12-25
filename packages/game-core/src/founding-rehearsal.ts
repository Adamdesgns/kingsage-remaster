/**
 * D-08 offline rehearsal. All numbers, site rules and region budgets are
 * proposals. No account writes, Roblox endpoints, transfers or shield enforcement.
 * Each batch models a server's chosen serial order for simultaneous joins.
 */
import {
  WORLD_SIZE, assertCoordinate, emptyArmy, initialTroopLevels,
  type BuildingLevels, type PlayerId, type WorldState,
} from "./contracts.ts";
import { armyPopulation, populationCapacity, storageCapacity } from "./economy.ts";
import { generateFrontierRegion } from "./frontier.ts";
import { distanceBetween, isValidArmy } from "./warfare.ts";

/** A fresh copy of the September opening proposal. No fixture or AI inventory is inherited. */
export function proposedOpeningStarter() {
  const buildings: BuildingLevels = {
    hq: 1, timber: 1, quarry: 1, iron: 1, farm: 1, warehouse: 1, barracks: 1, wall: 1,
    smithy: 0, stable: 0, workshop: 0, academy: 0, market: 0,
  };
  const army = { ...emptyArmy(), spear: 12, archer: 8, lightCavalry: 4 };
  const resources = { wood: 1_100, stone: 1_000, iron: 800 };
  const unclaimed = { wood: 100, stone: 0, iron: 0 };
  if (!isValidArmy(army) || armyPopulation(army) > populationCapacity(buildings.farm)) {
    throw new RangeError("The proposed guard does not fit the founding farm");
  }
  for (const kind of ["wood", "stone", "iron"] as const) {
    if (resources[kind] + unclaimed[kind] > storageCapacity(buildings.warehouse)) {
      throw new RangeError("The proposed opening budget exceeds storage");
    }
  }
  return {
    template: "opening-v1" as const, buildings, resources, unclaimed, army,
    horses: 0, troopLevels: initialTroopLevels(),
    shield: { active: true }, tutorial: { step: "arrival", milestones: [] as string[] },
  };
}

type Tile = { x: number; y: number };
export type TrialRegion = Tile & {
  /** Proposed rendering budget for new cities, independent of the human cap. */
  slots: number;
  settlements?: readonly Tile[]; // Additional protected NPC centers in this region.
  blocked?: readonly Tile[]; // Impassable or reserved local tiles.
};
type Site = Tile & { regionId: string; arrival: Tile; crossingId: string };
type Home = { playerId: PlayerId; kingdomId: string; capitalVillageId: string | null };
type Receipt = {
  id: string; worldId: string; playerId: PlayerId; kingdomId: string; capitalVillageId: string;
  acceptedAtMs: number; site: Site; starter: ReturnType<typeof proposedOpeningStarter>;
};
type Rehearsal = {
  worldId: string; active: boolean; humanCap: number;
  existing: readonly Home[];
  regions: readonly { id: string; slots: number; sites: readonly Site[] }[];
  receipts: readonly Receipt[];
};
type Result =
  | { kind: "existing"; home: Home }
  | { kind: "founded" | "resumed"; receipt: Receipt }
  | { kind: "refused"; reason: "ADMISSION_CLOSED" | "WORLD_FULL" | "REGIONS_FULL" | "NO_LEGAL_PLOT" };

const SPACING = 8;
const INSET = SPACING / 2;

function globalTile(region: Tile, tile: Tile): Tile {
  assertCoordinate(tile.x, tile.y);
  return { x: region.x * WORLD_SIZE + tile.x, y: region.y * WORLD_SIZE + tile.y };
}

function distanceToSegment(point: Tile, a: Tile, b: Tile) {
  const dx = b.x - a.x, dy = b.y - a.y;
  const t = ((point.x - a.x) * dx + (point.y - a.y) * dy) / (dx * dx + dy * dy);
  const along = Math.max(0, Math.min(1, t));
  return distanceBetween(point, { x: a.x + along * dx, y: a.y + along * dy });
}

/**
 * Sample both verges of the seeded junction roads in compass order. A
 * four-tile spur and two-tile keep clearance fit inside the eight-tile
 * spacing, including rounding. Test geometry only, no terrain/navmesh proof.
 */
function planRegion(seed: string, region: TrialRegion, occupied: readonly Tile[]) {
  const { id, junction, crossings } = generateFrontierRegion(seed, region.x, region.y);
  const blocked = region.blocked ?? [];
  for (const tile of blocked) assertCoordinate(tile.x, tile.y);
  const roads = Object.values(crossings).filter((road) => road !== null);
  const sites: Site[] = [];
  for (const road of roads) {
    if (sites.length === region.slots) break;
    if (blocked.some((tile) => distanceToSegment(tile, junction, road.exit) < 1)) continue;
    if (occupied.some((town) => distanceToSegment(town, globalTile(region, junction), globalTile(region, road.exit)) < 2)) continue;
    const length = distanceBetween(junction, road.exit);
    const dx = (road.exit.x - junction.x) / length, dy = (road.exit.y - junction.y) / length;
    for (let step = INSET; step < length && sites.length < region.slots; step++) {
      const x = junction.x + dx * step, y = junction.y + dy * step;
      const arrival = { x: Math.round(x), y: Math.round(y) };
      for (const side of [-INSET, INSET]) {
        if (sites.length === region.slots) break;
        const tile = { x: Math.round(x - side * dy), y: Math.round(y + side * dx) };
        if (Math.min(tile.x, tile.y, WORLD_SIZE - 1 - tile.x, WORLD_SIZE - 1 - tile.y) < INSET) continue;
        if (roads.some((other) => distanceToSegment(tile, junction, other.exit) < 2)) continue;
        if (blocked.some((b) => distanceToSegment(b, tile, arrival) < 1 || distanceBetween(tile, b) < 2)) continue;
        const global = globalTile(region, tile);
        if (occupied.some((town) => distanceBetween(town, global) < SPACING)) continue;
        if (sites.some((site) => distanceBetween(site, tile) < SPACING)) continue;
        sites.push({ ...tile, regionId: id, arrival, crossingId: road.id });
      }
    }
  }
  return { id, slots: region.slots, sites };
}

/**
 * Keep the entire authored origin intact. Only the supplied regions can
 * accept founders. The caller sets their priority, never a joining player.
 * Existing human mappings consume the proposed budget, including a ruler
 * with no surviving capital. Losing a city must not reissue the starter.
 */
export function stageFoundingRehearsal(world: WorldState, regions: readonly TrialRegion[], humanCap = 32): Rehearsal {
  if (!Number.isSafeInteger(humanCap) || humanCap < 0) throw new RangeError("Invalid founding budget");
  const existing = world.kingdoms.flatMap((k) => {
    if (!k.controllerPlayerId) return [];
    const capital = world.villages.find((v) => v.id === k.capitalVillageId && v.kingdomId === k.id);
    return [{ playerId: k.controllerPlayerId, kingdomId: k.id, capitalVillageId: k.alive && capital ? capital.id : null }];
  });
  const occupied: Tile[] = world.villages.map(({ x, y }) => ({ x, y }));
  const ids = new Set([generateFrontierRegion(world.seed, 0, 0).id]);
  for (const region of regions) {
    const { id } = generateFrontierRegion(world.seed, region.x, region.y);
    if (ids.has(id)) throw new RangeError("Reserved or repeated founding region");
    if (!Number.isSafeInteger(region.slots) || region.slots < 0) throw new RangeError("Invalid region budget");
    ids.add(id);
    for (const village of region.settlements ?? []) occupied.push(globalTile(region, village));
  }
  return {
    worldId: world.id, active: world.status === "active", humanCap, existing,
    regions: regions.map((region) => planRegion(world.seed, region, occupied)), receipts: [],
  };
}

function nextSite(state: Rehearsal, receipts: readonly Receipt[]): Site | Result {
  if (!state.active) return { kind: "refused", reason: "ADMISSION_CLOSED" };
  if (state.existing.length + receipts.length >= state.humanCap) return { kind: "refused", reason: "WORLD_FULL" };
  let hasSlot = false;
  for (const region of state.regions) {
    const taken = receipts.filter((r) => r.site.regionId === region.id).length;
    if (taken >= region.slots) continue;
    hasSlot = true;
    if (region.sites[taken]) return region.sites[taken];
  }
  return { kind: "refused", reason: hasSlot ? "NO_LEGAL_PLOT" : "REGIONS_FULL" };
}

/**
 * Opaque IDs stand in for already-authenticated identities. Use the returned
 * state for the next batch. A discarded batch leaves the input unchanged.
 * This models serialization, it does not exercise database contention.
 */
export function rehearseAdmissions(state: Rehearsal, players: readonly PlayerId[], acceptedAtMs: number) {
  if (!Number.isSafeInteger(acceptedAtMs) || acceptedAtMs < 0) throw new RangeError("Invalid acceptance time");
  const receipts = [...state.receipts];
  const results = players.map((playerId): Result => {
    if (typeof playerId !== "string" || !playerId.trim()) throw new RangeError("Missing trial identity");
    const home = state.existing.find((h) => h.playerId === playerId);
    if (home) return { kind: "existing", home };
    const previous = receipts.find((r) => r.playerId === playerId);
    if (previous) return { kind: "resumed", receipt: previous };
    const site = nextSite(state, receipts);
    if ("kind" in site) return site;
    const key = `${state.worldId}:${site.regionId}:${site.x}:${site.y}`;
    const receipt = {
      id: `founding:${key}`, worldId: state.worldId, playerId, acceptedAtMs,
      kingdomId: `realm:${key}`, capitalVillageId: `capital:${key}`, site, starter: proposedOpeningStarter(),
    };
    receipts.push(receipt);
    return { kind: "founded", receipt };
  });
  return { state: { ...state, receipts }, results: structuredClone(results) };
}
