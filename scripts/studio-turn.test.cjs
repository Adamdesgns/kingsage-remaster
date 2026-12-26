// Reproduce both launcher orders with a separate process under a disposable
// parent. Never touch the account's real turn or start either project.
"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const { join } = require("node:path");
const { tmpdir } = require("node:os");
const { execFileSync } = require("node:child_process");
const { takeStudioTurn } = require("./studio-turn.cjs");

test("two games share one Studio turn, including interrupted and replaced claims", t => {
  const root = fs.mkdtempSync(join(tmpdir(), "Kingsmarch turn "));
  t.after(() => fs.rmSync(root, { recursive: true, force: true }));
  const dir = join(root, "RobloxStudio-GameTurn.lock");
  const owner = join(dir, "owner.json");
  const peer = () => execFileSync(process.execPath, ["-e", `
    const fs = require("node:fs");
    try { fs.mkdirSync(process.argv[1]); }
    catch (error) {
      if (error.code !== "EEXIST") throw error;
      process.stdout.write("busy");
      process.exit(0);
    }
    fs.writeFileSync(process.argv[2], JSON.stringify({game:"DreamChapter",pid:process.pid,since:new Date().toISOString()}), {flag:"wx"});
    process.stdout.write("held");
  `, dir, owner], { encoding: "utf8" });
  const release = takeStudioTurn(root);
  const claim = JSON.parse(fs.readFileSync(owner, "utf8"));
  assert.equal(claim.game, "Kingsmarch");
  assert.equal(claim.pid, process.pid);
  assert.ok(Number.isFinite(Date.parse(claim.since)));
  assert.equal(peer(), "busy");
  assert.throws(() => takeStudioTurn(root), /reserved/);
  release();
  assert.equal(peer(), "held");
  const other = fs.readFileSync(owner, "utf8");
  release();
  assert.throws(() => takeStudioTurn(root), /reserved/);
  assert.equal(fs.readFileSync(owner, "utf8"), other);
  fs.unlinkSync(owner);
  assert.throws(() => takeStudioTurn(root), /reserved/);
  fs.rmdirSync(dir);
  const replaced = takeStudioTurn(root);
  fs.writeFileSync(owner, other);
  assert.throws(replaced, /changed/);
  assert.equal(fs.readFileSync(owner, "utf8"), other);
});
