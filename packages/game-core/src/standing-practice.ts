/**
 * The King Who Waited. One offline Ring Fort watch, one sealed order.
 * Story times belong to the caller. No village, account or live lock rule.
 * Inputs are trusted rehearsal snapshots, never commands from a player.
 */
import { isDeepStrictEqual } from "node:util";
import { consistentPracticeLosses, resolvePracticeSiege, type PracticeSiegeRequest, type PracticeSiegeResult } from "./practice-siege.ts";

type Wave = 1 | 2;
type Post = "guardGate" | "holdKeep";
export type StandingOrder = { version: 1; wave: Wave; orderId: number; post: Post };
type Seal = { order: StandingOrder; acceptedMs: number; plan: PracticeSiegeRequest };
type Replay = { version: 1; orderId: number; resolvedMs: number; result: PracticeSiegeResult };
type Watch = { wave: Wave; supperMs: number; bellMs: number; dawnMs: number };
export type StandingPractice = Watch & {
  version: 1;
  clockMs: number;
  seal: Seal | null;
  replay: Replay | null;
};

// This small fixture is checked against DefenseDrill.orders in both waves
// by scripts/check-standing-practice.mjs. Core tests need no Roblox runtime.
export function defenseDrill({ wave, post }: Pick<StandingOrder, "wave" | "post">): PracticeSiegeRequest {
  const line = (...points: [number, number][]) => points.map(([x, y]) => ({ x, y }));
  return {
    version: 1, defensePlan: post,
    objectives: wave === 1
      ? { vanguard: "gate", archers: "westTower", riders: "eastTower" }
      : { vanguard: "keep", archers: "gate", riders: "gate" },
    routes: {
      vanguard: line([50, 5], [50, 34], [50, 88]),
      archers: wave === 1
        ? line([10, 5], [28, 34], [28, 48], [50, 88])
        : line([10, 5], [50, 34], [50, 88]),
      riders: wave === 1
        ? line([90, 5], [72, 34], [50, 34], [72, 48], [50, 88])
        : line([90, 5], [50, 34], [50, 88]),
    },
  };
}

function checkOrder(order: StandingOrder, wave: Wave) {
  if (!order || order.version !== 1 || order.wave !== wave || !Number.isSafeInteger(order.orderId)
      || order.orderId < 1 || (order.post !== "guardGate" && order.post !== "holdKeep")
      || Object.keys(order).length !== 4) throw new RangeError("Invalid standing order");
}

function checkWatch({ wave, supperMs, bellMs, dawnMs }: Watch) {
  if ((wave !== 1 && wave !== 2) || ![supperMs, bellMs, dawnMs].every(Number.isSafeInteger)
      || supperMs < 0 || supperMs >= bellMs || bellMs >= dawnMs) throw new RangeError("Invalid watch");
}

export function startStandingPractice(watch: Watch): StandingPractice {
  checkWatch(watch);
  const { wave, supperMs, bellMs, dawnMs } = watch;
  return { version: 1, wave, supperMs, bellMs, dawnMs, clockMs: supperMs, seal: null, replay: null };
}

/** Validate links in the saved record without running the battle again. */
function checkSnapshot(saved: StandingPractice) {
  if (saved?.version !== 1) throw new RangeError("Invalid standing practice version");
  checkWatch(saved);
  const { clockMs, supperMs, bellMs, dawnMs, seal, replay } = saved;
  if (!Number.isSafeInteger(clockMs) || clockMs < supperMs) throw new RangeError("Invalid saved clock");
  if (seal !== null) {
    checkOrder(seal?.order, saved.wave);
    if (!Number.isSafeInteger(seal.acceptedMs) || seal.acceptedMs < supperMs || seal.acceptedMs >= bellMs
        || seal.acceptedMs > clockMs || !isDeepStrictEqual(seal.plan, defenseDrill(seal.order))) {
      throw new RangeError("Invalid sealed plan");
    }
  }
  if (!seal || clockMs < dawnMs) {
    if (replay !== null) throw new RangeError("Unexpected replay");
    return;
  }
  const result = replay?.result;
  if (replay?.version !== 1 || replay.orderId !== seal.order.orderId || replay.resolvedMs !== dawnMs
      || result?.mode !== "practice" || !isDeepStrictEqual(result.validated, seal.plan)
      || !Array.isArray(result.phaseEvents) || !result.phaseEvents.length
      || result.phaseEvents.some((entry) => typeof entry?.text !== "string" || typeof entry.code !== "string")
      || !isDeepStrictEqual(result.reasons, result.phaseEvents.map((entry) => entry.text))
      || !consistentPracticeLosses(result)
      || (result.outcome !== "attackerWin" && result.outcome !== "defenderWin")
      || result.phaseEvents.at(-1)?.code !== (result.outcome === "attackerWin" ? "siegeWon" : "siegeLost")) {
    throw new RangeError("Invalid standing replay");
  }
}

/** A seal is final. The bell closes empty posts too. A missed watch with no
 * accepted order has no invented defense or result. Dawn precedes a retry. */
export function advanceStandingPractice(saved: StandingPractice, nowMs: number, offer?: StandingOrder) {
  checkSnapshot(saved);
  if (!Number.isSafeInteger(nowMs) || nowMs < saved.clockMs) throw new RangeError("Invalid practice clock");
  if (offer !== undefined) checkOrder(offer, saved.wave);
  const state = structuredClone(saved);
  state.clockMs = nowMs;
  if (state.seal && !state.replay && nowMs >= state.dawnMs) {
    state.replay = {
      version: 1, orderId: state.seal.order.orderId, resolvedMs: state.dawnMs,
      result: resolvePracticeSiege(state.seal.plan),
    };
  }
  if (offer === undefined) return { state, refusal: null };
  if (state.seal?.order.orderId === offer.orderId) {
    return { state, refusal: state.seal.order.post === offer.post ? null : "ORDER_CONFLICT" as const };
  }
  if (nowMs >= state.bellMs) return { state, refusal: "TOO_LATE" as const };
  if (state.seal) return { state, refusal: "SEALED" as const };
  state.seal = { order: { ...offer }, acceptedMs: nowMs, plan: defenseDrill(offer) };
  return { state, refusal: null };
}

/** A viewer receives a copy of the recorded events, including their wording.
 * Looking up the wrong order cannot disclose a different watch. */
export function readStandingReplay(saved: StandingPractice, orderId: number): Replay | null {
  checkSnapshot(saved);
  return saved.replay?.orderId === orderId ? structuredClone(saved.replay) : null;
}
