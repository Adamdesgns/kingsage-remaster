import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import assert from "node:assert/strict";
import { resolvePracticeSiege } from "../packages/game-core/src/practice-siege.ts";

// Pointer sampling can add redundant points. Compare the resolver's actual
// entry event and victor, without requiring identical waypoint arrays.
const samples = JSON.parse(execFileSync("lune", ["run", "roblox/scripts/practice-client-check.luau", "--touch"], {
  cwd: fileURLToPath(new URL("../", import.meta.url)), encoding: "utf8", maxBuffer: 4 * 1024 * 1024,
}));
assert.equal(samples.length, 240);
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
  }
}
assert.equal(groups.size, 40);
for (const count of groups.values()) assert.equal(count, 6);
console.log("PASS  240 matched practice traces across four board widths, two towers and 0–4px vertical drift");
