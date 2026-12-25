import test from "node:test";
import assert from "node:assert/strict";
import {
  approachDirection, attackSchedule, distanceBetween, emptyArmy, marchDurationSeconds,
} from "../src/index.ts";

test("the road preserves the original pace, the forest trades travel time for less warning", () => {
  const infantry = { ...emptyArmy(), spear: 24 };
  const road = attackSchedule(20, infantry, "road");
  const woods = attackSchedule(20, infantry, "woods");
  assert.equal(road.travelMs, marchDurationSeconds(20, "attack", infantry) * 1000);
  assert.equal(road.travelMs, 36_000);
  assert.equal(road.sightingMs, 9_000);
  assert.equal(woods.travelMs, 49_000);
  assert.ok(woods.sightingMs > road.sightingMs);
  assert.ok(woods.travelMs - woods.sightingMs < road.travelMs - road.sightingMs);
  for (const route of ["road", "woods"] as const) {
    assert.ok(attackSchedule(20, { ...infantry, ram: 1 }, route).travelMs >
      attackSchedule(20, infantry, route).travelMs);
  }
});

test("even short approaches allow at least a heartbeat before arrival", () => {
  const riders = { ...emptyArmy(), lightCavalry: 10 };
  for (let tiles = 8; tiles <= 70; tiles++) {
    const road = attackSchedule(tiles, riders, "road");
    const woods = attackSchedule(tiles, riders, "woods");
    assert.ok(woods.travelMs - woods.sightingMs >= 12_000);
    assert.ok(road.travelMs - road.sightingMs > woods.travelMs - woods.sightingMs);
  }
});

test("approach is the compass direction seen from the watched village, with map north at the top", () => {
  const target = { x: 12, y: 12 };
  assert.equal(approachDirection({ x: 12, y: 2 }, target), "N");
  assert.equal(approachDirection({ x: 22, y: 22 }, target), "SE");
  assert.equal(approachDirection({ x: 1, y: 12 }, target), "W");
  assert.equal(approachDirection({ x: 0, y: 0 }, target), "NW");
  assert.equal(distanceBetween({ x: 9, y: 8 }, target), 5);
});
