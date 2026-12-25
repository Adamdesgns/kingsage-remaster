/** One offline council with fixed fictional roles. No shared text or troop
 * commands. The trusted exercise holds the ledger. Readers see only the
 * public bridge and an invitation addressed to their own role. */
import { isDeepStrictEqual } from "node:util";
import { contributeToRepair, createFrontierRepair, readFrontierRepair, repairNames, type FrontierRepair } from "./frontier-repair.ts";

type Role = keyof FrontierRepair["stock"];
type Guest = "ferryman" | "scholar";
type Place = { guest: Guest; accepted: boolean; visible: boolean };
type Table = {
  repair: FrontierRepair; clock: number; until: number; revision: number;
  officer: boolean; blocked: Guest[]; place: Place | null;
};
type Action =
  | { kind: "invite"; guest: Role; revision: number }
  | { kind: "accept"; revision: number }
  | { kind: "display"; visible: boolean; revision: number }
  | { kind: "visit" | "leave" | "block" | "revoke" };

// A timestamp on its own earns no place. Replay the accepted contributions
// in time order against the original crossing and verify the resulting work.
export function startTable(repair: FrontierRepair, until: number): Table {
  if (!Number.isSafeInteger(until) || until <= repair.clockMs || !Number.isSafeInteger(repair.clockMs)) {
    throw new RangeError("Invalid council session");
  }
  let verified = createFrontierRepair(repair.openedMs);
  const receipts = Object.values(repair.receipts).sort((a, b) => a.acceptedMs - b.acceptedMs);
  for (const receipt of receipts) {
    verified = contributeToRepair(verified, receipt, receipt.acceptedMs).ledger;
  }
  if (repair.clockMs < verified.clockMs || repair.version !== verified.version
      || repair.crossingId !== verified.crossingId || repair.completedMs !== verified.completedMs
      || !isDeepStrictEqual(repair.stock, verified.stock) || !isDeepStrictEqual(repair.receipts, verified.receipts)) {
    throw new RangeError("Unverified bridge");
  }
  return { repair: structuredClone(repair), clock: repair.clockMs, until, revision: 0, officer: true, blocked: [], place: null };
}

function guest(role: Role): role is Guest {
  return role === "ferryman" || role === "scholar";
}

export function readTable(state: Table, viewer: Role) {
  const place = state.clock < state.until ? state.place : null;
  const { crossingId, plaque } = readFrontierRepair(state.repair);
  const seat = place?.accepted && plaque ? {
    crossingId, year: plaque.year, name: place.visible ? repairNames[place.guest] : null,
  } : null;
  return {
    seat, invited: !!place && !place.accepted && place.guest === viewer,
    revision: state.revision, open: state.clock < state.until,
  };
}

export function tableAction(saved: Table, viewer: Role, now: number, action: Action) {
  if (!Number.isSafeInteger(now) || now < saved.clock) throw new RangeError("Invalid council clock");
  const state = structuredClone(saved);
  state.clock = now;
  function result(refusal: "STALE" | "FORBIDDEN" | "UNAVAILABLE" | "UNFINISHED" | "INELIGIBLE" | "CLOSED" | null) {
    return { state, refusal };
  }
  if (now >= state.until) {
    state.place = null;
    return result(action.kind === "visit" ? null : "CLOSED");
  }
  if (action.kind === "visit") return result(null);
  if (action.kind === "revoke") {
    if (viewer !== "scholar") return result("FORBIDDEN");
    if (state.officer) {
      state.officer = false;
      if (state.place && !state.place.accepted) state.place = null;
      state.revision++;
    }
    return result(null);
  }
  if (action.kind === "block") {
    if (!guest(viewer)) return result("FORBIDDEN");
    if (!state.blocked.includes(viewer)) {
      state.blocked.push(viewer);
      if (state.place?.guest === viewer) state.place = null;
      state.revision++;
    }
    return result(null);
  }
  if (action.kind === "invite") {
    if (viewer !== "captain" || !state.officer) return result("FORBIDDEN");
    if (action.revision !== state.revision) return result("STALE");
    if (state.repair.completedMs === null) return result("UNFINISHED");
    if (!guest(action.guest) || !state.repair.receipts[action.guest]) return result("INELIGIBLE");
    if (state.blocked.includes(action.guest) || state.place) return result("UNAVAILABLE");
    state.place = { guest: action.guest, accepted: false, visible: false };
  } else {
    if (!guest(viewer) || state.blocked.includes(viewer)) return result("UNAVAILABLE");
    if ("revision" in action && action.revision !== state.revision) return result("STALE");
    if (state.place?.guest !== viewer) return result("UNAVAILABLE");
    if (action.kind === "leave") {
      state.place = null;
    } else if (action.kind === "accept") {
      if (state.place.accepted) return result("UNAVAILABLE");
      state.place.accepted = true;
    } else if (action.kind === "display") {
      if (!state.place.accepted || typeof action.visible !== "boolean") return result("UNAVAILABLE");
      state.place.visible = action.visible;
    } else {
      throw new RangeError("Unknown council action");
    }
  }
  state.revision++;
  return result(null);
}

/** Facts for the private book, obtained from the same rehearsal and its
 * public projection. The book only plays back these fixed alternatives. */
function guestMemory() {
  const first = contributeToRepair(createFrontierRepair(0), { role: "ferryman", order: 1, expiresMs: 5 }, 1).ledger;
  const bridge = contributeToRepair(first, { role: "captain", order: 2, expiresMs: 5 }, 2).ledger;
  const open = startTable(bridge, 10);
  const offer = { kind: "invite", revision: 0, guest: "ferryman" } as const;
  const invite = tableAction(open, "captain", 2, offer);
  const accepted = tableAction(invite.state, "ferryman", 3, { kind: "accept", revision: 1 }).state;
  const named = tableAction(accepted, "ferryman", 4, { kind: "display", visible: true, revision: 2 }).state;
  const withdrawn = tableAction(named, "ferryman", 5, { kind: "display", visible: false, revision: 3 }).state;
  const closed = tableAction(withdrawn, "scout", 10, { kind: "visit" }).state;
  return {
    version: 1, crossing: bridge.crossingId, guest: readTable(named, "scout").seat?.name,
    unfinished: tableAction(startTable(first, 10), "captain", 1, offer).refusal,
    fighter: tableAction(open, "captain", 2, { ...offer, guest: "captain" }).refusal,
    witness: tableAction(open, "captain", 2, { ...offer, guest: "scholar" }).refusal,
    anonymous: readTable(accepted, "scout").seat?.name === null,
    hidden: readTable(withdrawn, "scout").seat?.name === null,
    vacated: readTable(closed, "scout").seat === null,
  };
}

export const GUEST_MEMORY = guestMemory();
