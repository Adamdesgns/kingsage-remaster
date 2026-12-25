/** Offline opening exercise. Keep the ledger with the trusted harness.
 * Only the selected founder's view is suitable for a player. The viewer
 * comes from the harness, never from the order or a client-supplied save.
 */
import type { PlayerId } from "./contracts.ts";
import type { rehearseAdmissions } from "./founding-rehearsal.ts";
import {
  openingBudgetBoard, rehearseOpening, rehearseSurvey, startOpeningRehearsal,
} from "./opening-rehearsal.ts";
import { resolvePracticeSiege } from "./practice-siege.ts";
import { defenseDrill, type StandingOrder } from "./standing-practice.ts";

type Admission = ReturnType<typeof rehearseAdmissions>["state"];
type Viewer = { playerId: PlayerId; cityId: string };
type Post = StandingOrder["post"];
type Seat = Viewer & {
  opening: ReturnType<typeof startOpeningRehearsal>;
  defense: { post: Post; revision: number };
};
type Hall = { version: 1; worldId: string; seats: Seat[] };
type Intent =
  | ({ kind: "order" } & NonNullable<Parameters<typeof rehearseOpening>[2]>)
  | { kind: "survey"; action: "start" | "read" }
  | { kind: "defense"; post: Post; revision: number }
  | { kind: "practice" };

export function startGreatHall(admission: Admission): Hall {
  return {
    version: 1, worldId: admission.worldId,
    seats: admission.receipts.map(founder => ({
      playerId: founder.playerId, cityId: founder.capitalVillageId,
      opening: startOpeningRehearsal(founder.acceptedAtMs, founder.starter),
      defense: { post: "guardGate", revision: 0 },
    })),
  };
}

function compare(post: Post) {
  const other = post === "guardGate" ? "holdKeep" : "guardGate";
  return {
    selected: resolvePracticeSiege(defenseDrill({ wave: 1, post })),
    other: resolvePracticeSiege(defenseDrill({ wave: 1, post: other })),
  };
}

function board(seat: Seat, survey: ReturnType<typeof rehearseSurvey>["view"], practice: boolean) {
  const { opening, defense } = seat;
  const { city, atMs } = opening;
  const budget = openingBudgetBoard(opening);
  // A ready report takes precedence. While either opening job is still
  // outstanding, suggest free practice before optional spending.
  const immediate = budget.next;
  const next = survey.status === "ready" ? "readSurvey"
    : immediate === "claim" || immediate === "timber" || immediate === "militia" ? immediate
    : survey.status === "idle" ? "startSurvey"
    : city.buildings.timber < 2 || city.army.militia < 1 ? "practice"
    : immediate ?? "practice";
  const quote = budget.choices.find(choice => choice.action === next)?.quote;
  return {
    cityId: seat.cityId, shield: city.shield.active, timber: city.buildings.timber,
    militia: city.army.militia, stock: { ...city.resources }, hourly: budget.hourly,
    population: budget.population, populationCap: budget.populationCap, storageCap: budget.storageCap,
    remainingWood: budget.remainingWood, choices: budget.choices,
    pending: budget.pending.map(order => ({ ...order, remainingMs: order.dueAtMs - atMs })),
    survey, next, cost: quote?.kind === "order" ? quote.cost : null,
    defense: { ...defense }, practice: practice ? compare(defense.post) : null,
  };
}

/** Resolve the viewer before advancing a queue or disclosing a report.
 * A rejected post edit refreshes the board with the accepted revision. */
export function visitGreatHall(previous: Hall, viewer: Viewer, atMs: number, intent?: Intent) {
  if (previous.version !== 1) throw new RangeError("Unsupported hall ledger");
  const index = previous.seats.findIndex(seat => seat.playerId === viewer.playerId && seat.cityId === viewer.cityId);
  if (index < 0) {
    return { state: previous, view: null, receipt: null, refusal: "UNAVAILABLE" as const };
  }
  const seat = previous.seats[index];
  if (intent && !["order", "survey", "defense", "practice"].includes(intent.kind)) {
    throw new RangeError("Unknown hall action");
  }
  if (intent?.kind === "survey" && intent.action !== "start" && intent.action !== "read") {
    throw new RangeError("Unknown survey action");
  }
  const { post, revision } = seat.defense;
  if ((post !== "guardGate" && post !== "holdKeep") || !Number.isSafeInteger(revision) || revision < 0) {
    throw new RangeError("Invalid saved post");
  }
  let defense = seat.defense;
  let refusal: "STALE_POST" | null = null;
  if (intent?.kind === "defense") {
    if (intent.post !== "guardGate" && intent.post !== "holdKeep") throw new RangeError("Unknown post");
    if (intent.revision !== revision) refusal = "STALE_POST";
    else if (post !== intent.post) {
      if (!Number.isSafeInteger(revision + 1)) throw new RangeError("Invalid next revision");
      defense = { post: intent.post, revision: revision + 1 };
    }
  }
  const order = intent?.kind === "order" ? { action: intent.action, id: intent.id } : undefined;
  const { state: opening, view: survey } = rehearseSurvey(
    seat.opening, atMs, intent?.kind === "survey" ? intent.action : "check",
  );
  const ordered = order ? rehearseOpening(opening, atMs, order) : null;
  const current = { ...seat, defense, opening: ordered?.state ?? opening };
  const seats = previous.seats.slice();
  seats[index] = current;
  return {
    state: { ...previous, seats },
    view: structuredClone(board(current, survey, intent?.kind === "practice")),
    receipt: ordered?.receipt ?? null, refusal,
  };
}
