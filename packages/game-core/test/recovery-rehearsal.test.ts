import assert from "node:assert/strict";
import test from "node:test";
import { createTwoPlayerWorldFixture } from "../src/fixture.ts";
import { troopCost, troopTrainingDurationSeconds } from "../src/economy.ts";
import { armyUnitCount } from "../src/warfare.ts";
import { stageRecovery, visitRecovery as visit, recordRepeatLoss } from "../src/recovery-rehearsal.ts";
import { stageFoundingRehearsal, rehearseAdmissions } from "../src/founding-rehearsal.ts";

const region = { x: 1, y: 0, slots: 1 };
const history = { milestones: ["practice", "survey"], cosmetics: ["blue-cloak"] };
const clone = <T>(value: T): T => JSON.parse(JSON.stringify(value));

function fixture() {
  const world = createTwoPlayerWorldFixture();
  const [fallen, ruler] = world.kingdoms;
  const owner = fallen.controllerPlayerId!;
  const old = world.villages.find(v => v.id === fallen.capitalVillageId)!;
  old.kingdomId = ruler.id;
  fallen.alive = false;
  fallen.warVictoryPoints = 41;
  fallen.villagesConquered = 2;
  return { world, owner, old, fallen, ruler, state: stageRecovery(world, owner, region, history, 1000) };
}

test("a returning ruler sees a private offer, never a second founding package", () => {
  const { world, owner, ruler, fallen, old, state } = fixture();
  const before = clone(world);
  const joining = rehearseAdmissions(stageFoundingRehearsal(world, [region]), [owner, owner], 1001);
  assert.deepEqual(joining.state.receipts, []);
  assert.ok(joining.results.every(result => result.kind === "existing" && result.home.capitalVillageId === null));
  const welcome = visit(clone(state), owner, 1002);
  assert.equal(welcome.view!.status, "offered");
  assert.equal(welcome.view!.site, null);
  assert.equal(welcome.view!.next, "return");
  assert.equal(welcome.state.home, null);
  assert.equal(visit(welcome.state, owner, 1003, "train").state.home, null);
  assert.equal(visit(welcome.state, ruler.controllerPlayerId!, 1003, "return").view, null);
  const accepted = visit(welcome.state, owner, 1003, "return");
  assert.equal(accepted.view!.kingdomId, fallen.id);
  assert.equal(accepted.view!.lostCity, old.id);
  assert.equal(accepted.view!.site!.regionId, "v1:1:0");
  assert.equal(accepted.view!.shield, true);
  assert.equal(accepted.view!.next, "train");
  assert.deepEqual(accepted.view!.history, history);
  assert.equal(accepted.view!.victories, 41);
  assert.equal(accepted.view!.conquests, 2);
  const home = accepted.state.home!;
  assert.equal(armyUnitCount(home.city.army), 0);
  assert.equal(home.city.horses, 0);
  assert.deepEqual(home.city.unclaimed, { wood: 0, stone: 0, iron: 0 });
  assert.deepEqual(home.city.resources, troopCost("militia", 1));
  assert.deepEqual(home.receipts, []);
  accepted.view!.history.milestones.length = 0;
  assert.deepEqual(accepted.state.history, history);
  assert.deepEqual(world, before, "the winner keeps the original city");
});

test("one rebuild task survives lost replies and completes at the recorded instant", () => {
  const { state, owner } = fixture();
  const accepted = visit(state, owner, 1001, "return");
  const reply = visit(clone(accepted.state), owner, 1002, "train");
  const due = 1002 + troopTrainingDurationSeconds("militia", 1, reply.state.home!.city.buildings) * 1000;
  assert.equal(reply.view!.next, "wait");
  assert.deepEqual(reply.view!.order!.outcome, { kind: "order", queue: "training", item: "militia",
    dueAtMs: due, cost: troopCost("militia", 1) });
  const retry = visit(clone(reply.state), owner, due - 1, "return");
  assert.equal(retry.view!.guards, 0);
  assert.deepEqual(retry.view!.order, reply.view!.order);
  const onTime = visit(clone(retry.state), owner, due);
  assert.equal(onTime.view!.guards, 1);
  assert.equal(onTime.view!.next, "practice");
  const late = visit(clone(reply.state), owner, due + 90_000, "train");
  assert.deepEqual(late.view, onTime.view);
  assert.deepEqual(late.state.home!.city.resources, { wood: 0, stone: 0, iron: 0 });
  assert.equal(late.state.home!.receipts.length, 1);
  assert.deepEqual(visit(clone(late.state), owner, late.state.clock, "return").state, late.state);
});

test("no return is granted from an occupied realm, a missing plot or a repeat loss", () => {
  const { state, world, owner, fallen, old, ruler } = fixture();
  assert.throws(() => stageRecovery(world, ruler.controllerPlayerId!, region, history, 1000), RangeError);
  const noRoom = stageRecovery(world, owner, { ...region, slots: 0 }, history, 1000);
  assert.equal(visit(noRoom, owner, 1001, "return").view!.status, "no_plot");
  const shelter = visit(state, owner, 1002, "return").state;
  const pending = visit(shelter, owner, 1003, "train").state;
  const again = recordRepeatLoss(clone(pending), 1004);
  const retry = visit(clone(again), owner, 100_000, "return");
  assert.equal(retry.view!.status, "further_review");
  assert.equal(retry.state.home, null);
  assert.equal(retry.view!.guards, 0);
  assert.equal(retry.view!.order, null);
  assert.deepEqual(retry.view!.history, history);
  assert.throws(() => visit(retry.state, owner, 99999), RangeError);
  assert.throws(() => visit({ ...retry.state, clock: NaN }, owner, 100000), RangeError);
  assert.throws(() => recordRepeatLoss(again, 1005), RangeError);
  old.kingdomId = fallen.id;
  assert.throws(() => stageRecovery(world, owner, region, history, 1000), RangeError);
});

test("rebuild practice uses only the fixed fort and never changes protection, supplies or the training receipt", () => {
  const { state, owner, ruler } = fixture();
  assert.equal(visit(state, owner, 1000, "practice").view!.practice, null);
  const home = visit(state, owner, 1001, "return").state;
  const waiting = visit(home, owner, 1002, "train").state;
  const practice = visit(clone(waiting), owner, waiting.clock, "practice");
  assert.equal(practice.view!.practice!.mode, "practice");
  assert.equal(practice.view!.practice!.fixedForces.attacker.vanguard, 18);
  assert.equal(practice.view!.shield, true);
  assert.deepEqual(practice.state, waiting);
  assert.equal(visit(waiting, ruler.controllerPlayerId!, 1003, "practice").view, null);
  const later = visit(clone(waiting), owner, 200_000, "practice");
  assert.equal(later.view!.guards, 1);
  assert.deepEqual(later.view!.practice, practice.view!.practice);
  assert.deepEqual(later.state, visit(clone(waiting), owner, 200_000).state);
  const lost = recordRepeatLoss(later.state, 200_001);
  assert.equal(visit(lost, owner, 200_002, "practice").view!.practice, null);
});
