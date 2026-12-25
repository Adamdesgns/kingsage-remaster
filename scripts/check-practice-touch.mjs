import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import assert from "node:assert/strict";
import { consistentPracticeLosses, resolvePracticeSiege } from "../packages/game-core/src/practice-siege.ts";

// Compare the four ways of making each specified turn. Extra samples can
// change waypoint arrays, but these controlled strokes should preserve the
// entry event, result and total losses of the tapped plan.
const samples = JSON.parse(execFileSync("lune", ["run", "roblox/scripts/practice-client-check.luau", "--touch"], {
  cwd: fileURLToPath(new URL("../", import.meta.url)), encoding: "utf8", maxBuffer: 4 * 1024 * 1024,
}));
const widths = [224, 256, 268, 292, 296, 328, 432];
assert.deepEqual([...new Set(samples.map(sample => sample.width))].sort((a, b) => a - b), widths);
assert.equal(samples.length, 60 * widths.length);
const groups = new Map();
for (const sample of samples) {
  const { width, squad, jitter, reference } = sample;
  const group = [width, squad, jitter].join("/");
  groups.set(group, (groups.get(group) ?? 0) + 1);
  const expected = resolvePracticeSiege(reference);
  for (const input of ["reference", "sparse", "dense", "noisy"]) {
    const actual = resolvePracticeSiege(sample[input]);
    const event = actual.phaseEvents.find(row => row.squad === squad &&
      (row.code === "enteredFort" || row.code === "blockedAtWall"));
    assert.equal(event?.code, "enteredFort", group + " " + input + " missed the gate");
    assert.equal(actual.outcome, expected.outcome, group + " " + input + " changed the outcome");
    assert.equal(actual.attackerCasualties.total, expected.attackerCasualties.total,
      group + " " + input + " changed the total losses");
    assert.ok(consistentPracticeLosses(actual), group + " " + input + " replay and force totals disagree");
  }
}
assert.equal(groups.size, 10 * widths.length);
for (const count of groups.values()) assert.equal(count, 6);
console.log(`PASS  ${samples.length} matched practice traces across ${widths.length} board widths, two towers and 0–4px vertical drift`);
