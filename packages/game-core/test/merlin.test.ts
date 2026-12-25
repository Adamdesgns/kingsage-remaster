import assert from "node:assert/strict";
import test from "node:test";
import { attackSchedule, createTwoPlayerWorldFixture, distanceBetween, emptyArmy } from "../src/index.ts";
import { MERLIN_MEMORY, MERLIN_SEAL } from "../src/merlin.ts";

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

test("the beacon uses the real watch and recall rules, including a tie at the first possible arrival", async () => {
  const { MERLIN_BEACON } = await import("../src/merlin.ts");
  const { watchWindow, recallSchedule } = await import("../src/warfare.ts");
  assert.deepEqual(watchWindow(24_999), { earliestMs: 20_000, latestMs: 25_000 });
  assert.deepEqual(watchWindow(25_000), { earliestMs: 25_000, latestMs: 30_000 });
  assert.deepEqual(watchWindow(25_001), watchWindow(25_000));
  assert.deepEqual(recallSchedule(9_001, 17_002), { elapsedMs: 8_001, homeMs: 25_003 });
  const { moments } = MERLIN_BEACON;
  assert.deepEqual(moments.map(m => m.best), ["oak", "oak", "ash"]);
  assert.deepEqual(moments.map(m => m.ash.marginMs), [-2_000, 0, 2_000]);
  assert.deepEqual(moments.map(m => m.oak.marginMs), [2_000, 4_000, 6_000]);
  for (const [index, m] of moments.entries()) {
    const nowMs = 12_000 - 1_000 * index;
    assert.ok(nowMs >= MERLIN_MEMORY.road.spottedMs, "a warning must already be visible");
    assert.ok(m.ash.returnMs < MERLIN_MEMORY.road.arrivalMs && m.oak.returnMs < MERLIN_MEMORY.road.arrivalMs);
    assert.equal(m.remainingMs + nowMs, watchWindow(MERLIN_MEMORY.road.arrivalMs).earliestMs);
    assert.equal(m.latestMs - m.remainingMs, 5_000);
    assert.equal(m.ash.returnMs, recallSchedule(-3_000, nowMs).elapsedMs);
    assert.equal(m.oak.returnMs, recallSchedule(1_000, nowMs).elapsedMs);
    assert.ok(Object.isFrozen(m) && Object.isFrozen(m.oak) && Object.isFrozen(m.ash));
  }
});

test("the same two Counts can take the keep or leave it standing one hour later", () => {
  const seal = MERLIN_SEAL;
  assert.deepEqual(seal.guards, { sent: 3, survived: 2 });
  assert.equal(seal.counts, 2);
  assert.equal(seal.spent, 1);
  assert.equal(seal.first, seal.maximum / 2);
  assert.deepEqual(seal.quick, { minutes: 1, before: 500, remaining: 0, newHold: 300 });
  assert.deepEqual(seal.late, { minutes: 60, before: 510, remaining: 10, newHold: 0 });
  assert.ok(Object.isFrozen(seal.quick) && Object.isFrozen(seal.late));
});
