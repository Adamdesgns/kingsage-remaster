/**
 * D-02 / OPEN-21, one disposable pair of fictional founders. The trusted
 * harness serializes proposals and supplies the clock. Public geography
 * instead of hostile scouting is a policy question for Adam. This exercise
 * has no connection to a live march, a battle, or the scout report table.
 */
import { isDeepStrictEqual } from "node:util";
import type { Army, AttackRoute, PlayerId } from "./contracts.ts";
import { TROOPS, TROOP_ORDER } from "./economy.ts";
import type { rehearseAdmissions } from "./founding-rehearsal.ts";
import { attackSchedule, distanceBetween, subtractArmy } from "./warfare.ts";

type Admission = ReturnType<typeof rehearseAdmissions>["state"];
type Draft = { city: string; army: Army; route: AttackRoute };
type City = { owner: PlayerId; city: string; army: Army; shield: boolean; besieged: boolean };
type MapPoint = { city: string; region: string; x: number; y: number };
type Terms = {
  version: 1; id: string; world: string; deadline: number;
  map: MapPoint[]; intel: "public map only"; shield: "both end on joint acceptance";
  order: Draft & { target: string }; guard: Army;
  travelMs: number; sightingMs: number;
};
type Receipt = Terms["order"] & { id: string; departedMs: number; arrivesMs: number; spottedMs: number };
type Side = { owner: PlayerId; terms: Terms; confirmed: boolean; receipt: Receipt | null };
type Status = "open" | "withdrawn" | "expired" | "invalidated" | "accepted";
type Challenge = { clock: number; status: Status; cities: City[]; sides: Side[] };
type Answer = { kind: "confirm"; terms: Terms } | { kind: "withdraw" };

function clock(value: number) {
  if (!Number.isSafeInteger(value) || value < 0) throw new RangeError("Invalid challenge time");
}

export function beginChallenge(admission: Admission, id: string, drafts: [Draft, Draft], start: number, deadline: number): Challenge {
  clock(start);
  clock(deadline);
  if (!admission.active || !id.trim() || start >= deadline || drafts.length !== 2 || drafts[0].city === drafts[1].city) {
    throw new RangeError("Expected two distinct active founders");
  }
  const founders = drafts.map(({ city }) => {
    const founder = admission.receipts.find(r => r.capitalVillageId === city);
    if (!founder || founder.worldId !== admission.worldId || founder.acceptedAtMs > start || !founder.starter.shield.active) {
      throw new RangeError("Unavailable founder");
    }
    return founder;
  });
  if (founders[0].playerId === founders[1].playerId || founders[0].site.regionId !== founders[1].site.regionId) {
    throw new RangeError("Expected different owners in one region");
  }
  const map = founders.map(({ site, capitalVillageId }) => ({
    city: capitalVillageId, region: site.regionId, x: site.x, y: site.y,
  }));
  const distance = distanceBetween(map[0], map[1]);
  const cities = founders.map(({ playerId, capitalVillageId, starter }) => ({
    owner: playerId, city: capitalVillageId, army: structuredClone(starter.army), shield: true, besieged: false,
  }));
  const sides = drafts.map(({ city, route, army }, index): Side => {
    if ((route !== "road" && route !== "woods") || Object.keys(army).length !== TROOP_ORDER.length
        || !TROOP_ORDER.every(unit => Number.isSafeInteger(army[unit]) && army[unit] >= 0)
        || !TROOP_ORDER.some(unit => army[unit] > 0 && TROOPS[unit].attack > 0)) {
      throw new RangeError("Invalid combat order");
    }
    const guard = subtractArmy(cities[index].army, army);
    if (!guard) throw new RangeError("Unavailable force");
    const timing = attackSchedule(distance, army, route);
    clock(deadline + timing.travelMs);
    return {
      owner: cities[index].owner, confirmed: false, receipt: null,
      terms: {
        version: 1, id, world: admission.worldId, deadline, map: structuredClone(map),
        shield: "both end on joint acceptance", intel: "public map only",
        order: { city, route, army: structuredClone(army), target: map[1 - index].city },
        guard, ...timing,
      },
    };
  });
  return { clock: start, status: "open", sides, cities };
}

function seat(state: Challenge, viewer: PlayerId) {
  return state.sides.find((side, i) => side.owner === viewer && state.cities[i].owner === viewer
    && state.cities[i].city === side.terms.order.city);
}

export function reviewChallenge(state: Challenge, viewer: PlayerId) {
  const side = seat(state, viewer);
  if (!side) return null;
  const status = state.status === "open" && side.confirmed ? "waiting" : state.status;
  return structuredClone({ status, terms: side.terms, receipt: side.receipt });
}

function eligible(state: Challenge) {
  return state.sides.every(({ owner, terms }, i) => {
    const city = state.cities[i];
    return city.owner === owner && city.city === terms.order.city && city.shield && !city.besieged
      && isDeepStrictEqual(subtractArmy(city.army, terms.order.army), terms.guard);
  });
}

/** Advance even when both players were away. The deadline belongs to the
 * proposal, never to either shield. Expiry wins an exact tie. */
export function advanceChallenge(previous: Challenge, now: number): Challenge {
  clock(previous.clock);
  clock(now);
  if (now < previous.clock) throw new RangeError("Challenge clock went backwards");
  const state = structuredClone(previous);
  state.clock = now;
  if (state.status === "open" && now >= state.sides[0].terms.deadline) state.status = "expired";
  return state;
}

/** A single state transition records both sides. Until then neither force
 * is reserved. A changed guard invalidates the entire offer. */
export function answerChallenge(previous: Challenge, viewer: PlayerId, now: number, answer: Answer) {
  if (answer.kind !== "withdraw" && answer.kind !== "confirm") throw new RangeError("Unknown challenge action");
  const state = advanceChallenge(previous, now);
  const side = seat(state, viewer);
  if (!side) return { state: previous, view: null, refusal: "UNAVAILABLE" as const };
  const result = (refusal: "CHANGED" | "CLOSED" | null) => ({ state, view: reviewChallenge(state, viewer), refusal });
  if (answer.kind === "confirm" && !isDeepStrictEqual(answer.terms, side.terms)) return result("CHANGED");
  if (previous.status === "open" && state.status === "expired") return result(null);
  if (state.status !== "open") {
    return result(state.status === "accepted" && answer.kind === "confirm" ? null : "CLOSED");
  }
  if (answer.kind === "withdraw") state.status = "withdrawn";
  else if (!eligible(state)) state.status = "invalidated";
  else {
    side.confirmed = true;
    if (state.sides.every(s => s.confirmed)) {
      state.status = "accepted";
      for (const [index, participant] of state.sides.entries()) {
        const { id, order, guard, travelMs, sightingMs } = participant.terms;
        const city = state.cities[index];
        city.army = structuredClone(guard);
        city.shield = false;
        participant.receipt = {
          ...structuredClone(order), id, departedMs: now, spottedMs: now + sightingMs, arrivesMs: now + travelMs,
        };
      }
    }
  }
  return result(null);
}
