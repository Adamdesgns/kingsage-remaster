import assert from "node:assert/strict";
import test from "node:test";
import { createTwoPlayerWorldFixture, FREEHOLD_COUNT } from "../src/fixture.ts";
import { rehearseAdmissions, stageFoundingRehearsal } from "../src/founding-rehearsal.ts";
import { openingBudgetBoard, rehearseOpening, rehearseSurvey, startOpeningRehearsal } from "../src/opening-rehearsal.ts";

const t = 123_456;
const restore = <T>(state: T): T => JSON.parse(JSON.stringify(state));

test("OPEN-15 the seventh founder can survey with every Freehold already occupied", () => {
  const world = createTwoPlayerWorldFixture();
  const sites = world.kingdoms.filter(k => k.seatKind === "freehold");
  assert.equal(sites.length, FREEHOLD_COUNT);
  for (const old of sites) {
    const town = world.villages.find(v => v.id === old.capitalVillageId)!;
    town.kingdomId = world.kingdoms[0].id;
    town.isCapital = old.alive = false;
    town.name = "Private town name";
    town.army.archer = 77777;
  }
  const before = structuredClone(world);
  const trial = stageFoundingRehearsal(world, [{ x: 1, y: 0, slots: 16 }, { x: 0, y: -1, slots: 16 }]);
  const admissions = rehearseAdmissions(trial, Array.from({ length: 7 }, (_, i) => "founder-" + i), t);
  const seventh = admissions.state.receipts[6];
  const home = startOpeningRehearsal(t, seventh.starter);
  const sent = rehearseSurvey(home, t, "start");
  const { state, view } = rehearseSurvey(restore(sent.state), t + 90_000, "read");
  assert.deepEqual(view, {
    title: "NPC survey · No combat", landmark: "Old Road milepost", status: "read", remainingMs: 0,
    report: "The carved arrow points home. Toma’s party took 90 seconds. Check your orders in the Great Hall.",
  });
  assert.deepEqual(state.city, home.city);
  assert.deepEqual(state.receipts, []);
  assert.deepEqual(world, before);
  assert.equal(rehearseSurvey(startOpeningRehearsal(t, admissions.state.receipts[5].starter), t + 90_000).view.status, "idle");
});

test("OPEN-08/15 missed start reply, early read, ready after restart, single receipt and reread", () => {
  const home = startOpeningRehearsal(t);
  assert.equal(rehearseSurvey(home, t, "read").view.status, "idle");
  const sent = rehearseSurvey(home, t, "start");
  assert.equal(sent.view.remainingMs, 90_000);
  const retry = rehearseSurvey(restore(sent.state), t + 35_000, "start");
  assert.deepEqual(retry.state.survey, sent.state.survey);
  const early = rehearseSurvey(retry.state, t + 89_999, "read");
  assert.equal(early.view.remainingMs, 1);
  assert.equal(early.view.status, "travelling");
  assert.equal(early.state.survey?.readAtMs, null);
  assert.equal(early.view.report, null);
  const ready = rehearseSurvey(restore(early.state), t + 90_000);
  assert.equal(ready.view.status, "ready");
  assert.equal(ready.view.report, null);
  const morning = t + 86_400_000;
  const late = rehearseSurvey(restore(sent.state), morning, "start");
  assert.deepEqual(late.view, ready.view);
  const first = rehearseSurvey(late.state, morning, "read");
  const again = rehearseSurvey(restore(first.state), morning + 100, "read");
  assert.deepEqual(again.view, first.view);
  assert.deepEqual(again.state.survey, { version: 1, startedAtMs: t, dueAtMs: t + 90_000, readAtMs: morning });
  assert.deepEqual(rehearseSurvey(again.state, morning + 101, "start").view, first.view);
  assert.deepEqual(home, startOpeningRehearsal(t));
});

test("OPEN-13 survey reads advance only already accepted jobs at their ordinary deadlines", () => {
  let orders = startOpeningRehearsal(t);
  for (const action of ["claim", "timber", "militia"] as const) {
    orders = rehearseOpening(orders, t, { id: action, action }).state;
  }
  const sent = rehearseSurvey(orders, t, "start");
  const busy = rehearseOpening(restore(sent.state), t + 44_999).state;
  assert.equal(busy.city.army.militia, 0);
  const trained = rehearseSurvey(busy, t + 45_000, "read");
  assert.equal(trained.state.city.army.militia, 1);
  assert.equal(trained.view.remainingMs, 45_000);
  const report = rehearseSurvey(trained.state, t + 90_000, "read");
  assert.equal(report.view.status, "read");
  assert.deepEqual(openingBudgetBoard(report.state).pending.map(o => o.dueAtMs), [t + 720_000]);
  const returned = rehearseSurvey(restore(report.state), t + 720_000);
  assert.deepEqual(returned.state.city, rehearseOpening(orders, t + 720_000).state.city);
  assert.deepEqual(returned.state.receipts, orders.receipts);
});

test("a survey cannot finish from a client claim, invalid restored receipt or unsafe clock", () => {
  const home = startOpeningRehearsal(t);
  const sent = rehearseSurvey(home, t, "start").state;
  assert.throws(() => rehearseSurvey(home, t, "finish" as never), RangeError);
  assert.throws(() => rehearseSurvey(home, Number.MAX_SAFE_INTEGER, "start"), RangeError);
  assert.throws(() => rehearseSurvey(sent, t - 1), RangeError);
  for (const patch of [{ version: 2 }, { dueAtMs: t }, { readAtMs: t }, { readAtMs: t + 100_000 }]) {
    const broken = { ...sent, survey: { ...sent.survey!, ...patch } };
    assert.throws(() => rehearseSurvey(broken, t + 100_000, "read"), RangeError);
  }
});

test("a lost reply one tick before a shared survey and Timber deadline cannot swallow either completion", () => {
  const home = startOpeningRehearsal(t);
  const built = rehearseOpening(home, t, { id: "camp", action: "timber" }).state;
  const due = openingBudgetBoard(built).pending[0].dueAtMs;
  const sent = rehearseSurvey(built, due - 90_000, "start").state;
  const retry = rehearseSurvey(restore(sent), due - 1, "start");
  assert.equal(retry.view.remainingMs, 1);
  assert.equal(retry.state.city.buildings.timber, 1);
  const onTime = rehearseSurvey(retry.state, due);
  const tomorrow = rehearseSurvey(restore(sent), due + 86_400_000);
  assert.deepEqual(onTime.view, tomorrow.view);
  assert.equal(onTime.view.status, "ready");
  assert.equal(onTime.state.city.buildings.timber, 2);
  assert.deepEqual(onTime.state.city, rehearseOpening(built, due).state.city);
  assert.deepEqual(tomorrow.state.city, onTime.state.city);
  assert.deepEqual(tomorrow.state.survey, onTime.state.survey);
  assert.deepEqual(openingBudgetBoard(tomorrow.state).pending, []);
});

test("a lost opening clock must not replay a completed militia receipt", () => {
  const order = rehearseOpening(startOpeningRehearsal(t), t, { id: "first", action: "militia" }).state;
  const trained = rehearseOpening(order, t + 45_000).state;
  assert.equal(trained.city.army.militia, 1);
  const corrupted = restore({ ...trained, atMs: NaN });
  assert.equal(corrupted.atMs, null);
  assert.throws(() => rehearseOpening(corrupted, t + 45_001), RangeError);
  assert.throws(() => rehearseSurvey(corrupted, t + 45_001, "start"), RangeError);
});
