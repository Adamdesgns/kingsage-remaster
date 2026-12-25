/** One fictional, chat-free escort exercise. The trusted harness supplies
 * each member's role and clock. A rally alone never commits a force. */
import { isDeepStrictEqual } from "node:util";
import { emptyArmy, type Army } from "./contracts.ts";
import { planFrontierTravel } from "./frontier-travel.ts";
import { addArmies, subtractArmy } from "./warfare.ts";

type Owner = "rowan" | "toma";
const owners = ["rowan", "toma"] as const;
type Member = Owner | "elin";
type Order = {
  owner: Owner; revision: number; destination: string; cutoff: number;
  army: Army; guard: Army; travelMs: number;
  watch?: { stayMs: number; travelHomeMs: number };
};
type Leg = { departedMs: number; arrivesMs: number; arrivedMs: number | null };
type Receipt = Order & Leg & { home?: Leg };
type Status = "open" | "requested" | "rally" | "departed" | "assembled" | "returning" | "home" | "expired" | "cancelled";
type Escort = {
  clock: number; cutoff: number; revision: number; officer: boolean; status: Status; stayMs?: number;
  blocked: Member[]; cities: Record<Owner, Army>; orders: Partial<Record<Owner, Order>>;
  confirmed: Owner[]; receipts: Partial<Record<Owner, Receipt>>;
};
type Action =
  | { kind: "request"; destination: string }
  | { kind: "rally"; revision: number }
  | { kind: "confirm"; order: Order }
  | { kind: "revoke" | "block" | "visit" };
const origin = { x: 2, y: 2 };
function road(army: Army, departedMs: number) {
  return planFrontierTravel({ seed: "gate-b-emberfall", origin, directions: ["S"], army, route: "road", departedMs });
}
const target = road({ ...emptyArmy(), axe: 6 }, 0).legs.at(-1)!.to.regionId;

/** A finite watch is an optional rehearsal. Its duration and the return trip
 * are part of both orders before either owner confirms. */
export function openEscort(clock: number, cutoff: number, stayMs?: number): Escort {
  if (![clock, cutoff].every(Number.isSafeInteger) || clock < 0 || cutoff <= clock) {
    throw new RangeError("Invalid escort window");
  }
  if (stayMs !== undefined && (!Number.isSafeInteger(stayMs) || stayMs <= 0)) {
    throw new RangeError("Invalid watch duration");
  }
  return {
    clock, cutoff, revision: 0, officer: true, status: "open", ...(stayMs === undefined ? {} : { stayMs }), blocked: [],
    cities: { rowan: { ...emptyArmy(), axe: 12 }, toma: { ...emptyArmy(), lightCavalry: 2 } },
    orders: {}, confirmed: [], receipts: {},
  };
}

function member(state: Escort, viewer: string): viewer is Member {
  return (viewer === "elin" || viewer === "rowan" || viewer === "toma") && !state.blocked.includes(viewer);
}

export function readEscort(state: Escort, viewer: string) {
  if (!member(state, viewer)) return null;
  const visible = state.status === "rally" || state.status === "departed" || state.status === "assembled"
    || state.status === "returning" || state.status === "home";
  const owner = viewer !== "elin" ? viewer : null;
  return structuredClone({
    status: state.status, revision: state.revision, cutoff: state.cutoff,
    destination: state.status === "open" ? null : target,
    order: visible && owner ? state.orders[owner] ?? null : null,
    receipt: owner ? state.receipts[owner] ?? null : null,
    confirmed: owner ? state.confirmed.includes(owner) : false,
  });
}

function proposal(state: Escort, owner: Owner): Order {
  const army = owner === "rowan" ? { ...emptyArmy(), axe: 6 } : { ...emptyArmy(), lightCavalry: 1 };
  const guard = subtractArmy(state.cities[owner], army);
  if (!guard) throw new RangeError("Missing escort");
  const travelMs = road(army, 0).arrivesMs;
  if (!Number.isSafeInteger(state.cutoff + travelMs)) throw new RangeError("Invalid arrival");
  const order: Order = { owner, army, guard, travelMs, revision: state.revision, destination: target, cutoff: state.cutoff };
  if (state.stayMs !== undefined) {
    const journey = planFrontierTravel({
      seed: "gate-b-emberfall", origin: { x: 2, y: 3 }, directions: ["N"], army, route: "road", departedMs: 0,
    });
    order.watch = { stayMs: state.stayMs, travelHomeMs: journey.arrivesMs };
  }
  return order;
}

/** Advance the trusted rehearsal even if nobody can see the table. */
export function advanceEscort(saved: Escort, now: number): Escort {
  if (!Number.isSafeInteger(now) || !Number.isSafeInteger(saved.clock) || now < saved.clock) {
    throw new RangeError("Invalid escort clock");
  }
  const state = structuredClone(saved);
  state.clock = now;
  const pending = state.status === "open" || state.status === "requested" || state.status === "rally";
  if (pending && now >= state.cutoff) state.status = "expired";
  if (state.status === "departed") {
    for (const owner of owners) {
      const receipt = state.receipts[owner]!;
      if (now >= receipt.arrivesMs) receipt.arrivedMs = receipt.arrivesMs;
    }
    if (owners.every(owner => state.receipts[owner]!.arrivedMs !== null)) state.status = "assembled";
  }
  if (state.status === "assembled" || state.status === "returning") {
    const home = state.receipts.rowan!.home;
    if (home && now >= home.departedMs) {
      state.status = "returning";
      for (const owner of owners) {
        const receipt = state.receipts[owner]!;
        const leg = receipt.home!;
        if (now >= leg.arrivesMs && leg.arrivedMs === null) {
          state.cities[owner] = addArmies(state.cities[owner], receipt.army);
          leg.arrivedMs = leg.arrivesMs;
        }
      }
      if (owners.every(owner => state.receipts[owner]!.home!.arrivedMs !== null)) state.status = "home";
    }
  }
  return state;
}

export function escortAction(saved: Escort, viewer: string, now: number, action: Action) {
  const state = member(saved, viewer) ? advanceEscort(saved, now) : structuredClone(saved);
  const pending = state.status === "open" || state.status === "requested" || state.status === "rally";
  function result(refusal: "UNAVAILABLE" | "FORBIDDEN" | "UNKNOWN_ROAD" | "CHANGED" | "CLOSED" | null) {
    return { state, refusal };
  }
  if (!member(state, viewer)) return result("UNAVAILABLE");
  if (action.kind === "visit") return result(null);
  if (action.kind === "block" || action.kind === "revoke") {
    if (action.kind === "revoke") {
      if (viewer !== "rowan") return result("FORBIDDEN");
      state.officer = false;
    } else state.blocked.push(viewer);
    if (pending) state.status = "cancelled";
    return result(null);
  }
  if (action.kind === "rally" && (viewer !== "elin" || !state.officer)) return result("FORBIDDEN");
  if (action.kind === "confirm") {
    if (viewer === "elin") return result("UNAVAILABLE");
    if (!state.orders[viewer] || !isDeepStrictEqual(state.orders[viewer], action.order)) return result("CHANGED");
    if (state.receipts[viewer]) return result(null);
  }
  if (!pending) return result("CLOSED");
  if (action.kind === "request") {
    if (viewer !== "rowan" || state.status !== "open") return result("FORBIDDEN");
    if (action.destination !== target) return result("UNKNOWN_ROAD");
    state.status = "requested";
    state.revision++;
  } else if (action.kind === "rally") {
    if (state.status !== "requested" || state.revision !== action.revision) return result("CHANGED");
    state.status = "rally";
    state.revision++;
    for (const owner of owners) state.orders[owner] = proposal(state, owner);
  } else if (action.kind === "confirm" && viewer !== "elin") {
    if (state.status !== "rally") return result("CLOSED");
    if (!owners.every(owner => {
      const order = state.orders[owner]!;
      return state.stayMs === order.watch?.stayMs &&
        isDeepStrictEqual(subtractArmy(state.cities[owner], order.army), order.guard);
    })) {
      state.status = "cancelled";
      return result("CHANGED");
    }
    if (!state.confirmed.includes(viewer)) state.confirmed.push(viewer);
    if (state.confirmed.length === owners.length) {
      state.confirmed = [...owners];
      state.status = "departed";
      const assembledMs = now + Math.max(...owners.map(owner => state.orders[owner]!.travelMs));
      for (const owner of owners) {
        const order = state.orders[owner]!;
        state.cities[owner] = structuredClone(order.guard);
        state.receipts[owner] = {
          ...structuredClone(order), departedMs: now, arrivesMs: now + order.travelMs, arrivedMs: null,
        };
        if (order.watch) {
          const departedMs = assembledMs + order.watch.stayMs;
          const arrivesMs = departedMs + order.watch.travelHomeMs;
          if (!Number.isSafeInteger(arrivesMs)) throw new RangeError("Invalid homeward deadline");
          state.receipts[owner]!.home = { departedMs, arrivesMs, arrivedMs: null };
        }
      }
    }
  } else throw new RangeError("Invalid escort action");
  return result(null);
}
