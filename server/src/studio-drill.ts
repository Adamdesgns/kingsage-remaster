// Standalone Server & Clients exercise. The normal entry point never imports
// this file. No account mapping, file-backed database or configurable host.
import { pathToFileURL } from "node:url";
import { once } from "node:events";
import { createWorldHttpServer } from "./http.ts";
import { SharedWorldStore } from "./store.ts";

// Reserve Emberfall seats 1 and 5 for the two close rivals, even if clients
// connect in reverse order. A third screen can watch from a separate realm.
const seats = new Map([
  [-1, "Rowan"], [-3, "Bryn"], [-4, "Elm"], [-5, "Yew"], [-2, "Elin"],
]);

class DrillWorld extends SharedWorldStore {
  constructor() {
    super(":memory:", { devSeedArmy: { axe: 24, scout: 1 }, devSeedBuildingLevel: 2 });
    for (const [robloxUserId, displayName] of seats) this.linkRobloxPlayer({ robloxUserId, displayName });
  }

  override acceptsRobloxUserId(value: unknown): value is number {
    return typeof value === "number" && seats.has(value);
  }
}

export async function startStudioDrill(robloxKey: string | undefined, port = 4178) {
  if (!robloxKey?.trim()) throw new Error("Set KINGSAGE_ROBLOX_KEY to the local development key.");
  if (!Number.isInteger(port) || port < 0 || port > 65535) throw new Error("Invalid loopback port.");
  const store = new DrillWorld();
  const app = createWorldHttpServer({ store, robloxKey, disableAi: true });
  async function close() {
    try { await app.close(); } finally { store.close(); }
  }
  try {
    app.server.listen(port, "127.0.0.1");
    await once(app.server, "listening");
    const address = app.server.address();
    if (!address || typeof address === "string") throw new Error("No loopback listener.");
    return { baseUrl: `http://127.0.0.1:${address.port}`, close };
  } catch (error) {
    // A port conflict must leave the pre-existing listener alone.
    await close().catch(() => {});
    throw error;
  }
}

// The launcher also supports the early Node 24 builds without import.meta.main.
if (process.argv[1] && pathToFileURL(process.argv[1]).href === import.meta.url) {
  const drill = await startStudioDrill(process.env.KINGSAGE_ROBLOX_KEY);
  console.log(`Kingsmarch Studio drill listening at ${drill.baseUrl}/`);
  console.log("Use Server & Clients with two or three clients.");
  console.log("This local world disappears when stopped. Only simulated players can join.");
  process.once("SIGINT", () => void drill.close());
  process.once("SIGTERM", () => void drill.close());
}
