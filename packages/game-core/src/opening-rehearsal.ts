/**
 * Provisional opening-v1 budget and return-session drill (OPEN-05 to 08, 18).
 * Offline only. No persistence, authenticated commands, or tutorial rewards.
 * Passive production is off for the budget audit. Quote the ordinary hourly
 * rates at the current levels, never implement a second accrual engine here.
 * The guide offers immediate starts only, leaving waiting queues to the store.
 */
import type { ResourceStock } from "./contracts.ts";
import {
  armyPopulation, buildingCost, buildingDurationSeconds, buildingRequirementProblem,
  canAfford, populationCapacity, productionPerHour, storageCapacity,
  troopCost, troopRequirementProblem, troopTrainingDurationSeconds,
} from "./economy.ts";
import { proposedOpeningStarter } from "./founding-rehearsal.ts";

const ACTIONS = ["claim", "timber", "militia", "barracks", "spear"] as const;
type Action = typeof ACTIONS[number];
type Order = {
  kind: "order"; item: Exclude<Action, "claim">; queue: "building" | "training";
  cost: ResourceStock; dueAtMs: number;
};
type Outcome =
  | Order
  | { kind: "supply"; wood: number; remaining: number }
  | { kind: "blocked"; reason: "empty" | "warehouseFull" | "completed" | "queueBusy" | "locked"
      | "populationFull" | "insufficientStock" | "intentConflict" };
type Intent = { id: string; action: Action };
type Receipt = Intent & { atMs: number; outcome: Outcome };
type Opening = {
  atMs: number;
  city: ReturnType<typeof proposedOpeningStarter>;
  receipts: Receipt[];
  survey?: { version: number; startedAtMs: number; dueAtMs: number; readAtMs: number | null };
};

function checkClock(atMs: number) {
  if (!Number.isSafeInteger(atMs) || atMs < 0) throw new RangeError("Invalid opening clock");
}

/** Feed in a fresh rehearsal receipt's starter or use the same proposed template. */
export function startOpeningRehearsal(atMs: number, starter = proposedOpeningStarter()): Opening {
  checkClock(atMs);
  return { atMs, city: structuredClone(starter), receipts: [] };
}

function pending(state: Opening) {
  return state.receipts.flatMap(({ id, outcome }) =>
    outcome.kind === "order" && outcome.dueAtMs > state.atMs ? [{ id, ...outcome }] : []);
}

function quote(state: Opening, item: Action): Outcome {
  const { buildings, resources, army, unclaimed } = state.city;
  if (item === "claim") {
    if (unclaimed.wood === 0) return { kind: "blocked", reason: "empty" };
    const wood = Math.min(unclaimed.wood, storageCapacity(buildings.warehouse) - resources.wood);
    if (wood <= 0) return { kind: "blocked", reason: "warehouseFull" };
    return { kind: "supply", wood, remaining: unclaimed.wood - wood };
  }
  // Only the opening objectives are single-use. Subsequent visits can
  // continue to improve the Barracks or train another Squire deliberately.
  if ((item === "timber" && buildings.timber >= 2) || (item === "militia" && army.militia >= 1)) {
    return { kind: "blocked", reason: "completed" };
  }
  const building = item === "timber" || item === "barracks";
  const queue = building ? "building" : "training";
  if (pending(state).some((order) => order.queue === queue)) return { kind: "blocked", reason: "queueBusy" };
  const locked = building ? buildingRequirementProblem(item, buildings) : troopRequirementProblem(item, buildings);
  if (locked) return { kind: "blocked", reason: "locked" };
  if (!building && armyPopulation({ ...army, [item]: army[item] + 1 }) > populationCapacity(buildings.farm)) {
    return { kind: "blocked", reason: "populationFull" };
  }
  const cost = building ? buildingCost(item, buildings[item]) : troopCost(item, 1);
  if (!canAfford(resources, cost)) return { kind: "blocked", reason: "insufficientStock" };
  const duration = building
    ? buildingDurationSeconds(item, buildings[item], buildings.hq)
    : troopTrainingDurationSeconds(item, 1, buildings);
  const dueAtMs = state.atMs + duration * 1000;
  checkClock(dueAtMs);
  return { kind: "order", item, queue, cost, dueAtMs };
}

/** A read advances only previously accepted jobs. A retry returns the original
 * receipt, even if a job has since completed or storage now has more room. */
export function rehearseOpening(previous: Opening, atMs: number, intent?: Intent) {
  // A non-finite time serializes to null. Treating it as zero replays settled jobs.
  checkClock(previous.atMs);
  checkClock(atMs);
  if (atMs < previous.atMs) throw new RangeError("Opening clock cannot go backwards");
  const state = structuredClone(previous);
  const { buildings, army, resources, unclaimed } = state.city;
  for (const { outcome } of state.receipts) {
    if (outcome.kind !== "order" || outcome.dueAtMs <= previous.atMs || outcome.dueAtMs > atMs) continue;
    const item = outcome.item;
    if (item === "timber" || item === "barracks") buildings[item]++;
    else army[item]++;
  }
  state.atMs = atMs;
  if (!intent) return { state, receipt: null };
  const { id, action } = intent;
  if (typeof id !== "string" || !id.trim() || !ACTIONS.includes(action)) throw new RangeError("Invalid opening intent");
  const prior = state.receipts.find((record) => record.id === id);
  if (prior?.action === action) return { state, receipt: structuredClone(prior) };
  const outcome: Outcome = prior ? { kind: "blocked", reason: "intentConflict" } : quote(state, action);
  if (outcome.kind === "supply") {
    resources.wood += outcome.wood;
    unclaimed.wood = outcome.remaining;
  } else if (outcome.kind === "order") {
    for (const kind of ["wood", "stone", "iron"] as const) resources[kind] -= outcome.cost[kind];
  }
  const receipt: Receipt = { id, action, atMs, outcome };
  if (!prior) state.receipts.push(receipt);
  return { state, receipt: structuredClone(receipt) };
}

/** Inspect after a read. This is the budget portion of the board, not a
 * claim that practice, defense, survey or the full tutorial is complete. */
export function openingBudgetBoard(state: Opening) {
  const { buildings, army, unclaimed } = state.city;
  const orders = pending(state);
  const choices = ACTIONS.map((action) => ({ action, quote: quote(state, action) }));
  return {
    pending: orders,
    choices,
    next: choices.find((choice) => choice.quote.kind !== "blocked")?.action ?? null,
    claimedWood: state.receipts.reduce((sum, { outcome }) => sum + (outcome.kind === "supply" ? outcome.wood : 0), 0),
    remainingWood: unclaimed.wood,
    population: armyPopulation(army),
    populationCap: populationCapacity(buildings.farm),
    storageCap: storageCapacity(buildings.warehouse),
    hourly: {
      wood: productionPerHour(buildings.timber),
      stone: productionPerHour(buildings.quarry),
      iron: productionPerHour(buildings.iron),
    },
  };
}

// OPEN-15, private offline exercise. The harness selects one founder's state
// and supplies the clock. The only destination in v1 is a fixed teaching
// landmark at home. No world lookup, scout, troop, reward or target ID.
const SURVEY_MS = 90_000;
export function rehearseSurvey(previous: Opening, atMs: number, action: "start" | "read" | "check" = "check") {
  if (action !== "start" && action !== "read" && action !== "check") throw new RangeError("Unknown survey action");
  if (previous.survey !== undefined) {
    const mission = previous.survey;
    if (!mission || mission.version !== 1) throw new RangeError("Unsupported survey receipt");
    const { startedAtMs, dueAtMs, readAtMs } = mission;
    checkClock(startedAtMs);
    checkClock(dueAtMs);
    if (readAtMs !== null) checkClock(readAtMs);
    if (startedAtMs > previous.atMs || dueAtMs !== startedAtMs + SURVEY_MS ||
        (readAtMs !== null && (readAtMs < dueAtMs || readAtMs > previous.atMs))) {
      throw new RangeError("Inconsistent survey receipt");
    }
  }
  // Advance both ordinary queues before moving the shared opening clock.
  const { state } = rehearseOpening(previous, atMs);
  if (action === "start" && !state.survey) {
    const dueAtMs = atMs + SURVEY_MS;
    checkClock(dueAtMs);
    state.survey = { version: 1, startedAtMs: atMs, dueAtMs, readAtMs: null };
  }
  const mission = state.survey;
  const remainingMs = mission ? Math.max(0, mission.dueAtMs - atMs) : 0;
  if (mission && action === "read" && remainingMs === 0) mission.readAtMs ??= atMs;
  const status = !mission ? "idle" : remainingMs > 0 ? "travelling" : mission.readAtMs === null ? "ready" : "read";
  const view = {
    title: "NPC survey · No combat", landmark: "Old Road milepost", status, remainingMs,
    report: status === "read"
      ? `The carved arrow points home. Toma’s party took ${SURVEY_MS / 1000} seconds. Check your orders in the Great Hall.`
      : null,
  };
  return { state, view };
}
