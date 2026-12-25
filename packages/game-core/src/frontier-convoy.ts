/**
 * Offline first convoy. One serialized ledger, one load, one atlas road.
 * Keepers are fixture labels. Supply counters are rehearsal props with no
 * exchange value. The escort sets the pace only. No live march or inventory.
 */
import { emptyArmy } from "./contracts.ts";
import { planFrontierTravel, sampleFrontierTravel, type FrontierJourney } from "./frontier-travel.ts";

type Depot = { keeper: string; regionId: string; supplies: number };
type Dispatch = { order: number; sender: string; recipient: string };
type Debit = Dispatch & { regionId: string; supplies: number; departedMs: number; arrivesMs: number };
type Credit = Pick<Debit, "order" | "regionId" | "recipient" | "supplies"> & { deliveredMs: number };
export type FrontierConvoy = {
  version: 1;
  clockMs: number;
  source: Depot;
  destination: Depot;
  shipment: { debit: Debit; journey: FrontierJourney; credit: Credit | null } | null;
};

const LOAD = 1;

export function createFrontierConvoy(): FrontierConvoy {
  // Both sides start with stock. A second debit would fit and a replacement
  // instead of a deposit would discard the beacon's existing supplies.
  return {
    version: 1, clockMs: 0, shipment: null,
    source: { keeper: "carving", regionId: "v1:2:2", supplies: 2 },
    destination: { keeper: "beacon", regionId: "v1:2:4", supplies: 1 },
  };
}

/** The single writer settles before reads or retries, even with no views.
 * A load becomes a credit at the saved deadline, never at first observation. */
export function advanceFrontierConvoy(saved: FrontierConvoy, nowMs: number): FrontierConvoy {
  if (saved.version !== 1 || !Number.isSafeInteger(nowMs) || nowMs < saved.clockMs) {
    throw new RangeError("Invalid convoy clock or version");
  }
  const ledger = structuredClone(saved);
  ledger.clockMs = nowMs;
  const { shipment, destination } = ledger;
  if (!shipment || shipment.credit || nowMs < shipment.journey.arrivesMs) return ledger;

  const { order, regionId, recipient, supplies } = shipment.debit;
  if (destination.regionId !== regionId || destination.keeper !== recipient) {
    // This exercise has no ownership-change or refund rules. Reject an
    // inconsistent fixture before publishing any replacement snapshot.
    throw new RangeError("Convoy recipient does not match the recorded destination");
  }
  destination.supplies += supplies;
  shipment.credit = { order, regionId, recipient, supplies, deliveredMs: shipment.journey.arrivesMs };
  return ledger;
}

/** Only the order number and two rehearsed roles are supplied. No caller
 * selects a quantity, route, time estimate or deposit location. */
export function dispatchFrontierConvoy(saved: FrontierConvoy, request: Dispatch, nowMs: number) {
  const ledger = advanceFrontierConvoy(saved, nowMs);
  const { source, destination, shipment } = ledger;
  const { order, sender, recipient } = request;
  function refuse(reason: "INVALID_ORDER" | "WRONG_SENDER" | "WRONG_RECIPIENT" | "ALREADY_SENT" | "NO_STOCK") {
    return { ledger, receipt: null, refusal: reason };
  }
  if (!Number.isSafeInteger(order) || order < 1) return refuse("INVALID_ORDER");
  if (sender !== source.keeper) return refuse("WRONG_SENDER");
  if (recipient !== destination.keeper) return refuse("WRONG_RECIPIENT");
  if (shipment) {
    const { debit } = shipment;
    if (order !== debit.order || sender !== debit.sender || recipient !== debit.recipient) return refuse("ALREADY_SENT");
    return { ledger, receipt: { ...debit }, refusal: null };
  }
  if (source.supplies < LOAD) return refuse("NO_STOCK");
  const journey = planFrontierTravel({
    seed: "gate-b-emberfall", origin: { x: 2, y: 2 }, directions: ["S", "S"],
    army: { ...emptyArmy(), axe: 12 }, route: "road", departedMs: nowMs,
  });
  const regionId = journey.legs.at(-1)!.to.regionId;
  if (journey.legs[0].from.regionId !== source.regionId || regionId !== destination.regionId) {
    throw new RangeError("Convoy road does not connect these depots");
  }
  const debit = { order, sender, recipient, regionId, supplies: LOAD, departedMs: nowMs, arrivesMs: journey.arrivesMs };
  source.supplies -= LOAD;
  ledger.shipment = { debit, journey, credit: null };
  return { ledger, receipt: { ...debit }, refusal: null };
}

/** Project from one already-advanced snapshot. The road and pending load stay
 * private to the sender. Both reports use the same credit, never a new grant. */
export function readFrontierConvoy(ledger: FrontierConvoy, viewer: string) {
  const { source, destination, shipment } = ledger;
  const credit = shipment?.credit;
  const publicReport = credit ? { kind: "supplies-arrived" as const, regionId: credit.regionId } : null;
  if (viewer === source.keeper && (!shipment || viewer === shipment.debit.sender)) {
    return {
      publicReport, stock: source.supplies,
      dispatch: shipment ? { ...shipment.debit } : null,
      progress: shipment && !credit ? sampleFrontierTravel(shipment.journey, ledger.clockMs) : null,
      delivery: credit ? { ...credit } : null,
    };
  }
  if (viewer === destination.keeper && (!shipment || viewer === shipment.debit.recipient)) {
    return { publicReport, stock: destination.supplies, delivery: credit ? { ...credit } : null };
  }
  return { publicReport };
}
