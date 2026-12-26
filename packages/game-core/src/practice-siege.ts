/**
 * A small, deterministic practice siege.
 *
 * This is deliberately separate from the persistent-world battle engine. It
 * has fixed practice forces, creates no rewards, reads no clock, and stores
 * nothing. The caller can safely serialize both its request and result.
 */

export const PRACTICE_SQUADS = ["vanguard", "archers", "riders"] as const;
export type PracticeSquadId = (typeof PRACTICE_SQUADS)[number];

export const PRACTICE_OBJECTIVES = ["gate", "westTower", "eastTower", "barricade", "keep"] as const;
export type PracticeObjectiveId = (typeof PRACTICE_OBJECTIVES)[number];

export const PRACTICE_DEFENSE_PLANS = ["guardGate", "towerCrossfire", "holdKeep"] as const;
export type PracticeDefensePlanId = (typeof PRACTICE_DEFENSE_PLANS)[number];

export type PracticePoint = { x: number; y: number };
export type PracticeRoute = PracticePoint[];

export type PracticeSiegeRequest = {
  version: 1;
  routes: Record<PracticeSquadId, PracticeRoute>;
  objectives: Record<PracticeSquadId, PracticeObjectiveId>;
  defensePlan: PracticeDefensePlanId;
};

export type PracticeSiegePhase = "approach" | "wall" | "courtyard" | "keep";
export type PracticeSiegeFeature = PracticeObjectiveId;

export type PracticeSiegeEventCode =
  | "towerFire"
  | "outsideTowerRange"
  | "objectiveWon"
  | "objectiveHeld"
  | "objectiveSkipped"
  | "enteredFort"
  | "blockedAtWall"
  | "barricadeHit"
  | "barricadeAvoided"
  | "siegeWon"
  | "siegeLost";

export type PracticeSiegePhaseEvent = {
  phase: PracticeSiegePhase;
  code: PracticeSiegeEventCode;
  squad: PracticeSquadId | null;
  feature: PracticeSiegeFeature | null;
  position: PracticePoint | null;
  casualties: number;
  text: string;
};

export type PracticeAttackerCounts = Record<PracticeSquadId, number> & { total: number };
export type PracticeDefenderCounts = {
  gate: number;
  westTower: number;
  eastTower: number;
  barricade: number;
  keep: number;
  total: number;
};

export type PracticeSiegeResult = {
  mode: "practice";
  validated: PracticeSiegeRequest;
  fixedForces: {
    attacker: Record<PracticeSquadId, number>;
    defender: Omit<PracticeDefenderCounts, "total">;
  };
  phaseEvents: PracticeSiegePhaseEvent[];
  outcome: "attackerWin" | "defenderWin";
  attackerCasualties: PracticeAttackerCounts;
  attackerSurvivors: PracticeAttackerCounts;
  defenderCasualties: PracticeDefenderCounts;
  reasons: string[];
};

export type PracticeSiegeLayout = {
  size: 100;
  deploymentMaxY: number;
  frontWallY: number;
  gate: { position: PracticePoint; openingHalfWidth: number };
  westTower: { position: PracticePoint; range: number };
  eastTower: { position: PracticePoint; range: number };
  barricade: { minimum: PracticePoint; maximum: PracticePoint };
  keep: { position: PracticePoint; finishRadius: number };
};

export class PracticeSiegeValidationError extends Error {
  readonly code = "INVALID_PRACTICE_SIEGE";
  readonly path: string;

  constructor(path: string, message: string) {
    super(`${path}: ${message}`);
    this.name = "PracticeSiegeValidationError";
    this.path = path;
  }
}

const LAYOUT: PracticeSiegeLayout = {
  size: 100,
  deploymentMaxY: 12,
  frontWallY: 34,
  gate: { position: { x: 50, y: 34 }, openingHalfWidth: 6 },
  westTower: { position: { x: 28, y: 34 }, range: 24 },
  eastTower: { position: { x: 72, y: 34 }, range: 24 },
  barricade: { minimum: { x: 43, y: 54 }, maximum: { x: 57, y: 60 } },
  keep: { position: { x: 50, y: 88 }, finishRadius: 8 },
};

const OBJECTIVE_CONTACT_RADIUS: Record<PracticeObjectiveId, number> = {
  gate: 7,
  westTower: 7,
  eastTower: 7,
  barricade: 6,
  keep: LAYOUT.keep.finishRadius,
};

const ATTACKER_FORCE: Record<PracticeSquadId, number> = {
  vanguard: 18,
  archers: 14,
  riders: 10,
};

type DefensePlan = Omit<PracticeDefenderCounts, "total">;

const DEFENSE_PLANS: Record<PracticeDefensePlanId, DefensePlan> = {
  guardGate: { gate: 17, westTower: 5, eastTower: 5, barricade: 6, keep: 10 },
  towerCrossfire: { gate: 12, westTower: 8, eastTower: 8, barricade: 5, keep: 8 },
  holdKeep: { gate: 12, westTower: 5, eastTower: 5, barricade: 5, keep: 16 },
};

const TOWER_VULNERABILITY: Record<PracticeSquadId, number> = {
  vanguard: 0.14,
  archers: 0.11,
  riders: 0.08,
};

const SQUAD_ROUTE_SPEED: Record<PracticeSquadId, number> = {
  vanguard: 1,
  archers: 1,
  riders: 1.35,
};

const GATE_ATTACK: Record<PracticeSquadId, number> = {
  vanguard: 1.4,
  archers: 0.65,
  riders: 0.9,
};

const TOWER_ATTACK: Record<PracticeSquadId, number> = {
  vanguard: 0.75,
  archers: 1.25,
  riders: 1,
};

const BARRICADE_ATTACK: Record<PracticeSquadId, number> = {
  vanguard: 1.2,
  archers: 0.55,
  riders: 0.8,
};

const BARRICADE_LOSS: Record<PracticeSquadId, number> = {
  vanguard: 0.22,
  archers: 0.25,
  riders: 0.38,
};

const KEEP_ATTACK: Record<PracticeSquadId, number> = {
  vanguard: 1,
  archers: 0.85,
  riders: 1.2,
};

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function exactKeys(value: Record<string, unknown>, expected: readonly string[], path: string): void {
  const actual = Object.keys(value).sort();
  const wanted = [...expected].sort();
  if (actual.length !== wanted.length || actual.some((key, index) => key !== wanted[index])) {
    throw new PracticeSiegeValidationError(path, `expected only ${wanted.join(", ")}`);
  }
}

function objectivePosition(objective: PracticeObjectiveId): PracticePoint {
  if (objective === "barricade") {
    return {
      x: (LAYOUT.barricade.minimum.x + LAYOUT.barricade.maximum.x) / 2,
      y: (LAYOUT.barricade.minimum.y + LAYOUT.barricade.maximum.y) / 2,
    };
  }
  if (objective === "keep") return LAYOUT.keep.position;
  return LAYOUT[objective].position;
}

function distance(a: PracticePoint, b: PracticePoint): number {
  return Math.hypot(a.x - b.x, a.y - b.y);
}

function pointToSegmentDistance(point: PracticePoint, a: PracticePoint, b: PracticePoint): number {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const lengthSquared = dx * dx + dy * dy;
  if (lengthSquared === 0) return distance(point, a);
  const t = Math.max(0, Math.min(1, ((point.x - a.x) * dx + (point.y - a.y) * dy) / lengthSquared));
  return distance(point, { x: a.x + dx * t, y: a.y + dy * t });
}

function distanceToRoute(point: PracticePoint, route: PracticeRoute): number {
  let closest = Number.POSITIVE_INFINITY;
  for (let index = 1; index < route.length; index += 1) {
    closest = Math.min(closest, pointToSegmentDistance(point, route[index - 1], route[index]));
  }
  return closest;
}

function validatePoint(value: unknown, path: string): PracticePoint {
  if (!isRecord(value)) throw new PracticeSiegeValidationError(path, "expected an {x, y} point");
  exactKeys(value, ["x", "y"], path);
  const { x, y } = value;
  if (typeof x !== "number" || !Number.isFinite(x) || typeof y !== "number" || !Number.isFinite(y)) {
    throw new PracticeSiegeValidationError(path, "x and y must be finite numbers");
  }
  if (!Number.isInteger(x) || !Number.isInteger(y)) {
    throw new PracticeSiegeValidationError(path, "x and y must be whole grid numbers");
  }
  if (x < 0 || x > LAYOUT.size || y < 0 || y > LAYOUT.size) {
    throw new PracticeSiegeValidationError(path, "x and y must stay between 0 and 100");
  }
  return { x: Object.is(x, -0) ? 0 : x, y: Object.is(y, -0) ? 0 : y };
}

// Points on the face of the wall are still outside. A squad can silence a
// tower and move along the wall to the gate, but it cannot walk through a
// tower or touch an objective from the far side of the wall.
function routeToWall(route: PracticeRoute): PracticeRoute {
  for (let index = 1; index < route.length; index += 1) {
    const a = route[index - 1];
    const b = route[index];
    if (b.y <= LAYOUT.frontWallY) continue;
    const outside = route.slice(0, index);
    if (a.y < LAYOUT.frontWallY) {
      // Keep integer arithmetic until the final division. A crossing at
      // exactly x=56 must not be rounded past the right gatepost.
      const y = LAYOUT.frontWallY;
      const x = (a.x * (b.y - y) + b.x * (y - a.y)) / (b.y - a.y);
      outside.push({ x, y });
    }
    return outside;
  }
  throw new PracticeSiegeValidationError("routes", "every route must cross the front wall");
}

function validateRoute(value: unknown, squad: PracticeSquadId, objective: PracticeObjectiveId): PracticeRoute {
  const path = `routes.${squad}`;
  if (!Array.isArray(value)) throw new PracticeSiegeValidationError(path, "expected a list of route points");
  if (value.length < 2 || value.length > 6) {
    throw new PracticeSiegeValidationError(path, "a route needs 2 to 6 points");
  }
  const route = Array.from(value, (point, index) => validatePoint(point, `${path}[${index}]`));
  if (route[0].y > LAYOUT.deploymentMaxY) {
    throw new PracticeSiegeValidationError(`${path}[0]`, "start in the deployment area at y 12 or lower");
  }
  for (let index = 1; index < route.length; index += 1) {
    const previous = route[index - 1];
    const current = route[index];
    if (current.y < previous.y) {
      throw new PracticeSiegeValidationError(`${path}[${index}]`, "routes cannot turn back toward the deployment area");
    }
    if (current.x === previous.x && current.y === previous.y) {
      throw new PracticeSiegeValidationError(`${path}[${index}]`, "two neighboring route points cannot be the same");
    }
  }
  if (distance(route[route.length - 1], LAYOUT.keep.position) > LAYOUT.keep.finishRadius) {
    throw new PracticeSiegeValidationError(path, "finish at the keep doors");
  }
  const atWall = objective === "gate" || objective === "westTower" || objective === "eastTower";
  const targetRoute = atWall ? routeToWall(route) : route;
  if (distanceToRoute(objectivePosition(objective), targetRoute) > OBJECTIVE_CONTACT_RADIUS[objective]) {
    const when = atWall ? " before crossing the wall" : "";
    throw new PracticeSiegeValidationError(path, `reach the ${featureName(objective)}${when}`);
  }
  return route;
}

function validateRequest(value: unknown): PracticeSiegeRequest {
  if (!isRecord(value)) throw new PracticeSiegeValidationError("request", "expected an object");
  exactKeys(value, ["version", "routes", "objectives", "defensePlan"], "request");
  if (value.version !== 1) throw new PracticeSiegeValidationError("version", "expected version 1");
  if (!isRecord(value.routes)) throw new PracticeSiegeValidationError("routes", "expected all three squad routes");
  if (!isRecord(value.objectives)) throw new PracticeSiegeValidationError("objectives", "expected all three squad objectives");
  exactKeys(value.routes, PRACTICE_SQUADS, "routes");
  exactKeys(value.objectives, PRACTICE_SQUADS, "objectives");
  if (typeof value.defensePlan !== "string" || !PRACTICE_DEFENSE_PLANS.includes(value.defensePlan as PracticeDefensePlanId)) {
    throw new PracticeSiegeValidationError("defensePlan", `choose ${PRACTICE_DEFENSE_PLANS.join(", ")}`);
  }

  const objectives = {} as Record<PracticeSquadId, PracticeObjectiveId>;
  for (const squad of PRACTICE_SQUADS) {
    const objective = value.objectives[squad];
    if (typeof objective !== "string" || !PRACTICE_OBJECTIVES.includes(objective as PracticeObjectiveId)) {
      throw new PracticeSiegeValidationError(`objectives.${squad}`, `choose ${PRACTICE_OBJECTIVES.join(", ")}`);
    }
    objectives[squad] = objective as PracticeObjectiveId;
  }

  const routes = {} as Record<PracticeSquadId, PracticeRoute>;
  for (const squad of PRACTICE_SQUADS) routes[squad] = validateRoute(value.routes[squad], squad, objectives[squad]);
  return { version: 1, routes, objectives, defensePlan: value.defensePlan as PracticeDefensePlanId };
}

// Keep every submitted point in the replay, but use the same geometry when
// an input device samples an extra point in the middle of a straight line.
// The positive dot product protects genuine turnarounds along the wall.
function routeCorners(route: PracticeRoute): PracticeRoute {
  const corners: PracticeRoute = [];
  for (const point of route) {
    if (corners.length >= 2) {
      const a = corners[corners.length - 2];
      const b = corners[corners.length - 1];
      const dx = b.x - a.x, dy = b.y - a.y;
      const ex = point.x - b.x, ey = point.y - b.y;
      if (dx * ey === dy * ex && dx * ex + dy * ey > 0) corners.pop();
    }
    corners.push(point);
  }
  return corners;
}

function segmentLengthInsideCircle(a: PracticePoint, b: PracticePoint, center: PracticePoint, radius: number): number {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const segmentLengthSquared = dx * dx + dy * dy;
  if (segmentLengthSquared === 0) return 0;
  const fx = a.x - center.x;
  const fy = a.y - center.y;
  const bTerm = 2 * (fx * dx + fy * dy);
  const cTerm = fx * fx + fy * fy - radius * radius;
  const discriminant = bTerm * bTerm - 4 * segmentLengthSquared * cTerm;
  if (discriminant < 0) return cTerm <= 0 ? Math.sqrt(segmentLengthSquared) : 0;
  const root = Math.sqrt(discriminant);
  const first = (-bTerm - root) / (2 * segmentLengthSquared);
  const second = (-bTerm + root) / (2 * segmentLengthSquared);
  const low = Math.max(0, Math.min(first, second));
  const high = Math.min(1, Math.max(first, second));
  return high > low ? (high - low) * Math.sqrt(segmentLengthSquared) : 0;
}

function towerExposureBeforeWall(
  route: PracticeRoute,
  center: PracticePoint,
  radius: number,
  travelLimit = Number.POSITIVE_INFINITY,
): number {
  let exposure = 0;
  let distanceTraveled = 0;
  for (let index = 1; index < route.length; index += 1) {
    const a = route[index - 1];
    const b = route[index];
    let end = b;
    const availableLength = distance(a, end);
    const remainingLength = travelLimit - distanceTraveled;
    if (remainingLength <= 0) break;
    if (availableLength > remainingLength) {
      const t = remainingLength / availableLength;
      end = { x: a.x + (end.x - a.x) * t, y: a.y + (end.y - a.y) * t };
    }
    exposure += segmentLengthInsideCircle(a, end, center, radius);
    // Stop on this segment. A tiny rounding remainder must never be
    // counted at the *next* vertex after the tower stopped firing.
    if (availableLength >= remainingLength) break;
    distanceTraveled += availableLength;
  }
  return exposure;
}

function distanceUntilCircle(route: PracticeRoute, center: PracticePoint, radius: number): number {
  let traveled = 0;
  for (let index = 1; index < route.length; index += 1) {
    const a = route[index - 1];
    const b = route[index];
    const dx = b.x - a.x;
    const dy = b.y - a.y;
    const segmentLength = Math.hypot(dx, dy);
    if (segmentLength === 0) continue;
    if (distance(a, center) <= radius) return traveled;
    const fx = a.x - center.x;
    const fy = a.y - center.y;
    const aTerm = dx * dx + dy * dy;
    const bTerm = 2 * (fx * dx + fy * dy);
    const cTerm = fx * fx + fy * fy - radius * radius;
    const discriminant = bTerm * bTerm - 4 * aTerm * cTerm;
    if (discriminant >= 0) {
      const root = Math.sqrt(discriminant);
      const first = (-bTerm - root) / (2 * aTerm);
      const second = (-bTerm + root) / (2 * aTerm);
      const entry = Math.min(first, second);
      const exit = Math.max(first, second);
      if (exit >= 0 && entry <= 1) return traveled + Math.max(0, entry) * segmentLength;
    }
    traveled += segmentLength;
  }
  return Number.POSITIVE_INFINITY;
}

function segmentLengthInsideRectangle(
  a: PracticePoint,
  b: PracticePoint,
  minimum: PracticePoint,
  maximum: PracticePoint,
): number {
  const dx = b.x - a.x;
  const dy = b.y - a.y;
  const length = Math.hypot(dx, dy);
  if (length === 0) return 0;
  let low = 0;
  let high = 1;
  const clips: Array<[number, number]> = [
    [-dx, a.x - minimum.x],
    [dx, maximum.x - a.x],
    [-dy, a.y - minimum.y],
    [dy, maximum.y - a.y],
  ];
  for (const [p, q] of clips) {
    if (p === 0) {
      if (q < 0) return 0;
      continue;
    }
    const t = q / p;
    if (p < 0) low = Math.max(low, t);
    else high = Math.min(high, t);
    if (low > high) return 0;
  }
  return Math.max(0, high - low) * length;
}

function routeLengthInsideBarricade(route: PracticeRoute): number {
  let length = 0;
  for (let index = 1; index < route.length; index += 1) {
    length += segmentLengthInsideRectangle(
      route[index - 1],
      route[index],
      LAYOUT.barricade.minimum,
      LAYOUT.barricade.maximum,
    );
  }
  return length;
}

function featureName(feature: PracticeSiegeFeature): string {
  const names: Record<PracticeSiegeFeature, string> = {
    gate: "gate",
    westTower: "west tower",
    eastTower: "east tower",
    barricade: "courtyard barricade",
    keep: "keep doors",
  };
  return names[feature];
}

function squadName(squad: PracticeSquadId): string {
  return squad === "vanguard" ? "Vanguard" : squad === "archers" ? "Archers" : "Riders";
}

function roundStep(value: number): number {
  return Math.round(value * 10) / 10;
}

function totalAttackerCounts(counts: Record<PracticeSquadId, number>): PracticeAttackerCounts {
  return {
    vanguard: counts.vanguard,
    archers: counts.archers,
    riders: counts.riders,
    total: counts.vanguard + counts.archers + counts.riders,
  };
}

function totalDefenderCounts(counts: Omit<PracticeDefenderCounts, "total">): PracticeDefenderCounts {
  return {
    ...counts,
    total: counts.gate + counts.westTower + counts.eastTower + counts.barricade + counts.keep,
  };
}

/** Check a stored result against the fixed forces without replaying the
 * assault. Historical wording belongs to the receipt, not today's resolver. */
export function consistentPracticeLosses(result: PracticeSiegeResult): boolean {
  const { fixedForces, attackerCasualties, attackerSurvivors, defenderCasualties, phaseEvents } = result;
  if (!fixedForces?.attacker || !fixedForces.defender || !attackerCasualties || !attackerSurvivors || !defenderCasualties) {
    return false;
  }
  for (const squad of PRACTICE_SQUADS) {
    const sent = ATTACKER_FORCE[squad];
    const lost = attackerCasualties[squad];
    if (fixedForces.attacker[squad] !== sent || !Number.isSafeInteger(lost) || lost < 0 || lost > sent
        || attackerSurvivors[squad] !== sent - lost) return false;
  }
  const defense = DEFENSE_PLANS[result.validated.defensePlan];
  for (const post of PRACTICE_OBJECTIVES) {
    const lost = defenderCasualties[post];
    if (fixedForces.defender[post] !== defense[post] || !Number.isSafeInteger(lost) || lost < 0 || lost > defense[post]) {
      return false;
    }
  }
  if (attackerCasualties.total !== totalAttackerCounts(attackerCasualties).total
      || attackerSurvivors.total !== totalAttackerCounts(attackerSurvivors).total
      || defenderCasualties.total !== totalDefenderCounts(defenderCasualties).total) return false;
  let total = 0;
  for (const event of phaseEvents) {
    if (!Number.isSafeInteger(event.casualties) || event.casualties < 0) return false;
    const p = event.position;
    if (p !== null && (!p || ![p.x, p.y].every(n => Number.isFinite(n) && n >= 0 && n <= LAYOUT.size))) return false;
    total += event.casualties;
  }
  return total === attackerCasualties.total;
}

function event(
  phase: PracticeSiegePhase,
  code: PracticeSiegeEventCode,
  text: string,
  options: {
    squad?: PracticeSquadId;
    feature?: PracticeSiegeFeature;
    position?: PracticePoint;
    casualties?: number;
  } = {},
): PracticeSiegePhaseEvent {
  return {
    phase,
    code,
    squad: options.squad ?? null,
    feature: options.feature ?? null,
    position: options.position ? { ...options.position } : null,
    casualties: options.casualties ?? 0,
    text,
  };
}

function clamp(value: number, minimum: number, maximum: number): number {
  return Math.max(minimum, Math.min(maximum, value));
}

type TowerId = "westTower" | "eastTower";

type ApproachCalculation = {
  survivors: Record<PracticeSquadId, number>;
  casualties: Record<PracticeSquadId, number>;
  exposure: Record<PracticeSquadId, Record<TowerId, number>>;
  lossesByTower: Record<PracticeSquadId, Record<TowerId, number>>;
};

function calculateApproach(
  outside: PracticeSiegeRequest["routes"],
  defense: DefensePlan,
  towerStopsAt: Record<TowerId, number | null>,
): ApproachCalculation {
  const survivors: Record<PracticeSquadId, number> = { ...ATTACKER_FORCE };
  const casualties: Record<PracticeSquadId, number> = { vanguard: 0, archers: 0, riders: 0 };
  const exposure: ApproachCalculation["exposure"] = {
    vanguard: { westTower: 0, eastTower: 0 },
    archers: { westTower: 0, eastTower: 0 },
    riders: { westTower: 0, eastTower: 0 },
  };
  const lossesByTower: ApproachCalculation["lossesByTower"] = {
    vanguard: { westTower: 0, eastTower: 0 },
    archers: { westTower: 0, eastTower: 0 },
    riders: { westTower: 0, eastTower: 0 },
  };

  for (const squad of PRACTICE_SQUADS) {
    for (const tower of ["westTower", "eastTower"] as const) {
      const layoutTower = LAYOUT[tower];
      const stopAt = towerStopsAt[tower];
      const travelLimit = stopAt === null ? Number.POSITIVE_INFINITY : stopAt * SQUAD_ROUTE_SPEED[squad];
      const stepsInRange = towerExposureBeforeWall(
        outside[squad],
        layoutTower.position,
        layoutTower.range,
        travelLimit,
      );
      const wanted = Math.round((stepsInRange * defense[tower] * TOWER_VULNERABILITY[squad]) / 8);
      const losses = Math.min(survivors[squad], Math.max(0, wanted));
      survivors[squad] -= losses;
      casualties[squad] += losses;
      exposure[squad][tower] = stepsInRange;
      lossesByTower[squad][tower] = losses;
    }
  }
  return { survivors, casualties, exposure, lossesByTower };
}

// Resolve at most three arrivals in route-time order. A later section of the
// route cannot retroactively kill a squad before it silences a tower.
function towerClearTimes(
  outside: PracticeSiegeRequest["routes"],
  objectives: PracticeSiegeRequest["objectives"],
  defense: DefensePlan,
): Record<TowerId, number | null> {
  const arrivals: Array<{ squad: PracticeSquadId; tower: TowerId; time: number }> = [];
  for (const squad of PRACTICE_SQUADS) {
    const tower = objectives[squad];
    if (tower !== "westTower" && tower !== "eastTower") continue;
    const steps = distanceUntilCircle(outside[squad], LAYOUT[tower].position, OBJECTIVE_CONTACT_RADIUS[tower]);
    arrivals.push({ squad, tower, time: steps / SQUAD_ROUTE_SPEED[squad] });
  }
  arrivals.sort((a, b) => a.time - b.time || PRACTICE_SQUADS.indexOf(a.squad) - PRACTICE_SQUADS.indexOf(b.squad));
  const stops: Record<TowerId, number | null> = { westTower: null, eastTower: null };
  const power: Record<TowerId, number> = { westTower: 0, eastTower: 0 };
  for (const { squad, tower, time } of arrivals) {
    if (stops[tower] !== null) continue;
    const atContact = calculateApproach(outside, defense, {
      westTower: stops.westTower ?? time, eastTower: stops.eastTower ?? time,
    });
    power[tower] += atContact.survivors[squad] * TOWER_ATTACK[squad];
    if (power[tower] >= defense[tower]) stops[tower] = time;
  }
  return stops;
}

/** Return a fresh JSON-safe copy so a renderer cannot mutate the rules. */
export function practiceSiegeLayout(): PracticeSiegeLayout {
  return {
    size: LAYOUT.size,
    deploymentMaxY: LAYOUT.deploymentMaxY,
    frontWallY: LAYOUT.frontWallY,
    gate: { position: { ...LAYOUT.gate.position }, openingHalfWidth: LAYOUT.gate.openingHalfWidth },
    westTower: { position: { ...LAYOUT.westTower.position }, range: LAYOUT.westTower.range },
    eastTower: { position: { ...LAYOUT.eastTower.position }, range: LAYOUT.eastTower.range },
    barricade: { minimum: { ...LAYOUT.barricade.minimum }, maximum: { ...LAYOUT.barricade.maximum } },
    keep: { position: { ...LAYOUT.keep.position }, finishRadius: LAYOUT.keep.finishRadius },
  };
}

/** Resolve one practice attempt. Invalid player-authored plans are rejected. */
export function resolvePracticeSiege(request: PracticeSiegeRequest): PracticeSiegeResult {
  const validated = validateRequest(request);
  const defense = { ...DEFENSE_PLANS[validated.defensePlan] };
  const routes = {
    vanguard: routeCorners(validated.routes.vanguard),
    archers: routeCorners(validated.routes.archers),
    riders: routeCorners(validated.routes.riders),
  };
  const outside = {
    vanguard: routeToWall(routes.vanguard),
    archers: routeToWall(routes.archers),
    riders: routeToWall(routes.riders),
  };
  const towerStopsAt = towerClearTimes(outside, validated.objectives, defense);
  const approach = calculateApproach(outside, defense, towerStopsAt);
  const survivors: Record<PracticeSquadId, number> = { ...approach.survivors };
  const attackerLosses: Record<PracticeSquadId, number> = { ...approach.casualties };
  const defenderLosses: Omit<PracticeDefenderCounts, "total"> = {
    gate: 0,
    westTower: 0,
    eastTower: 0,
    barricade: 0,
    keep: 0,
  };
  const phaseEvents: PracticeSiegePhaseEvent[] = [];

  const takeAttackerLoss = (squad: PracticeSquadId, wanted: number): number => {
    const taken = Math.min(survivors[squad], Math.max(0, Math.floor(wanted)));
    survivors[squad] -= taken;
    attackerLosses[squad] += taken;
    return taken;
  };

  for (const squad of PRACTICE_SQUADS) {
    let totalExposure = 0;
    for (const tower of ["westTower", "eastTower"] as const) {
      const layoutTower = LAYOUT[tower];
      const exposure = approach.exposure[squad][tower];
      totalExposure += exposure;
      const losses = approach.lossesByTower[squad][tower];
      if (losses > 0) {
        phaseEvents.push(event(
          "approach",
          "towerFire",
          `${featureName(tower)} caught the ${squadName(squad).toLowerCase()} in range for ${roundStep(exposure)} route steps and knocked out ${losses}.`,
          { squad, feature: tower, position: layoutTower.position, casualties: losses },
        ));
      }
    }
    if (totalExposure === 0) {
      phaseEvents.push(event(
        "approach",
        "outsideTowerRange",
        `${squadName(squad)} avoided active tower fire on the approach.`,
        { squad },
      ));
    }
  }

  const targetPower = (feature: "gate" | "westTower" | "eastTower", weights: Record<PracticeSquadId, number>): number =>
    PRACTICE_SQUADS.reduce((power, squad) =>
      power + (validated.objectives[squad] === feature ? survivors[squad] * weights[squad] : 0), 0);

  const gatePower = targetPower("gate", GATE_ATTACK);
  const gateOpened = gatePower >= defense.gate;
  if (!PRACTICE_SQUADS.some((squad) => validated.objectives[squad] === "gate")) {
    phaseEvents.push(event("wall", "objectiveSkipped", "No squad was sent to open the gate. It is the only way in.", {
      feature: "gate",
      position: LAYOUT.gate.position,
    }));
  } else if (gateOpened) {
    defenderLosses.gate = defense.gate;
    phaseEvents.push(event("wall", "objectiveWon", "The gate team broke the gate open.", {
      feature: "gate",
      position: LAYOUT.gate.position,
    }));
  } else {
    defenderLosses.gate = Math.min(defense.gate, Math.floor(gatePower / 2));
    phaseEvents.push(event("wall", "objectiveHeld", "The gate held because its attack team was too small.", {
      feature: "gate",
      position: LAYOUT.gate.position,
    }));
  }

  for (const tower of ["westTower", "eastTower"] as const) {
    const power = targetPower(tower, TOWER_ATTACK);
    if (!PRACTICE_SQUADS.some((squad) => validated.objectives[squad] === tower)) continue;
    if (towerStopsAt[tower] !== null) {
      defenderLosses[tower] = defense[tower];
      phaseEvents.push(event("wall", "objectiveWon", `Clearing the ${featureName(tower)} stopped its fire. The wall still stands.`, {
        feature: tower,
        position: LAYOUT[tower].position,
      }));
    } else {
      defenderLosses[tower] = Math.min(defense[tower], Math.floor(power / 2));
      phaseEvents.push(event("wall", "objectiveHeld", `The ${featureName(tower)} held because its attack team was too small.`, {
        feature: tower,
        position: LAYOUT[tower].position,
      }));
    }
  }

  const inside: Record<PracticeSquadId, boolean> = { vanguard: false, archers: false, riders: false };
  for (const squad of PRACTICE_SQUADS) {
    if (survivors[squad] === 0) continue;
    // A turn just outside the post can round onto the open gate. Report
    // the same intersection that decided entry, even on a very shallow cut.
    const crossing = outside[squad][outside[squad].length - 1];
    const offset = crossing.x - LAYOUT.gate.position.x;
    const throughGate = Math.abs(offset) <= LAYOUT.gate.openingHalfWidth && gateOpened;
    inside[squad] = throughGate;
    if (inside[squad]) {
      phaseEvents.push(event("wall", "enteredFort", `${squadName(squad)} followed its route through the open gate.`, {
        squad,
        position: crossing,
      }));
    } else {
      const losses = takeAttackerLoss(squad, Math.ceil(survivors[squad] * 0.4));
      const why = gateOpened
        ? `missed the open gate. Turn along the wall to the ${offset < 0 ? "right" : "left"}, then head inside.`
        : "could not enter. Break the gate first.";
      phaseEvents.push(event("wall", "blockedAtWall", `${squadName(squad)} ${why}`, {
        squad,
        position: crossing,
        casualties: losses,
      }));
    }
  }

  const barricadePower = PRACTICE_SQUADS.reduce((power, squad) =>
    power + (inside[squad] && validated.objectives[squad] === "barricade" ? survivors[squad] * BARRICADE_ATTACK[squad] : 0), 0);
  const barricadeBroken = barricadePower >= defense.barricade;
  if (barricadePower > 0) {
    if (barricadeBroken) {
      defenderLosses.barricade = defense.barricade;
      phaseEvents.push(event("courtyard", "objectiveWon", "The courtyard team cleared the barricade for every squad.", {
        feature: "barricade",
        position: objectivePosition("barricade"),
      }));
    } else {
      defenderLosses.barricade = Math.min(defense.barricade, Math.floor(barricadePower / 2));
      phaseEvents.push(event("courtyard", "objectiveHeld", "The courtyard team was too small to clear the barricade.", {
        feature: "barricade",
        position: objectivePosition("barricade"),
      }));
    }
  }

  for (const squad of PRACTICE_SQUADS) {
    if (!inside[squad] || survivors[squad] === 0 || barricadeBroken) continue;
    const blockedLength = routeLengthInsideBarricade(routes[squad]);
    if (blockedLength > 0) {
      const losses = takeAttackerLoss(squad, Math.max(1, Math.round(blockedLength * BARRICADE_LOSS[squad])));
      const steps = roundStep(blockedLength);
      const contact = steps === 0 ? "brushed the barricade" : `crossed ${steps} route steps of barricade`;
      phaseEvents.push(event("courtyard", "barricadeHit", `${squadName(squad)} ${contact} and lost ${losses}.`, {
        squad,
        feature: "barricade",
        position: objectivePosition("barricade"),
        casualties: losses,
      }));
    } else {
      phaseEvents.push(event("courtyard", "barricadeAvoided", `${squadName(squad)} routed around the courtyard barricade.`, {
        squad,
        feature: "barricade",
        position: objectivePosition("barricade"),
      }));
    }
  }

  const remainingDefense = {
    gate: defense.gate - defenderLosses.gate,
    westTower: defense.westTower - defenderLosses.westTower,
    eastTower: defense.eastTower - defenderLosses.eastTower,
    barricade: defense.barricade - defenderLosses.barricade,
    keep: defense.keep - defenderLosses.keep,
  };
  const attackStrength = PRACTICE_SQUADS.reduce((power, squad) => {
    if (!inside[squad]) return power;
    const directKeepBonus = validated.objectives[squad] === "keep" ? 1.15 : 1;
    return power + survivors[squad] * KEEP_ATTACK[squad] * directKeepBonus;
  }, 0);
  const defenseStrength = remainingDefense.keep * 1.5
    + remainingDefense.barricade * 0.9
    + remainingDefense.gate * 0.5
    + (remainingDefense.westTower + remainingDefense.eastTower) * 0.35;
  const attackerWon = attackStrength >= defenseStrength && attackStrength > 0;
  const finalLossRate = attackerWon
    ? clamp((defenseStrength / attackStrength) * 0.22, 0.08, 0.3)
    : clamp(0.4 + (defenseStrength / Math.max(1, attackStrength)) * 0.12, 0.5, 0.75);
  let keepLosses = 0;
  for (const squad of PRACTICE_SQUADS) {
    if (!inside[squad] || survivors[squad] === 0) continue;
    keepLosses += takeAttackerLoss(squad, Math.ceil(survivors[squad] * finalLossRate));
  }

  if (attackerWon) {
    defenderLosses.gate = defense.gate;
    defenderLosses.westTower = defense.westTower;
    defenderLosses.eastTower = defense.eastTower;
    defenderLosses.barricade = defense.barricade;
    defenderLosses.keep = defense.keep;
    phaseEvents.push(event("keep", "siegeWon", "Enough attackers reached the keep doors. The practice fort is yours.", {
      feature: "keep",
      position: LAYOUT.keep.position,
      casualties: keepLosses,
    }));
  } else {
    defenderLosses.keep = Math.min(defense.keep, Math.floor(attackStrength / 3));
    phaseEvents.push(event("keep", "siegeLost", attackStrength === 0
      ? "No squad reached the keep doors, so the defenders held the practice fort."
      : "Too few attackers reached the keep doors, so the defenders held the practice fort.", {
      feature: "keep",
      position: LAYOUT.keep.position,
      casualties: keepLosses,
    }));
  }

  return {
    mode: "practice",
    validated,
    fixedForces: {
      attacker: { ...ATTACKER_FORCE },
      defender: { ...defense },
    },
    phaseEvents,
    outcome: attackerWon ? "attackerWin" : "defenderWin",
    attackerCasualties: totalAttackerCounts(attackerLosses),
    attackerSurvivors: totalAttackerCounts(survivors),
    defenderCasualties: totalDefenderCounts(defenderLosses),
    reasons: phaseEvents.map((entry) => entry.text),
  };
}
