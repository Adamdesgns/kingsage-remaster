import assert from "node:assert/strict";
import test from "node:test";
import { attackSchedule, createTwoPlayerWorldFixture, distanceBetween, emptyArmy } from "../src/index.ts";
import { MERLIN_MEMORY } from "../src/merlin.ts";

test("Arthur's route choices use the same distance and watch as an Emberfall march", () => {
  const { villages } = createTwoPlayerWorldFixture({ seed: "gate-b-emberfall" });
  const gate = villages.find((v) => v.id === "village-1-capital");
  const crossing = villages.find((v) => v.name === "Saltmarsh Freehold");
  assert.ok(gate && crossing);

  for (const route of ["road", "woods"] as const) {
    const march = attackSchedule(distanceBetween(gate, crossing), { ...emptyArmy(), axe: 12 }, route);
    assert.deepEqual(MERLIN_MEMORY[route], { arrivalMs: march.travelMs, spottedMs: march.sightingMs });
  }

  const { road, woods } = MERLIN_MEMORY;
  assert.ok(road.arrivalMs < woods.arrivalMs, "the road reaches the crossing first");
  assert.ok(woods.spottedMs > road.spottedMs, "the trees conceal the column longer");
  assert.ok(woods.arrivalMs - woods.spottedMs < road.arrivalMs - road.spottedMs,
    "the enemy gets less warning despite the longer march");
});

test("only the road beats the ferry and only the woods beat the watch raising the chain", () => {
  const { road, woods, ferryMs, chainMs } = MERLIN_MEMORY;
  const routes = [road, woods];
  assert.deepEqual(routes.filter((r) => r.arrivalMs < ferryMs), [road]);
  assert.deepEqual(routes.filter((r) => r.arrivalMs - r.spottedMs < chainMs), [woods]);
});
