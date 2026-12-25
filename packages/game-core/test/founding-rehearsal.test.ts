import assert from "node:assert/strict";
import test from "node:test";
import { emptyArmy, initialTroopLevels, WORLD_SIZE } from "../src/contracts.ts";
import {
  armyPopulation, buildingCost, buildingDurationSeconds, populationCapacity, storageCapacity,
  troopCost, troopRequirementProblem, troopTrainingDurationSeconds,
} from "../src/economy.ts";
import { createTwoPlayerWorldFixture } from "../src/fixture.ts";
import {
  proposedOpeningStarter, rehearseAdmissions, stageFoundingRehearsal, type TrialRegion,
} from "../src/founding-rehearsal.ts";
import { generateFrontierRegion } from "../src/frontier.ts";
import { armyUnitCount, distanceBetween } from "../src/warfare.ts";

const seed = "gate-b-emberfall";
const fixture = () => createTwoPlayerWorldFixture({ seed });
const east = { x: 1, y: 0, slots: 16 };
const north = { x: 0, y: -1, slots: 16 };
const names = Array.from({ length: 32 }, (_, i) => `guest-${i + 1}`);

test("OPEN-01/06/07 proposed guard fits the farm and does not unlock ordinary replacements", () => {
  const fresh = proposedOpeningStarter();
  assert.equal(fresh.template, "opening-v1");
  assert.deepEqual(fresh.buildings, fixture().villages[0].buildings);
  assert.deepEqual(fresh.resources, { wood: 1100, stone: 1000, iron: 800 });
  assert.deepEqual(fresh.unclaimed, { wood: 100, stone: 0, iron: 0 });
  assert.deepEqual(fresh.army, { ...emptyArmy(), spear: 12, archer: 8, lightCavalry: 4 });
  assert.equal(armyUnitCount(fresh.army), 24);
  assert.equal(armyPopulation(fresh.army), 36);
  assert.equal(fresh.horses, 0);
  assert.deepEqual(fresh.troopLevels, initialTroopLevels());
  assert.deepEqual(fresh.shield, { active: true });
  assert.deepEqual(fresh.tutorial, { step: "arrival", milestones: [] });
  assert.ok(troopRequirementProblem("archer", fresh.buildings));
  assert.ok(troopRequirementProblem("lightCavalry", fresh.buildings));
  assert.equal(troopRequirementProblem("militia", fresh.buildings), null);
  assert.equal(populationCapacity(fresh.buildings.farm), 232);
  assert.equal(storageCapacity(fresh.buildings.warehouse), 1464);
  const timber = buildingCost("timber", fresh.buildings.timber);
  const militia = troopCost("militia", 1);
  const balance = { ...fresh.resources };
  for (const kind of ["wood", "stone", "iron"] as const) {
    balance[kind] += fresh.unclaimed[kind] - timber[kind] - militia[kind];
  }
  assert.deepEqual(balance, { wood: 1110, stone: 900, iron: 735 });
  assert.equal(buildingDurationSeconds("timber", fresh.buildings.timber, fresh.buildings.hq), 720);
  assert.equal(troopTrainingDurationSeconds("militia", 1, fresh.buildings), 45);
  assert.equal(armyPopulation({ ...fresh.army, militia: 1 }), 37);
});

test("OPEN-02 ten simultaneous requests and a lost reply converge on one site and one original receipt", () => {
  const staged = stageFoundingRehearsal(fixture(), [east], 3);
  const before = structuredClone(staged);
  const batch = rehearseAdmissions(staged, Array(10).fill("guest"), 123);
  assert.deepEqual(staged, before, "discarding a batch does not reserve its plot");
  assert.equal(batch.state.receipts.length, 1);
  const [saved] = batch.state.receipts;
  assert.equal(saved.acceptedAtMs, 123);
  for (const [index, result] of batch.results.entries()) {
    assert.deepEqual(result, { kind: index === 0 ? "founded" : "resumed", receipt: saved });
  }
  const first = batch.results[0];
  assert.ok(first.kind === "founded");
  first.receipt.starter.army.spear = 999; // caller's copy cannot change the next reply
  const restored = JSON.parse(JSON.stringify(batch.state));
  const retry = rehearseAdmissions(restored, ["guest", "other"], 500);
  assert.equal(saved.starter.army.spear, 12);
  assert.deepEqual(retry.results, [
    { kind: "resumed", receipt: saved }, { kind: "refused", reason: "WORLD_FULL" },
  ]);
  assert.deepEqual(retry.state, batch.state);
});

test("OPEN-03 seven fresh founders protect authored settlements, NPC reservations and arrival roads", () => {
  const world = fixture();
  const old = structuredClone(world);
  const original = stageFoundingRehearsal(world, [east]).regions[0].sites;
  assert.deepEqual(original[0], {
    x: 21, y: 16, regionId: "v1:1:0", arrival: { x: 24, y: 19 }, crossingId: "v1:1:-1:S",
  });
  const npc = original[0], hazard = original[1];
  const policy: TrialRegion = { ...east, settlements: [npc], blocked: [hazard] };
  const staged = stageFoundingRehearsal(world, [policy]);
  const batch = rehearseAdmissions(staged, names.slice(0, 7), 100);
  assert.deepEqual(world, old);
  assert.equal(batch.state.receipts.length, 7);
  assert.deepEqual(batch, rehearseAdmissions(stageFoundingRehearsal(world, [policy]), names.slice(0, 7), 100));
  const region = generateFrontierRegion(seed, east.x, east.y);
  for (const { site, kingdomId, capitalVillageId } of batch.state.receipts) {
    assert.ok(!world.kingdoms.some((k) => k.id === kingdomId));
    assert.ok(!world.villages.some((v) => v.id === capitalVillageId));
    assert.ok(distanceBetween(site, npc) >= 8 && distanceBetween(site, hazard) >= 2);
    assert.equal(site.regionId, region.id);
    const road = Object.values(region.crossings).find((edge) => edge?.id === site.crossingId);
    assert.ok(road);
    const length = distanceBetween(region.junction, road.exit);
    assert.ok(distanceBetween(region.junction, site.arrival) + distanceBetween(site.arrival, road.exit) <= length + 1);
    assert.ok(distanceBetween(site, site.arrival) < 6);
  }
});

test("OPEN-04 global budget admits two of three on the last slots and never forks into another world", () => {
  const staged = stageFoundingRehearsal(fixture(), [east, north]);
  const { state } = rehearseAdmissions(staged, names.slice(0, 28), 100);
  const race = rehearseAdmissions(state, names.slice(28, 31), 200);
  assert.deepEqual(race.results.map((r) => r.kind), ["founded", "founded", "refused"]);
  assert.deepEqual(race.results[2], { kind: "refused", reason: "WORLD_FULL" });
  assert.equal(state.existing.length + race.state.receipts.length, 32);
  assert.deepEqual(race, rehearseAdmissions(state, names.slice(28, 31), 200));
  const retry = rehearseAdmissions(race.state, [names[30], names[29]], 300);
  assert.deepEqual(retry.results.map((r) => r.kind), ["refused", "resumed"]);
  assert.deepEqual(retry.state, race.state);
  assert.equal(new Set(race.state.receipts.map((r) => r.capitalVillageId)).size, 30);
  assert.equal(new Set(race.state.receipts.map((r) => r.kingdomId)).size, 30);
  assert.equal(new Set(race.state.receipts.map((r) => r.id)).size, 30);
  const global = race.state.receipts.map(({ site }) => {
    const region = site.regionId === "v1:1:0" ? east : north;
    return { x: region.x * WORLD_SIZE + site.x, y: region.y * WORLD_SIZE + site.y };
  });
  global.forEach((site, i) => {
    for (const other of [...fixture().villages, ...global.slice(0, i)]) assert.ok(distanceBetween(site, other) >= 8);
  });
});

test("region slots, exhausted geography, and a paused world are distinct refusals without grants", () => {
  const world = fixture();
  const junction = generateFrontierRegion(seed, 1, 0).junction;
  const closed = { ...east, blocked: [junction] };
  for (const [status, regions, reason] of [
    ["active", [closed], "NO_LEGAL_PLOT"],
    ["active", [{ ...east, slots: 0 }], "REGIONS_FULL"],
    ["paused", [east], "ADMISSION_CLOSED"],
  ] as const) {
    const staged = stageFoundingRehearsal({ ...world, status }, regions);
    const attempt = rehearseAdmissions(staged, ["newcomer"], 1);
    assert.deepEqual(attempt.results, [{ kind: "refused", reason }]);
    assert.deepEqual(attempt.state, staged);
  }
  for (const region of [closed, { ...east, slots: 0 }]) {
    const first = rehearseAdmissions(stageFoundingRehearsal(world, [region, north]), ["guest"], 1);
    assert.equal(first.state.receipts[0].site.regionId, "v1:0:-1");
  }
  const staged = stageFoundingRehearsal(world, [{ ...east, slots: 1 }, { ...north, slots: 1 }]);
  const batch = rehearseAdmissions(staged, ["a", "b", "c", "a"], 1);
  assert.deepEqual(batch.state.receipts.map((r) => r.site.regionId), ["v1:1:0", "v1:0:-1"]);
  assert.deepEqual(batch.results[2], { kind: "refused", reason: "REGIONS_FULL" });
  assert.equal(batch.results[3].kind, "resumed");
});

test("OPEN-09 existing rulers, including those with a lost capital, never get a founding package", () => {
  const world = fixture();
  const [ruler, fallen] = world.kingdoms;
  fallen.alive = false;
  const staged = stageFoundingRehearsal(world, [east]);
  const batch = rehearseAdmissions(staged, [ruler.controllerPlayerId!, fallen.controllerPlayerId!], 1);
  assert.deepEqual(batch.results, [
    { kind: "existing", home: { playerId: ruler.controllerPlayerId, kingdomId: ruler.id, capitalVillageId: ruler.capitalVillageId } },
    { kind: "existing", home: { playerId: fallen.controllerPlayerId, kingdomId: fallen.id, capitalVillageId: null } },
  ]);
  assert.deepEqual(batch.state, staged);
});

test("refuse invalid region configuration and malformed batches before handing out a receipt", () => {
  const world = fixture();
  for (const regions of [[east, east], [{ ...east, x: 0 }], [{ ...east, slots: -1 }], [{ ...east, blocked: [{ x: 50, y: 1 }] }]]) {
    assert.throws(() => stageFoundingRehearsal(world, regions), RangeError);
  }
  const staged = stageFoundingRehearsal(world, [east]);
  assert.throws(() => rehearseAdmissions(staged, ["a", " "], 10), RangeError);
  assert.throws(() => rehearseAdmissions(staged, ["a"], NaN), RangeError);
  assert.equal(staged.receipts.length, 0);
});

test("two 16-slot regions can run out of road frontage below the cap, a third requires explicit configuration", () => {
  const world = createTwoPlayerWorldFixture({ seed: "founding-test-5" });
  const first = rehearseAdmissions(stageFoundingRehearsal(world, [east, north]), names, 1);
  assert.equal(first.state.receipts.length, 28);
  assert.deepEqual(first.results[28], { kind: "refused", reason: "NO_LEGAL_PLOT" });
  const south = { x: 0, y: 1, slots: 16 };
  const expanded = rehearseAdmissions(stageFoundingRehearsal(world, [east, north, south]), names, 1);
  assert.deepEqual(expanded.state.receipts.slice(0, 28), first.state.receipts);
  assert.equal(expanded.state.receipts[28].site.regionId, "v1:0:1");
  assert.equal(expanded.state.receipts.length, 30);
  assert.deepEqual(expanded.results[30], { kind: "refused", reason: "WORLD_FULL" });
});
