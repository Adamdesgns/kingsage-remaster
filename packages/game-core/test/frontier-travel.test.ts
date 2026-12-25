import assert from "node:assert/strict";
import test from "node:test";
import { emptyArmy, WORLD_SIZE } from "../src/contracts.ts";
import { FRONTIER_LIMIT, previewFrontierRoad } from "../src/frontier.ts";
import { MAX_FRONTIER_CROSSINGS, planFrontierTravel, sampleFrontierTravel } from "../src/frontier-travel.ts";
import { attackSchedule, distanceBetween } from "../src/warfare.ts";

type Request = Parameters<typeof planFrontierTravel>[0];
const atlas: Request = {
  seed: "gate-b-emberfall", origin: { x: 2, y: 2 }, directions: ["S", "S"],
  departedMs: Date.parse("2026-12-25T10:00:00.413Z"), route: "road", army: { ...emptyArmy(), axe: 12 },
};

test("the published atlas route passes Ring Fort and reaches Pendragon Beacon on one march clock", () => {
  const journey = planFrontierTravel(atlas);
  assert.equal(journey.legs.length, 6);
  assert.deepEqual(journey.legs.flatMap((leg) => leg.crossing ?? []), [
    { id: "v1:2:2:S", kind: "stepping-stones" },
    { id: "v1:2:3:S", kind: "roman-causeway" },
  ]);
  const points = [journey.legs[0].from, ...journey.legs.map((leg) => leg.to)];
  assert.deepEqual(points.map((p) => p.trace).filter(Boolean), ["round-table-carving", "ring-fort", "pendragon-beacon"]);
  const first = previewFrontierRoad(atlas.seed, 2, 2, "S")!;
  const second = previewFrontierRoad(atlas.seed, 2, 3, "S")!;
  assert.deepEqual(points.map(({ global, ...point }) => point), [...first.waypoints, ...second.waypoints.slice(1)]);
  assert.ok(Math.abs(journey.distance - 99.14531248667654) < 1e-10);
  assert.equal(journey.arrivesMs, atlas.departedMs + 131_000);
  assert.equal(journey.legs[2].endsMs, atlas.departedMs + 55_639);
  assert.equal(journey.legs.at(-1)!.endsMs, journey.arrivesMs);
  assert.ok(journey.distance > distanceBetween(points[0].global, points.at(-1)!.global));
  for (const route of ["road", "woods"] as const) {
    const withCover = planFrontierTravel({ ...atlas, route });
    assert.equal(withCover.arrivesMs - atlas.departedMs, route === "road" ? 131_000 : 177_000);
    const slow = { ...atlas.army, trebuchet: 1 };
    const siege = planFrontierTravel({ ...atlas, route, army: slow });
    assert.equal(siege.distance, journey.distance);
    assert.ok(siege.arrivesMs > withCover.arrivesMs);
    assert.equal(siege.arrivesMs, atlas.departedMs + attackSchedule(journey.distance, slow, route).travelMs);
  }
});

test("the global position stays continuous when the region frame changes in any direction", () => {
  for (const [out, back, dx, dy] of [["N", "S", 0, -1], ["E", "W", 1, 0], ["S", "N", 0, 1], ["W", "E", -1, 0]] as const) {
    const origin = { x: dx > 0 ? -1 : 0, y: dy > 0 ? -1 : 0 };
    const trip = planFrontierTravel({ ...atlas, origin, directions: [out] });
    const reverse = planFrontierTravel({
      ...atlas, origin: { x: origin.x + dx, y: origin.y + dy }, directions: [back],
    });
    const seam = trip.legs[1];
    assert.equal(seam.distance, 1);
    assert.equal(seam.to.x, seam.from.x - dx * (WORLD_SIZE - 1));
    assert.equal(seam.to.y, seam.from.y - dy * (WORLD_SIZE - 1));
    assert.deepEqual(seam.to.global, { x: seam.from.global.x + dx, y: seam.from.global.y + dy });
    assert.deepEqual(reverse.legs[1].crossing, seam.crossing);
    assert.deepEqual(reverse.legs[1].to, seam.from);
    assert.deepEqual(reverse.legs[1].from, seam.to);
    const sample = (ms: number) => sampleFrontierTravel(trip, ms);
    assert.equal(sample(seam.startsMs - 1).regionId, seam.from.regionId);
    assert.deepEqual(sample(seam.startsMs).global, seam.from.global);
    assert.equal(sample(seam.startsMs).crossingId, seam.crossing!.id);
    assert.equal(sample(seam.endsMs - 1).regionId, null, "the column is still on the crossing");
    assert.ok(distanceBetween(sample(seam.endsMs - 1).global, seam.to.global) < 0.01);
    assert.equal(sample(seam.endsMs).regionId, seam.to.regionId);
    assert.equal(sample(seam.endsMs).crossingId, null);
    assert.deepEqual(sample(seam.endsMs).global, seam.to.global);
  }
});

test("reversing a winding itinerary preserves the exact distances, roads and arrival", () => {
  const out = planFrontierTravel({ ...atlas, directions: ["N", "W", "W", "S", "S", "E"] });
  const back = planFrontierTravel({ ...atlas, origin: { x: 1, y: 3 }, directions: ["W", "N", "N", "E", "E", "S"] });
  assert.equal(out.distance, back.distance);
  assert.equal(out.arrivesMs, back.arrivesMs);
  for (const [i, leg] of out.legs.entries()) {
    const reversed = back.legs.at(-i - 1)!;
    assert.deepEqual(leg.from, reversed.to);
    assert.deepEqual(leg.to, reversed.from);
    assert.deepEqual(leg.crossing, reversed.crossing);
    assert.equal(leg.distance, reversed.distance);
    assert.ok(leg.endsMs > leg.startsMs);
    if (i > 0) {
      assert.equal(out.legs[i - 1].endsMs, leg.startsMs);
      assert.deepEqual(out.legs[i - 1].to, leg.from);
    }
  }
});

test("a saved journey resumes in either region or on the crossing without ticking through the outage", () => {
  const request = structuredClone(atlas);
  const trip = planFrontierTravel(request);
  const saved = JSON.stringify(trip);
  request.origin.y++;
  request.army.trebuchet = 1;
  const restored = JSON.parse(saved);
  for (const at of [trip.arrivesMs + 86_400_000, trip.legs[4].startsMs + 1, trip.departedMs, trip.legs[2].endsMs]) {
    assert.deepEqual(sampleFrontierTravel(restored, at), sampleFrontierTravel(trip, at));
  }
  const before = sampleFrontierTravel(restored, trip.departedMs - 1);
  assert.equal(before.phase, "waiting");
  assert.equal(before.fraction, 0);
  assert.deepEqual(before.global, trip.legs[0].from.global);
  assert.equal(sampleFrontierTravel(restored, trip.departedMs).phase, "travelling");
  assert.equal(sampleFrontierTravel(restored, trip.arrivesMs - 1).phase, "travelling");
  const arrival = sampleFrontierTravel(restored, trip.arrivesMs);
  assert.equal(arrival.phase, "arrived");
  assert.equal(arrival.fraction, 1);
  assert.deepEqual(arrival.global, { x: 119, y: 228 });
  assert.deepEqual(sampleFrontierTravel(restored, trip.arrivesMs + 86_400_000), arrival);
  assert.equal(JSON.stringify(trip), saved);
  assert.equal(JSON.stringify(restored), saved);
});

test("a closed edge rejects the whole trip and work is bounded before reading the first step", () => {
  const edge = FRONTIER_LIMIT;
  const bad = (change: Partial<Request>) => assert.throws(() => planFrontierTravel({ ...atlas, ...change }), RangeError);
  bad({ origin: { x: edge - 1, y: 0 }, directions: ["E", "E"] });
  bad({ origin: { x: 0, y: -edge }, directions: ["N"] });
  bad({ origin: { x: edge + 1, y: 0 } });
  bad({ directions: [] });
  bad({ directions: ["S", "toString" as "S"] });
  bad({ directions: new Array(2) });
  const tooLong = new Array(MAX_FRONTIER_CROSSINGS + 1);
  Object.defineProperty(tooLong, 0, { get() { throw new Error("unexpected traversal"); } });
  bad({ directions: tooLong });
  const maximum = planFrontierTravel({ ...atlas, directions: Array(MAX_FRONTIER_CROSSINGS).fill("E") });
  assert.equal(maximum.legs.length, MAX_FRONTIER_CROSSINGS * 3);
  bad({ departedMs: Number.MAX_SAFE_INTEGER });
  bad({ departedMs: -1 });
  bad({ army: emptyArmy() });
  bad({ army: { ...atlas.army, ram: 0.5 } });
  bad({ route: "shortcut" as "road" });
  assert.throws(() => sampleFrontierTravel(maximum, NaN), RangeError);
  assert.throws(() => sampleFrontierTravel({ ...maximum, legs: [...maximum.legs, ...maximum.legs] }, 0), RangeError);
});
