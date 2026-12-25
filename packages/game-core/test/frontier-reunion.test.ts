import assert from "node:assert/strict";
import test from "node:test";
import { emptyArmy } from "../src/contracts.ts";
import { FRONTIER_LIMIT, previewFrontierRoad } from "../src/frontier.ts";
import { planFrontierTravel } from "../src/frontier-travel.ts";
import {
  createFrontierReunion, MAX_REUNION_ATTEMPTS, visitFrontierReunion as visit, type FrontierReunion,
} from "../src/frontier-reunion.ts";

const approach = {
  seed: "gate-b-emberfall", origin: { x: 2, y: 2 }, directions: ["S"],
  departedMs: 100_000, army: { ...emptyArmy(), axe: 12 }, route: "road",
} as const;
const timeout = 10_000;
const fresh = createFrontierReunion(approach, timeout);
const [north, south] = fresh.banks;
const start = fresh.clockMs;
const deadline = start + timeout;
const confirm = {
  kind: "confirm", regionId: north.regionId, destinationId: south.regionId,
  crossingId: fresh.crossingId, attempt: 1, available: true,
} as const;
const attach = { kind: "attach", regionId: south.regionId, crossingId: fresh.crossingId, attempt: 1, available: true } as const;
const returnTrip = { ...confirm, regionId: south.regionId, destinationId: north.regionId, attempt: 2 };
const restore = (ledger: FrontierReunion): FrontierReunion => JSON.parse(JSON.stringify(ledger));

// Both starting orders must agree after losing all process-local data between reads.
function rejoin(ledger: FrontierReunion, now: number, owner: typeof north) {
  const orders = [[north, south], [south, north]].map((order) => {
    let saved = restore(ledger);
    const commanders = [];
    for (const { regionId } of order) {
      const view = visit(saved, { kind: "rejoin", regionId }, now);
      assert.equal(view.ownerRegionId, owner.regionId);
      if (view.commander) {
        assert.equal(view.commander.regionId, regionId);
        commanders.push(view.commander);
      }
      assert.deepEqual(view.receipt, view.ledger.receipts.at(-1) ?? null);
      saved = restore(view.ledger);
    }
    assert.deepEqual(commanders, [owner]);
    return saved;
  });
  assert.deepEqual(orders[0], orders[1]);
  return orders[0];
}

test("independent views meet at the same stepping stones from opposite directions", () => {
  const reverse = createFrontierReunion({ ...approach, origin: { x: 2, y: 3 }, directions: ["N"] }, timeout);
  const road = previewFrontierRoad(approach.seed, 2, 3, "N")!;
  assert.equal(fresh.crossingId, "v1:2:2:S");
  assert.equal(fresh.crossingId, reverse.crossingId);
  assert.equal(road.id, reverse.crossingId);
  assert.deepEqual(reverse.banks, [south, north]);
  assert.deepEqual(reverse.banks, road.waypoints.slice(1, 3));
  assert.equal(start, planFrontierTravel(approach).legs[1].startsMs);
  assert.deepEqual(rejoin(fresh, start, north), fresh);
  assert.deepEqual(fresh.receipts, []);
});

test("lost confirmation and attachment replies resume from either end, once", () => {
  const pending = visit(fresh, confirm, start);
  assert.equal(pending.refusal, null);
  assert.deepEqual(pending.receipt, {
    attempt: 1, from: north.regionId, to: south.regionId, crossingId: fresh.crossingId,
    confirmedMs: start, expiresMs: deadline, outcome: "pending", resolvedMs: null,
  });
  const resumed = rejoin(pending.ledger, start + 100, north);
  const retry = visit(resumed, { ...confirm, available: false }, start + 101);
  assert.equal(retry.refusal, null);
  assert.deepEqual(retry.receipt, pending.receipt);
  assert.equal(retry.ledger.receipts.length, 1);
  const closed = visit(retry.ledger, { ...attach, available: false }, start + 102);
  assert.equal(closed.refusal, "UNAVAILABLE");
  assert.deepEqual(closed.receipt, pending.receipt);
  assert.equal(closed.commander, null);
  const success = visit(restore(closed.ledger), attach, deadline - 1);
  assert.equal(success.refusal, null);
  assert.deepEqual(success.receipt, { ...pending.receipt, outcome: "attached", resolvedMs: deadline - 1 });
  assert.deepEqual(success.commander, south);
  const late = rejoin(success.ledger, deadline + 86_400_000, south);
  for (const command of [confirm, attach]) {
    const replay = visit(late, { ...command, available: false }, late.clockMs);
    assert.equal(replay.refusal, null);
    assert.deepEqual(replay.receipt, success.receipt);
    assert.deepEqual(replay.ledger, late);
  }
  assert.equal(fresh.receipts.length, 0);
  assert.equal(pending.ledger.receipts[0].outcome, "pending", "old snapshots are independent");
});

test("timeout wins an exact tie, and a forgotten ticket cannot take over a second attempt", () => {
  const pending = visit(fresh, confirm, start).ledger;
  const expected = { ...pending.receipts[0], outcome: "expired", resolvedMs: deadline };
  for (const now of [deadline, deadline + 1, deadline + 86_400_000]) {
    const late = visit(restore(pending), attach, now);
    assert.deepEqual(late.receipt, expected);
    assert.equal(late.commander, null);
    assert.deepEqual(late.ledger, rejoin(pending, now, north));
    assert.deepEqual(visit(late.ledger, confirm, now).receipt, expected);
  }
  const retry = visit(pending, { ...confirm, attempt: 2 }, deadline);
  assert.equal(retry.receipt?.outcome, "pending");
  const stale = visit(retry.ledger, attach, deadline + 1);
  assert.deepEqual(stale.receipt, expected);
  assert.equal(stale.commander, null);
  assert.deepEqual(stale.ledger.receipts, [expected, retry.receipt]);
  const done = visit(restore(stale.ledger), { ...attach, attempt: 2 }, deadline + 2);
  rejoin(done.ledger, deadline + 3, south);
});

test("crossing back fences old replies even when both sessions act in the same millisecond", () => {
  const outbound = visit(visit(fresh, confirm, start).ledger, attach, start);
  const back = visit(restore(outbound.ledger), returnTrip, start);
  rejoin(back.ledger, start, south);
  rejoin(back.ledger, deadline, south);
  const returned = visit(back.ledger, { ...attach, regionId: north.regionId, attempt: 2 }, start);
  assert.equal(returned.receipt?.outcome, "attached");
  const ledger = rejoin(returned.ledger, start, north);
  assert.equal(ledger.receipts.length, 2);
  for (const command of [confirm, attach]) {
    const replay = visit(ledger, command, start);
    assert.deepEqual(replay.receipt, outbound.receipt);
    assert.equal(replay.ownerRegionId, north.regionId);
    assert.deepEqual(replay.ledger, ledger);
  }
});

test("a collision, competing request, unavailable destination or wrong bank cannot move the commander", () => {
  assert.equal(visit(fresh, attach, start).refusal, "OUT_OF_SEQUENCE");
  assert.equal(visit(fresh, { ...returnTrip, attempt: 1 }, start).refusal, "NOT_OWNER");
  assert.equal(visit(fresh, { ...confirm, crossingId: "v1:2:3:S" }, start).refusal, "WRONG_CROSSING");
  assert.equal(visit(fresh, { ...confirm, destinationId: north.regionId }, start).refusal, "WRONG_CROSSING");
  const closed = visit(fresh, { ...confirm, available: false }, start);
  assert.equal(closed.refusal, "UNAVAILABLE");
  assert.deepEqual(closed.ledger, fresh);
  const pending = visit(fresh, confirm, start).ledger;
  assert.equal(visit(pending, { ...confirm, attempt: 2 }, start).refusal, "ALREADY_PENDING");
  assert.equal(visit(pending, { ...returnTrip, attempt: 1 }, start).refusal, "ATTEMPT_CONFLICT");
  assert.equal(visit(pending, { ...attach, regionId: north.regionId }, start).refusal, "WRONG_BANK");
  for (const attempt of [0, NaN, 1.5, 3]) {
    assert.equal(visit(pending, { ...confirm, attempt }, start).refusal, "OUT_OF_SEQUENCE");
  }
  assert.throws(() => visit(pending, { ...attach, regionId: "v1:2:4" }, start), RangeError);
  rejoin(pending, start, north);
});

test("two roads into Ring Fort cannot consume each other's first ticket", () => {
  const west = createFrontierReunion({ ...approach, origin: { x: 1, y: 3 }, directions: ["E"] }, timeout);
  assert.equal(west.banks[1].regionId, south.regionId);
  const onRoad = visit(west, {
    ...confirm, regionId: west.banks[0].regionId, crossingId: west.crossingId,
  }, west.clockMs).ledger;
  const mistake = visit(onRoad, attach, west.clockMs);
  assert.equal(mistake.refusal, "WRONG_CROSSING");
  assert.equal(mistake.commander, null);
  assert.deepEqual(mistake.ledger, onRoad);
  const corrected = visit(onRoad, { ...attach, crossingId: west.crossingId }, west.clockMs);
  assert.deepEqual(corrected.commander, west.banks[1]);
});

test("bounded attempts retain every receipt, reject closed edges and never rewind the ledger", () => {
  assert.throws(() => createFrontierReunion({ ...approach, directions: ["S", "S"] }, timeout), RangeError);
  assert.throws(() => createFrontierReunion({ ...approach, origin: { x: 0, y: FRONTIER_LIMIT } }, timeout), RangeError);
  assert.throws(() => createFrontierReunion(approach, 0), RangeError);
  assert.throws(() => visit(fresh, confirm, start - 1), RangeError);
  assert.throws(() => visit(fresh, confirm, Number.MAX_SAFE_INTEGER), RangeError);
  let ledger = fresh;
  for (let attempt = 1; attempt <= MAX_REUNION_ATTEMPTS; attempt++) {
    ledger = visit(ledger, { ...confirm, attempt }, start + (attempt - 1) * timeout).ledger;
  }
  const full = visit(ledger, { ...confirm, attempt: MAX_REUNION_ATTEMPTS + 1 }, start + MAX_REUNION_ATTEMPTS * timeout);
  assert.equal(full.refusal, "REHEARSAL_FULL");
  assert.equal(full.ledger.receipts.length, MAX_REUNION_ATTEMPTS);
  assert.ok(full.ledger.receipts.every((receipt) => receipt.outcome === "expired"));
  assert.deepEqual(visit(full.ledger, confirm, full.ledger.clockMs).receipt, full.ledger.receipts[0]);
});
