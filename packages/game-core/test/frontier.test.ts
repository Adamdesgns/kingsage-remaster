import test from "node:test";
import assert from "node:assert/strict";
import { WORLD_SIZE, assertCoordinate } from "../src/contracts.ts";
import { FRONTIER_LIMIT, generateFrontierRegion, previewFrontierRoad } from "../src/frontier.ts";

const seed = "gate-b-emberfall";
const directions = [
  ["N", "S", 0, -1], ["E", "W", 1, 0], ["S", "N", 0, 1], ["W", "E", -1, 0],
] as const;

test("v1 road from the cwm cairn to the Round Table carving stays reproducible", () => {
  assert.deepEqual(previewFrontierRoad(seed, -1, 0, "E"), {
    id: "v1:-1:0:E",
    kind: "oak-bridge",
    waypoints: [
      { regionId: "v1:-1:0", x: 24, y: 15, trace: "cwm-cairn" },
      { regionId: "v1:-1:0", x: 49, y: 4 },
      { regionId: "v1:0:0", x: 0, y: 4 },
      { regionId: "v1:0:0", x: 19, y: 29, trace: "round-table-carving" },
    ],
  });
  const west = generateFrontierRegion(seed, -1, 0);
  assert.equal(west.terrain, "uplands");
  assert.deepEqual(west.crossings.N, {
    id: "v1:-1:-1:S", kind: "ridge-track", to: { id: "v1:-1:-1", x: -1, y: -1 },
    exit: { x: 33, y: 0 }, entry: { x: 33, y: 49 },
  });
});

test("the same road runs both ways and each seam is one global tile wide", () => {
  for (const world of [seed, "rowan"]) {
    const unique = new Set<string>();
    for (let x = -5; x <= 5; x++) {
      for (let y = -5; y <= 5; y++) {
        const here = generateFrontierRegion(world, x, y);
        for (const [out, back, dx, dy] of directions) {
          const crossing = here.crossings[out];
          assert.ok(crossing);
          const next = generateFrontierRegion(world, x + dx, y + dy);
          assert.deepEqual(crossing.to, { id: next.id, x: x + dx, y: y + dy });
          assert.equal(dx * WORLD_SIZE + crossing.entry.x - crossing.exit.x, dx);
          assert.equal(dy * WORLD_SIZE + crossing.entry.y - crossing.exit.y, dy);
          const forward = previewFrontierRoad(world, x, y, out);
          const reverse = previewFrontierRoad(world, x + dx, y + dy, back);
          assert.ok(forward && reverse);
          assert.deepEqual(forward, { ...reverse, waypoints: reverse.waypoints.toReversed() });
          assert.equal(forward.id, crossing.id);
          assert.equal(forward.kind, crossing.kind);
          for (const point of forward.waypoints) assertCoordinate(point.x, point.y);
          unique.add(forward.id);
        }
      }
    }
    assert.equal(unique.size, 2 * 11 * 12);
  }
});

test("independent generations, including out-of-order visits and local edits, keep the landscape", () => {
  const first = generateFrontierRegion(seed, -3, -1);
  const saved = structuredClone(first);
  first.junction.x++;
  first.crossings.N = null;
  generateFrontierRegion(seed, -3, -2);
  const other = generateFrontierRegion("rowan", -3, -1);
  assert.notDeepEqual(other.crossings, saved.crossings);
  assert.notDeepEqual(other.junction, saved.junction);
  assert.deepEqual(generateFrontierRegion(seed, -3, -1), saved);
  assert.deepEqual(generateFrontierRegion(seed, -0, -0), generateFrontierRegion(seed, 0, 0));
});

test("3 by 3 tracts group terrain evenly across the zero meridian and the equator", () => {
  const terrain = new Set<string>();
  const traces = new Set<string>();
  for (let x = -9; x < 9; x += 3) {
    for (let y = -9; y < 9; y += 3) {
      const tract = generateFrontierRegion(seed, x, y).terrain;
      terrain.add(tract);
      for (let i = 0; i < 3; i++) {
        for (let j = 0; j < 3; j++) {
          const region = generateFrontierRegion(seed, x + i, y + j);
          assert.equal(region.terrain, tract);
          traces.add(region.junction.trace);
        }
      }
    }
  }
  assert.equal(terrain.size, 4);
  assert.ok(traces.has("pendragon-beacon") && traces.has("round-table-carving"));
});

test("outer edges are closed rather than wrapping or referring to impossible regions", () => {
  for (const sign of [-1, 1]) {
    const point = sign * FRONTIER_LIMIT;
    for (const [out, back, dx, dy] of directions) {
      const road = previewFrontierRoad(seed, point, point, out);
      if (sign * (dx + dy) > 0) {
        assert.equal(road, null);
      } else {
        assert.ok(road);
        assert.equal(previewFrontierRoad(seed, point + dx, point + dy, back)?.id, road.id);
      }
    }
  }
});

test("invalid seeds, coordinates and compass bearings fail before producing a road", () => {
  for (const invalid of ["", "  ", "x".repeat(129), null, 3]) {
    assert.throws(() => generateFrontierRegion(invalid as string, 0, 0), RangeError);
  }
  for (const invalid of [1.1, NaN, Infinity, -Infinity, FRONTIER_LIMIT + 1, -FRONTIER_LIMIT - 1, "1"]) {
    assert.throws(() => generateFrontierRegion(seed, invalid as number, 0), RangeError);
    assert.throws(() => generateFrontierRegion(seed, 0, invalid as number), RangeError);
  }
  for (const invalid of ["NE", "toString", null, ["E"]]) {
    assert.throws(() => previewFrontierRoad(seed, 0, 0, invalid as "E"), RangeError);
  }
});
