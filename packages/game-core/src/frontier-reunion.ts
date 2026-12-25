/**
 * Offline first reunion. One trusted ledger represents one commander at one
 * matched atlas crossing. The two views submit events in the supplied order.
 * No identities, authority tokens, network, concurrent writers or persistence.
 */
import { planFrontierTravel } from "./frontier-travel.ts";

type Bank = { regionId: string; x: number; y: number };
type Receipt = {
  attempt: number;
  crossingId: string;
  from: string;
  to: string;
  confirmedMs: number;
  expiresMs: number;
  outcome: "pending" | "attached" | "expired";
  resolvedMs: number | null;
};

export type FrontierReunion = {
  version: 1;
  crossingId: string;
  banks: [Bank, Bank];
  clockMs: number;
  timeoutMs: number;
  receipts: Receipt[];
};

// An attempt number is a ledger-local sequence, never a credential. Availability
// is an observation supplied by the rehearsal when processing the event.
type Visit = { regionId: string } & (
  | { kind: "rejoin" }
  | { kind: "confirm"; attempt: number; crossingId: string; destinationId: string; available: boolean }
  | { kind: "attach"; attempt: number; crossingId: string; available: boolean }
);
type Refusal = "WRONG_CROSSING" | "NOT_OWNER" | "ATTEMPT_CONFLICT" | "OUT_OF_SEQUENCE"
  | "ALREADY_PENDING" | "UNAVAILABLE" | "WRONG_BANK" | "REHEARSAL_FULL";

export const MAX_REUNION_ATTEMPTS = 8;

/** Start at the exit. Use the existing reciprocal road checks and local tiles.
 * The march clock only sets the fixture's start time. It cannot move the owner. */
export function createFrontierReunion(
  approach: Parameters<typeof planFrontierTravel>[0], timeoutMs: number,
): FrontierReunion {
  if (!Array.isArray(approach.directions) || approach.directions.length !== 1) throw new RangeError("Choose one crossing");
  if (!Number.isSafeInteger(timeoutMs) || timeoutMs <= 0) throw new RangeError("Invalid handoff timeout");
  const seam = planFrontierTravel(approach).legs[1];
  if (!seam.crossing) throw new Error("Missing atlas crossing");
  const { from, to } = seam;
  return {
    version: 1, crossingId: seam.crossing.id, clockMs: seam.startsMs, timeoutMs,
    banks: [
      { regionId: from.regionId, x: from.x, y: from.y },
      { regionId: to.regionId, x: to.x, y: to.y },
    ],
    receipts: [],
  };
}

/**
 * Save the returned ledger even after a refusal. A deadline can have passed.
 * Both ends rejoin by consulting this same record. Neither a rejoin nor the
 * replay of a historical receipt grants ownership to the requesting region.
 */
export function visitFrontierReunion(saved: FrontierReunion, visit: Visit, nowMs: number) {
  if (saved.version !== 1 || saved.receipts.length > MAX_REUNION_ATTEMPTS) throw new RangeError("Invalid reunion");
  if (!Number.isSafeInteger(nowMs) || nowMs < saved.clockMs) throw new RangeError("Invalid reunion clock");
  const [a, b] = saved.banks;
  const other = visit.regionId === a.regionId ? b : visit.regionId === b.regionId ? a : null;
  if (!other) throw new RangeError("Unknown reunion region");

  const ledger = structuredClone(saved);
  ledger.clockMs = nowMs;
  const { receipts, crossingId } = ledger;
  const last = receipts.at(-1);
  if (last?.outcome === "pending" && nowMs >= last.expiresMs) {
    last.outcome = "expired";
    last.resolvedMs = last.expiresMs;
  }

  // A pending or expired crossing stays on its recorded source bank. Derive
  // the owner once from the latest receipt, never from two presence flags.
  function owner() {
    const current = receipts.at(-1);
    if (!current) return a;
    const region = current.outcome === "attached" ? current.to : current.from;
    return region === a.regionId ? a : b;
  }

  function result(receipt: Receipt | null, refusal: Refusal | null = null) {
    const bank = owner();
    return {
      ledger, refusal, receipt: receipt && { ...receipt },
      ownerRegionId: bank.regionId,
      commander: visit.regionId === bank.regionId ? { ...bank } : null,
    };
  }

  if (visit.kind === "rejoin") return result(last ?? null);
  if (visit.crossingId !== crossingId) return result(null, "WRONG_CROSSING");
  if (!Number.isSafeInteger(visit.attempt) || visit.attempt < 1) return result(null, "OUT_OF_SEQUENCE");
  const existing = receipts[visit.attempt - 1];
  if (visit.kind === "attach") {
    if (!existing) return result(null, "OUT_OF_SEQUENCE");
    if (visit.regionId !== existing.to) return result(null, "WRONG_BANK");
    if (existing.outcome !== "pending") return result(existing);
    if (visit.available !== true) return result(existing, "UNAVAILABLE");
    existing.outcome = "attached";
    existing.resolvedMs = nowMs;
    return result(existing);
  }

  if (visit.kind !== "confirm" || visit.destinationId !== other.regionId) {
    return result(null, "WRONG_CROSSING");
  }
  if (existing) return existing.from === visit.regionId ? result(existing) : result(null, "ATTEMPT_CONFLICT");
  if (visit.attempt !== receipts.length + 1) return result(null, "OUT_OF_SEQUENCE");
  if (last?.outcome === "pending") return result(last, "ALREADY_PENDING");
  if (visit.regionId !== owner().regionId) return result(null, "NOT_OWNER");
  if (receipts.length === MAX_REUNION_ATTEMPTS) return result(null, "REHEARSAL_FULL");
  if (visit.available !== true) return result(null, "UNAVAILABLE");

  const expiresMs = nowMs + ledger.timeoutMs;
  if (!Number.isSafeInteger(expiresMs)) throw new RangeError("Invalid handoff deadline");
  const receipt: Receipt = {
    attempt: visit.attempt, crossingId, from: visit.regionId, to: other.regionId,
    confirmedMs: nowMs, expiresMs, outcome: "pending", resolvedMs: null,
  };
  receipts.push(receipt);
  return result(receipt);
}
