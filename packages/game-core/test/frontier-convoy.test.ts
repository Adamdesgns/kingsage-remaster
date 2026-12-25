import assert from "node:assert/strict";
import test from "node:test";
import {
  advanceFrontierConvoy as advance, createFrontierConvoy, dispatchFrontierConvoy as dispatch,
  readFrontierConvoy as read, type FrontierConvoy,
} from "../src/frontier-convoy.ts";

const fixture = createFrontierConvoy();
const request = { order: 17, sender: "carving", recipient: "beacon" };
const departedMs = Date.parse("2026-12-25T10:00:00.413Z");
const arrivesMs = departedMs + 131_000;
const late = arrivesMs + 86_400_000;
const debit = { ...request, regionId: "v1:2:4", supplies: 1, departedMs, arrivesMs };
const credit = { order: 17, regionId: "v1:2:4", recipient: "beacon", supplies: 1, deliveredMs: arrivesMs };
const publicReport = { kind: "supplies-arrived", regionId: "v1:2:4" };
const restart = (ledger: FrontierConvoy): FrontierConvoy => JSON.parse(JSON.stringify(ledger));
const launch = () => dispatch(fixture, request, departedMs).ledger;

function inventory(ledger: FrontierConvoy) {
  const { source, destination, shipment } = ledger;
  const onRoad = shipment && !shipment.credit ? shipment.debit.supplies : 0;
  assert.equal(source.supplies + onRoad + destination.supplies, 3);
  return [source.supplies, onRoad, destination.supplies];
}

test("one fixed load follows the timed atlas through Ring Fort, with no endpoint attached", () => {
  const forged = { ...request, supplies: 99, arrivesMs: departedMs, regionId: "v1:2:3" };
  const sent = dispatch(fixture, forged, departedMs);
  assert.equal(sent.refusal, null);
  assert.deepEqual(sent.receipt, debit);
  assert.deepEqual(inventory(fixture), [2, 0, 1]);
  assert.deepEqual(inventory(sent.ledger), [1, 1, 1]);
  const { journey } = sent.ledger.shipment!;
  assert.equal(journey.arrivesMs, arrivesMs);
  assert.deepEqual(journey.legs.flatMap((leg) => leg.crossing?.id ?? []), ["v1:2:2:S", "v1:2:3:S"]);
  for (const leg of journey.legs.filter((leg) => leg.crossing)) {
    const crossing = advance(restart(sent.ledger), leg.startsMs);
    assert.equal(read(crossing, "carving").progress?.crossingId, leg.crossing!.id);
    assert.deepEqual(inventory(crossing), [1, 1, 1]);
  }
  const atFort = advance(restart(sent.ledger), departedMs + 55_639);
  assert.equal(read(atFort, "carving").progress?.regionId, "v1:2:3");
  assert.deepEqual(inventory(atFort), [1, 1, 1]);
  assert.deepEqual(atFort.shipment!.journey, journey);
});

test("an empty world settles at the recorded deadline even if the first reader is a day late", () => {
  const outbound = launch();
  const justBefore = advance(restart(outbound), arrivesMs - 1);
  assert.deepEqual(inventory(justBefore), [1, 1, 1]);
  assert.equal(justBefore.shipment!.credit, null);
  const onTime = advance(restart(justBefore), arrivesMs);
  assert.deepEqual(inventory(onTime), [1, 0, 2]);
  assert.deepEqual(onTime.shipment!.credit, credit);
  for (const now of [arrivesMs, arrivesMs + 1, late]) {
    const noReaders = advance(restart(outbound), now);
    assert.deepEqual(noReaders, advance(restart(onTime), now));
    assert.deepEqual(noReaders.shipment!.credit, credit);
    assert.deepEqual(advance(restart(noReaders), now), noReaders);
    assert.deepEqual(inventory(noReaders), [1, 0, 2]);
  }
  assert.equal(outbound.shipment!.credit, null);
});

test("a lost dispatch reply or late retry never schedules a second run or pays twice", () => {
  const outbound = launch();
  const expected = advance(outbound, late);
  const delayed = dispatch(restart(outbound), request, late);
  assert.deepEqual(delayed.ledger, expected);
  assert.deepEqual(delayed.receipt, debit);
  let ledger = outbound;
  for (const now of [departedMs, departedMs + 1, arrivesMs - 1, arrivesMs, arrivesMs + 1, late]) {
    const retry = dispatch(restart(ledger), request, now);
    assert.equal(retry.refusal, null);
    assert.deepEqual(retry.receipt, debit);
    assert.deepEqual(retry.ledger, advance(outbound, now));
    retry.receipt!.supplies = 50;
    assert.deepEqual(retry.ledger.shipment!.debit, debit);
    ledger = retry.ledger;
  }
  const duplicate = dispatch(ledger, { ...request, order: 18 }, late);
  assert.equal(duplicate.refusal, "ALREADY_SENT");
  assert.deepEqual(duplicate.ledger, expected);
});

test("rejoining in either order projects the same credit without publishing a manifest", () => {
  const pending = advance(launch(), arrivesMs - 1);
  assert.deepEqual(read(pending, "beacon"), { stock: 1, delivery: null, publicReport: null });
  assert.deepEqual(read(pending, "visitor"), { publicReport: null });
  assert.equal(read(pending, "carving").publicReport, null);
  const delivered = advance(pending, late);
  const expected = {
    carving: { stock: 1, dispatch: debit, delivery: credit, publicReport, progress: null },
    beacon: { stock: 2, delivery: credit, publicReport },
    visitor: { publicReport },
  };
  for (const viewers of [["beacon", "carving", "visitor"], ["visitor", "carving", "beacon"]] as const) {
    let ledger = restart(delivered);
    for (const viewer of viewers) {
      const view = read(ledger, viewer);
      assert.deepEqual(view, expected[viewer]);
      if (view.delivery) view.delivery.supplies = 1_000;
      view.publicReport!.regionId = "other";
      ledger = restart(ledger);
    }
    assert.deepEqual(ledger, delivered);
  }
  const replaced = restart(delivered);
  replaced.destination.keeper = "visitor";
  assert.deepEqual(read(replaced, "visitor"), { publicReport });
});

test("wrong recipients and senders cannot redirect the order or claim its receipt", () => {
  for (const ledger of [fixture, launch(), advance(launch(), late)]) {
    for (const change of [{ recipient: "visitor" }, { sender: "beacon" }, { order: 0 }]) {
      const refused = dispatch(ledger, { ...request, ...change }, ledger.clockMs);
      assert.equal(refused.receipt, null);
      assert.ok(refused.refusal);
      assert.deepEqual(refused.ledger, ledger);
    }
  }
  // A rejected retry can be the very first work after a long outage. The
  // original shipment is due regardless of which endpoint happens to wake.
  const wrong = dispatch(restart(launch()), { ...request, recipient: "visitor" }, late);
  assert.equal(wrong.refusal, "WRONG_RECIPIENT");
  assert.equal(wrong.receipt, null);
  assert.deepEqual(wrong.ledger, advance(launch(), late));
  assert.deepEqual(read(wrong.ledger, "visitor"), { publicReport });
  for (const change of [{ keeper: "visitor" }, { regionId: "v1:2:3" }]) {
    const changed = launch();
    Object.assign(changed.destination, change);
    assert.throws(() => advance(changed, arrivesMs), /recipient/);
    assert.deepEqual(inventory(changed), [1, 1, 1]);
    assert.equal(changed.shipment!.credit, null);
  }
});

test("invalid timing, insufficient stock or a disconnected depot never publishes a partial debit", () => {
  const empty = restart(fixture);
  empty.source.supplies = 0;
  assert.deepEqual(dispatch(empty, request, 0), { ledger: empty, refusal: "NO_STOCK", receipt: null });
  const wrongRoad = restart(fixture);
  wrongRoad.destination.regionId = "v1:2:3";
  assert.throws(() => dispatch(wrongRoad, request, 0), /road/);
  for (const clock of [-1, NaN, 0.5, Number.MAX_SAFE_INTEGER]) {
    assert.throws(() => dispatch(fixture, request, clock), RangeError);
  }
  assert.throws(() => advance(launch(), departedMs - 1), RangeError);
  assert.deepEqual(fixture, createFrontierConvoy());
});
