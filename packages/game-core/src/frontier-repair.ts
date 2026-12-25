/**
 * First history, offline. One trusted serial ledger, two test bundles from
 * distinct roles. The plaque is a public overlay on the original atlas.
 * No accounts, free text, payments, rewards or changes to existing journeys.
 */
import { WINTER_MEMORY, quoteWinterRoad, type WinterDirection } from "./frontier-winter.ts";

const stones = quoteWinterRoad("center", 0).legs[1].crossing;
if (stones?.kind !== "stepping-stones") throw new Error("The Ring Fort stepping stones are missing");
const crossingId = stones.id;
export const repairNames = { ferryman: "Rhys", captain: "Elin", scout: "Toma", scholar: "Merlin" } as const;
type Role = keyof typeof repairNames;
const roles = Object.keys(repairNames) as Role[];
type Offer = { role: Role; order: number; expiresMs: number };
type Receipt = Offer & { crossingId: string; acceptedMs: number; bundles: 1 };
type Listing = { visible: boolean; revision: number };

export type FrontierRepair = {
  version: 1;
  crossingId: string;
  openedMs: number;
  clockMs: number;
  completedMs: number | null;
  stock: Record<Role, number>;
  receipts: Partial<Record<Role, Receipt>>;
  listings: Partial<Record<Role, Listing>>;
};

export function createFrontierRepair(openedMs: number): FrontierRepair {
  if (!Number.isSafeInteger(openedMs) || openedMs < 0 || !Number.isFinite(new Date(openedMs).getTime())) {
    throw new RangeError("Invalid repair date");
  }
  return {
    version: 1, crossingId, openedMs, clockMs: openedMs, completedMs: null,
    stock: { ferryman: 2, captain: 1, scout: 1, scholar: 0 }, receipts: {}, listings: {},
  };
}

/** Expiry rejects a fresh offer. An accepted offer still has a receipt after
 * expiry or completion. The same order number is independent for each role. */
export function contributeToRepair(saved: FrontierRepair, offer: Offer, nowMs: number) {
  if (saved.version !== 1 || saved.crossingId !== crossingId || !Number.isSafeInteger(nowMs) ||
      nowMs < saved.clockMs || !Number.isFinite(new Date(nowMs).getTime())) {
    throw new RangeError("Invalid repair ledger or clock");
  }
  const { role, order, expiresMs } = offer;
  if (!roles.includes(role) || !Number.isSafeInteger(order) || order < 1 || !Number.isSafeInteger(expiresMs)) {
    throw new RangeError("Invalid repair offer");
  }
  const ledger = structuredClone(saved);
  ledger.clockMs = nowMs;
  function refuse(refusal: "ALREADY_GAVE" | "COMPLETE" | "EXPIRED" | "NO_STOCK") {
    return { ledger, receipt: null, refusal };
  }
  const prior = ledger.receipts[role];
  if (prior) {
    if (prior.order !== order || prior.expiresMs !== expiresMs) return refuse("ALREADY_GAVE");
    return { ledger, receipt: { ...prior }, refusal: null };
  }
  if (ledger.completedMs !== null) return refuse("COMPLETE");
  if (nowMs >= expiresMs) return refuse("EXPIRED");
  if (ledger.stock[role] < 1) return refuse("NO_STOCK");
  const receipt: Receipt = { role, order, expiresMs, crossingId, acceptedMs: nowMs, bundles: 1 };
  ledger.stock[role] -= receipt.bundles;
  ledger.receipts[role] = receipt;
  if (Object.keys(ledger.receipts).length === 2) ledger.completedMs = nowMs;
  return { ledger, receipt: { ...receipt }, refusal: null };
}

/** A delayed opt-in cannot undo a later withdrawal. Neither edits history. */
export function setRepairListing(saved: FrontierRepair, role: Role, visible: boolean, revision: number) {
  if (!roles.includes(role) || !saved.receipts[role] || typeof visible !== "boolean") {
    throw new RangeError("A contributor must choose a listing");
  }
  if (revision !== (saved.listings[role]?.revision ?? 0)) throw new RangeError("Stale listing revision");
  const ledger = structuredClone(saved);
  ledger.listings[role] = { visible, revision: revision + 1 };
  return ledger;
}

export function readFrontierRepair(ledger: FrontierRepair, viewer?: Role) {
  const { completedMs, receipts, listings } = ledger;
  const plaque = completedMs === null ? null : {
    year: new Date(completedMs).getUTCFullYear(),
    names: roles.filter((role) => receipts[role] && listings[role]?.visible).map((role) => repairNames[role]),
  };
  const publicView = { crossingId: ledger.crossingId, structure: plaque ? "bridge" : "stepping-stones", plaque };
  if (!viewer || !roles.includes(viewer)) return publicView;
  const receipt = receipts[viewer];
  return {
    ...publicView, stock: ledger.stock[viewer], receipt: receipt ? { ...receipt } : null,
    listing: { ...(listings[viewer] ?? { visible: false, revision: 0 }) },
  };
}

/** A completed bridge removes only this storm's wait on the center road.
 * Once the water falls, the original and repaired routes take equal time. */
export function quoteRepairRoad(
  ledger: FrontierRepair, road: Parameters<typeof quoteWinterRoad>[0], departedMs: number, direction: WinterDirection = "south",
) {
  if (departedMs < ledger.clockMs) throw new RangeError("Cannot backdate a new quote");
  const repaired = ledger.completedMs !== null && ledger.crossingId === crossingId && road === "center";
  return quoteWinterRoad(road, departedMs, repaired ? undefined : {
    rainMs: ledger.openedMs + WINTER_MEMORY.rainMs,
    clearsMs: ledger.openedMs + WINTER_MEMORY.deadlineMs,
  }, direction);
}

/** The Lake's Debt. Hold the departure fixed across two possible histories.
 * The bridge's crossing time gives the instant the rider first reaches the
 * bank, even when the other history keeps them waiting there. */
function rememberLake() {
  const clearsMs = WINTER_MEMORY.deadlineMs;
  const rhys = contributeToRepair(createFrontierRepair(0), { role: "ferryman", order: 1, expiresMs: clearsMs }, 0);
  const elin = contributeToRepair(rhys.ledger, { role: "captain", order: 1, expiresMs: clearsMs }, 15_000);
  if (!rhys.receipt || !elin.receipt || elin.ledger.completedMs === null) throw new Error("Missing bridge repair");

  function departure(departureMs: number) {
    function rider(direction: WinterDirection) {
      const before = quoteRepairRoad(rhys.ledger, "center", departureMs, direction);
      const after = quoteRepairRoad(elin.ledger, "center", departureMs, direction);
      const crossing = after.legs.find((leg) => leg.crossing?.id === crossingId);
      if (!crossing) throw new Error("Missing Ring Fort crossing");
      return Object.freeze({
        bankMs: crossing.startsMs - departureMs,
        stonesMs: before.arrivesMs - departureMs,
        bridgeMs: after.arrivesMs - departureMs,
      });
    }
    return Object.freeze({ departureMs, south: rider("south"), north: rider("north") });
  }
  return Object.freeze({
    version: 1, clearsMs, early: departure(elin.ledger.completedMs), late: departure(180_000),
  });
}

export const LAKE_MEMORY = rememberLake();
