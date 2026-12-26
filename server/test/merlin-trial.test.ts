import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { resolvePracticeSiege, type PracticeSiegeRequest } from "../../packages/game-core/src/practice-siege.ts";

function execute(mode: string, input?: string) {
  return execFileSync("lune", ["run", "roblox/scripts/practice-client-check.luau", mode], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input,
  });
}

test("the practice bridge preserves all default targeting combinations on each defensive post", () => {
  const bridge = (mode: string, input?: string) => execFileSync("lune", [
    "run", "roblox/scripts/practice-bridge-check.luau", mode,
  ], { cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input });
  const plans = JSON.parse(bridge("--plans")) as PracticeSiegeRequest[];
  assert.equal(new Set(plans.map(p => JSON.stringify([p.objectives, p.defensePlan]))).size, 375);
  const results = plans.map(plan => resolvePracticeSiege(plan));
  assert.deepEqual(new Set(results.map(result => result.outcome)), new Set(["attackerWin", "defenderWin"]));
  assert.match(bridge("--results", JSON.stringify(results)), /PASS  375 unchanged resolver reports/);
});

test("Toma flies one turn on both phone layouts using the real controller and realm", () => {
  const play = (mode: string, input?: string) => execFileSync("lune", [
    "run", "roblox/scripts/practice-wiring-check.luau", mode,
  ], { cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input });
  const orders = JSON.parse(play("--toma-orders")) as (PracticeSiegeRequest & {kind:string})[];
  assert.equal(orders.length, 4);
  const replies = orders.map(({kind, ...plan}) => {
    assert.equal(kind, "practiceSiege");
    assert.equal(plan.defensePlan, "towerCrossfire");
    const result = resolvePracticeSiege(plan);
    const withoutTurn = structuredClone(plan);
    assert.equal(withoutTurn.routes.vanguard.length, 4);
    withoutTurn.routes.vanguard.splice(1, 1);
    const {kind: _ignore, ...reference} = structuredClone(orders[0]);
    reference.routes.vanguard.splice(1, 1);
    assert.deepEqual(withoutTurn, reference, "only the Vanguard bend may change");
    return result;
  });
  assert.deepEqual(replies.map(r => r.attackerCasualties.total), [16, 15, 14, 14]);
  assert.deepEqual(replies.map(r => r.phaseEvents.filter(e => e.phase === "approach" && e.squad === "vanguard")
    .map(e => [e.code, e.casualties])), [
    [["towerFire", 2]], [["towerFire", 1]], [["outsideTowerRange", 0]], [],
  ]);
  assert.match(play("--toma", JSON.stringify(replies)), /PASS  Toma/);

  // This field includes simultaneous fire, zero-loss exposure and an
  // explicit outsideTowerRange event. Check all reachable snapped bends.
  const {kind: _kind, ...scout} = orders[0];
  const field = [];
  for (let x=6; x<=94; x+=2) for (let y=14; y<=26; y+=2) {
    const order = structuredClone(scout);
    order.routes.vanguard[1] = { x, y };
    field.push(resolvePracticeSiege(order));
  }
  const traces = execFileSync("lune", ["run", "roblox/scripts/practice-bridge-check.luau", "--kestrel"], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input: JSON.stringify(field),
  });
  assert.match(traces, /PASS  315 unchanged resolver reports/);
});

test("Merlin replays one new turn with real planner callbacks and real siege results", () => {
  const line = execute("--plans").split("\n").find(row => row.startsWith("PLANS "));
  assert.ok(line);
  const submitted = JSON.parse(line.slice(6)) as Record<string, PracticeSiegeRequest & {kind:string}>;
  const replies = Object.fromEntries(Object.entries(submitted).map(([name, {kind, ...request}]) => {
    assert.equal(kind, "practiceSiege");
    return [name, resolvePracticeSiege(request)];
  }));
  const {first, westTower, eastTower, gate, tapPlan} = replies;
  assert.equal(first.outcome, "defenderWin");
  assert.equal(first.attackerCasualties.total, 23);
  assert.equal(westTower.outcome, "defenderWin");
  assert.deepEqual(eastTower, first, "returning to the start leaves the vision unchanged");
  assert.equal(gate.outcome, "attackerWin");
  assert.equal(gate.attackerCasualties.total, 15);
  assert.deepEqual(gate, tapPlan, "players can do exactly the same thing by hand");
  const withoutTurn = structuredClone(gate.validated);
  assert.deepEqual(withoutTurn.routes.riders.splice(2, 1), [{x: 50, y: 34}]);
  assert.deepEqual(withoutTurn, first.validated);
  assert.deepEqual(resolvePracticeSiege(withoutTurn), first);
  assert.deepEqual(replies.guardGate1, gate, "Elin faces Merlin's actual winning order");
  for (const wave of [1, 2]) {
    const guard = replies["guardGate" + wave];
    const keep = replies["holdKeep" + wave];
    assert.deepEqual({ ...guard.validated, defensePlan: "holdKeep" }, keep.validated);
    assert.equal(guard.outcome, wave === 1 ? "attackerWin" : "defenderWin");
    assert.equal(keep.outcome, wave === 1 ? "defenderWin" : "attackerWin");
    const change = wave === 1 ? 11 : 4;
    assert.deepEqual(guard.phaseEvents.slice(0, change), keep.phaseEvents.slice(0, change));
    assert.notEqual(guard.phaseEvents[change].code, keep.phaseEvents[change].code);
    assert.equal(guard.phaseEvents[change].phase, wave === 1 ? "keep" : "wall");
    assert.equal(guard.attackerCasualties.total, wave === 1 ? 15 : 23);
    assert.equal(keep.attackerCasualties.total, wave === 1 ? 24 : 20);
  }
  assert.match(execute("--replies", JSON.stringify(replies)), /ACTUAL REPLIES VERIFIED/);
  const walk = execFileSync("lune", ["run", "roblox/scripts/practice-wiring-check.luau", "--wall"], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input: JSON.stringify({first, gate}),
  });
  assert.match(walk, /PASS  all three standards, undo, new turn, both orientations and interruption/);
  // Arthur keeps the victorious plan. Only the Archers change. All nine
  // variations take the fort, so a win alone cannot answer his question.
  const nine = [28, 50, 72].flatMap(wall => [28, 50, 72].map(yard => {
    const plan = structuredClone(gate.validated);
    const route = plan.routes.archers;
    route.splice(2, 1, ...(wall === 28 ? [] : [{x: wall, y: 34}]), {x: yard, y: 66});
    const result = resolvePracticeSiege(plan);
    assert.equal(result.outcome, "attackerWin");
    const crossing = result.phaseEvents.find(e => e.phase === "wall" && e.squad === "archers");
    assert.equal(crossing?.code, wall === 50 ? "enteredFort" : "blockedAtWall");
    const obstacle = result.phaseEvents.find(e => e.phase === "courtyard" && e.squad === "archers");
    assert.equal(obstacle?.code, wall !== 50 ? undefined : yard === 50 ? "barricadeHit" : "barricadeAvoided");
    assert.equal(result.attackerSurvivors.archers, wall !== 50 ? 7 : yard === 50 ? 9 : 11);
    return result;
  }));
  const banner = execFileSync("lune", ["run", "roblox/scripts/practice-wiring-check.luau", "--banner"], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input: JSON.stringify({first, gate, nine}),
  });
  assert.match(banner, /PASS  nine Archer routes, both boards, lost and mismatched reports/);
  const testimony = execFileSync("lune", ["run", "roblox/scripts/practice-wiring-check.luau", "--bolt"], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input: JSON.stringify({first, gate}),
  });
  assert.match(testimony, /PASS  two reports, two orientations, no extra orders/);
  const result = execFileSync("lune", ["run", "roblox/scripts/elin-vision-check.luau", "--replies"], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8", input: JSON.stringify(replies),
  });
  assert.match(result, /PASS  missing, mismatched and malformed receipts/);
});
