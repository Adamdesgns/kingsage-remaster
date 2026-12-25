import test from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { resolvePracticeSiege, type PracticeSiegeRequest } from "../../packages/game-core/src/practice-siege.ts";

function execute(...options: string[]) {
  return execFileSync("lune", ["run", "roblox/scripts/practice-client-check.luau", ...options], {
    cwd: fileURLToPath(new URL("../../", import.meta.url)), encoding: "utf8",
  });
}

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
  assert.match(execute("--replies", JSON.stringify(replies)), /ACTUAL REPLIES VERIFIED/);
});
