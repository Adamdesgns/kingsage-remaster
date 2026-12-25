/**
 * D-03 candidate. One isolated loss, one reserved plot and one private
 * rebuild task. This is an offline policy exercise. The writer supplies
 * the post-loss world, profile and clock. No account or live command path.
 */
import { emptyArmy, type PlayerId, type WorldState } from "./contracts.ts";
import { troopCost } from "./economy.ts";
import { proposedOpeningStarter, stageFoundingRehearsal, type TrialRegion } from "./founding-rehearsal.ts";
import { rehearseOpening, startOpeningRehearsal } from "./opening-rehearsal.ts";
import { resolvePracticeSiege } from "./practice-siege.ts";
import { defenseDrill } from "./standing-practice.ts";

type Opening = ReturnType<typeof startOpeningRehearsal>;
type Origin = { milestones: string[]; cosmetics: string[] };

export function stageRecovery(world: WorldState, owner: PlayerId, region: TrialRegion, history: Origin, atMs: number) {
  if (!Number.isSafeInteger(atMs) || atMs < 0) throw new RangeError("Invalid recovery time");
  if (typeof owner !== "string" || !owner.trim()) throw new RangeError("Missing ruler");
  const realm = world.kingdoms.find(k => k.controllerPlayerId === owner && k.seatKind === "human");
  if (!realm || realm.alive || world.villages.some(v => v.kingdomId === realm.id)) {
    throw new RangeError("A confirmed final loss is required");
  }
  const trial = stageFoundingRehearsal(world, [region]);
  const area = trial.regions[0];
  const site = trial.active && area.slots > 0 ? area.sites[0] ?? null : null;
  return {
    version: 1 as const, clock: atMs, owner, worldId: world.id, kingdomId: realm.id, lostCity: realm.capitalVillageId,
    history: structuredClone(history), victories: realm.warVictoryPoints, conquests: realm.villagesConquered,
    site: structuredClone(site), used: false, home: null as Opening | null,
  };
}

type Recovery = ReturnType<typeof stageRecovery>;
type Choice = "return" | "train" | "practice" | "visit";

/** This reservation cannot mint a founding grant. The only supplies are
 * bound to a single militia order. No trading, export or inherited queues. */
function rebuild(state: Recovery, atMs: number) {
  const shelter = proposedOpeningStarter();
  shelter.army = emptyArmy();
  shelter.unclaimed = { wood: 0, stone: 0, iron: 0 };
  shelter.resources = troopCost("militia", 1);
  shelter.tutorial.milestones = [...state.history.milestones];
  return startOpeningRehearsal(atMs, shelter);
}

export function visitRecovery(saved: Recovery, viewer: PlayerId, atMs: number, action: Choice = "visit") {
  if (viewer !== saved.owner) return { state: saved, view: null };
  if (saved.version !== 1 || !Number.isSafeInteger(saved.clock) || !Number.isSafeInteger(atMs)
      || atMs < saved.clock || !["return", "train", "practice", "visit"].includes(action)) {
    throw new RangeError("Invalid recovery visit");
  }
  const state = structuredClone(saved);
  state.clock = atMs;
  if (state.site && !state.used && action === "return") {
    state.home = rebuild(state, atMs);
    state.used = true;
  }
  if (state.home) {
    const command = action === "train" ? { id: "rebuild-militia", action: "militia" as const } : undefined;
    state.home = rehearseOpening(state.home, atMs, command).state;
  }
  const order = state.home?.receipts[0] ?? null;
  const guards = state.home?.city.army.militia ?? 0;
  const next = state.home ? (guards ? "practice" : order ? "wait" : "train")
    : !state.used && state.site ? "return" : "review";
  const view = {
    status: state.home ? "sheltered" : state.used ? "further_review" : state.site ? "offered" : "no_plot",
    kingdomId: state.kingdomId, lostCity: state.lostCity, history: state.history,
    victories: state.victories, conquests: state.conquests, site: state.home ? state.site : null,
    shield: state.home?.city.shield.active ?? false,
    guards, order, next,
    practice: action === "practice" && state.home
      ? resolvePracticeSiege(defenseDrill({ wave: 1, post: "guardGate" })) : null,
  };
  return { state, view: structuredClone(view) };
}

/** Only the trusted fixture can record another defeat. Keep the original
 * recovery spent. A second package is a separate decision for the owner. */
export function recordRepeatLoss(saved: Recovery, atMs: number) {
  if (!saved.home || !Number.isSafeInteger(saved.clock) || !Number.isSafeInteger(atMs) || atMs < saved.clock) {
    throw new RangeError("No active shelter");
  }
  return { ...structuredClone(saved), clock: atMs, home: null };
}
