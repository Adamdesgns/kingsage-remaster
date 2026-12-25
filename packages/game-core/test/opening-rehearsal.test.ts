import assert from "node:assert/strict";
import test from "node:test";
import { armyPopulation, buildingCost, storageCapacity, troopRequirementProblem } from "../src/economy.ts";
import { createTwoPlayerWorldFixture } from "../src/fixture.ts";
import { proposedOpeningStarter, rehearseAdmissions, stageFoundingRehearsal } from "../src/founding-rehearsal.ts";
import { openingBudgetBoard, rehearseOpening, startOpeningRehearsal } from "../src/opening-rehearsal.ts";
import { armyUnitCount } from "../src/warfare.ts";

const start = 123_456;
const starter = () => startOpeningRehearsal(start);
type State = ReturnType<typeof starter>;
const restore = (state: State): State => JSON.parse(JSON.stringify(state));
const claim = { id: "stores-1", action: "claim" } as const;
const timber = { id: "camp-1", action: "timber" } as const;
const militia = { id: "guard-1", action: "militia" } as const;
const barracks = { id: "barracks-1", action: "barracks" } as const;
const squire = { id: "return-1", action: "spear" } as const;

function firstVisit() {
  const city = rehearseOpening(starter(), start, claim);
  const camp = rehearseOpening(city.state, start, timber);
  return rehearseOpening(camp.state, start, militia).state;
}

test("OPEN-05 partial supply claims cannot overflow, duplicate or erase wood when receipt replies are lost", () => {
  const proposed = proposedOpeningStarter();
  const cap = storageCapacity(proposed.buildings.warehouse);
  // An earlier session filled storage before claiming. Use ordinary costs
  // to create room, including the last ten wood after both required jobs.
  proposed.resources.wood = cap;
  const initial = startOpeningRehearsal(start, proposed);
  assert.equal(openingBudgetBoard(initial).next, "timber");
  const refused = rehearseOpening(initial, start, claim);
  assert.deepEqual(refused.receipt?.outcome, { kind: "blocked", reason: "warehouseFull" });
  assert.equal(refused.state.city.unclaimed.wood, 100);
  const built = rehearseOpening(refused.state, start, timber);
  const old = rehearseOpening(restore(built.state), start, claim);
  assert.deepEqual(old.receipt, refused.receipt);
  assert.deepEqual(old.state, built.state);

  const first = rehearseOpening(old.state, start, { id: "stores-2", action: "claim" });
  assert.deepEqual(first.receipt?.outcome, { kind: "supply", wood: 75, remaining: 25 });
  assert.equal(first.state.city.resources.wood, cap);
  const trained = rehearseOpening(first.state, start, militia);
  const retry = rehearseOpening(restore(trained.state), start, { id: "stores-2", action: "claim" });
  assert.deepEqual(retry.receipt, first.receipt);
  assert.deepEqual(retry.state, trained.state);
  const second = rehearseOpening(retry.state, start, { id: "stores-3", action: "claim" });
  assert.deepEqual(second.receipt?.outcome, { kind: "supply", wood: 15, remaining: 10 });
  const extra = rehearseOpening(restore(second.state), start + 45_000, squire);
  const third = rehearseOpening(extra.state, start + 45_000, { id: "stores-4", action: "claim" });
  assert.deepEqual(third.receipt?.outcome, { kind: "supply", wood: 10, remaining: 0 });
  const replay = rehearseOpening(restore(third.state), start + 45_000, { id: "stores-5", action: "claim" });
  assert.deepEqual(replay.receipt?.outcome, { kind: "blocked", reason: "empty" });
  assert.equal(openingBudgetBoard(replay.state).claimedWood, 100);
  assert.equal(replay.state.city.resources.wood, cap - 40);
  assert.equal(proposed.unclaimed.wood, 100, "the original template remains untouched");
});

test("OPEN-06 both compulsory orders start together for exactly the proposed budget and deadlines", () => {
  const trial = stageFoundingRehearsal(createTwoPlayerWorldFixture(), [{ x: 1, y: 0, slots: 1 }]);
  const { state: admission } = rehearseAdmissions(trial, ["newcomer"], start);
  const [founder] = admission.receipts;
  const fresh = startOpeningRehearsal(founder.acceptedAtMs, founder.starter);
  assert.equal(openingBudgetBoard(fresh).next, "claim");
  const accepted = [claim, timber, militia].reduce((state, action) => rehearseOpening(state, start, action).state, fresh);
  assert.deepEqual(accepted, firstVisit());
  assert.deepEqual(accepted.city.resources, { wood: 1110, stone: 900, iron: 735 });
  assert.deepEqual(openingBudgetBoard(accepted).pending, [
    { id: timber.id, kind: "order", item: "timber", queue: "building", cost: { wood: 75, stone: 90, iron: 60 }, dueAtMs: start + 720_000 },
    { id: militia.id, kind: "order", item: "militia", queue: "training", cost: { wood: 15, stone: 10, iron: 5 }, dueAtMs: start + 45_000 },
  ]);
  assert.deepEqual(openingBudgetBoard(accepted).hourly, { wood: 28, stone: 28, iron: 28 });
  assert.equal(founder.starter.army.militia, 0);
  assert.equal(founder.starter.unclaimed.wood, 100);
});

test("OPEN-07/08 either side of both deadlines, replay before and after completion never charges or trains twice", () => {
  const fresh = starter();
  rehearseOpening(fresh, start, claim); // discarded before acceptance
  assert.deepEqual(fresh, starter());
  const submitted = firstVisit();
  const before = rehearseOpening(restore(submitted), start + 44_999, militia);
  assert.equal(before.state.city.army.militia, 0);
  assert.deepEqual(before.receipt, submitted.receipts[2]);
  const trained = rehearseOpening(restore(before.state), start + 45_000, militia);
  assert.equal(armyUnitCount(trained.state.city.army), 25);
  assert.equal(armyPopulation(trained.state.city.army), 37);
  assert.equal(trained.state.city.buildings.timber, 1);
  assert.equal(openingBudgetBoard(trained.state).pending.length, 1);
  assert.deepEqual(trained.receipt, submitted.receipts[2]);
  const near = rehearseOpening(restore(trained.state), start + 719_999, timber);
  assert.equal(near.state.city.buildings.timber, 1);
  const finished = rehearseOpening(restore(near.state), start + 720_000, timber);
  assert.equal(finished.state.city.buildings.timber, 2);
  assert.deepEqual(finished.receipt, submitted.receipts[1]);
  assert.deepEqual(finished.state, rehearseOpening(restore(submitted), start + 720_000).state);
  for (const order of [militia, timber]) {
    const repeat = rehearseOpening(finished.state, start + 720_000, { ...order, id: order.id + "-new" });
    assert.deepEqual(repeat.receipt?.outcome, { kind: "blocked", reason: "completed" });
    assert.deepEqual(repeat.state.city, finished.state.city);
  }
  assert.deepEqual(finished.state.city.resources, submitted.city.resources);
  assert.deepEqual(finished.state.city.shield, { active: true });
});

test("OPEN-18 a voluntary building or training order keeps its queue, cost and original intent", () => {
  const upgrade = rehearseOpening(starter(), start, barracks);
  const collision = rehearseOpening(upgrade.state, start, { id: barracks.id, action: "claim" });
  assert.deepEqual(collision.receipt?.outcome, { kind: "blocked", reason: "intentConflict" });
  assert.deepEqual(collision.state, upgrade.state);
  const blocked = rehearseOpening(collision.state, start, timber);
  assert.deepEqual(blocked.receipt?.outcome, { kind: "blocked", reason: "queueBusy" });
  assert.deepEqual(blocked.state.city, upgrade.state.city);
  const unit = rehearseOpening(blocked.state, start, squire);
  const busy = rehearseOpening(unit.state, start, militia);
  assert.deepEqual(busy.receipt?.outcome, { kind: "blocked", reason: "queueBusy" });
  assert.deepEqual(busy.state.city, unit.state.city);
  const due = openingBudgetBoard(busy.state).pending[0].dueAtMs;
  const resumed = rehearseOpening(restore(busy.state), due, { id: "camp-2", action: "timber" });
  assert.equal(resumed.receipt?.outcome.kind, "order");
  assert.equal(resumed.state.city.buildings.barracks, 2);
  assert.equal(resumed.state.city.army.spear, 13);
  assert.equal(resumed.state.city.army.militia, 0);
});

test("next visit offers a legal Barracks step and a normal Squire, with actual costs and no imaginary income", () => {
  const morning = start + 24 * 3_600_000;
  const resumed = rehearseOpening(restore(firstVisit()), morning);
  const board = openingBudgetBoard(resumed.state);
  assert.deepEqual(board.pending, []);
  assert.equal(board.population, 37);
  assert.equal(board.populationCap, 232);
  assert.equal(board.storageCap, 1464);
  assert.equal(board.hourly.wood, 33);
  assert.equal(board.next, "barracks");
  const next = rehearseOpening(resumed.state, morning, barracks);
  assert.deepEqual(next.receipt?.outcome, board.choices.find((c) => c.action === board.next)?.quote);
  assert.equal(next.state.city.resources.wood, 1110 - buildingCost("barracks", 1).wood);
  assert.equal(openingBudgetBoard(next.state).next, "spear");
  const second = rehearseOpening(next.state, morning, squire);
  assert.equal(openingBudgetBoard(second.state).next, null);
  const end = rehearseOpening(restore(second.state), morning + 3_600_000);
  assert.equal(end.state.city.buildings.barracks, 2);
  assert.equal(end.state.city.army.spear, 13);
  assert.ok(troopRequirementProblem("archer", end.state.city.buildings));
  assert.ok(troopRequirementProblem("lightCavalry", end.state.city.buildings));
  assert.equal(end.state.city.shield.active, true);
});

test("unaffordable, unavailable and full-farm actions cannot create free orders", () => {
  for (const reason of ["insufficientStock", "locked", "populationFull"] as const) {
    const city = proposedOpeningStarter();
    if (reason === "insufficientStock") city.resources.iron = 0;
    if (reason === "locked") city.buildings.barracks = 0;
    if (reason === "populationFull") city.army.spear += 196;
    const before = startOpeningRehearsal(start, city);
    const refused = rehearseOpening(before, start, militia);
    assert.deepEqual(refused.receipt?.outcome, { kind: "blocked", reason });
    assert.deepEqual(refused.state.city, before.city);
    assert.deepEqual(openingBudgetBoard(refused.state).pending, []);
  }
  const state = firstVisit();
  assert.throws(() => rehearseOpening(state, start - 1), RangeError);
  assert.throws(() => rehearseOpening(state, NaN), RangeError);
  assert.throws(() => rehearseOpening(state, start, { ...claim, id: "" }), RangeError);
  assert.deepEqual(state, firstVisit());
});
