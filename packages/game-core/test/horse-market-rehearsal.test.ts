import assert from "node:assert/strict";
import test from "node:test";
import { BREEDING_PAIR, horseCapacity, horsesPerHour } from "../src/horses.ts";
import {
  createHorseMarket as market, advanceHorseMarket as tick, readHorseMarket as read,
  type HorseMarket, EMPTY_SADDLE_MEMORY,
} from "../src/horse-market-rehearsal.ts";

const start = Date.parse("2026-12-25T10:00:00.413Z");
const fresh = market(start, { protectPair: false });
const { dispatchMs, arrivalMs, deadlineMs } = fresh.quote;
const late = start + 86_400_000;
const bid = { order: 7, buyer: "elin" as const, quote: fresh.quote };
const restore = (state: HorseMarket): HorseMarket => JSON.parse(JSON.stringify(state));
const booked = (delayMs = 0) => tick(market(start, { protectPair: false, delayMs }), start, bid).state;

function balance(state: HorseMarket) {
  const accounts = Object.values(state.stables);
  const escrow = state.sale?.escrow;
  assert.equal(accounts.reduce((n, a) => n + a.tokens, escrow?.tokens ?? 0), 16);
  return accounts.reduce((n, a) => n + a.horses, escrow?.horses ?? 0);
}

test("the breeder previews a protected pair and can offer only the surplus", () => {
  const kept = market(start, { protectPair: true });
  const owner = read(kept, "rowan");
  assert.ok("preview" in owner);
  assert.deepEqual(owner.preview, { home: 2, reserve: 2, available: 0, quantity: 2, tokens: 6, wouldLeave: 0 });
  assert.equal(owner.offer, null);
  assert.equal(tick(kept, start, bid).refusal, "PAIR_RESERVED");
  const extra = market(start, { protectPair: true, herd: 4 });
  const buyer = read(extra, "elin");
  assert.ok("offer" in buyer && buyer.offer);
  assert.equal(buyer.preview, null);
  const accepted = tick(extra, start, { ...bid, quote: buyer.offer });
  assert.equal(accepted.refusal, null);
  assert.equal(accepted.state.stables.rowan.horses, BREEDING_PAIR);
  assert.equal(balance(accepted.state), 4);
  assert.equal(extra.stables.rowan.horses, 4);
});

test("changed terms, insufficient funds, insufficient horses or a full stable take nothing", () => {
  const full = restore(fresh);
  full.stables.elin.horses = horseCapacity(1) - 1;
  const poor = market(start, { herd: 3, quantity: 3, protectPair: false });
  const short = market(start, { herd: 1, protectPair: false });
  for (const [fixture, reason] of [[full, "FULL"], [poor, "NO_FUNDS"], [short, "NO_HORSES"]] as const) {
    const rejected = tick(fixture, start, { ...bid, quote: fixture.quote });
    assert.equal(rejected.refusal, reason);
    assert.equal(rejected.receipt, null);
    assert.deepEqual(rejected.state, fixture);
  }
  for (const change of [{ horses: 1 }, { tokens: 0 }, { arrivalMs: start }, { crossingId: "v1:1:2:E" }]) {
    const rejected = tick(fresh, start, { ...bid, quote: { ...bid.quote, ...change } });
    assert.equal(rejected.refusal, "TERMS_CHANGED");
    assert.deepEqual(rejected.state, fresh);
  }
  assert.equal(tick(fresh, start, { ...bid, buyer: "rowan" as "elin" }).refusal, "INVALID_BID");
  assert.equal(tick(fresh, start, { ...bid, order: 1.5 }).refusal, "INVALID_BID");
  assert.equal(tick(fresh, dispatchMs, bid).refusal, "CLOSED");
  assert.equal(tick(fresh, dispatchMs - 1, bid).refusal, null);
});

test("competing buyers cannot spend the same pair, even after the winner loses the reply", () => {
  for (const [winner, other] of [["elin", "toma"], ["toma", "elin"]] as const) {
    const offer = { ...bid, buyer: winner };
    const accepted = tick(fresh, start, offer);
    assert.deepEqual(accepted.state.sale?.escrow, { horses: 2, tokens: 6 });
    assert.equal(accepted.state.stables.rowan.horses, 0);
    assert.equal(accepted.state.stables[winner].tokens, 2);
    assert.equal(balance(accepted.state), 2);
    const rival = tick(restore(accepted.state), start, { ...bid, buyer: other });
    assert.equal(rival.refusal, "SOLD");
    assert.deepEqual(rival.state, accepted.state);
    assert.equal(tick(rival.state, start, { ...offer, order: 8 }).refusal, "SOLD");
    const retry = tick(restore(rival.state), late, offer);
    assert.deepEqual(retry.receipt, accepted.receipt);
    assert.equal(retry.state.sale?.transfer?.to, winner);
    assert.equal(retry.state.sale?.settlement?.to, "rowan");
    assert.equal(retry.state.stables[other].tokens, 8);
    assert.deepEqual(tick(restore(retry.state), late, offer), retry);
  }
});

test("the stored road clock dispatches and settles when both parties skip a day", () => {
  const held = booked();
  assert.deepEqual(held.quote, {
    version: 1, crossingId: "v1:2:2:S", horses: 2, tokens: 6,
    dispatchMs: start + 10_000, arrivalMs: start + 50_000, deadlineMs: start + 60_000,
  });
  assert.equal(tick(held, dispatchMs - 1).state.sale?.dispatch, null);
  const out = tick(held, dispatchMs).state;
  assert.deepEqual(out.sale?.dispatch, { atMs: dispatchMs, dueMs: arrivalMs });
  const waiting = tick(restore(out), arrivalMs - 1).state;
  assert.equal(waiting.sale?.transfer, null);
  assert.equal(waiting.stables.rowan.tokens, 0);
  assert.equal(waiting.stables.elin.horses, 0);
  const arrived = tick(restore(waiting), arrivalMs).state;
  assert.deepEqual(arrived.sale?.transfer, { atMs: arrivalMs, to: "elin", horses: 2 });
  assert.deepEqual(arrived.sale?.settlement, { atMs: arrivalMs, to: "rowan", tokens: 6, outcome: "delivered" });
  assert.deepEqual(arrived.sale?.escrow, { horses: 0, tokens: 0 });
  assert.equal(arrived.stables.elin.horses, 2);
  assert.equal(arrived.stables.rowan.tokens, 6);
  assert.equal(balance(arrived), 2);
  assert.deepEqual(tick(restore(held), late), tick(restore(arrived), late));
});

test("on-time arrival wins a tie, one millisecond late releases the escrow exactly once", () => {
  for (const offset of [-1, 0, 1]) {
    const held = booked(deadlineMs - arrivalMs + offset);
    const settled = tick(restore(held), deadlineMs).state;
    assert.equal(balance(settled), 2);
    assert.equal(settled.sale?.settlement?.outcome, offset > 0 ? "late" : "delivered");
    if (offset > 0) {
      assert.deepEqual(settled.sale?.transfer, { atMs: deadlineMs, to: "rowan", horses: 2 });
      assert.deepEqual(settled.sale?.settlement, { atMs: deadlineMs, to: "elin", tokens: 6, outcome: "late" });
      assert.equal(settled.stables.elin.tokens, 8);
      assert.equal(settled.stables.rowan.horses, 2);
    }
    assert.deepEqual(tick(settled, deadlineMs + 1).state.sale, settled.sale);
    assert.deepEqual(tick(restore(held), late), tick(restore(settled), late));
  }
});

test("a birth at delivery can fill the last stall and trigger a full refund", () => {
  for (const offset of [-1, 0, 1]) {
    const fixture = restore(fresh);
    fixture.stables.elin.horses = horseCapacity(1) - 2;
    fixture.stables.elin.bredFromMs = arrivalMs + offset - EMPTY_SADDLE_MEMORY.firstHorseMs;
    const held = tick(fixture, start, bid).state;
    const arrived = tick(held, arrivalMs).state;
    assert.equal(arrived.sale?.settlement?.outcome, offset <= 0 ? "full" : "delivered");
    assert.equal(arrived.stables.elin.horses, horseCapacity(1) - (offset <= 0 ? 1 : 0));
    assert.equal(arrived.stables.elin.tokens, offset <= 0 ? 8 : 2);
    assert.equal(arrived.stables.rowan.horses, offset <= 0 ? 2 : 0);
    assert.deepEqual(tick(restore(held), late), tick(arrived, late));
  }
});

test("trade records belong to the two parties and public readers see no stock", () => {
  for (const state of [booked(), tick(booked(), arrivalMs).state]) {
    assert.deepEqual(read(state), { crossingId: "v1:2:2:S" });
    const rival = read(state, "toma");
    assert.deepEqual(rival, {
      crossingId: "v1:2:2:S", horses: 0, tokens: 8, capacity: horseCapacity(1), preview: null, offer: null, receipts: null,
    });
    const before = restore(state);
    for (const viewer of ["rowan", "elin"] as const) {
      const view = read(state, viewer);
      assert.ok("receipts" in view && view.receipts);
      assert.deepEqual(view.receipts, state.sale);
      view.receipts.accepted.quote.tokens = 1;
    }
    assert.deepEqual(state, before);
  }
});

test("the Empty Saddle choices affect immediate mounts, never the stable's breeding rate", () => {
  assert.deepEqual(EMPTY_SADDLE_MEMORY, {
    version: 1, dispatchMs: 10_000, arrivalMs: 50_000, deadlineMs: 60_000,
    firstHorseMs: 9_000_000, pairMs: 18_000_000, keep: { home: 2, ally: 0 }, sell: { home: 0, ally: 2 },
  });
  const birth = 3_600_000 / horsesPerHour(1);
  const held = booked();
  for (const n of [1, 2]) {
    assert.equal(tick(held, start + n * birth - 1).state.stables.rowan.horses, n - 1);
    assert.equal(tick(held, start + n * birth).state.stables.rowan.horses, n);
  }
  let active = held;
  for (let time = start; time <= start + 2 * birth; time += 10_000) active = tick(active, time).state;
  assert.deepEqual(active, tick(restore(held), start + 2 * birth).state);
  assert.equal(tick(held, late).state.stables.rowan.horses, horseCapacity(1));
  assert.throws(() => tick(active, start), RangeError);
  assert.throws(() => market(start, { protectPair: false, delayMs: -1 }), RangeError);
  assert.throws(() => market(start, { protectPair: true, quantity: 0.5 }), RangeError);
});
