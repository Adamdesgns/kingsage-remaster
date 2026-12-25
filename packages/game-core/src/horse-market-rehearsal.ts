/**
 * One disposable offer on the road to Ring Fort. Fictional keepers, level-one
 * stables, test counters and a single trusted writer. Dispatch, price, cutoff
 * and refund policy are proposals for this exercise only.
 */
import { isDeepStrictEqual } from "node:util";
import { emptyArmy } from "./contracts.ts";
import { planFrontierTravel } from "./frontier-travel.ts";
import { BREEDING_PAIR, accrueHorses, horseCapacity, horsesPerHour } from "./horses.ts";

const level = 1;
const capacity = horseCapacity(level);
const hourMs = 3_600_000;
const birthMs = hourMs / horsesPerHour(level);
type Buyer = "elin" | "toma";
type Keeper = "rowan" | Buyer;
type Stable = { horses: number; tokens: number; bredFromMs: number };
type Quote = {
  version: 1; crossingId: string; horses: number; tokens: number;
  dispatchMs: number; arrivalMs: number; deadlineMs: number;
};
type Bid = { buyer: Buyer; order: number; quote: Quote };
type Sale = {
  accepted: Bid & { acceptedMs: number };
  escrow: { horses: number; tokens: number };
  dispatch: { atMs: number; dueMs: number } | null;
  transfer: { atMs: number; to: Keeper; horses: number } | null;
  settlement: { atMs: number; to: Keeper; tokens: number; outcome: "delivered" | "late" | "full" } | null;
};
export type HorseMarket = {
  version: 1; clockMs: number; quote: Quote; reserve: number; delayMs: number;
  stables: Record<Keeper, Stable>; sale: Sale | null;
};

export function createHorseMarket(openedMs: number, options: {
  protectPair: boolean; quantity?: number; herd?: number; delayMs?: number;
}): HorseMarket {
  const { protectPair, quantity = BREEDING_PAIR, herd = BREEDING_PAIR, delayMs = 0 } = options;
  const dispatchMs = openedMs + 10_000;
  const deadlineMs = openedMs + 60_000;
  if (![openedMs, deadlineMs, quantity, herd, delayMs].every(Number.isSafeInteger) || openedMs < 0
      || delayMs < 0 || quantity < 1 || quantity > capacity || herd < 0 || herd > capacity
      || typeof protectPair !== "boolean") throw new RangeError("Invalid horse market fixture");
  // The escort supplies the pace. Only the separately quoted herd changes hands.
  const trip = planFrontierTravel({
    seed: "gate-b-emberfall", origin: { x: 2, y: 2 }, directions: ["S"], departedMs: dispatchMs,
    route: "road", army: { ...emptyArmy(), lightCavalry: 1 },
  });
  if (!Number.isSafeInteger(trip.arrivesMs + delayMs)) throw new RangeError("Invalid delivery clock");
  const stable = (horses: number, tokens: number) => ({ horses, tokens, bredFromMs: openedMs });
  return {
    version: 1, clockMs: openedMs, reserve: protectPair ? BREEDING_PAIR : 0, delayMs,
    quote: {
      version: 1, crossingId: trip.legs[1].crossing!.id, horses: quantity, tokens: 3 * quantity,
      dispatchMs, arrivalMs: trip.arrivesMs, deadlineMs,
    },
    stables: { rowan: stable(herd, 0), elin: stable(0, 8), toma: stable(0, 8) }, sale: null,
  };
}

// Carry unfinished breeding time through frequent reads. Reserved return
// stalls count against capacity until settlement. Even an empty stable grows.
function grow(state: HorseMarket, nowMs: number) {
  for (const stable of Object.values(state.stables)) {
    const reserved = stable === state.stables.rowan ? state.sale?.escrow.horses ?? 0 : 0;
    const held = stable.horses + reserved;
    const total = accrueHorses({ horses: held, stableLevel: level, hours: (nowMs - stable.bredFromMs) / hourMs });
    stable.bredFromMs = total >= capacity ? nowMs : stable.bredFromMs + (total - held) * birthMs;
    stable.horses = total - reserved;
  }
}

/** Dispatch even if nobody visits. An on-time arrival wins the exact tie,
 * subject to space after breeding. A missed cutoff or full stable releases
 * both reservations immediately. No physical return trip is simulated. */
function settleDue(state: HorseMarket, nowMs: number) {
  const { sale } = state;
  if (!sale || sale.settlement) return;
  const { buyer, quote } = sale.accepted;
  if (nowMs < quote.dispatchMs) return;
  sale.dispatch ??= { atMs: quote.dispatchMs, dueMs: quote.arrivalMs + state.delayMs };
  const atMs = Math.min(sale.dispatch.dueMs, quote.deadlineMs);
  if (nowMs < atMs) return;
  grow(state, atMs);
  const { horses, tokens } = sale.escrow;
  const outcome = sale.dispatch.dueMs > quote.deadlineMs ? "late"
    : state.stables[buyer].horses + horses > capacity ? "full" : "delivered";
  const herdTo = outcome === "delivered" ? buyer : "rowan";
  const payTo = outcome === "delivered" ? "rowan" : buyer;
  state.stables[herdTo].horses += horses;
  state.stables[payTo].tokens += tokens;
  sale.transfer = { atMs, to: herdTo, horses };
  sale.settlement = { atMs, to: payTo, tokens, outcome };
  sale.escrow = { horses: 0, tokens: 0 };
}

function preview({ stables, quote, reserve }: HorseMarket) {
  const home = stables.rowan.horses;
  return {
    home, reserve, available: Math.max(0, home - reserve), quantity: quote.horses, tokens: quote.tokens,
    wouldLeave: home < quote.horses ? null : home - quote.horses,
  };
}

/** A buyer can confirm only the prepared terms. Retrying an accepted bid
 * recovers its original receipt, including after the offer has closed. */
export function advanceHorseMarket(saved: HorseMarket, nowMs: number, bid?: Bid) {
  if (saved.version !== 1 || !Number.isSafeInteger(nowMs) || nowMs < saved.clockMs) throw new RangeError("Invalid market clock");
  const state = structuredClone(saved);
  settleDue(state, nowMs);
  grow(state, nowMs);
  state.clockMs = nowMs;
  function refuse(reason: "INVALID_BID" | "TERMS_CHANGED" | "SOLD" | "CLOSED" | "NO_HORSES" | "PAIR_RESERVED" | "FULL" | "NO_FUNDS") {
    return { state, receipt: null, refusal: reason };
  }
  if (bid === undefined) return { state, receipt: null, refusal: null };
  const { buyer, order } = bid;
  if ((buyer !== "elin" && buyer !== "toma") || !Number.isSafeInteger(order) || order < 1) return refuse("INVALID_BID");
  const { quote, stables, sale } = state;
  if (!isDeepStrictEqual(bid.quote, quote)) return refuse("TERMS_CHANGED");
  if (sale) {
    if (sale.accepted.buyer !== buyer || sale.accepted.order !== order) return refuse("SOLD");
    return { state, receipt: structuredClone(sale.accepted), refusal: null };
  }
  if (nowMs >= quote.dispatchMs) return refuse("CLOSED");
  const { wouldLeave, reserve } = preview(state);
  if (wouldLeave === null) return refuse("NO_HORSES");
  if (wouldLeave < reserve) return refuse("PAIR_RESERVED");
  if (stables[buyer].horses + quote.horses > capacity) return refuse("FULL");
  if (stables[buyer].tokens < quote.tokens) return refuse("NO_FUNDS");
  stables.rowan.horses -= quote.horses;
  stables[buyer].tokens -= quote.tokens;
  const accepted = { buyer, order, quote: { ...quote }, acceptedMs: nowMs };
  state.sale = {
    accepted, escrow: { horses: quote.horses, tokens: quote.tokens },
    dispatch: null, transfer: null, settlement: null,
  };
  return { state, receipt: structuredClone(accepted), refusal: null };
}

/** Only the named participants see the receipts. A competing buyer cannot
 * inspect the winning buyer's stock, the breeder's reserve or the sale. */
export function readHorseMarket(state: HorseMarket, viewer?: Keeper) {
  const { quote, sale } = state;
  const road = { crossingId: quote.crossingId };
  if (viewer !== "rowan" && viewer !== "elin" && viewer !== "toma") return road;
  const { horses, tokens } = state.stables[viewer];
  const open = !sale && state.clockMs < quote.dispatchMs;
  const check = open ? preview(state) : null;
  return {
    ...road, horses, tokens, capacity,
    preview: viewer === "rowan" ? check : null,
    offer: check && check.wouldLeave !== null && check.wouldLeave >= check.reserve ? { ...quote } : null,
    receipts: viewer === "rowan" || viewer === sale?.accepted.buyer ? structuredClone(sale) : null,
  };
}

// A possible Empty Saddle comparison. The two horses are useful immediately
// at home or at Ring Fort. No story choice alters the breeding rate.
function rememberSaddle() {
  const keep = createHorseMarket(0, { protectPair: true });
  const offer = createHorseMarket(0, { protectPair: false });
  const { quote } = offer;
  const sent = advanceHorseMarket(offer, 0, { buyer: "elin", order: 1, quote }).state;
  const counts = (state: HorseMarket) => {
    const { stables } = advanceHorseMarket(state, quote.arrivalMs).state;
    return Object.freeze({ home: stables.rowan.horses, ally: stables.elin.horses });
  };
  return Object.freeze({
    version: 1, dispatchMs: quote.dispatchMs, arrivalMs: quote.arrivalMs, deadlineMs: quote.deadlineMs,
    firstHorseMs: birthMs, pairMs: birthMs * BREEDING_PAIR, keep: counts(keep), sell: counts(sent),
  });
}

export const EMPTY_SADDLE_MEMORY = rememberSaddle();
