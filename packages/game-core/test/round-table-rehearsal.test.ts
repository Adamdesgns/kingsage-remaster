import test from "node:test";
import assert from "node:assert/strict";
import { createFrontierRepair, contributeToRepair, setRepairListing } from "../src/frontier-repair.ts";
import { startTable, tableAction, readTable } from "../src/round-table-rehearsal.ts";

const base = 1_000;
const end = 90_000;
const copy = <T>(state: T): T => JSON.parse(JSON.stringify(state));
const stone = { role: "ferryman", order: 7, expiresMs: 50_000 } as const;
const first = contributeToRepair(createFrontierRepair(base), stone, base).ledger;
const complete = contributeToRepair(first, { ...stone, role: "captain" }, base + 1).ledger;
const invitation = { kind: "invite", guest: "ferryman", revision: 0 } as const;
const fixture = () => startTable(complete, end);

test("a finished bridge and a noncombatant's actual receipt earn the invitation", () => {
  const unfinished = startTable(first, end);
  const incomplete = tableAction(unfinished, "captain", base + 1, invitation);
  assert.equal(incomplete.refusal, "UNFINISHED");
  assert.equal(readTable(incomplete.state, "ferryman").invited, false);
  const state = fixture();
  const absent = tableAction(state, "captain", base + 1, { ...invitation, guest: "scholar" });
  assert.equal(absent.refusal, "INELIGIBLE");
  const fighter = tableAction(state, "captain", base + 1, { ...invitation, guest: "captain" });
  assert.equal(fighter.refusal, "INELIGIBLE");
  const offered = tableAction(state, "captain", base + 1, invitation);
  assert.equal(offered.refusal, null);
  assert.equal(readTable(offered.state, "ferryman").invited, true);
  assert.equal(readTable(offered.state, "scout").invited, false);
  assert.equal(readTable(offered.state, "scholar").seat, null);
  assert.deepEqual(offered.state.repair, complete);
  assert.equal(tableAction(offered.state, "scout", base + 2, { kind: "accept", revision: 1 }).refusal, "UNAVAILABLE");
  assert.equal(tableAction(offered.state, "captain", base + 2, invitation).refusal, "STALE");
});

test("the thirteenth seat is anonymous by default, temporary and distinct from the plaque", () => {
  const table = fixture();
  const invited = tableAction(table, "captain", base + 1, invitation).state;
  const answer = { kind: "accept", revision: 1 } as const;
  const seated = tableAction(copy(invited), "ferryman", base + 2, answer).state;
  const view = readTable(seated, "scout");
  assert.deepEqual(view.seat, { crossingId: complete.crossingId, year: 1970, name: null });
  assert.equal(JSON.stringify(view).includes("Rhys"), false);
  assert.equal(JSON.stringify(view).includes("order"), false);
  const listed = tableAction(seated, "ferryman", base + 3, { kind: "display", visible: true, revision: 2 }).state;
  assert.equal(readTable(listed, "scholar").seat!.name, "Rhys");
  assert.deepEqual(listed.repair, complete);
  const hidden = tableAction(listed, "ferryman", base + 4, { kind: "display", visible: false, revision: 3 }).state;
  assert.equal(readTable(hidden, "captain").seat!.name, null);
  assert.equal(tableAction(hidden, "ferryman", base + 5, { kind: "display", visible: true, revision: 2 }).refusal, "STALE");
  const expired = tableAction(copy(hidden), "scout", end, { kind: "visit" });
  assert.equal(readTable(expired.state, "scout").seat, null);
  assert.deepEqual(expired.state.repair, complete);
  assert.equal(tableAction(expired.state, "ferryman", end + 1, answer).refusal, "CLOSED");
  assert.equal(tableAction(invited, "ferryman", end, answer).refusal, "CLOSED");
});

test("revocation, blocking and a missed reply cannot grant a stale officer or guest a seat", () => {
  const initial = fixture();
  const invited = tableAction(initial, "captain", base + 1, invitation).state;
  const revoke = tableAction(invited, "scholar", base + 2, { kind: "revoke" }).state;
  assert.equal(tableAction(revoke, "captain", base + 3, { ...invitation, revision: 2 }).refusal, "FORBIDDEN");
  assert.equal(readTable(revoke, "ferryman").invited, false);
  const blocked = tableAction(invited, "ferryman", base + 2, { kind: "block" }).state;
  const answer = { kind: "accept", revision: 1 } as const;
  assert.equal(tableAction(blocked, "ferryman", base + 3, answer).refusal, "UNAVAILABLE");
  assert.equal(readTable(blocked, "captain").seat, null);
  const accepted = tableAction(invited, "ferryman", base + 2, answer).state;
  assert.deepEqual(tableAction(copy(accepted), "ferryman", base + 2, answer).state, accepted);
  const withdrawn = tableAction(accepted, "ferryman", base + 3, { kind: "leave" }).state;
  assert.equal(readTable(withdrawn, "scout").seat, null);
  assert.equal(tableAction(withdrawn, "ferryman", base + 4, answer).refusal, "STALE");
  assert.throws(() => tableAction(accepted, "ferryman", base, { kind: "visit" }), RangeError);
  assert.deepEqual(initial, fixture());
});

test("plaque consent cannot substitute for seat consent, and a forged completion cannot start a table", () => {
  const named = startTable(setRepairListing(complete, "ferryman", true, 0), end);
  const invited = tableAction(named, "captain", base + 1, invitation).state;
  const accepted = tableAction(invited, "ferryman", base + 1, { kind: "accept", revision: 1 }).state;
  assert.equal(readTable(accepted, "scout").seat!.name, null);
  assert.throws(() => startTable({ ...first, completedMs: base }, end), RangeError);
  assert.throws(() => startTable({ ...complete, crossingId: "elsewhere" }, end), RangeError);
  assert.throws(() => startTable({ ...complete, receipts: {} }, end), RangeError);
  assert.throws(() => startTable(complete, base), RangeError);
});

test("an earlier block prevents even a fresh invitation and a later block removes an occupied place", () => {
  const state = fixture();
  const blocked = tableAction(state, "ferryman", base + 1, { kind: "block" }).state;
  assert.equal(tableAction(blocked, "captain", base + 1, { ...invitation, revision: 1 }).refusal, "UNAVAILABLE");
  const invited = tableAction(state, "captain", base + 1, invitation).state;
  const seated = tableAction(invited, "ferryman", base + 1, { kind: "accept", revision: 1 }).state;
  const removed = tableAction(seated, "ferryman", base + 2, { kind: "block" }).state;
  assert.equal(readTable(removed, "scout").seat, null);
  assert.equal(readTable(removed, "ferryman").invited, false);
  assert.deepEqual(removed.repair, complete);
  assert.deepEqual(tableAction(removed, "ferryman", base + 2, { kind: "block" }).state, removed);
});
