import assert from "node:assert/strict";
import test from "node:test";
import {
  createFrontierRepair, contributeToRepair as give, setRepairListing as list,
  readFrontierRepair as read, quoteRepairRoad as quote, LAKE_MEMORY, type FrontierRepair,
} from "../src/frontier-repair.ts";
import { quoteWinterRoad, WINTER_MEMORY } from "../src/frontier-winter.ts";
import { sampleFrontierTravel } from "../src/frontier-travel.ts";

// Cross a UTC year boundary between the two contributions.
const start = Date.UTC(2025, 11, 31, 23, 59, 45);
const done = start + 15_000;
const expiresMs = done + 1;
const late = Date.UTC(2028, 0, 1);
const fresh = createFrontierRepair(start);
const first = { role: "ferryman", order: 1, expiresMs } as const;
const second = { role: "captain", order: 1, expiresMs } as const;
const crossingId = "v1:2:2:S";
const stones = { crossingId, structure: "stepping-stones", plaque: null };
const bridge = { crossingId, structure: "bridge", plaque: { year: 2026, names: [] } };
const reload = (ledger: FrontierRepair): FrontierRepair => JSON.parse(JSON.stringify(ledger));
const partial = () => give(fresh, first, start).ledger;
const finished = () => give(partial(), second, done).ledger;

test("losing either reply still spends two bundles once and commits the original completion date", () => {
  const sent = give(fresh, first, start);
  const retry = give(reload(sent.ledger), first, done);
  assert.deepEqual(retry.receipt, { ...first, crossingId, acceptedMs: start, bundles: 1 });
  assert.deepEqual(retry.receipt, sent.receipt);
  assert.equal(retry.ledger.completedMs, null);
  assert.equal(give(retry.ledger, { ...first, order: 2 }, done).refusal, "ALREADY_GAVE");
  const built = give(reload(retry.ledger), second, done);
  assert.deepEqual(built.ledger, finished());
  assert.equal(built.ledger.completedMs, done);
  assert.deepEqual(built.ledger.stock, { ferryman: 1, captain: 0, scout: 1, scholar: 0 });
  const replay = give(reload(built.ledger), second, late);
  assert.deepEqual(replay.receipt, built.receipt);
  assert.deepEqual(replay.ledger, { ...built.ledger, clockMs: late });
  assert.deepEqual(read(replay.ledger), bridge);
  const extra = give(replay.ledger, { role: "scout", order: 2, expiresMs: late + 1 }, late);
  assert.equal(extra.refusal, "COMPLETE");
  assert.deepEqual(extra.ledger, replay.ledger);
  assert.deepEqual(fresh, createFrontierRepair(start));
});

test("no credit for an empty store or a late offer, but a fresh offer can finish the repair", () => {
  const pending = partial();
  const empty = give(pending, { ...second, role: "scholar" }, start);
  assert.equal(empty.refusal, "NO_STOCK");
  assert.deepEqual(empty.ledger, pending);
  for (const now of [expiresMs, expiresMs + 1]) {
    const expired = give(pending, second, now);
    assert.equal(expired.refusal, "EXPIRED");
    assert.equal(expired.receipt, null);
    assert.deepEqual(expired.ledger, { ...pending, clockMs: now });
    assert.deepEqual(read(expired.ledger), stones);
    const renewed = give(expired.ledger, { ...second, order: 2, expiresMs: now + 1 }, now);
    assert.equal(renewed.ledger.completedMs, now);
  }
  assert.throws(() => give(pending, { ...second, role: "toString" as "captain" }, start), RangeError);
  assert.throws(() => give(pending, second, start - 1), RangeError);
});

test("a late visitor sees only the year and consenting names, never a private receipt", () => {
  const offer = { ...first, label: "ignored", visible: true };
  const sent = give(fresh, offer, start);
  assert.deepEqual(sent.receipt, { ...first, crossingId, acceptedMs: start, bundles: 1 });
  assert.deepEqual(sent.ledger.listings, {});
  const consent = list(sent.ledger, "ferryman", true, 0);
  assert.deepEqual(read(consent), stones);
  const built = give(consent, second, done).ledger;
  const saved = JSON.stringify(built);
  const expected = { ...bridge, plaque: { year: 2026, names: ["Rhys"] } };
  assert.deepEqual(read(reload(built)), expected);
  assert.deepEqual(read(built, "captain"), {
    ...expected, stock: 0, receipt: { ...second, crossingId, acceptedMs: done, bundles: 1 },
    listing: { revision: 0, visible: false },
  });
  assert.deepEqual(read(built, "scout"), {
    ...expected, stock: 1, receipt: null, listing: { visible: false, revision: 0 },
  });
  const personal = read(built, "ferryman");
  assert.ok("receipt" in personal && personal.receipt);
  personal.receipt.acceptedMs = 1;
  personal.plaque!.names.length = 0;
  assert.equal(JSON.stringify(built), saved);
  assert.throws(() => list(built, "scout", true, 0), RangeError);
});

test("withdrawing a name survives old replies and leaves the bridge and private receipts alone", () => {
  const both = list(list(finished(), "captain", true, 0), "ferryman", true, 0);
  assert.deepEqual(read(both).plaque?.names, ["Rhys", "Elin"]);
  const withdrawn = list(reload(both), "captain", false, 1);
  assert.throws(() => list(withdrawn, "captain", true, 0), /Stale/);
  const replay = give(reload(withdrawn), second, late);
  assert.deepEqual(read(replay.ledger), { ...bridge, plaque: { year: 2026, names: ["Rhys"] } });
  assert.deepEqual(replay.ledger.receipts, both.receipts);
  assert.deepEqual(replay.ledger.stock, both.stock);
  assert.equal(replay.ledger.completedMs, done);
});

test("two volunteers at the same instant cannot both supply the final bundle", () => {
  for (const [winner, other] of [["captain", "scout"], ["scout", "captain"]] as const) {
    const accepted = give(reload(partial()), { ...second, role: winner }, done);
    const refused = give(reload(accepted.ledger), { ...second, role: other }, done);
    assert.equal(refused.refusal, "COMPLETE");
    assert.deepEqual(refused.ledger, accepted.ledger);
    assert.equal(refused.ledger.stock[winner], 0);
    assert.equal(refused.ledger.stock[other], 1);
    assert.deepEqual(read(refused.ledger), bridge);
  }
});

test("only new trips over the repaired stones lose their wait, and no trip beats its dry schedule", () => {
  const after = finished();
  const before = quote(partial(), "center", done);
  const saved = JSON.stringify(before);
  assert.equal(before.arrivesMs - done, 311_000);
  assert.deepEqual(quote(after, "center", done), quoteWinterRoad("center", done));
  const retry = give(after, second, done).ledger;
  assert.equal(quote(retry, "center", done).arrivesMs - done, 131_000);
  assert.equal(sampleFrontierTravel(before, done + 131_000).phase, "travelling");
  assert.equal(JSON.stringify(before), saved);
  for (const road of ["west", "east"] as const) assert.deepEqual(quote(after, road, done), quote(fresh, road, done));
  const atClearance = start + WINTER_MEMORY.deadlineMs - quoteWinterRoad("center", 0).legs[1].startsMs;
  assert.equal(quote(fresh, "center", atClearance - 1).arrivesMs - quote(after, "center", atClearance - 1).arrivesMs, 180_000);
  assert.deepEqual(quote(after, "center", atClearance), quote(fresh, "center", atClearance));
  assert.deepEqual(quote(after, "center", late), quote(fresh, "center", late));
  assert.throws(() => quote(after, "center", done - 1), RangeError);
});

test("The Lake's Debt compares the same departure and discloses only travel times", () => {
  assert.deepEqual(LAKE_MEMORY, {
    version: 1, clearsMs: 280_000,
    early: {
      departureMs: 15_000,
      south: { bankMs: 25_070, stonesMs: 311_000, bridgeMs: 131_000 },
      north: { bankMs: 104_609, stonesMs: 311_000, bridgeMs: 131_000 },
    },
    late: {
      departureMs: 180_000,
      south: { bankMs: 25_070, stonesMs: 311_000, bridgeMs: 131_000 },
      north: { bankMs: 104_609, stonesMs: 131_000, bridgeMs: 131_000 },
    },
  });
  assert.ok(Object.isFrozen(LAKE_MEMORY) && Object.isFrozen(LAKE_MEMORY.late) && Object.isFrozen(LAKE_MEMORY.late.north));
});

test("the three roads reverse through the same atlas crossings before weather is applied", () => {
  const built = finished();
  for (const road of ["west", "center", "east"] as const) {
    const out = quoteWinterRoad(road, done);
    const back = quoteWinterRoad(road, done, undefined, "north");
    assert.deepEqual(quote(built, road, done, "south"), out);
    assert.deepEqual(quote(built, road, done), out);
    assert.deepEqual(quote(built, road, done, "north"), back);
    if (road !== "center") assert.deepEqual(quote(fresh, road, done, "north"), back);
    assert.equal(back.arrivesMs, out.arrivesMs);
    assert.equal(back.legs.length, out.legs.length);
    for (const [i, leg] of back.legs.entries()) {
      const opposite = out.legs.at(-i - 1)!;
      assert.deepEqual(leg.from, opposite.to);
      assert.deepEqual(leg.to, opposite.from);
      assert.deepEqual(leg.crossing, opposite.crossing);
    }
  }
  assert.throws(() => quote(built, "center", done, "up" as "north"), RangeError);
});

test("the two banks have distinct wait positions and exact last flooded departures", () => {
  const pending = partial();
  const built = finished();
  for (const [direction, bank, entryMs, firstClear] of [
    ["south", "v1:2:2", 25_070, 254_930], ["north", "v1:2:3", 104_609, 175_391],
  ] as const) {
    const prior = quote(pending, "center", done, direction);
    const unlocked = quote(built, "center", done, direction);
    const crossing = unlocked.legs.find((leg) => leg.crossing?.id === crossingId)!;
    assert.equal(crossing.startsMs, done + entryMs);
    assert.equal(crossing.from.regionId, bank);
    for (const offset of [0, 179_999]) {
      const waiting = sampleFrontierTravel(prior, crossing.startsMs + offset);
      assert.equal(waiting.regionId, bank);
      assert.deepEqual(waiting.global, crossing.from.global);
    }
    assert.equal(sampleFrontierTravel(prior, crossing.startsMs + 180_000).crossingId, crossingId);
    assert.equal(sampleFrontierTravel(unlocked, crossing.startsMs).crossingId, crossingId);
    for (const offset of [-1, 0, 1]) {
      const departure = start + firstClear + offset;
      const old = quote(pending, "center", departure, direction);
      const repaired = quote(built, "center", departure, direction);
      assert.equal(old.arrivesMs - repaired.arrivesMs, offset < 0 ? 180_000 : 0);
      const forecast = { rainMs: crossing.startsMs + offset, clearsMs: start + WINTER_MEMORY.deadlineMs };
      const winter = quoteWinterRoad("center", done, forecast, direction);
      assert.equal(winter.arrivesMs - unlocked.arrivesMs, offset <= 0 ? 180_000 : 0);
    }
    assert.equal(prior.arrivesMs, done + 311_000, "the accepted wet trip is still on its original clock");
  }
});
