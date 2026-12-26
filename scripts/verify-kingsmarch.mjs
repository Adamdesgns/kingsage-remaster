// One offline cycle. Run this from npm so child scripts use the current npm
// executable on Windows and POSIX. No Studio control or live publication.
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import assert from "node:assert/strict";

const cwd = fileURLToPath(new URL("../", import.meta.url));
const npm = process.env.npm_execpath;
if (!npm) throw new Error("Use npm run verify:kingsmarch from the repository root.");
const run = (tool, args) => execFileSync(tool, args, { cwd, stdio: "inherit" });
const scratch = mkdtempSync(join(tmpdir(), "kingsmarch-check-"));
try {
  run(process.execPath, ["--test", "scripts/studio-turn.test.cjs"]);
  for (const project of ["default", "demo", "spike"]) {
    const path = join(scratch, project + ".rbxlx");
    run("rojo", ["build", "roblox/" + project + ".project.json", "-o", path]);
    run("lune", ["run", "roblox/scripts/place-check.luau", project, path]);
    const xml = readFileSync(path, "utf8");
    assert.ok(xml.includes("<roblox"), "Missing place root");
    if (project === "spike") continue;
    for (const name of ["RowanDesk", "RowanWatch", "RowanWalk", "RowanCard", "RowanWaymarks",
      "TimberCraft", "TimberWork", "KestrelRun", "TomaHanging", "TomaWatch", "TomaSculpt", "ElinVision", "ElinActing", "ElinSculpt", "ElinGallery", "FieldTap", "MerlinActing", "MerlinGallery", "WayfarerSculpt", "SaltmarshWatch", "MooredPunt", "SaltmarshCurrent", "CrossingVision", "ChairVision", "MarshGulls", "SaltmarshLens", "ShoulderView", "PrivateDelivery", "SaltmarshBanks", "SaltmarshHills", "SaltmarshWoodland", "SaltmarshOutcrops", "Paddock", "PaddockSpec", "PaddockGallery", "BakerGallery", "BakerSculpt", "BakerBell", "Courser", "LastBanner", "LastBannerScene", "WatchRibbon", "WatchSigil", "WallWitness", "RingFortVision", "ArthurVision", "EmberSky", "Heraldry", "MerlinWayfarer", "MerlinCouncil", "MerlinTrial", "MerlinEffigy", "BeaconMemory",
      "BeaconScene", "AfterlightVision", "WinterMap", "WinterMemory", "LakeMemory", "LakeScene", "SupperMemory", "SupperScene", "GuestMemory", "PennantMemory", "PennantScene", "SealMemory", "SealScene", "BakerMemory", "BakerScene", "SmithyWork", "SaddleMemory", "StableScene", "CaptainElin", "DefenseDrill", "Herald", "PracticeSiege", "PracticeSiegeConfig", "CommandService", "MarchColumns", "WarTable"]) {
      assert.ok(xml.includes('name="Name">' + name + '</string>'), project + " omitted " + name);
    }
  }
  for (const check of ["check:types", "check:gate-a", "check:gate-b", "check:gate-c", "check:gate-d",
    "test:core", "test:server", "test:luau", "test:roblox-layer", "check:practice-persistence", "check:practice-touch", "check:atlas"]) {
    run(process.execPath, [npm, "run", check]);
  }
  console.log("Kingsmarch offline cycle passed. Studio and device play remain separate checks.");
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
