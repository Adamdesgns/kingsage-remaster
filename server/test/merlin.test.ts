import assert from "node:assert/strict";
import test from "node:test";
import { emptyArmy } from "../../packages/game-core/src/index.ts";
import { createWorldHttpServer } from "../src/http.ts";
import { SharedWorldStore, type SharedWorldSnapshot } from "../src/store.ts";

test("Merlin shares only historical timings across two kingdoms without moving troops or writing state", async (t) => {
  const store = new SharedWorldStore(":memory:", {
    now: () => new Date("2026-12-25T13:14:15.321Z"),
    marchDurationMs: 333, // The dev clock for real orders must not compress Arthur's memory.
  });
  const robloxKey = "merlin-local-test-only";
  const app = createWorldHttpServer({ store, robloxKey });
  t.after(async () => {
    await app.close();
    store.close();
  });
  const { player } = store.linkRobloxPlayer({ robloxUserId: 81, displayName: "Gareth" });
  store.linkRobloxPlayer({ robloxUserId: 82, displayName: "Elaine" });
  // A slower real army would change the lesson if the projection used the current garrison.
  const army = { ...emptyArmy(), ram: 3 };
  store.db.prepare("UPDATE local_villages SET army_json = ? WHERE kingdom_id = ?")
    .run(JSON.stringify(army), player.kingdomId);
  const changes = () => store.db.prepare("SELECT total_changes() AS n").get()?.n;
  const before = changes();

  await new Promise<void>((resolve) => app.server.listen(0, "127.0.0.1", resolve));
  const address = app.server.address();
  assert.ok(address && typeof address !== "string");
  const response = await fetch(`http://127.0.0.1:${address.port}/api/roblox/state`, {
    method: "POST",
    headers: { "content-type": "application/json", "x-kingsage-key": robloxKey },
    body: JSON.stringify({ robloxUserIds: [81, 82] }),
  });
  assert.equal(response.status, 200);
  const { states } = await response.json() as { states: Record<number, SharedWorldSnapshot> };
  for (const id of [81, 82]) {
    const snapshot = states[id];
    assert.deepEqual(snapshot.merlinMemory, {
      version: 1,
      ferryMs: 30_000,
      chainMs: 15_000,
      road: { arrivalMs: 25_000, spottedMs: 6_250 },
      woods: { arrivalMs: 34_000, spottedMs: 22_000 },
    });
    assert.deepEqual(snapshot.merlinBeacon, states[81].merlinBeacon);
    assert.deepEqual(snapshot.merlinBeacon.moments.map(m => m.best), ["oak", "oak", "ash"]);
    assert.deepEqual(Object.keys(snapshot.merlinBeacon.moments[0]).sort(), ["ash", "best", "latestMs", "oak", "remainingMs"]);
    const garrison = snapshot.world.villages.find((v) => v.kingdomId === player.kingdomId)?.army;
    assert.deepEqual(garrison, id === 81 ? army : emptyArmy());
    assert.deepEqual(snapshot.marches, []);
    assert.deepEqual(snapshot.watchReports, []);
  }
  assert.equal(changes(), before);
});
