// Cooperative with DreamChapter on the same Windows account. This takes
// no Studio actions. Always inspect the editor separately before opening.
"use strict";
const fs = require("node:fs");
const { join } = require("node:path");
const { homedir } = require("node:os");

function takeStudioTurn(root = process.env.LOCALAPPDATA || homedir()) {
  const lock = join(root, "RobloxStudio-GameTurn.lock");
  const owner = join(lock, "owner.json");
  const claim = JSON.stringify({ game: "Kingsmarch", pid: process.pid, since: new Date().toISOString() });
  try {
    fs.mkdirSync(lock);
  } catch (error) {
    if (error.code !== "EEXIST") throw error;
    throw Error("Studio already reserved. Wait for the other test to finish. Never remove an unknown reservation.");
  }
  try {
    fs.writeFileSync(owner, claim, { flag: "wx" });
  } catch (error) {
    // Remove only the empty directory we just created. Preserve any contents.
    try { fs.rmdirSync(lock); } catch {}
    throw error;
  }

  let finished = false;
  return function release() {
    if (finished) return;
    const stat = fs.lstatSync(lock);
    if (!stat.isDirectory() || stat.isSymbolicLink() ||
        fs.readdirSync(lock).length !== 1 || !fs.lstatSync(owner).isFile() ||
        fs.readFileSync(owner, "utf8") !== claim) {
      throw Error("Studio reservation changed. Leaving it intact.");
    }
    finished = true;
    fs.unlinkSync(owner);
    fs.rmdirSync(lock);
  };
}

module.exports = { takeStudioTurn };
