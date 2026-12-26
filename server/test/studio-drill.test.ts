import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { execFile } from "node:child_process";
import test from "node:test";
import { fileURLToPath } from "node:url";
import { promisify } from "node:util";
import { createWorldHttpServer } from "../src/http.ts";
import { SharedWorldStore, type SharedWorldSnapshot } from "../src/store.ts";
import { startStudioDrill } from "../src/studio-drill.ts";

const ROOT = fileURLToPath(new URL("../../", import.meta.url));
// Use the local launcher's fixture so a drift between it and the Luau
// development policy fails this end-to-end exercise.
const launcher = readFileSync(new URL("../../roblox/start-dev.ps1", import.meta.url), "utf8");
const KEY = launcher.match(/KINGSAGE_ROBLOX_KEY='([^']+)'/)?.[1];
assert.ok(KEY);
const session = (robloxUserId: unknown) => ({ robloxUserId, displayName: "Ignored fixture name" });
const order = (robloxUserId: unknown) => ({
  robloxUserId, commandId: "bad-actor", command: { type: "march.launch", payload: {} },
});
function post(base: string, path: string, body: unknown, key = KEY) {
  return fetch(base + "/api/roblox/" + path, {
    method: "POST", headers: { "content-type": "application/json", "x-kingsage-key": key },
    body: JSON.stringify(body),
  });
}
async function state(base: string) {
  const response = await post(base, "state", { robloxUserIds: [-2, -1, -3, 0, 1, -1.5, "-1"] });
  assert.equal(response.status, 200);
  const { states } = await response.json() as { states: Record<number, SharedWorldSnapshot> };
  assert.deepEqual(Object.keys(states).sort(), ["-1", "-2", "-3"]);
  return states;
}

test("normal server rejects signed simulation IDs even on loopback with the development key", async () => {
  const store = new SharedWorldStore(":memory:");
  const app = createWorldHttpServer({ store, robloxKey: KEY });
  await new Promise<void>(ok => app.server.listen(0, "127.0.0.1", ok));
  try {
    const address = app.server.address();
    assert.ok(address && typeof address !== "string");
    const base = "http://127.0.0.1:" + address.port;
    for (const id of [-1, -2]) {
      assert.equal((await post(base, "session", session(id))).status, 400);
      assert.equal((await post(base, "commands", order(id))).status, 400);
      assert.equal(store.peekRobloxPlayer(id), null);
    }
    const response = await post(base, "state", { robloxUserIds: [-1, -2] });
    assert.deepEqual((await response.json()).states, {});
  } finally { await app.close(); store.close(); }
});

test("drill refuses missing keys, occupied ports, real IDs, invalid IDs and legacy admission", async t => {
  await assert.rejects(startStudioDrill(undefined, 0), /KINGSAGE_ROBLOX_KEY/);
  const app = await startStudioDrill(KEY, 0);
  t.after(app.close);
  const base = app.baseUrl;
  assert.match(base, /^http:\/\/127\.0\.0\.1:\d+$/);
  await assert.rejects(startStudioDrill(KEY, Number(new URL(base).port)), { code: "EADDRINUSE" });
  assert.equal((await fetch(base + "/api/health")).status, 200);
  assert.equal((await fetch(base + "/api/auth/register", { method: "POST" })).status, 404);
  assert.equal((await post(base, "session", session(-1), "wrong")).status, 401);
  for (const id of [1, 0, -99, -1.5, "-1", null]) {
    assert.equal((await post(base, "session", session(id))).status, 400);
    assert.equal((await post(base, "commands", order(id))).status, 400);
  }
  const views = await state(base);
  assert.equal(views[-1].kingdom.id, "kingdom-1");
  assert.equal(views[-2].kingdom.id, "kingdom-5");
  assert.equal(new Set(Object.values(views).map(view => view.player.id)).size, 3);
});

for (const drill of ["lost", "switch"]) test(drill === "switch"
  ? "a fresh client recovers private scout state after lost replies without issuing an order"
  : "a lost scout reply and stale tap send one spy even with a second available", async t => {
  // Local fixture only. The public server still rejects every negative ID.
  t.mock.timers.enable({ apis: ["Date"], now: Date.parse("2026-12-25T08:00:00.413Z") });
  class TwoScouts extends SharedWorldStore {
    override acceptsRobloxUserId(value: unknown): value is number { return value === -1 || value === -2; }
  }
  const store = new TwoScouts(":memory:", { devSeedArmy: { scout: 2 }, devSeedBuildingLevel: 2 });
  const app = createWorldHttpServer({ store, robloxKey: KEY, disableAi: true });
  await new Promise<void>(ok => app.server.listen(0, "127.0.0.1", ok));
  try {
    const address = app.server.address();
    assert.ok(address && typeof address !== "string");
    let commands = 0;
    app.server.on("request", req => { if (req.url?.endsWith("/api/roblox/commands")) commands++; });
    const run = async (phase: "scout" | "rejoin" | "settled") => {
      const { stdout } = await promisify(execFile)("lune", [
        "run", "roblox/scripts/studio-drill-check.luau", "http://127.0.0.1:" + address.port, phase, drill,
      ], { cwd: ROOT, timeout: 60_000 });
      assert.match(stdout, phase === "scout" ? /PASS  three lost receipts, one departure/ : /PASS  private state only/);
    };
    await run("scout");
    const own = store.getSnapshot(store.peekRobloxPlayer(-1)!);
    const other = store.getSnapshot(store.peekRobloxPlayer(-2)!);
    assert.equal(own.marches.length, 1);
    assert.equal(own.marches[0].status, "outbound");
    assert.equal(own.marches[0].army.scout, 1);
    assert.equal(own.world.villages.find(v => v.id === own.kingdom.capitalVillageId)?.army.scout, 1);
    assert.deepEqual(other.marches, []);
    if (drill === "switch") {
      // Separate Lune processes receive no command ID or envelope. This
      // checks the owner view, not durable recovery of a pending receipt.
      const read = () => store.getSnapshot(store.peekRobloxPlayer(-1)!);
      const trip = own.marches[0];
      t.mock.timers.setTime(Date.parse(trip.departedAt) + 5_100);
      await run("rejoin");
      assert.deepEqual(read().marches, [trip]);
      t.mock.timers.setTime(Date.parse(trip.arrivesAt));
      t.mock.timers.setTime(Date.parse(read().marches[0].arrivesAt));
      await run("settled");
      const end = read();
      assert.equal(end.player.id, own.player.id);
      assert.deepEqual(end.marches.map(m => [m.id, m.status]), [[trip.id, "complete"]]);
      assert.equal(end.world.villages.find(v => v.id === trip.fromVillageId)?.army.scout, 2);
      assert.equal(commands, 3, "a fresh client resubmitted an order");
    }
  } finally { await app.close(); store.close(); }
});

for (const drill of ["steady", "levy", "recall"]) test(drill === "recall"
  ? "lost recall reply turns one army, clears the watch and returns every fighter once"
  : `simulated War tab, reversed rejoin and Take field with ${drill === "levy" ? "stale" : "current"} intel`, async t => {
  t.mock.timers.enable({ apis: ["Date"], now: Date.parse("2026-12-25T08:00:00.413Z") });
  const app = await startStudioDrill(KEY, 0);
  try {
    const base = app.baseUrl;
    const exercise = async (phase: "scout" | "attack" | "contact" | "recover" | "recall" | "field") => {
      const { stdout } = await promisify(execFile)("lune", [
        "run", "roblox/scripts/studio-drill-check.luau", base, phase, drill,
      ], { cwd: ROOT, timeout: 60_000 });
      assert.match(stdout, /PASS  two simulated clients/);
    };
    await exercise("scout");
    const away = await state(base);
    assert.equal(away[-1].marches.length, 1);
    assert.equal(away[-1].marches[0].kind, "scout");
    assert.equal(away[-2].recruitmentJobs.length, drill === "levy" ? 1 : 0);
    t.mock.timers.setTime(Date.parse(away[-1].marches[0].arrivesAt));
    const report = await state(base);
    assert.equal(report[-1].scoutReports.length, 1);
    t.mock.timers.setTime(Date.parse(report[-1].marches[0].arrivesAt));
    await exercise("attack");
    const launched = await state(base);
    for (const id of [-1, -2, -3]) assert.equal(launched[id].player.id, away[id].player.id);
    const attacks = launched[-1].marches.filter(m => m.kind === "attack");
    assert.equal(attacks.length, 1);
    const [march] = attacks;
    assert.equal(march.route, "woods");
    assert.equal(march.army.axe, 24);
    assert.equal(march.targetVillageId, launched[-2].kingdom.capitalVillageId);
    assert.equal(Date.parse(march.arrivesAt) - Date.now(), 34_000);
    t.mock.timers.setTime(Date.parse(march.departedAt) + 24_999);
    const seen = await state(base);
    assert.equal(seen[-2].watchReports.length, 1);
    assert.equal(seen[-2].watchReports[0].targetVillageId, march.targetVillageId);
    assert.deepEqual(seen[-1].watchReports, []);
    assert.deepEqual(seen[-3].watchReports, []);
    assert.ok(!JSON.stringify([seen[-2], seen[-3]]).includes(march.id));
    if (drill === "recall") {
      // As in the lost-scout case, advance only the transport clock during
      // retries. The world turns the column at precisely t+24.999s.
      await exercise("recall");
      const homeAt = Date.now() + (Date.now() - Date.parse(march.departedAt));
      const origin = (view: SharedWorldSnapshot) => view.world.villages.find(v => v.id === march.fromVillageId)!;
      for (const ms of [homeAt - 1, homeAt, homeAt + 1]) {
        t.mock.timers.setTime(ms);
        const views = await state(base);
        const [trip, ...others] = views[-1].marches.filter(m => m.kind === "attack");
        assert.equal(others.length, 0);
        assert.equal(trip.id, march.id);
        assert.equal(Date.parse(trip.arrivesAt), homeAt);
        assert.equal(trip.status, ms < homeAt ? "returning" : "complete");
        assert.equal(origin(views[-1]).army.axe, ms < homeAt ? 0 : 24);
        for (const seat of [-2, -3]) {
          assert.deepEqual(views[seat].watchReports, []);
          assert.deepEqual(views[seat].battleSessions, []);
          assert.ok(!JSON.stringify(views[seat]).includes(march.id));
        }
      }
      return;
    }
    // A scout observes the garrison at t+12s. Elin's optional militia joins
    // later, before contact. The same button must now reject the stale report.
    t.mock.timers.setTime(Date.parse(march.arrivesAt));
    await exercise("contact");
    const gate = await state(base);
    const guard = gate[-2].world.villages.find(v => v.id === march.targetVillageId)!;
    assert.equal(gate[-1].scoutReports[0].observedArmy.militia, 0);
    assert.equal(guard.army.militia, drill === "levy" ? 1 : 0);
    assert.equal(gate[-1].battleSessions.length, drill === "levy" ? 0 : 1);
    if (drill === "steady") {
      // The local standards respond to a confirmed count. Neither the
      // squad nor the order point is part of the shared battle view.
      const battle = gate[-1].battleSessions[0];
      assert.equal(battle.status, "open");
      assert.equal(battle.acceptedOrders, 0);
      const giveOrder = (actor: number) => post(base, "commands", {
        robloxUserId: actor, commandId: "field-order-" + actor, expectedWorldVersion: gate[-1].world.version,
        command: { type: "battle.order", payload: {
          battleId: battle.id, sequence: 1, squad: "vanguard", x: 1367, y: 3529, atMs: 0,
        } },
      });
      assert.equal((await giveOrder(-2)).status, 409);
      assert.equal((await state(base))[-2].battleSessions[0].acceptedOrders, 0);
      assert.equal((await giveOrder(-1)).status, 200);
      assert.equal((await giveOrder(-1)).status, 200);
      const orders = await state(base);
      for (const actor of [-1, -2]) {
        assert.deepEqual(orders[actor].battleSessions, [{ ...battle, acceptedOrders: 1 }]);
      }
      assert.deepEqual(orders[-3].battleSessions, []);
      assert.ok(!JSON.stringify(orders[-3]).includes(battle.id));
      // Lose all three replies to the next order. A stale tap must never
      // spend another slot merely because the authority names it.
      await exercise("field");
      const afterLoss = await state(base);
      for (const actor of [-1, -2]) {
        assert.deepEqual(afterLoss[actor].battleSessions, [{ ...battle, acceptedOrders: 2 }]);
      }
      assert.deepEqual(afterLoss[-3].battleSessions, []);
      assert.ok(!JSON.stringify(afterLoss[-3]).includes(battle.id));
    }
    assert.deepEqual(gate[-3].battleSessions, []);
    if (drill === "levy") {
      // The rejection hasn't released the garrison or committed another army.
      assert.equal(gate[-2].watchReports[0].status, "at_walls");
      const retry = gate[-1].marches.find(m => m.kind === "scout" && m.status === "outbound")!;
      assert.equal(retry.army.scout, 1);
      t.mock.timers.setTime(Date.parse(retry.arrivesAt));
      const updated = await state(base);
      assert.equal(updated[-1].scoutReports[0].observedArmy.militia, 1);
      assert.notEqual(updated[-1].scoutReports[0].id, report[-1].scoutReports[0].id);
      await exercise("recover");
      const recovered = await state(base);
      assert.equal(recovered[-1].marches.filter(m => m.kind === "attack").length, 1);
      assert.equal(recovered[-1].battleSessions.length, 1);
      assert.equal(recovered[-1].battleSessions[0].marchId, march.id);
      assert.equal(recovered[-1].battleSessions[0].status, "open");
      assert.deepEqual(recovered[-2].watchReports, []);
      assert.deepEqual(recovered[-3].battleSessions, []);
    }
  } finally { await app.close(); }
  const fresh = await startStudioDrill(KEY, 0);
  try {
    const next = await state(fresh.baseUrl);
    assert.deepEqual(next[-1].marches, []);
    assert.deepEqual(next[-1].scoutReports, []);
    assert.deepEqual(next[-2].watchReports, []);
  } finally { await fresh.close(); }
});

test("the development launcher actually enters the CLI and refuses a missing fixture", async () => {
  // Imports above must stay inert. An accidentally skipped entry point would
  // exit successfully without ever reaching the fixture check.
  await assert.rejects(promisify(execFile)(process.execPath, [
    "--experimental-strip-types", "src/studio-drill.ts",
  ], {
    cwd: fileURLToPath(new URL("../", import.meta.url)),
    env: { ...process.env, KINGSAGE_ROBLOX_KEY: "" },
    timeout: 15_000,
  }), /Set KINGSAGE_ROBLOX_KEY to the local development key/);
});
