import assert from "node:assert/strict";
import test from "node:test";

import {
  PracticeSiegeValidationError,
  practiceSiegeLayout,
  resolvePracticeSiege,
  type PracticeSiegeRequest,
} from "../src/practice-siege.ts";

function baseRequest(defensePlan: PracticeSiegeRequest["defensePlan"] = "towerCrossfire"): PracticeSiegeRequest {
  return {
    version: 1,
    defensePlan,
    objectives: {
      vanguard: "gate",
      archers: "westTower",
      riders: "eastTower",
    },
    routes: {
      vanguard: [
        { x: 50, y: 5 },
        { x: 50, y: 28 },
        { x: 50, y: 34 },
        { x: 35, y: 48 },
        { x: 35, y: 68 },
        { x: 50, y: 88 },
      ],
      archers: [
        { x: 10, y: 5 },
        { x: 20, y: 20 },
        { x: 28, y: 31 },
        { x: 50, y: 34 },
        { x: 30, y: 68 },
        { x: 50, y: 88 },
      ],
      riders: [
        { x: 90, y: 5 },
        { x: 80, y: 20 },
        { x: 72, y: 31 },
        { x: 50, y: 34 },
        { x: 70, y: 68 },
        { x: 50, y: 88 },
      ],
    },
  };
}

test("the same practice plan always gives the same JSON-safe result", () => {
  const request = baseRequest();
  const first = resolvePracticeSiege(request);
  const second = resolvePracticeSiege(request);

  assert.deepEqual(first, second);
  assert.deepEqual(JSON.parse(JSON.stringify(first)), first);
  assert.equal(first.mode, "practice");
  assert.equal(first.outcome, "attackerWin");
  assert.deepEqual(new Set(first.phaseEvents.map((entry) => entry.phase)), new Set(["approach", "wall", "courtyard", "keep"]));
  assert.ok(first.reasons.every((reason) => typeof reason === "string" && reason.length > 0));

  request.routes.vanguard[0].x = 0;
  request.objectives.vanguard = "keep";
  assert.equal(first.validated.routes.vanguard[0].x, 50, "result must snapshot caller-owned points");
  assert.equal(first.validated.objectives.vanguard, "gate", "result must snapshot caller-owned objectives");
});

test("tower range measures the drawn path, not how many route points it has", () => {
  const direct = baseRequest();
  const exposed = baseRequest();
  exposed.routes.vanguard = [
    { x: 28, y: 5 },
    { x: 10, y: 18 },
    { x: 46, y: 23 },
    { x: 10, y: 28 },
    { x: 50, y: 34 },
    { x: 50, y: 88 },
  ];

  const directResult = resolvePracticeSiege(direct);
  const exposedResult = resolvePracticeSiege(exposed);

  assert.equal(direct.routes.vanguard.length, exposed.routes.vanguard.length);
  assert.ok(exposedResult.attackerCasualties.vanguard > directResult.attackerCasualties.vanguard);
  assert.ok(exposedResult.phaseEvents.some((entry) =>
    entry.phase === "approach" && entry.squad === "vanguard" && entry.text.includes("route steps")));
});

test("a wall crossing works only where the attackers made an opening", () => {
  const throughGate = baseRequest("holdKeep");
  throughGate.objectives.riders = "keep";
  throughGate.routes.riders = [
    { x: 50, y: 5 },
    { x: 50, y: 20 },
    { x: 50, y: 34 },
    { x: 65, y: 48 },
    { x: 65, y: 68 },
    { x: 50, y: 88 },
  ];
  const intoWall = structuredClone(throughGate);
  intoWall.routes.riders[0].x = 40;
  intoWall.routes.riders[1].x = 40;
  intoWall.routes.riders[2].x = 40;

  const openResult = resolvePracticeSiege(throughGate);
  const wallResult = resolvePracticeSiege(intoWall);

  assert.ok(openResult.phaseEvents.some((entry) => entry.code === "enteredFort" && entry.squad === "riders"));
  assert.ok(wallResult.phaseEvents.some((entry) => entry.code === "blockedAtWall" && entry.squad === "riders"));
  assert.ok(wallResult.attackerCasualties.riders > openResult.attackerCasualties.riders);
  assert.equal(openResult.outcome, "attackerWin");
  assert.equal(wallResult.outcome, "defenderWin");
});

test("crossing the barricade costs riders while a route around it does not", () => {
  const crossing = baseRequest();
  crossing.objectives.riders = "keep";
  crossing.routes.riders = [
    { x: 50, y: 5 },
    { x: 50, y: 34 },
    { x: 50, y: 48 },
    { x: 50, y: 60 },
    { x: 50, y: 75 },
    { x: 50, y: 88 },
  ];
  const around = structuredClone(crossing);
  around.routes.riders = [
    { x: 50, y: 5 },
    { x: 50, y: 34 },
    { x: 65, y: 48 },
    { x: 65, y: 65 },
    { x: 55, y: 75 },
    { x: 50, y: 88 },
  ];

  const crossingResult = resolvePracticeSiege(crossing);
  const aroundResult = resolvePracticeSiege(around);

  assert.ok(crossingResult.phaseEvents.some((entry) => entry.code === "barricadeHit" && entry.squad === "riders"));
  assert.ok(aroundResult.phaseEvents.some((entry) => entry.code === "barricadeAvoided" && entry.squad === "riders"));
  assert.ok(crossingResult.attackerCasualties.riders > aroundResult.attackerCasualties.riders);
});

test("clearing a tower stops its later fire along the same route", () => {
  const clearTower = baseRequest();
  const ignoreTower = structuredClone(clearTower);
  ignoreTower.objectives.archers = "keep";

  const clearResult = resolvePracticeSiege(clearTower);
  const ignoreResult = resolvePracticeSiege(ignoreTower);

  assert.ok(clearResult.phaseEvents.some((entry) =>
    entry.code === "objectiveWon" && entry.feature === "westTower" && entry.text.includes("stopped its fire")));
  assert.ok(clearResult.attackerCasualties.archers < ignoreResult.attackerCasualties.archers);
});

test("clearing the barricade helps every route that crosses it", () => {
  const ignored = baseRequest();
  ignored.routes.vanguard = [
    { x: 50, y: 5 },
    { x: 50, y: 34 },
    { x: 50, y: 48 },
    { x: 50, y: 57 },
    { x: 50, y: 72 },
    { x: 50, y: 88 },
  ];
  const cleared = structuredClone(ignored);
  cleared.objectives.riders = "barricade";
  cleared.routes.riders = [
    { x: 50, y: 5 },
    { x: 50, y: 25 },
    { x: 50, y: 34 },
    { x: 50, y: 48 },
    { x: 50, y: 57 },
    { x: 50, y: 88 },
  ];

  const ignoredResult = resolvePracticeSiege(ignored);
  const clearedResult = resolvePracticeSiege(cleared);

  assert.ok(ignoredResult.phaseEvents.some((entry) => entry.code === "barricadeHit" && entry.squad === "vanguard"));
  assert.ok(clearedResult.phaseEvents.some((entry) => entry.code === "objectiveWon" && entry.feature === "barricade"));
  assert.ok(!clearedResult.phaseEvents.some((entry) => entry.code === "barricadeHit"));
});

test("the layout is normalized and each caller gets its own copy", () => {
  const first = practiceSiegeLayout();
  const second = practiceSiegeLayout();
  assert.equal(first.size, 100);
  assert.equal(first.gate.position.x, 50);
  assert.deepEqual(Object.keys(first.westTower).sort(), ["position", "range"]);
  assert.deepEqual(Object.keys(first.eastTower).sort(), ["position", "range"]);
  first.gate.position.x = 1;
  first.westTower.range = 99;
  first.westTower.position.y = 22;
  assert.equal(second.gate.position.x, 50);
  assert.equal(second.westTower.range, 24);
  assert.equal(second.westTower.position.y, 34);
  assert.equal(practiceSiegeLayout().gate.position.x, 50);
  assert.equal(practiceSiegeLayout().westTower.range, 24);
});

test("the saved defense priority changes the same attack", () => {
  const crossfire = resolvePracticeSiege(baseRequest("towerCrossfire"));
  const keepReserve = resolvePracticeSiege(baseRequest("holdKeep"));

  assert.ok(crossfire.fixedForces.defender.westTower > keepReserve.fixedForces.defender.westTower);
  const losses = (result: typeof crossfire, phase: "approach" | "keep") => result.phaseEvents
    .filter((entry) => entry.phase === phase)
    .reduce((total, entry) => total + entry.casualties, 0);
  assert.ok(losses(crossfire, "approach") > losses(keepReserve, "approach"));
  assert.ok(losses(keepReserve, "keep") > losses(crossfire, "keep"));
  assert.ok(keepReserve.fixedForces.defender.keep > crossfire.fixedForces.defender.keep);
});

test("bad routes and unknown saved plans are rejected before simulation", () => {
  const cases: Array<{ name: string; mutate: (request: any) => void; path: string }> = [
    { name: "wrong version", mutate: (request) => { request.version = 2; }, path: "version" },
    { name: "unknown plan", mutate: (request) => { request.defensePlan = "surprise"; }, path: "defensePlan" },
    { name: "extra request key", mutate: (request) => { request.reward = 100; }, path: "request" },
    { name: "more than six points", mutate: (request) => { request.routes.vanguard.push({ x: 50, y: 90 }); }, path: "routes.vanguard" },
    { name: "outside map", mutate: (request) => { request.routes.vanguard[0].x = -1; }, path: "routes.vanguard[0]" },
    { name: "sparse route", mutate: (request) => { delete request.routes.vanguard[1]; }, path: "routes.vanguard[1]" },
    { name: "not finite", mutate: (request) => { request.routes.vanguard[0].x = Number.NaN; }, path: "routes.vanguard[0]" },
    { name: "decimal grid point", mutate: (request) => { request.routes.vanguard[0].x = 50.5; }, path: "routes.vanguard[0]" },
    { name: "starts inside fort", mutate: (request) => { request.routes.vanguard[0].y = 20; }, path: "routes.vanguard[0]" },
    { name: "turns backward", mutate: (request) => { request.routes.vanguard[3].y = 30; }, path: "routes.vanguard[3]" },
    { name: "misses objective", mutate: (request) => { request.objectives.vanguard = "westTower"; }, path: "routes.vanguard" },
    { name: "misses keep", mutate: (request) => { request.routes.vanguard[5] = { x: 20, y: 70 }; }, path: "routes.vanguard" },
  ];

  for (const entry of cases) {
    const request: any = baseRequest();
    entry.mutate(request);
    assert.throws(
      () => resolvePracticeSiege(request),
      (error: unknown) => error instanceof PracticeSiegeValidationError
        && error.code === "INVALID_PRACTICE_SIEGE"
        && error.path === entry.path,
      entry.name,
    );
  }
});

// Merlin's demonstration uses the original failed training plan. Edge routes
// point straight through the towers. Keep every other decision fixed and add
// exactly one point to only one of those routes.
function towerLesson(): PracticeSiegeRequest {
  return {
    version: 1,
    defensePlan: "guardGate",
    objectives: { vanguard: "gate", archers: "westTower", riders: "eastTower" },
    routes: {
      vanguard: [{ x: 50, y: 5 }, { x: 50, y: 34 }, { x: 50, y: 88 }],
      archers: [{ x: 10, y: 5 }, { x: 28, y: 34 }, { x: 28, y: 48 }, { x: 50, y: 88 }],
      riders: [{ x: 90, y: 5 }, { x: 72, y: 34 }, { x: 72, y: 48 }, { x: 50, y: 88 }],
    },
  };
}

test("Merlin's A/B/A lesson changes only one route and cannot carry a tower breach into another try", () => {
  const plan = towerLesson();
  const held = resolvePracticeSiege(plan);
  assert.equal(held.outcome, "defenderWin");
  assert.deepEqual(held.attackerCasualties, { vanguard: 11, archers: 7, riders: 5, total: 23 });
  for (const squad of ["archers", "riders"] as const) {
    const tower = plan.objectives[squad];
    assert.ok(held.phaseEvents.some((entry) => entry.code === "objectiveWon"
      && entry.feature === tower && entry.text.includes("The wall still stands")));
    assert.ok(held.phaseEvents.some((entry) => entry.code === "blockedAtWall" && entry.squad === squad
      && entry.position?.x === plan.routes[squad][1].x && entry.text.includes("missed the open gate")));

    const changed = structuredClone(plan);
    changed.routes[squad].splice(2, 0, { x: 50, y: 34 });
    const taken = resolvePracticeSiege(changed);
    assert.equal(taken.outcome, "attackerWin");
    assert.equal(taken.attackerCasualties.total, squad === "archers" ? 14 : 15);
    assert.ok(taken.phaseEvents.some((entry) => entry.code === "enteredFort" && entry.squad === squad
      && entry.position?.x === 50 && entry.text.includes("open gate")));
    assert.ok(taken.phaseEvents.some((entry) => entry.code === "barricadeAvoided" && entry.squad === squad));
    assert.deepEqual(resolvePracticeSiege(plan), held);
  }
});

test("every wall column requires an open gate, including both tower centers and both gate edges", () => {
  const plan = towerLesson();
  // The riders touch the gate, follow the wall, then cross at x. First
  // contact is never enough if they later leave the face outside the gate.
  plan.objectives.riders = "keep";
  for (const open of [false, true]) {
    plan.objectives.vanguard = open ? "gate" : "keep";
    for (let x = 0; x <= 100; x += 1) {
      plan.routes.riders = [{ x: 50, y: 5 }, { x: 50, y: 34 }];
      if (x !== 50) plan.routes.riders.push({ x, y: 34 });
      plan.routes.riders.push({ x: 50, y: 88 });
      const result = resolvePracticeSiege(plan);
      const entry = result.phaseEvents.find((event) => event.phase === "wall" && event.squad === "riders");
      const expectedInside = open && x >= 44 && x <= 56;
      assert.equal(entry?.code, expectedInside ? "enteredFort" : "blockedAtWall", `open=${open} x=${x}`);
      assert.deepEqual(entry?.position, { x, y: 34 });
      if (!open) {
        assert.equal(result.outcome, "defenderWin");
        assert.match(entry!.text, /Break the gate first/);
        assert.ok(result.reasons.some((why) => why.includes("only way in")));
        assert.ok(!result.phaseEvents.some((event) => event.code === "enteredFort"));
      }
      assert.equal(result.attackerCasualties.total + result.attackerSurvivors.total, 42);
      assert.equal(result.phaseEvents.reduce((sum, event) => sum + event.casualties, 0), result.attackerCasualties.total);
    }
  }
});

test("wall targets cannot be claimed by reaching around from inside the fort", () => {
  for (const [squad, target] of [["vanguard", 50], ["archers", 28], ["riders", 72]] as const) {
    const plan = towerLesson();
    plan.routes[squad] = [{ x: 10, y: 5 }, { x: 10, y: 34 }, { x: target, y: 36 }, { x: 50, y: 88 }];
    assert.throws(() => resolvePracticeSiege(plan), (e: unknown) => e instanceof PracticeSiegeValidationError
      && e.path === `routes.${squad}` && e.message.includes("before crossing the wall"));
  }
});

test("active tower fire follows a sideways detour, but later travel cannot undo an earlier tower clear", () => {
  const direct = towerLesson();
  direct.defensePlan = "towerCrossfire";
  direct.routes.riders = [{ x: 90, y: 5 }, { x: 72, y: 34 }, { x: 50, y: 34 }, { x: 50, y: 88 }];
  const detour = structuredClone(direct);
  detour.routes.riders.splice(2, 0, { x: 96, y: 34 }, { x: 72, y: 34 });
  const eastFire = (plan: PracticeSiegeRequest) => resolvePracticeSiege(plan).phaseEvents.find((event) =>
    event.squad === "riders" && event.code === "towerFire" && event.feature === "eastTower")!.casualties;
  assert.equal(eastFire(direct), eastFire(detour));
  assert.ok(resolvePracticeSiege(detour).phaseEvents.some((entry) =>
    entry.code === "objectiveWon" && entry.feature === "eastTower"));
  direct.objectives.riders = "keep";
  detour.objectives.riders = "keep";
  assert.ok(eastFire(detour) > eastFire(direct));
});

test("interpolated gatepost crossings are inclusive, including one that rounds above 56 with a float fraction", () => {
  const plan = towerLesson();
  plan.objectives.riders = "keep";
  for (const x of [82, 83]) {
    plan.routes.riders = [{ x: 0, y: 6 }, { x, y: 47 }, { x: 50, y: 88 }];
    const result = resolvePracticeSiege(plan);
    const arrival = result.phaseEvents.find((entry) => entry.phase === "wall" && entry.squad === "riders");
    assert.equal(arrival?.code, x === 82 ? "enteredFort" : "blockedAtWall");
    if (x === 82) assert.deepEqual(arrival?.position, { x: 56, y: 34 });
  }
});

test("an extra sample on a straight path cannot change a tower event or the result", () => {
  const plan = towerLesson();
  plan.objectives.archers = "keep";
  plan.routes.archers = [{ x: 17, y: 0 }, { x: 95, y: 34 }, { x: 50, y: 88 }];
  const before = resolvePracticeSiege(plan);
  plan.routes.archers.splice(1, 0, { x: 56, y: 17 });
  const after = resolvePracticeSiege(plan);
  assert.deepEqual(after.validated, plan, "the replay should still echo the exact submitted points");
  assert.deepEqual(after, { ...before, validated: plan });
});

test("one turn beside a gatepost keeps the wall marker on the side that decided entry", () => {
  for (const side of [-1, 1]) {
    const post = 50 + side * 6;
    const plan = towerLesson();
    const squad = side < 0 ? "archers" : "riders";
    // Target the tower, then turn one step below the wall. Moving the
    // next point by one column moves the actual crossing by just 1/50.
    plan.routes[squad] = [
      plan.routes[squad][0], { x: 50 + side * 22, y: 33 }, { x: post, y: 33 },
      { x: post, y: 83 }, { x: 50, y: 88 },
    ];
    for (const offset of [0, 1, -1, 0]) {
      plan.routes[squad][3].x = post + side * offset;
      const result = resolvePracticeSiege(plan);
      const wall = result.phaseEvents.find(e => e.phase === "wall" && e.squad === squad)!;
      assert.equal(wall.code, offset === 1 ? "blockedAtWall" : "enteredFort");
      assert.equal(result.outcome, offset === 1 ? "defenderWin" : "attackerWin");
      assert.deepEqual(wall.position, { x: post + side * offset / 50, y: 34 });
      if (offset === 1) assert.match(wall.text, side < 0 ? /right/ : /left/);
      assert.ok(result.reasons.includes(wall.text));
    }
  }
});

test("a short clip of the barricade never reports crossing zero steps for a loss", () => {
  const plan = towerLesson();
  // The first line clips the corner for ~0.046 steps. The second touches
  // the corner but never enters. Both go through the same open gate.
  for (const x of [14, 13]) {
    plan.routes.riders = [
      { x: 90, y: 5 }, { x: 72, y: 34 }, { x: 50, y: 34 },
      { x: 44, y: 53 }, { x, y: 84 }, { x: 50, y: 88 },
    ];
    const result = resolvePracticeSiege(plan);
    const event = result.phaseEvents.find(e => e.phase === "courtyard" && e.squad === "riders")!;
    assert.equal(event.code, x === 14 ? "barricadeHit" : "barricadeAvoided");
    assert.equal(event.casualties, x === 14 ? 1 : 0);
    assert.equal(result.attackerCasualties.riders, x === 14 ? 4 : 3);
    assert.doesNotMatch(event.text, /crossed 0 route/);
    if (x === 14) assert.match(event.text, /brushed the barricade and lost 1/);
    assert.ok(result.reasons.includes(event.text));
  }
});
