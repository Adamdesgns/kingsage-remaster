// Compare cold supper snapshots with the actual Luau defense buttons.
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { isDeepStrictEqual } from "node:util";
import { resolvePracticeSiege } from "../packages/game-core/src/practice-siege.ts";
import {
  startStandingPractice, advanceStandingPractice as advance, readStandingReplay,
} from "../packages/game-core/src/standing-practice.ts";

const output = execFileSync("lune", ["run", "roblox/scripts/practice-client-check.luau", "--plans"], {
  cwd: fileURLToPath(new URL("../", import.meta.url)), encoding: "utf8",
});
const row = output.split("\n").find((line) => line.startsWith("PLANS "));
assert.ok(row, "Missing practice plans");
const plans = JSON.parse(row.slice(6));
const restore = (state) => JSON.parse(JSON.stringify(state));

function rehearse(wave, post) {
  const { kind, ...request } = plans[post + wave];
  assert.equal(kind, "practiceSiege");
  const watch = startStandingPractice({ wave, supperMs: 0, bellMs: 2, dawnMs: 3 });
  const { state } = advance(watch, 1, { version: 1, wave, orderId: 1, post });
  assert.deepEqual(state.seal.plan, request, "Standing fixture differs from Elin's drill");
  const bell = advance(state, watch.bellMs).state;
  const present = advance(bell, watch.dawnMs).state;
  const absent = advance(restore(state), watch.dawnMs + 86_400_000).state;
  const recorded = readStandingReplay(restore(absent), 1);
  assert.deepEqual(recorded, present.replay);
  assert.deepEqual(recorded.result, resolvePracticeSiege(request));
  return recorded.result;
}

const waves = [1, 2].map((wave) => {
  const gate = rehearse(wave, "guardGate");
  const keep = rehearse(wave, "holdKeep");
  const index = gate.phaseEvents.findIndex((event, i) => !isDeepStrictEqual(event, keep.phaseEvents[i]));
  assert.ok(index >= 0 && keep.phaseEvents[index], "Missing change of outcome");
  assert.notEqual(gate.outcome, keep.outcome);
  function facts(result) {
    const defenders = Object.values(result.fixedForces.defender).reduce((sum, count) => sum + count, 0);
    const { gate, keep } = result.fixedForces.defender;
    return {
      held: result.outcome === "defenderWin", left: defenders - result.defenderCasualties.total,
      code: result.phaseEvents[index].code, gate, keep,
    };
  }
  return { wave, step: index + 1, phase: gate.phaseEvents[index].phase, guardGate: facts(gate), holdKeep: facts(keep) };
});
console.log(process.argv.includes("--json") ? JSON.stringify({ version: 1, waves })
  : "PASS  Four defense orders match Elin's drills after a missed bell and a replay restart");
