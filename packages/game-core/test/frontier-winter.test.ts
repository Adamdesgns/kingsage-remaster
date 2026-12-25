import assert from "node:assert/strict";
import test from "node:test";
import { advanceFrontierConvoy, createFrontierConvoy, dispatchFrontierConvoy } from "../src/frontier-convoy.ts";
import { sampleFrontierTravel } from "../src/frontier-travel.ts";
import { WINTER_MEMORY, quoteWinterRoad as quote } from "../src/frontier-winter.ts";

const rain = Object.freeze({ rainMs: 20_000, clearsMs: 280_000 });

test("Merlin's dry shortcut loses to the west road after a forecast, with 13 seconds to spare", () => {
  assert.deepEqual(WINTER_MEMORY, {
    version: 1, deadlineMs: 280_000, rainMs: 20_000, delayMs: 180_000,
    routes: {
      west: { dryMs: 267_000, wetMs: 267_000 },
      center: { dryMs: 131_000, wetMs: 311_000 },
      east: { dryMs: 294_000, wetMs: 294_000 },
    },
  });
  const { deadlineMs, routes } = WINTER_MEMORY;
  assert.equal(deadlineMs - routes.west.wetMs, 13_000);
  assert.ok(Object.isFrozen(WINTER_MEMORY) && Object.isFrozen(routes) && Object.isFrozen(routes.west));
  const center = quote("center", 0);
  assert.deepEqual(center.legs[1].crossing, { id: "v1:2:2:S", kind: "stepping-stones" });
  const west = quote("west", 0);
  assert.deepEqual(west.legs[1].crossing, { id: "v1:1:2:E", kind: "stepping-stones" });
  assert.ok(west.legs[1].startsMs > rain.rainMs);
  assert.equal(west.legs[2].to.trace, "hollow-oak");
  assert.equal(quote("east", 0).legs.filter((leg) => leg.crossing?.kind === "oak-bridge").length, 4);
  for (const road of ["west", "east"] as const) {
    const dry = quote(road, 0);
    assert.deepEqual(dry.legs[0].from, center.legs[0].from);
    assert.deepEqual(dry.legs.at(-1)!.to, center.legs.at(-1)!.to);
    assert.deepEqual(quote(road, 0, rain), dry);
  }
});

test("the rider waits on the bank and each leg beyond it shifts exactly once", () => {
  const dry = quote("center", 0);
  const wet = quote("center", 0, rain);
  assert.equal(dry.distance, wet.distance);
  assert.deepEqual(wet.legs[0], dry.legs[0]);
  const wait = wet.legs[1];
  assert.equal(wait.startsMs, 25_070);
  assert.equal(wait.endsMs, 205_070);
  assert.equal(wet.legs.length, dry.legs.length + 1);
  for (const [i, leg] of dry.legs.slice(1).entries()) {
    assert.deepEqual(wet.legs[i + 2], { ...leg, startsMs: leg.startsMs + 180_000, endsMs: leg.endsMs + 180_000 });
  }
  for (const time of [wait.startsMs, dry.arrivesMs, wait.endsMs - 1]) {
    const rider = sampleFrontierTravel(wet, time);
    assert.deepEqual(rider.global, dry.legs[1].from.global);
    assert.equal(rider.regionId, "v1:2:2");
  }
  assert.equal(sampleFrontierTravel(wet, wait.endsMs).crossingId, "v1:2:2:S");
  assert.equal(sampleFrontierTravel(wet, wet.legs[2].endsMs).regionId, "v1:2:3");
  assert.equal(sampleFrontierTravel(wet, wet.arrivesMs - 1).phase, "travelling");
  assert.equal(sampleFrontierTravel(wet, wet.arrivesMs).phase, "arrived");
});

test("the exact entry time determines rain exposure, including trips departing before the flood", () => {
  const start = 175_000;
  const dry = quote("center", start);
  const entry = dry.legs[1].startsMs;
  for (const offset of [-1, 0, 1]) {
    const begins = quote("center", start, { ...rain, rainMs: entry + offset });
    const recedes = quote("center", start, { ...rain, clearsMs: entry + offset });
    assert.equal(begins.arrivesMs - dry.arrivesMs, offset <= 0 ? 180_000 : 0);
    assert.equal(recedes.arrivesMs - dry.arrivesMs, offset > 0 ? 180_000 : 0);
  }
  assert.deepEqual(quote("center", rain.clearsMs, rain), quote("center", rain.clearsMs));
});

test("publishing rain never retimes a locked convoy or permanently changes the road", () => {
  const request = { order: 1, sender: "carving", recipient: "beacon" };
  const sent = dispatchFrontierConvoy(createFrontierConvoy(), request, 0);
  const saved = JSON.stringify(sent.ledger);
  const dry = quote("center", 0);
  const wet = quote("center", 0, rain);
  assert.ok(wet.arrivesMs > dry.arrivesMs && dry.arrivesMs < rain.clearsMs);
  assert.deepEqual(sent.ledger.shipment!.journey, dry);
  const onTime = advanceFrontierConvoy(JSON.parse(saved), dry.arrivesMs);
  assert.equal(onTime.shipment!.credit?.deliveredMs, 131_000);
  assert.equal(JSON.stringify(sent.ledger), saved);
  assert.deepEqual(quote("center", 0), dry);
});

test("malformed windows and overflow do not produce a winter quote", () => {
  assert.throws(() => quote("toString" as "west", 0), RangeError);
  for (const rainMs of [-1, NaN, 0.5, rain.clearsMs]) {
    assert.throws(() => quote("center", 0, { ...rain, rainMs }), RangeError);
  }
  const limit = Number.MAX_SAFE_INTEGER;
  assert.throws(() => quote("center", limit - 150_000, { rainMs: 0, clearsMs: limit }), /winter arrival/);
});
