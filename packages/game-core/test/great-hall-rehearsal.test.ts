import assert from "node:assert/strict";
import test from "node:test";
import { createTwoPlayerWorldFixture } from "../src/fixture.ts";
import { rehearseAdmissions, stageFoundingRehearsal } from "../src/founding-rehearsal.ts";
import { startGreatHall, visitGreatHall } from "../src/great-hall-rehearsal.ts";

const start = 1000;
const restore = <T>(state: T): T => JSON.parse(JSON.stringify(state));
function setup() {
  const trial = stageFoundingRehearsal(createTwoPlayerWorldFixture(), [{ x: 1, y: 0, slots: 2 }]);
  const { state: admission } = rehearseAdmissions(trial, ["first", "second"], start);
  const [first, second] = admission.receipts;
  const owner = { playerId: first.playerId, cityId: first.capitalVillageId };
  const other = { playerId: second.playerId, cityId: second.capitalVillageId };
  return { owner, other, state: startGreatHall(admission) };
}

test("OPEN-17 a foreign viewer cannot read or acknowledge a ready report, even across restored sessions", () => {
  const { owner, other, state } = setup();
  const sent = visitGreatHall(state, owner, start, { kind: "survey", action: "start" });
  const due = start + 90_000;
  const wrong = { ...owner, playerId: other.playerId };
  const attempted = visitGreatHall(restore(sent.state), wrong, due, { kind: "survey", action: "read" });
  assert.equal(attempted.view, null);
  assert.deepEqual(attempted.state, sent.state);
  assert.equal(visitGreatHall(sent.state, { ...wrong, cityId: "missing" }, due).view, null);
  const second = visitGreatHall(sent.state, other, due);
  assert.equal(second.view!.survey.status, "idle");
  assert.equal(JSON.stringify(second.view).includes(owner.cityId), false);
  const first = visitGreatHall(restore(second.state), owner, due);
  assert.equal(first.view!.survey.status, "ready");
  assert.equal(first.view!.next, "readSurvey");
  const read = visitGreatHall(first.state, owner, due, { kind: "survey", action: "read" });
  assert.match(read.view!.survey.report!, /arrow points home/);
  assert.equal(read.view!.next, "claim");
  assert.equal(read.view!.shield, true);
  read.view!.stock.wood = 0;
  assert.equal(visitGreatHall(read.state, owner, due).view!.stock.wood, 1100);
});

test("OPEN-18 Rowan follows the actual orders and the next legal action after a restart", () => {
  const { owner, state } = setup();
  let today = visitGreatHall(state, owner, start);
  for (const action of ["claim", "timber", "militia"] as const) {
    assert.equal(today.view!.next, action);
    today = visitGreatHall(today.state, owner, start, { kind: "order", action, id: action });
  }
  assert.equal(today.view!.next, "startSurvey");
  const survey = visitGreatHall(today.state, owner, start, { kind: "survey", action: "start" });
  assert.equal(survey.view!.next, "practice");
  assert.deepEqual(survey.view!.pending.map(job => job.remainingMs), [720_000, 45_000]);
  const early = visitGreatHall(restore(survey.state), owner, start + 89_999);
  assert.equal(early.view!.militia, 1);
  assert.equal(early.view!.timber, 1);
  assert.equal(early.view!.survey.remainingMs, 1);
  const read = visitGreatHall(early.state, owner, start + 90_000, { kind: "survey", action: "read" });
  assert.equal(read.view!.pending[0].remainingMs, 630_000);
  assert.equal(read.view!.next, "practice");
  const returned = visitGreatHall(restore(read.state), owner, start + 720_000);
  assert.equal(returned.view!.timber, 2);
  assert.equal(returned.view!.next, "barracks");
  assert.equal(returned.view!.pending.length, 0);
  assert.deepEqual(returned.view!.stock, { wood: 1110, stone: 900, iron: 735 });
  const next = visitGreatHall(returned.state, owner, start + 720_000, { kind: "order", action: "barracks", id: "next" });
  assert.deepEqual(next.view!.pending[0].cost, returned.view!.cost);
  assert.equal(next.view!.next, "spear");
  assert.equal(next.view!.shield, true);
});

test("OPEN-14 only the owner can change a practice post and a competing save cannot replace it", () => {
  const { owner, other, state } = setup();
  const first = visitGreatHall(state, owner, start);
  const post = { kind: "defense", post: "holdKeep", revision: 0 } as const;
  const wrong = visitGreatHall(state, { ...other, cityId: owner.cityId }, start, post);
  assert.equal(wrong.view, null);
  const saved = visitGreatHall(state, owner, start, post);
  assert.deepEqual(saved.view!.defense, { post: "holdKeep", revision: 1 });
  const stale = visitGreatHall(restore(saved.state), owner, start, { ...post, post: "guardGate" });
  assert.equal(stale.refusal, "STALE_POST");
  assert.deepEqual(stale.view, saved.view);
  assert.deepEqual(stale.state, saved.state);
  assert.throws(() => visitGreatHall(state, owner, start, { ...post, post: "towerCrossfire" as never }), RangeError);
  assert.deepEqual(visitGreatHall(saved.state, other, start).view!.defense, first.view!.defense);
  const compare = visitGreatHall(stale.state, owner, start, { kind: "practice" });
  assert.equal(compare.view!.practice!.selected.outcome, "defenderWin");
  assert.equal(compare.view!.practice!.other.outcome, "attackerWin");
  const { selected, other: alternate } = compare.view!.practice!;
  assert.deepEqual({ ...selected.validated, defensePlan: "guardGate" }, alternate.validated);
  assert.deepEqual(selected.phaseEvents.slice(0, 11), alternate.phaseEvents.slice(0, 11));
  assert.notEqual(selected.phaseEvents[11].code, alternate.phaseEvents[11].code);
  assert.deepEqual(compare.state, saved.state);
});

test("a missed claim reply and voluntary work preserve stock, deadlines and the original receipt", () => {
  const { state, owner } = setup();
  const claim = { kind: "order", action: "claim", id: "crate" } as const;
  const first = visitGreatHall(state, owner, start, claim);
  const retry = visitGreatHall(restore(first.state), owner, start + 1, claim);
  assert.deepEqual(retry.receipt, first.receipt);
  assert.deepEqual(retry.view!.stock, first.view!.stock);
  assert.equal(retry.view!.remainingWood, 0);
  const busy = visitGreatHall(retry.state, owner, start + 1, { kind: "order", action: "barracks", id: "opt" });
  assert.equal(busy.view!.next, "militia");
  const denied = visitGreatHall(busy.state, owner, start + 2, { kind: "order", action: "timber", id: "camp" });
  assert.deepEqual(denied.receipt!.outcome, { kind: "blocked", reason: "queueBusy" });
  assert.deepEqual(denied.view!.stock, busy.view!.stock);
  const due = busy.view!.pending[0].dueAtMs;
  const later = visitGreatHall(restore(denied.state), owner, due);
  assert.equal(later.view!.next, "timber");
  assert.equal(later.view!.pending.length, 0);
  assert.throws(() => visitGreatHall(later.state, owner, due, { kind: "finish" } as never), RangeError);
});

test("the Hall never offers an empty crate, an unaffordable order or a full farm recruit", () => {
  const { state, owner } = setup();
  const city = state.seats[0].opening.city;
  city.resources.wood = 1464;
  city.resources.iron = 0;
  city.army.spear += 196;
  const board = visitGreatHall(state, owner, start);
  assert.equal(board.view!.next, "startSurvey");
  assert.equal(board.view!.cost, null);
  assert.deepEqual(board.view!.choices.slice(0, 3).map(c => c.quote), [
    { kind: "blocked", reason: "warehouseFull" },
    { kind: "blocked", reason: "insufficientStock" },
    { kind: "blocked", reason: "populationFull" },
  ]);
  const waiting = visitGreatHall(board.state, owner, start, { kind: "survey", action: "start" });
  assert.equal(waiting.view!.next, "practice");
  assert.deepEqual(waiting.view!.stock, city.resources);
  assert.equal(waiting.view!.remainingWood, 100);
  assert.equal(waiting.view!.population, waiting.view!.populationCap);
  const ready = visitGreatHall(waiting.state, owner, start + 90_000);
  assert.equal(ready.view!.next, "readSurvey");
  const done = visitGreatHall(ready.state, owner, start + 90_000, { kind: "survey", action: "read" });
  assert.equal(done.view!.next, "practice");
  assert.deepEqual(done.state.seats[0].opening.city, city);
});
