import { randomBytes, randomUUID, scryptSync, timingSafeEqual, createHash } from "node:crypto";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { DatabaseSync } from "node:sqlite";
import { isDeepStrictEqual } from "node:util";
import {
  BUILDINGS,
  GAME_CONTRACT_VERSION,
  TROOPS,
  TROOP_ORDER,
  addArmies,
  armyCasualties,
  armyPopulation,
  armyPower,
  BREEDING_PAIR,
  accrueHorses,
  applyRealmOfPower,
  cavalryConversion,
  horseCapacity,
  horsesPerHour,
  planConversion,
  countSurvivesEscort,
  ramWallAfterBattle,
  realmOfPowerRegen,
  settlementPoints,
  REALM_OF_POWER_ON_CAPTURE,
  initialTroopLevels,
  armyUnitCount,
  battlePlanScore,
  conquestWarVictoryPoints,
  distanceBetween,

  BATTLE_ORDER_CAP,
  BATTLE_RALLY_CLAMP,
  emptyArmy,
  isValidArmy,
  marchDurationSeconds,
  ATTACK_TRAVEL,
  attackSchedule,
  recallSchedule,
  watchWindow,
  approachDirection,
  resolveBattle,
  retreatSurvivors,
  UNPLANNED_ATTACK_PLAN,
  subtractArmy,
  buildingCost,
  buildingDurationSeconds,
  buildingRequirementProblem,
  canAfford,
  createTwoPlayerWorldFixture,
  populationCapacity,
  productionPerHour,
  researchRequirementProblem,
  storageCapacity,
  troopCost,
  troopResearchCost,
  troopResearchDurationSeconds,
  troopRequirementProblem,
  troopTrainingDurationSeconds,
  type Army,
  type BuildingLevels,
  type BuildingType,
  type BattleClaim,
  type BattleOutcome,
  type BattleSettlement,
  type BattlePlan,
  type BattleSessionState,
  type CommandEnvelope,
  type GameCommand,
  type KingdomState,
  type MarchState,
  type PlayerArenaStanding,
  type ResourceStock,
  type ScoutReportState,
  type TroopLevels,
  type TroopType,
  type VillageState,
  type WorldState,
} from "../../packages/game-core/src/index.ts";
import { MERLIN_MEMORY, MERLIN_BEACON } from "../../packages/game-core/src/merlin.ts";

type DbRow = Record<string, unknown>;

type PlayerRow = {
  id: string;
  username: string;
  kingdom_id: string | null;
};

export type SessionPlayer = {
  id: string;
  username: string;
  kingdomId: string;
};

export type ConstructionJob = {
  id: string;
  villageId: string;
  building: BuildingType;
  targetLevel: number;
  startedAt: string;
  completesAt: string;
};

/** A place in the village queue, with a price but no running clock. */
export type WaitingConstruction = Pick<ConstructionJob, "id" | "villageId" | "building" | "targetLevel"> & {
  position: number;
  cost: ResourceStock;
};

export type RecruitmentJob = {
  id: string;
  villageId: string;
  troop: TroopType;
  quantity: number;
  startedAt: string;
  completesAt: string;
};

export type ResearchJob = {
  id: string;
  kingdomId: string;
  villageId: string;
  troop: TroopType;
  targetLevel: number;
  startedAt: string;
  completesAt: string;
};

type BuildQuote = { targetLevel: number; cost: ResourceStock } | { code: string; problem: string };

export type VillageEconomy = {
  buildQuotes: Record<BuildingType, BuildQuote>;
  villageId: string;
  productionPerHour: ResourceStock;
  storageCapacity: number;
  populationUsed: number;
  populationCapacity: number;
};

export type KingdomNotification = {
  id: string;
  kind: "construction" | "recruitment" | "research" | "scout" | "battle" | "march";
  message: string;
  createdAt: string;
};

export type WorldChatMessage = {
  id: string;
  playerId: string;
  kingdomId: string;
  username: string;
  kingdomName: string;
  arenaTier: string;
  body: string;
  sentAt: string;
};

/**
 * Server-authoritative troop display data. The Roblox client renders costs,
 * prerequisites and research steps from THIS, never from a Luau mirror of
 * economy.ts - mirrored copies drifting is this repo's classic bug, and
 * numbers on buttons are exactly the kind of copy that drifts silently.
 */
export type TroopCatalogEntry = {
  troop: TroopType;
  cost: ResourceStock;
  conversion: { from: TroopType; soldiersPerUnit: number; horsesPerUnit: number } | null;
  population: number;
  barracksLevel: number;
  requires: Partial<Record<BuildingType, number>>;
  baseSeconds: number;
  researchLevel: number;
  nextResearch: { targetLevel: number; cost: ResourceStock } | null;
};

// An observation, never a redacted copy of the attacker's order. No army,
// march id, route, source village, exact arrival or private battle plan.
export type WatchReport = {
  targetVillageId: string;
  direction: string;
  earliestArrival: string;
  latestArrival: string;
  status: "approaching" | "at_walls";
};

export type SharedWorldSnapshot = {
  snapshotVersion: number;
  serverTime: string;
  player: SessionPlayer;
  kingdom: KingdomState;
  arena: PlayerArenaStanding;
  world: WorldState;
  troopCatalog: TroopCatalogEntry[];
  villageEconomy: VillageEconomy[];
  constructionJobs: ConstructionJob[];
  waitingConstructionJobs: WaitingConstruction[];
  recruitmentJobs: RecruitmentJob[];
  researchJobs: ResearchJob[];
  marches: MarchState[];
  attackTravel: typeof ATTACK_TRAVEL;
  merlinMemory: typeof MERLIN_MEMORY;
  merlinBeacon: typeof MERLIN_BEACON;
  watchReports: WatchReport[];
  scoutReports: ScoutReportState[];
  battleSessions: BattleSessionState[];
  notifications: KingdomNotification[];
  chatMessages: WorldChatMessage[];
};

export type StoredWorldEvent = {
  worldId: string;
  worldVersion: number;
  eventSequence: number;
  type: string;
  payload: unknown;
  createdAt: string;
};

export type CommandResult =
  | {
      type: "command.accepted";
      payload: {
        commandId: string;
        worldVersion: number;
        constructionJob?: ConstructionJob;
        recruitmentJob?: RecruitmentJob;
        researchJob?: ResearchJob;
        march?: MarchState;
        scoutReport?: ScoutReportState;
        battle?: BattleSessionState;
      };
    }
  | {
      type: "command.rejected";
      payload: {
        commandId: string;
        code: string;
        message: string;
        currentWorldVersion: number;
      };
    };

type StoreOptions = {
  buildDurationMs?: number;
  recruitDurationMs?: number;
  researchDurationMs?: number;
  marchDurationMs?: number;
  returnDurationMs?: number;
  /**
   * How long an arrived attack waits at the walls for its owner before the
   * server fights it without them. Tests shorten it; production wants it long
   * enough that showing up is a real choice.
   */
  autoResolveMs?: number;
  /**
   * DEV ONLY. Seeds this many Counts into every NON-FREEHOLD village at world
   * creation.
   *
   * Conquest is deliberately a long commitment - a Count costs a fortune and
   * takes 900s, and the 50% per-attack cap means a settlement always needs at
   * least two of them across separate attacks. That is the design working, but
   * it also means the conquest path cannot be walked in a play session or a
   * recording, and an unwalkable path is an unproven one.
   *
   * Unset (the default, and every production boot) seeds nothing.
   */
  devSeedNobles?: number;

  /**
   * DEV ONLY. Raises every building in every NON-FREEHOLD village to this level
   * at world creation, clamped to each building's own maximum.
   *
   * [Adam, 2026-08-23] *"how the fuck are we gonna test to make sure the game
   * works if it starts from zero in a test"* — and he is right. Starting from
   * nothing is correct for a REAL game and useless for a ten-minute check: with
   * every building at level 1 there is no Stable, so no horses; no Barracks
   * worth the name, so no army worth watching; and nothing on screen that looks
   * any different from a brand-new world.
   *
   * A seeded Stable also stocks its herd to capacity, so horses are visible
   * immediately rather than after hours of breeding.
   *
   * Unset in production, and it never touches a Freehold - the thing a drill is
   * meant to capture has to stay capturable.
   */
  devSeedBuildingLevel?: number;

  /**
   * DEV ONLY. Seeds an offensive army into every NON-FREEHOLD village at world
   * creation.
   *
   * Needed since kingdoms started with no troops at all [Adam, 2026-08-22:
   * "I should start with no troops if I'm starting the game from beginning to
   * finish"]. That is right for the game and fatal for a drill: a Studio run
   * would have to sit through real training before it could fight anything.
   *
   * ⚠️ This is a TEST FIXTURE and is named like one. It never fires in
   * production, and it deliberately skips Freeholds so the thing the drill is
   * meant to capture stays capturable.
   */
  devSeedArmy?: Partial<Army>;
  now?: () => Date;
};

/**
 * Two minutes at the walls. Long enough that a player who is in the world can
 * get to the table and attend; short enough that an attack is never a parked
 * army the owner has to remember to finish.
 */
const DEFAULT_AUTO_RESOLVE_MS = 120_000;

/** How long an accepted battle.open holds the realm off: presence earns a
 * hard +3 minutes and not a second more (red-team floor against stalling). */
const ATTENDED_GRACE_MS = 3 * 60_000;
// How long a second army waits at the walls before re-checking whether the
// open battle ahead of it has settled (sequential sieges, audit finding 8.1).
const SIEGE_RETRY_MS = 30_000;

const BUILDING_TYPES = Object.keys(BUILDINGS) as BuildingType[];
const TROOP_TYPES = TROOP_ORDER as readonly TroopType[];

/**
 * How many construction jobs one village may hold at once.
 *
 * [OURS — Adam, 2026-08-22] *"I want to be able to que as many jobs as possible
 * then they auto complete as the resources are available if you don't have
 * them."* One-at-a-time was the whole complaint: the village refused a second
 * order before he had built anything.
 *
 * A limit still exists, because an unbounded queue is a way to pin work in a
 * village forever and it makes the panel unreadable. Ten is enough to line up a
 * whole evening of building.
 */
export const BUILD_QUEUE_LIMIT = 10;

// The private price list and the actual purchase must agree on the level,
// cap and prerequisites. A quote promises neither a start nor a completion.
function quoteBuild(buildings: BuildingLevels, pending: DbRow[], building: BuildingType): BuildQuote {
  if (pending.length >= BUILD_QUEUE_LIMIT) {
    return { code: "QUEUE_FULL", problem: `That village is already holding ${BUILD_QUEUE_LIMIT} construction orders.` };
  }
  const same = pending.filter((job) => job.building === building);
  const level = buildings[building] + same.length;
  // A ram can lower the standing level while an older order still targets
  // the original height. Never resell that level or substitute a costlier one.
  if (same.some((job) => Number(job.target_level) > level)) {
    return { code: "INVALID_COMMAND", problem: `An earlier ${BUILDINGS[building].name} order covers this level. Let it finish first.` };
  }
  if (level >= BUILDINGS[building].maxLevel) {
    return { code: "INVALID_COMMAND", problem: `${BUILDINGS[building].name} is already at its maximum level.` };
  }
  const problem = buildingRequirementProblem(building, buildings);
  if (problem) return { code: "PREREQUISITE_MISSING", problem };
  return { targetLevel: level + 1, cost: buildingCost(building, level) };
}

const RESOURCE_KINDS = ["wood", "stone", "iron"] as const;

// Each millisecond adds the integer hourly rate in ticks. Queue forecasting
// and actual income must agree on the very first millisecond a cost fits.
const RESOURCE_TICKS_PER_UNIT = 3_600_000;

function resourceCarryTicks(fraction: number): number {
  // Decode the exact tick previously written. Old off-grid remainders round
  // down by less than one tick, never granting a whole resource early.
  const nearest = Math.round(fraction * RESOURCE_TICKS_PER_UNIT);
  return nearest / RESOURCE_TICKS_PER_UNIT > fraction ? nearest - 1 : nearest;
}

function productionRates(buildings: BuildingLevels): ResourceStock {
  return {
    wood: productionPerHour(buildings.timber),
    stone: productionPerHour(buildings.quarry),
    iron: productionPerHour(buildings.iron),
  };
}

function parseJson<T>(value: unknown): T {
  return JSON.parse(String(value)) as T;
}

function passwordDigest(password: string, salt: Buffer): Buffer {
  return scryptSync(password, salt, 64);
}

function sessionTokenHash(token: string): string {
  return createHash("sha256").update(token).digest("hex");
}

function isValidBattlePlan(plan: unknown): plan is BattlePlan {
  if (!plan || typeof plan !== "object") return false;
  const candidate = plan as BattlePlan;
  return ["West Ridge", "Main Breach", "East Woods"].includes(candidate.entry)
    && ["Vanguard Heavy", "Balanced Army", "Cavalry Wing"].includes(candidate.troops)
    && ["Dawn", "Midday", "Night"].includes(candidate.time)
    && ["Siege Push", "Flanking Strike", "Full Assault"].includes(candidate.style);
}

function arenaTier(points: number): PlayerArenaStanding["tier"] {
  if (points >= 20_000) return "Legend";
  if (points >= 10_000) return "Crown";
  if (points >= 5_000) return "Gold";
  if (points >= 2_000) return "Silver";
  if (points >= 500) return "Bronze";
  return "Unranked";
}

function normalizeUsername(value: string): string {
  const username = value.trim();
  if (!/^[A-Za-z0-9_]{3,24}$/.test(username)) {
    throw new StoreError("INVALID_USERNAME", "Username must be 3–24 letters, numbers, or underscores.", 400);
  }
  return username;
}

function normalizeKingdomName(value: string): string {
  const name = value.trim().replace(/\s+/g, " ");
  if (name.length < 3 || name.length > 32) {
    throw new StoreError("INVALID_KINGDOM_NAME", "Kingdom name must be 3–32 characters.", 400);
  }
  return name;
}

export class StoreError extends Error {
  readonly code: string;
  readonly status: number;

  constructor(code: string, message: string, status = 400) {
    super(message);
    this.name = "StoreError";
    this.code = code;
    this.status = status;
  }
}

export function isRobloxUserId(value: unknown): value is number {
  return typeof value === "number" && Number.isSafeInteger(value) && value > 0;
}

export class SharedWorldStore {
  readonly db: DatabaseSync;
  readonly buildDurationMs: number;
  readonly recruitDurationMs?: number;
  readonly researchDurationMs?: number;
  readonly marchDurationMs?: number;
  readonly returnDurationMs?: number;
  readonly autoResolveMs: number;
  /** rally pace clocks, keyed battleId:sequence - memory only, see applyRallyUpdate */
  private rallyClocks = new Map<string, { x: number; y: number; atMs: number }>();
  private readonly devSeedNobles: number;
  /** DEV ONLY. An offensive army so a drill can fight without training first. */
  private readonly devSeedArmy: Partial<Army> | undefined;
  /** DEV ONLY. A developed village, so a test has something to look at. */
  private readonly devSeedBuildingLevel: number;
  readonly now: () => Date;
  private readonly listeners = new Set<(event: StoredWorldEvent) => void>();

  constructor(databasePath: string, options: StoreOptions = {}) {
    this.db = new DatabaseSync(databasePath);
    this.buildDurationMs = options.buildDurationMs ?? 0;
    this.recruitDurationMs = options.recruitDurationMs;
    this.researchDurationMs = options.researchDurationMs;
    this.marchDurationMs = options.marchDurationMs;
    this.returnDurationMs = options.returnDurationMs;
    this.autoResolveMs = options.autoResolveMs ?? DEFAULT_AUTO_RESOLVE_MS;
    this.devSeedNobles = Math.max(0, Math.floor(options.devSeedNobles ?? 0));
    this.devSeedArmy = options.devSeedArmy;
    this.devSeedBuildingLevel = Math.max(0, Math.floor(options.devSeedBuildingLevel ?? 0));
    this.now = options.now ?? (() => new Date());
    try {
      this.db.exec("PRAGMA foreign_keys = ON; PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000;");
      this.migrate();
      this.seedWorld();
      this.ensureEconomyRows();
    } catch (error) {
      // No store is returned on a failed upgrade. Release the file here
      // so the operator can inspect or retry it without restarting Node.
      this.db.close();
      throw error;
    }
  }

  close(): void {
    this.db.close();
  }

  subscribe(listener: (event: StoredWorldEvent) => void): () => void {
    this.listeners.add(listener);
    return () => this.listeners.delete(listener);
  }

  private publish(events: StoredWorldEvent[]): void {
    for (const event of events) {
      for (const listener of this.listeners) listener(event);
    }
  }

  private migrate(): void {
    for (const [version, filename] of [[2, "0002_gate_b_local_sqlite.sql"], [3, "0003_gate_c_economy.sql"], [4, "0004_gate_d_warfare.sql"], [5, "0005_roblox_identity.sql"], [6, "0006_battles_slice_a.sql"]] as const) {
      const migrationPath = fileURLToPath(new URL(`../db/migrations/${filename}`, import.meta.url));
      this.db.exec(readFileSync(migrationPath, "utf8"));
      this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)").run(version, this.now().toISOString());
    }
    this.migrateFreeholdSeatKind();
    this.migrateRealmOfPower();
    this.migrateBuildQueue();
    this.migrateHorses();
    this.migrateScoutRealmIntel();
    this.migrateOpenSeats();
    this.migrateMarchRoutesAndHorseFraction();
    this.withTransaction(() => {
      const columns = this.db.prepare("PRAGMA table_info(local_battle_sessions)").all() as DbRow[];
      if (!columns.some(column => column.name === "settlement_json")) {
        this.db.exec(readFileSync(new URL("../db/migrations/0015_battle_settlement.sql", import.meta.url), "utf8"));
      }
      this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
        .run(15, this.now().toISOString());
    });
  }

  /**
   * Migration 0007, run CONDITIONALLY.
   *
   * Every other migration is IF NOT EXISTS and replays harmlessly on each boot.
   * 0007 cannot be: SQLite has no way to alter a CHECK constraint, so widening
   * `seat_kind` to accept 'freehold' means rebuilding the table - copy, drop,
   * rename. Replaying that unconditionally would churn the kingdoms table on
   * every single startup.
   *
   * So we read the live schema and act only if the old constraint is still
   * there. Checking the schema rather than the migrations table is deliberate:
   * a row saying "applied" is a claim, while the constraint text is the fact,
   * and this project has already been bitten twice by trusting a claim over the
   * thing itself.
   */
  private migrateFreeholdSeatKind(): void {
    const row = this.db.prepare(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'local_kingdoms'",
    ).get() as DbRow | undefined;
    if (!row) return;
    if (String(row.sql).includes("'freehold'")) return;

    const migrationPath = fileURLToPath(new URL("../db/migrations/0007_freeholds.sql", import.meta.url));
    this.db.exec(readFileSync(migrationPath, "utf8"));
    this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
      .run(7, this.now().toISOString());
  }

  /**
   * Migration 0008, run CONDITIONALLY - same reason as 0007. `ALTER TABLE ADD
   * COLUMN` throws on the second run, and migrate() replays everything.
   *
   * Backfills every existing settlement's Realm of Power from its buildings, so
   * a world created under the loyalty model keeps a sensible conquest state
   * rather than sitting at zero and being free to take.
   */
  private migrateRealmOfPower(): void {
    const columns = this.db.prepare("PRAGMA table_info(local_villages)").all() as DbRow[];
    if (columns.some((column) => String(column.name) === "realm_of_power")) return;

    const migrationPath = fileURLToPath(new URL("../db/migrations/0008_realm_of_power.sql", import.meta.url));
    this.db.exec(readFileSync(migrationPath, "utf8"));

    const now = this.now().toISOString();
    for (const row of this.db.prepare("SELECT id, buildings_json FROM local_villages").all() as DbRow[]) {
      const maximum = settlementPoints(parseJson<BuildingLevels>(row.buildings_json));
      this.db.prepare("UPDATE local_villages SET realm_of_power = ?, realm_of_power_at = ? WHERE id = ?")
        .run(maximum, now, String(row.id));
    }
    this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
      .run(8, now);
  }

  /**
   * Migration 0009, run CONDITIONALLY - SQLite cannot alter a CHECK constraint,
   * so widening `status` to accept 'waiting' means rebuilding the table, and
   * migrate() replays everything in its unconditional loop.
   *
   * Decided by reading the LIVE SCHEMA rather than the migrations table, for
   * the same reason as 0007: a row saying "applied" is a claim, the constraint
   * text is the fact.
   */
  private migrateBuildQueue(): void {
    const row = this.db.prepare(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'local_construction_jobs'",
    ).get() as DbRow | undefined;
    if (!row) return;
    if (String(row.sql).includes("'waiting'")) return;

    const migrationPath = fileURLToPath(new URL("../db/migrations/0009_build_queue.sql", import.meta.url));
    this.db.exec(readFileSync(migrationPath, "utf8"));
    this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
      .run(9, this.now().toISOString());
  }

  /** Migration 0010, CONDITIONAL — see migrateRealmOfPower for why. */
  private migrateHorses(): void {
    const columns = this.db.prepare("PRAGMA table_info(local_villages)").all() as DbRow[];
    if (columns.some((column) => String(column.name) === "horses")) return;
    const migrationPath = fileURLToPath(new URL("../db/migrations/0010_horses.sql", import.meta.url));
    this.db.exec(readFileSync(migrationPath, "utf8"));
    this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
      .run(10, this.now().toISOString());
  }

  private migrateScoutRealmIntel(): void {
    const columns = this.db.prepare("PRAGMA table_info(local_scout_reports)").all() as DbRow[];
    if (columns.some((column) => String(column.name) === "observed_realm_of_power")) return;
    const migrationPath = fileURLToPath(new URL("../db/migrations/0011_scout_realm_intel.sql", import.meta.url));
    this.db.exec(readFileSync(migrationPath, "utf8"));
    this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
      .run(11, this.now().toISOString());
  }

  private migrateOpenSeats(): void {
    const row = this.db.prepare(
      "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'local_kingdoms'",
    ).get() as DbRow | undefined;
    if (!row) return;
    if (String(row.sql).includes("'open'")) return;
    const migrationPath = fileURLToPath(new URL("../db/migrations/0012_open_seats.sql", import.meta.url));
    this.db.exec(readFileSync(migrationPath, "utf8"));
    this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)")
      .run(12, this.now().toISOString());
  }

  // Both development branches wrote version 13. Detect the actual schema,
  // preserve the original date for a horse-only world, and add only what's
  // missing. A failed upgrade must leave the old world and ledger together.
  private migrateMarchRoutesAndHorseFraction(): void {
    this.withTransaction(() => {
      const marches = this.db.prepare("PRAGMA table_info(local_marches)").all() as DbRow[];
      const villages = this.db.prepare("PRAGMA table_info(local_villages)").all() as DbRow[];
      const hasRoutes = marches.some((column) => column.name === "route");
      const hasFraction = villages.some((column) => column.name === "horses_fraction");
      if (!hasRoutes && hasFraction) {
        this.db.exec("UPDATE OR IGNORE local_schema_migrations SET version = 14 WHERE version = 13");
      }
      if (!hasRoutes) {
        this.db.exec(readFileSync(new URL("../db/migrations/0013_march_routes.sql", import.meta.url), "utf8"));
      }
      if (!hasFraction) {
        this.db.exec(readFileSync(new URL("../db/migrations/0014_horse_fraction.sql", import.meta.url), "utf8"));
      }
      const record = this.db.prepare("INSERT OR IGNORE INTO local_schema_migrations(version, applied_at) VALUES (?, ?)");
      const appliedAt = this.now().toISOString();
      record.run(13, appliedAt);
      record.run(14, appliedAt);
    });
  }

  /**
   * Bring a village's herd up to date.
   *
   * A Stable stocks itself the first time it stands: [Adam] horses are BRED,
   * and a stable with no horses is not a stable. After that the herd grows on
   * its own, capped by Stable level — the cap being the pressure that makes a
   * breeder want to sell rather than a rule telling them to.
   */
  private accrueHorses(villageId: string, at: Date): void {
    const row = this.db.prepare("SELECT buildings_json, horses, horses_at, horses_fraction FROM local_villages WHERE id = ?")
      .get(villageId) as DbRow | undefined;
    if (!row) return;
    const stable = parseJson<BuildingLevels>(row.buildings_json).stable ?? 0;
    const held = Number(row.horses ?? 0);

    // No Stable: nothing breeds. `horses_at` is deliberately left NULL, because
    // a NULL is what marks "this village has never had a Stable" - stamping it
    // here would mean a Stable built later never received its breeding pair.
    if (stable < 1) return;

    // First time a Stable stands here: it arrives with its pair. [Adam] horses
    // are BRED, and a stable with no horses is not a stable.
    if (!row.horses_at) {
      this.db.prepare("UPDATE local_villages SET horses = ?, horses_at = ?, state_version = state_version + 1 WHERE id = ?")
        .run(Math.max(held, BREEDING_PAIR), at.toISOString(), villageId);
      return;
    }

    const since = Date.parse(String(row.horses_at));
    if (!Number.isFinite(since)) {
      this.db.prepare("UPDATE local_villages SET horses_at = ? WHERE id = ?").run(at.toISOString(), villageId);
      return;
    }
    const hours = Math.max(0, (at.getTime() - since) / 3_600_000);
    if (hours <= 0) return;
    // Keep the fraction durably: snapshots every ten seconds must breed the
    // same herd as one snapshot after an hour. At capacity, production is lost
    // rather than banked for the next conversion. The shared rule still owns
    // whole-animal growth and capacity; the store owns elapsed-time carry.
    const rate = horsesPerHour(stable);
    const production = Number(row.horses_fraction ?? 0) + rate * hours;
    const grown = accrueHorses({ horses: held, stableLevel: stable, hours: (production + 1e-9) / rate });
    const fraction = grown >= horseCapacity(stable) ? 0 : Math.max(0, production - (grown - held));
    if (grown !== held) {
      this.db.prepare("UPDATE local_villages SET horses = ?, horses_at = ?, horses_fraction = ?, state_version = state_version + 1 WHERE id = ?")
        .run(grown, at.toISOString(), fraction, villageId);
    } else {
      this.db.prepare("UPDATE local_villages SET horses_at = ?, horses_fraction = ? WHERE id = ?").run(at.toISOString(), fraction, villageId);
    }
  }

  private seedWorld(): void {
    const existing = Number((this.db.prepare("SELECT COUNT(*) AS count FROM local_worlds").get() as DbRow).count);
    if (existing > 0) return;

    const createdAt = this.now().toISOString();
    const fixture = createTwoPlayerWorldFixture({ seed: "gate-b-emberfall", createdAt });
    this.withTransaction(() => {
      this.db.prepare(`
        INSERT INTO local_worlds(id, contract_version, version, name, seed, width, height, status, created_at)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
      `).run(fixture.id, fixture.contractVersion, fixture.version, "World 1 — Emberfall", fixture.seed, fixture.width, fixture.height, fixture.status, fixture.createdAt);

      const insertKingdom = this.db.prepare(`
        INSERT INTO local_kingdoms(
          id, world_id, name, color, seat_kind, controller_player_id, capital_village_id,
          troop_levels_json, war_victory_points, villages_conquered, alive
        ) VALUES (?, ?, ?, ?, ?, NULL, ?, ?, ?, ?, ?)
      `);
      for (const [index, kingdom] of fixture.kingdoms.entries()) {
        const initialName = kingdom.seatKind !== "freehold" && index < 2 ? `Frontier March ${index + 1}` : kingdom.name;
        insertKingdom.run(
          kingdom.id,
          kingdom.worldId,
          initialName,
          kingdom.color,
          // A freshly seeded world has no players in it. The fixture's two
          // "human" kingdoms are placeholders, not occupants - they seed as
          // 'open': fresh-start seats that findOpenSeat() hands out FIRST and
          // that the AI tick never develops (migration 0012). The four named
          // kingdoms seed as 'ai' and are claimable once the open seats run
          // out. Freeholds must survive verbatim: one stamped 'ai' would be
          // handed to a player as their starting kingdom - seating them
          // inside the very thing the game wants them to conquer.
          kingdom.seatKind === "freehold" ? "freehold" : index < 2 ? "open" : "ai",
          kingdom.capitalVillageId,
          JSON.stringify(kingdom.troopLevels),
          kingdom.warVictoryPoints,
          kingdom.villagesConquered,
          kingdom.alive ? 1 : 0,
        );
      }

      const insertVillage = this.db.prepare(`
        INSERT INTO local_villages(
          id, world_id, kingdom_id, name, x, y, is_capital, loyalty, realm_of_power, realm_of_power_at,
          horses, horses_at, resources_json, buildings_json, army_json, state_version
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      `);
      for (const [index, village] of fixture.villages.entries()) {
        // DEV SEEDING. Off in production, additive rather than replacing, so
        // nothing else about the fixture shifts underneath the tests.
        //
        // ⚠️ NEVER seeds a Freehold. The knobs exist so a Studio drill can walk
        // a path that would otherwise take hours of real training - arming the
        // TARGET as well as the attacker defeats the point, and it does so
        // INVISIBLY: the drill simply loses and nothing on screen says why.
        // That is exactly how the 2026-08-22 conquest run died, at 875 attack
        // against 1,828 defence.
        const isFreehold = fixture.kingdoms.find((k) => k.id === village.kingdomId)?.seatKind === "freehold";
        let buildings = village.buildings;
        let horses = 0;
        if (!isFreehold && this.devSeedBuildingLevel > 0) {
          buildings = { ...buildings };
          for (const id of BUILDING_TYPES) {
            buildings[id] = Math.min(this.devSeedBuildingLevel, BUILDINGS[id].maxLevel);
          }
          // A seeded Stable comes with a full herd, so horses are something you
          // can SEE in a test rather than something you wait hours for.
          horses = horseCapacity(buildings.stable);
        }
        let army = village.army;
        if (!isFreehold) {
          if (this.devSeedArmy) {
            army = addArmies(army, { ...emptyArmy(), ...this.devSeedArmy });
          }
          if (this.devSeedNobles > 0) {
            army = { ...army, noble: (army.noble ?? 0) + this.devSeedNobles };
          }
        }
        insertVillage.run(
          village.id,
          village.worldId,
          village.kingdomId,
          index < 2 ? `Open Seat ${index + 1}` : village.name,
          village.x,
          village.y,
          village.isCapital ? 1 : 0,
          // `loyalty` is a dead column kept only because dropping it would mean
          // another table rebuild. Realm of Power is the live track, and a new
          // settlement starts at its own maximum - untouched.
          0,
          Math.max(1, settlementPoints(buildings)),
          fixture.createdAt,
          horses,
          // Stamped only when a Stable already stands, so a village that builds
          // one LATER still receives its breeding pair (a NULL is what marks
          // "never had a Stable").
          buildings.stable > 0 ? fixture.createdAt : null,
          JSON.stringify(village.resources),
          JSON.stringify(buildings),
          JSON.stringify(army),
          village.stateVersion,
        );
      }
    });
  }

  private ensureEconomyRows(): void {
    this.db.prepare(`
      INSERT OR IGNORE INTO local_village_economy(village_id, last_materialized_at, resource_carry_json, layout_json)
      SELECT id, ?, '{"wood":0,"stone":0,"iron":0}', '{}' FROM local_villages
    `).run(this.now().toISOString());
  }

  // Shared seat-claim mechanics. register() and linkRobloxPlayer() MUST found
  // kingdoms identically or web- and Roblox-founded kingdoms drift apart
  // structurally; every claim change goes through these two helpers.
  private findOpenSeat(): { kingdomId: string; worldId: string; villageId: string } {
    const seat = this.db.prepare(`
      SELECT k.id, k.world_id, k.capital_village_id
      FROM local_kingdoms k
      JOIN local_villages v ON v.id = k.capital_village_id AND v.kingdom_id = k.id AND v.world_id = k.world_id
      WHERE k.controller_player_id IS NULL AND k.seat_kind IN ('open', 'ai') AND k.alive = 1
      ORDER BY CASE k.seat_kind WHEN 'open' THEN 0 ELSE 1 END, k.id
      LIMIT 1
    `).get() as DbRow | undefined;
    if (!seat) throw new StoreError("WORLD_FULL", "This alpha world has no open kingdom seats.", 409);
    return { kingdomId: String(seat.id), worldId: String(seat.world_id), villageId: String(seat.capital_village_id) };
  }

  private occupySeat(seat: { kingdomId: string; worldId: string; villageId: string }, playerId: string, kingdomName: string): StoredWorldEvent {
    this.db.prepare(`
      UPDATE local_kingdoms
      SET controller_player_id = ?, seat_kind = 'human', name = ?
      WHERE id = ?
    `).run(playerId, kingdomName, seat.kingdomId);
    this.db.prepare("UPDATE local_villages SET name = ?, state_version = state_version + 1 WHERE id = ?")
      .run(`${kingdomName} Keep`, seat.villageId);
    const worldVersion = this.incrementWorldVersion(seat.worldId);
    return this.insertEvent(seat.worldId, worldVersion, "kingdom.claimed", {
      kingdomId: seat.kingdomId,
      playerId,
      kingdomName,
    });
  }

  private kingdomNameTaken(name: string): boolean {
    return this.db.prepare("SELECT 1 FROM local_kingdoms WHERE name = ? COLLATE NOCASE").get(name) !== undefined;
  }

  register(input: { username: string; password: string; kingdomName: string }): { token: string; player: SessionPlayer } {
    const username = normalizeUsername(input.username);
    const kingdomName = normalizeKingdomName(input.kingdomName);
    if (input.password.length < 8 || input.password.length > 128) {
      throw new StoreError("INVALID_PASSWORD", "Password must be 8–128 characters.", 400);
    }

    const existing = this.db.prepare("SELECT 1 FROM local_players WHERE username = ?").get(username);
    if (existing) throw new StoreError("USERNAME_TAKEN", "That username is already registered.", 409);
    if (this.kingdomNameTaken(kingdomName)) {
      throw new StoreError("KINGDOM_NAME_TAKEN", "That kingdom name already exists in this world.", 409);
    }

    const playerId = `player-${randomUUID()}`;
    const salt = randomBytes(16);
    const digest = passwordDigest(input.password, salt);
    const createdAt = this.now().toISOString();
    let kingdomId = "";
    const published: StoredWorldEvent[] = [];

    this.withTransaction(() => {
      const seat = this.findOpenSeat();
      kingdomId = seat.kingdomId;
      this.db.prepare(`
        INSERT INTO local_players(id, username, password_salt, password_hash, kingdom_id, created_at)
        VALUES (?, ?, ?, ?, ?, ?)
      `).run(playerId, username, salt.toString("hex"), digest.toString("hex"), kingdomId, createdAt);
      published.push(this.occupySeat(seat, playerId, kingdomName));
    });

    const token = this.createSession(playerId);
    this.publish(published);
    return { token, player: { id: playerId, username, kingdomId } };
  }

  // Session, state, rallies and commands must all agree on the identity
  // namespace. Only the isolated Studio drill overrides this predicate.
  acceptsRobloxUserId(value: unknown): value is number {
    return isRobloxUserId(value);
  }

  linkRobloxPlayer(input: { robloxUserId: number; displayName: string }): { player: SessionPlayer; created: boolean } {
    const robloxUserId = input.robloxUserId;
    if (!this.acceptsRobloxUserId(robloxUserId)) {
      throw new StoreError("INVALID_ROBLOX_USER", "robloxUserId must be a positive integer.", 400);
    }
    const existing = this.peekRobloxPlayer(robloxUserId);
    if (existing) return { player: existing, created: false };

    // Base name is capped at 20 so every generated candidate stays inside
    // normalizeKingdomName's 32-char ceiling ("'s Realm 99" adds 11).
    const baseName = String(input.displayName ?? "").replace(/[^A-Za-z0-9 _-]/g, "").replace(/\s+/g, " ").trim().slice(0, 20).trim() || `Ruler ${robloxUserId % 100000}`;
    const playerId = `player-${randomUUID()}`;
    // The ':' namespace is un-squattable: normalizeUsername rejects ':' on the
    // web register path, so no web account can ever pre-claim this username.
    const username = `roblox:${robloxUserId}`;
    const createdAt = this.now().toISOString();
    let kingdomId = "";
    const published: StoredWorldEvent[] = [];

    this.withTransaction(() => {
      const seat = this.findOpenSeat();
      kingdomId = seat.kingdomId;

      let kingdomName = "";
      const candidates = [`${baseName}'s Realm`];
      for (let suffix = 2; suffix <= 99; suffix += 1) candidates.push(`${baseName}'s Realm ${suffix}`);
      for (const candidate of candidates) {
        if (!this.kingdomNameTaken(candidate)) {
          kingdomName = candidate;
          break;
        }
      }
      if (!kingdomName) kingdomName = normalizeKingdomName(`Realm ${playerId.slice(7, 15)}`);

      this.db.prepare(`
        INSERT INTO local_players(id, username, password_salt, password_hash, kingdom_id, created_at)
        VALUES (?, ?, '', '', ?, ?)
      `).run(playerId, username, kingdomId, createdAt);
      this.db.prepare("INSERT INTO roblox_players(roblox_user_id, player_id, created_at) VALUES (?, ?, ?)")
        .run(robloxUserId, playerId, createdAt);
      published.push(this.occupySeat(seat, playerId, normalizeKingdomName(kingdomName)));
    });

    this.publish(published);
    return { player: { id: playerId, username, kingdomId }, created: true };
  }

  /**
   * A rally step from the batched state pull. The commander's position is a
   * client claim (Roblox movement is client-authoritative), so a step lands
   * only if it is WALKABLE: within BATTLE_RALLY_CLAMP order-units/second of
   * the last accepted position. A teleport-sized move is rejected and
   * logged - that log line is the spoof audit the red team asked for.
   *
   * The pace clock lives in memory on purpose (no schema change): a server
   * restart forgets the clock, never the position - the first step after a
   * restart is judged from the stored row at walking pace from "now", which
   * fails safe toward rejecting a jump.
   *
   * Anything stale or malformed is IGNORED, never an error: a rally arriving
   * after its battle resolved is the normal end of every rally.
   */
  applyRallyUpdate(entry: unknown): void {
    if (typeof entry !== "object" || entry === null) return;
    const claim = entry as { robloxUserId?: unknown; battleId?: unknown; sequence?: unknown; x?: unknown; y?: unknown };
    const robloxUserId = claim.robloxUserId;
    const battleId = String(claim.battleId ?? "");
    const sequence = Math.trunc(Number(claim.sequence));
    const x = Math.trunc(Number(claim.x));
    const y = Math.trunc(Number(claim.y));
    if (!this.acceptsRobloxUserId(robloxUserId) || !battleId || !Number.isInteger(sequence) || sequence < 1) return;
    if (!Number.isInteger(x) || !Number.isInteger(y) || x < 0 || y < 0 || x > 5000 || y > 5000) return;
    const player = this.peekRobloxPlayer(robloxUserId);
    if (!player) return;
    const battle = this.db.prepare("SELECT status, attacker_kingdom_id FROM local_battle_sessions WHERE id = ?")
      .get(battleId) as DbRow | undefined;
    if (!battle || String(battle.status) !== "open" || String(battle.attacker_kingdom_id) !== player.kingdomId) return;
    const row = this.db.prepare("SELECT x, y FROM local_battle_orders WHERE battle_id = ? AND sequence = ?")
      .get(battleId, sequence) as DbRow | undefined;
    if (!row) return;

    const key = `${battleId}:${sequence}`;
    const nowMs = this.now().getTime();
    const last = this.rallyClocks.get(key) ?? { x: Number(row.x), y: Number(row.y), atMs: nowMs };
    // Bankable time is capped: at the 10s heartbeat cadence an uncapped
    // delta would allow the whole field in one step, making the clamp
    // decorative. Three seconds of walking is the most any single sample
    // may claim, however long it waited.
    const deltaSeconds = Math.min(Math.max((nowMs - last.atMs) / 1000, 0.05), 3);
    const allowed = BATTLE_RALLY_CLAMP * deltaSeconds;
    const moved = Math.hypot(x - last.x, y - last.y);
    if (moved > allowed) {
      console.warn(`[rally] rejected teleport-sized move for ${player.kingdomId} on ${key}: ${Math.round(moved)} units in ${deltaSeconds.toFixed(2)}s (allowed ${Math.round(allowed)})`);
      return;
    }
    this.db.prepare("UPDATE local_battle_orders SET x = ?, y = ? WHERE battle_id = ? AND sequence = ?")
      .run(x, y, battleId, sequence);
    this.rallyClocks.set(key, { x, y, atMs: nowMs });
  }

  peekRobloxPlayer(robloxUserId: number): SessionPlayer | null {
    if (!this.acceptsRobloxUserId(robloxUserId)) return null;
    const row = this.db.prepare(`
      SELECT p.id, p.username, p.kingdom_id
      FROM roblox_players r JOIN local_players p ON p.id = r.player_id
      WHERE r.roblox_user_id = ?
    `).get(robloxUserId) as DbRow | undefined;
    return row ? { id: String(row.id), username: String(row.username), kingdomId: String(row.kingdom_id) } : null;
  }

  login(input: { username: string; password: string }): { token: string; player: SessionPlayer } {
    const username = normalizeUsername(input.username);
    const row = this.db.prepare(`
      SELECT id, username, kingdom_id, password_salt, password_hash
      FROM local_players WHERE username = ?
    `).get(username) as DbRow | undefined;
    if (!row) throw new StoreError("INVALID_LOGIN", "Username or password is incorrect.", 401);
    const expected = Buffer.from(String(row.password_hash), "hex");
    const actual = passwordDigest(input.password, Buffer.from(String(row.password_salt), "hex"));
    if (expected.length !== actual.length || !timingSafeEqual(expected, actual)) {
      throw new StoreError("INVALID_LOGIN", "Username or password is incorrect.", 401);
    }
    const player = {
      id: String(row.id),
      username: String(row.username),
      kingdomId: String(row.kingdom_id),
    };
    return { token: this.createSession(player.id), player };
  }

  logout(token: string): void {
    this.db.prepare("DELETE FROM local_sessions WHERE token_hash = ?").run(sessionTokenHash(token));
  }

  authenticate(token: string | undefined): SessionPlayer | null {
    if (!token) return null;
    const row = this.db.prepare(`
      SELECT p.id, p.username, p.kingdom_id
      FROM local_sessions s
      JOIN local_players p ON p.id = s.player_id
      WHERE s.token_hash = ? AND s.expires_at > ?
    `).get(sessionTokenHash(token), this.now().toISOString()) as PlayerRow | undefined;
    if (!row?.kingdom_id) return null;
    return { id: row.id, username: row.username, kingdomId: row.kingdom_id };
  }

  private createSession(playerId: string): string {
    const token = randomBytes(32).toString("base64url");
    const createdAt = this.now();
    const expiresAt = new Date(createdAt.getTime() + 30 * 24 * 60 * 60 * 1000);
    this.db.prepare(`
      INSERT INTO local_sessions(token_hash, player_id, expires_at, created_at)
      VALUES (?, ?, ?, ?)
    `).run(sessionTokenHash(token), playerId, expiresAt.toISOString(), createdAt.toISOString());
    return token;
  }

  getSnapshot(player: SessionPlayer, options: { skipMaterialize?: boolean; omitLegacyChat?: boolean } = {}): SharedWorldSnapshot {
    if (!options.skipMaterialize) this.materializeDueJobs();
    const kingdomRow = this.db.prepare("SELECT * FROM local_kingdoms WHERE id = ?").get(player.kingdomId) as DbRow | undefined;
    if (!kingdomRow) throw new StoreError("KINGDOM_NOT_FOUND", "The player's kingdom no longer exists.", 404);
    const worldId = String(kingdomRow.world_id);
    const fullWorld = this.readWorld(worldId);
    const kingdom = fullWorld.kingdoms.find((candidate) => candidate.id === player.kingdomId);
    if (!kingdom) throw new StoreError("KINGDOM_NOT_FOUND", "The player's kingdom is missing from its world.", 404);
    const world: WorldState = {
      ...fullWorld,
      // A map color and a ruler's name are public. The internal player key
      // and smithy ledger are not. Zero is fog, below the first legal level.
      kingdoms: fullWorld.kingdoms.map((realm) => realm.id === player.kingdomId ? realm : {
        ...realm,
        controllerPlayerId: null,
        troopLevels: Object.fromEntries(TROOP_ORDER.map((troop) => [troop, 0])) as KingdomState["troopLevels"],
      }),
      villages: fullWorld.villages.map((village) => this.fogVillageForKingdom(village, player.kingdomId)),
    };
    // Waiting rows have placeholder dates. Keep them out of the timed
    // contract and expose only their queue position and price to the owner.
    const jobs: ConstructionJob[] = [];
    const waitingConstructionJobs: WaitingConstruction[] = [];
    const byVillage = new Map<string, DbRow[]>();
    const construction = this.db.prepare(`
      SELECT id, village_id, building, target_level, started_at, completes_at, status
      FROM local_construction_jobs
      WHERE world_id = ? AND status IN ('queued', 'waiting')
        AND village_id IN (SELECT id FROM local_villages WHERE kingdom_id = ?)
      ORDER BY village_id, rowid
    `).all(worldId, player.kingdomId) as DbRow[];
    for (const row of construction) {
      const villageId = String(row.village_id);
      const building = String(row.building) as BuildingType;
      const targetLevel = Number(row.target_level);
      const order = { id: String(row.id), villageId, building, targetLevel };
      const pending = byVillage.get(villageId) ?? [];
      const position = pending.push(row);
      byVillage.set(villageId, pending);
      if (row.status === "waiting") {
        waitingConstructionJobs.push({ ...order, position, cost: buildingCost(building, targetLevel - 1) });
      } else {
        jobs.push({ ...order, startedAt: String(row.started_at), completesAt: String(row.completes_at) });
      }
    }
    jobs.sort((a, b) => a.completesAt.localeCompare(b.completesAt));
    const chatMessages = options.omitLegacyChat ? [] : (this.db.prepare(`
      SELECT id, player_id, kingdom_id, username, kingdom_name, arena_tier, body, sent_at
      FROM local_chat_messages WHERE world_id = ?
      ORDER BY sent_at DESC, id DESC LIMIT 50
    `).all(worldId) as DbRow[]).reverse().map((row) => ({
      id: String(row.id),
      playerId: String(row.player_id),
      kingdomId: String(row.kingdom_id),
      username: String(row.username),
      kingdomName: String(row.kingdom_name),
      arenaTier: String(row.arena_tier),
      body: String(row.body),
      sentAt: String(row.sent_at),
    }));
    const serverTime = this.now().toISOString();
    return {
      snapshotVersion: world.version,
      serverTime,
      player,
      kingdom,
      arena: {
        playerId: player.id,
        seasonId: "season-1",
        warVictoryPoints: kingdom.warVictoryPoints,
        worldWins: 0,
        villagesConquered: kingdom.villagesConquered,
        tier: arenaTier(kingdom.warVictoryPoints),
      },
      world,
      troopCatalog: TROOP_ORDER.map((troop) => {
        const definition = TROOPS[troop];
        const conversion = cavalryConversion(troop);
        const researchLevel = Number(kingdom.troopLevels[troop] ?? 1);
        return {
          troop,
          cost: conversion ? { wood: 0, stone: 0, iron: 0 } : definition.cost,
          conversion: conversion ? { from: conversion.from, soldiersPerUnit: 1, horsesPerUnit: conversion.horses } : null,
          population: definition.population,
          barracksLevel: definition.barracksLevel,
          requires: definition.requires ?? {},
          baseSeconds: definition.baseSeconds,
          researchLevel,
          nextResearch: researchLevel < 10
            ? { targetLevel: researchLevel + 1, cost: troopResearchCost(troop, researchLevel + 1) }
            : null,
        };
      }),
      villageEconomy: fullWorld.villages.filter((village) => village.kingdomId === player.kingdomId).map((village) => this.readVillageEconomy(village, byVillage.get(village.id) ?? [])),
      constructionJobs: jobs,
      waitingConstructionJobs,
      recruitmentJobs: this.readRecruitmentJobs(worldId).filter((job) => fullWorld.villages.some((village) => village.id === job.villageId && village.kingdomId === player.kingdomId)),
      researchJobs: this.readResearchJobs(worldId).filter((job) => job.kingdomId === player.kingdomId),
      marches: this.readMarches(player.kingdomId),
      attackTravel: ATTACK_TRAVEL,
      merlinMemory: MERLIN_MEMORY,
      merlinBeacon: MERLIN_BEACON,
      watchReports: this.readWatchReports(player.kingdomId, serverTime),
      scoutReports: this.readScoutReports(player.kingdomId),
      battleSessions: this.readBattleSessions(player.kingdomId),
      // Several settlements can share one deadline. Break ties by receipt
      // insertion order rather than the random notification UUID.
      notifications: (this.db.prepare(`
        SELECT id, kind, message, created_at FROM local_kingdom_notifications
        WHERE kingdom_id = ? ORDER BY created_at DESC, rowid DESC LIMIT 12
      `).all(player.kingdomId) as DbRow[]).map((row) => ({
        id: String(row.id),
        kind: String(row.kind) as KingdomNotification["kind"],
        message: String(row.message),
        createdAt: String(row.created_at),
      })),
      chatMessages,
    };
  }

  readEvents(worldId: string, sinceVersion: number, forKingdomId?: string): StoredWorldEvent[] {
    const events = (this.db.prepare(`
      SELECT world_id, world_version, event_sequence, event_type, payload_json, created_at
      FROM local_world_events
      WHERE world_id = ? AND world_version > ?
      ORDER BY world_version, event_sequence
    `).all(worldId, sinceVersion) as DbRow[]).map((row) => ({
      worldId: String(row.world_id),
      worldVersion: Number(row.world_version),
      eventSequence: Number(row.event_sequence),
      type: String(row.event_type),
      payload: parseJson(row.payload_json),
      createdAt: String(row.created_at),
    }));
    if (!forKingdomId) return events;
    return events
      .map((event) => this.filterEventForKingdom(event, forKingdomId))
      .filter((event): event is StoredWorldEvent => event !== null);
  }

  /**
   * The event stream wears the same fog as the snapshot (audit finding 8.2:
   * before this, /api/world/events?since=0 handed any session every rival's
   * exact resources, buildings, army and march timings - the entire premise
   * of scouting, free).
   *
   * Private events (marches, scout reports, queue orders, battles you are
   * not part of) are dropped for other readers; public ones pass with any
   * embedded village fogged and foreign job details stripped. Consumers
   * already tolerate version gaps - the snapshot is the authority.
   */
  filterEventForKingdom(event: StoredWorldEvent, kingdomId: string): StoredWorldEvent | null {
    const payload = event.payload as Record<string, unknown> | null;
    if (!payload || typeof payload !== "object") return event;

    switch (event.type) {
      case "chat.message":
      case "kingdom.claimed":
        return event;

      case "village.changed":
      case "recruitment.completed": {
        const village = payload.village as VillageState | undefined;
        if (!village || village.kingdomId === kingdomId) return event;
        // Foreign: the village is fogged and the job/message details
        // (which name the building or troop) do not travel.
        return { ...event, payload: { village: this.fogVillageForKingdom(village, kingdomId) } };
      }

      case "troop.level.changed": {
        // A captured smithy can finish its previous ruler's research.
        // Read the original job for both live delivery and historical events.
        const village = payload.village as VillageState | undefined;
        if (!village) return null;
        const visible = this.fogVillageForKingdom(village, kingdomId);
        const ownsJob = this.db.prepare("SELECT 1 FROM local_research_jobs WHERE id = ? AND kingdom_id = ?")
          .get(String(payload.completedJobId ?? ""), kingdomId);
        return { ...event, payload: ownsJob ? { ...payload, village: visible } : { village: visible } };
      }

      case "march.changed":
      case "march.arrived":
      case "march.completed": {
        const march = payload.march as { kingdomId?: string } | undefined;
        if (march?.kingdomId !== kingdomId) return null;
        // A recall may start after the departure village changed hands.
        const village = payload.village as VillageState | undefined;
        return village ? { ...event, payload: { ...payload, village: this.fogVillageForKingdom(village, kingdomId) } } : event;
      }

      case "recruitment.queued": {
        const villageId = String(payload.villageId ?? "");
        return this.villageOwnerKingdomId(villageId) === kingdomId ? event : null;
      }

      case "research.queued": {
        const job = payload.researchJob as { kingdomId?: string } | undefined;
        return job?.kingdomId === kingdomId ? event : null;
      }

      case "scout.report.ready": {
        const report = payload.report as { kingdomId?: string } | undefined;
        return report?.kingdomId === kingdomId ? event : null;
      }

      case "battle.started":
      case "battle.retreated":
      case "battle.resolved": {
        const battle = payload.battle as { attackerKingdomId?: string; defenderKingdomId?: string } | undefined;
        const involved = battle?.attackerKingdomId === kingdomId || battle?.defenderKingdomId === kingdomId;
        return involved ? event : null;
      }

      case "village.conquered": {
        // Conquest is public news (the map changed hands) - but the village
        // detail inside it is only for the two kingdoms that fought over it.
        const involved = payload.fromKingdomId === kingdomId || payload.toKingdomId === kingdomId;
        if (involved) return event;
        const village = payload.village as VillageState | undefined;
        return {
          ...event,
          payload: { ...payload, village: village ? this.fogVillageForKingdom(village, kingdomId) : undefined },
        };
      }

      default:
        // A type this filter does not know is a leak waiting to happen:
        // fail closed for foreign readers rather than open.
        return null;
    }
  }

  private villageOwnerKingdomId(villageId: string): string | null {
    const row = this.db.prepare("SELECT kingdom_id FROM local_villages WHERE id = ?").get(villageId) as DbRow | undefined;
    return row ? String(row.kingdom_id) : null;
  }

  // A retry gets the historical answer, never a new action. The HTTP adapter
  // stamps issuedAt anew, so compare the actual order and its review context.
  // This read must not materialize deadlines, publish events or write an inbox row.
  peekCommandReceipt(player: SessionPlayer, envelope: CommandEnvelope): CommandResult | null {
    const row = this.db.prepare("SELECT player_id, request_json, result_json FROM local_command_inbox WHERE command_id = ?")
      .get(envelope.commandId) as DbRow | undefined;
    if (!row) return null;
    if (row.player_id !== player.id || envelope.actorPlayerId !== player.id) {
      return this.reject(envelope.commandId, "FORBIDDEN", "This order cannot be confirmed.", 0);
    }
    const original = parseJson<CommandEnvelope>(row.request_json);
    if (original.commandId !== envelope.commandId || original.actorPlayerId !== player.id
      || original.worldId !== envelope.worldId || original.contractVersion !== envelope.contractVersion
      || original.expectedWorldVersion !== envelope.expectedWorldVersion
      || !isDeepStrictEqual(original.command, envelope.command)) {
      return this.reject(envelope.commandId, "INVALID_COMMAND", "This order changed. Review it again.", 0);
    }
    return parseJson<CommandResult>(row.result_json);
  }

  applyCommand(player: SessionPlayer, envelope: CommandEnvelope): CommandResult {
    // Defence in depth behind the HTTP-layer shape check: an empty commandId
    // must never reach the inbox, where every later "" would replay the first
    // one as a silent success. Not storeRejected - a garbage id cannot be a
    // primary key.
    if (typeof envelope.commandId !== "string" || envelope.commandId.length < 1 || envelope.commandId.length > 128) {
      return this.reject("", "INVALID_COMMAND", "commandId must be a non-empty string of at most 128 characters.", this.currentWorldVersion(String(envelope.worldId ?? "")));
    }
    if (!envelope.command || typeof envelope.command !== "object" || typeof (envelope.command as { type?: unknown }).type !== "string") {
      return this.reject(envelope.commandId, "INVALID_COMMAND", "command must be an object with a string type.", this.currentWorldVersion(String(envelope.worldId ?? "")));
    }
    const duplicate = this.peekCommandReceipt(player, envelope);
    if (duplicate) return duplicate;

    if (envelope.contractVersion !== GAME_CONTRACT_VERSION) {
      return this.storeRejected(player, envelope, "INVALID_CONTRACT", "The client contract version is not supported.");
    }
    if (envelope.actorPlayerId !== player.id) {
      return this.storeRejected(player, envelope, "FORBIDDEN", "The command actor does not match the authenticated player.");
    }
    if (envelope.worldId !== this.worldIdForKingdom(player.kingdomId)) {
      return this.storeRejected(player, envelope, "FORBIDDEN", "The player does not belong to that world.");
    }
    if (!["village.build.queue", "village.recruit.queue", "kingdom.research.queue", "march.launch", "march.cancel", "battle.open", "battle.order", "battle.retreat", "battle.resolve", "chat.send"].includes(envelope.command.type)) {
      return this.storeRejected(player, envelope, "INVALID_COMMAND", "This world command is not active yet.");
    }

    this.materializeDueJobs();
    let result!: CommandResult;
    const published: StoredWorldEvent[] = [];
    this.withTransaction(() => {
      const currentVersion = this.currentWorldVersion(envelope.worldId);
      // Live field orders are exempt from the optimistic world-version check.
      //
      // The check exists so a player cannot act on world state that has moved
      // on. But the world version bumps every time ANY village earns a log of
      // wood, so a running economy makes every client stale within seconds -
      // and a squad order refused for that reason is refused for something that
      // has nothing to do with the battle. Found live on 2026-08-22: the demo
      // tour issued three orders and exactly ONE landed.
      //
      // These commands are safe to exempt because they validate themselves
      // completely against the BATTLE rather than the world: the session must
      // exist, be open, belong to the caller's kingdom, and carry the exact
      // next sequence number. That sequence check is a stronger ordering
      // guarantee than the world version ever gave them.
      //
      // Deliberately narrow. Launching troops or opening a battle DOES depend
      // on the world the player was looking at, and still guards.
      const isLiveFieldOrder = envelope.command.type === "battle.order"
        || envelope.command.type === "battle.retreat";
      if (!isLiveFieldOrder && currentVersion !== envelope.expectedWorldVersion) {
        result = this.reject(envelope.commandId, "WORLD_VERSION_CONFLICT", "The world changed before this command was applied.", currentVersion);
        this.insertCommand(player, envelope, result);
        return;
      }

      if (envelope.command.type === "chat.send") {
        if (typeof envelope.command.payload?.body !== "string") {
          result = this.reject(envelope.commandId, "INVALID_COMMAND", "World chat messages must contain 1–280 characters.", currentVersion);
          this.insertCommand(player, envelope, result);
          return;
        }
        const body = envelope.command.payload.body.trim().replace(/\s+/g, " ");
        if (envelope.command.payload.channelId !== `world:${envelope.worldId}` || body.length < 1 || body.length > 280) {
          result = this.reject(envelope.commandId, "INVALID_COMMAND", "World chat messages must contain 1–280 characters.", currentVersion);
          this.insertCommand(player, envelope, result);
          return;
        }
        const kingdomRow = this.db.prepare("SELECT name, war_victory_points FROM local_kingdoms WHERE id = ? AND controller_player_id = ?")
          .get(player.kingdomId, player.id) as DbRow | undefined;
        if (!kingdomRow) {
          result = this.reject(envelope.commandId, "FORBIDDEN", "The player does not control a kingdom in this world.", currentVersion);
          this.insertCommand(player, envelope, result);
          return;
        }
        const message: WorldChatMessage = {
          id: `message-${randomUUID()}`,
          playerId: player.id,
          kingdomId: player.kingdomId,
          username: player.username,
          kingdomName: String(kingdomRow.name),
          arenaTier: arenaTier(Number(kingdomRow.war_victory_points)),
          body,
          sentAt: this.now().toISOString(),
        };
        this.db.prepare(`
          INSERT INTO local_chat_messages(id, world_id, player_id, kingdom_id, username, kingdom_name, arena_tier, body, sent_at)
          VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
        `).run(message.id, envelope.worldId, message.playerId, message.kingdomId, message.username, message.kingdomName, message.arenaTier, message.body, message.sentAt);
        const worldVersion = this.incrementWorldVersion(envelope.worldId);
        published.push(this.insertEvent(envelope.worldId, worldVersion, "chat.message", { message }));
        result = { type: "command.accepted", payload: { commandId: envelope.commandId, worldVersion } };
        this.insertCommand(player, envelope, result);
        return;
      }

      if (["march.launch", "march.cancel", "battle.open", "battle.order", "battle.retreat", "battle.resolve"].includes(envelope.command.type)) {
        result = this.applyWarCommand(player, envelope, currentVersion, published);
        this.insertCommand(player, envelope, result);
        return;
      }

      if (envelope.command.type === "village.recruit.queue") {
        result = this.queueRecruitment(player, envelope, envelope.command.payload, currentVersion, published);
        this.insertCommand(player, envelope, result);
        return;
      }

      if (envelope.command.type === "kingdom.research.queue") {
        result = this.queueResearch(player, envelope, envelope.command.payload, currentVersion, published);
        this.insertCommand(player, envelope, result);
        return;
      }

      if (envelope.command.type === "village.build.queue") {
        result = this.queueConstruction(player, envelope, envelope.command.payload, currentVersion, published);
        this.insertCommand(player, envelope, result);
        return;
      }

      result = this.reject(envelope.commandId, "INVALID_COMMAND", "This world command is not active yet.", currentVersion);
      this.insertCommand(player, envelope, result);
    });
    this.publish(published);
    return result;
  }

  /**
   * Queue a construction job through the same core the player command uses.
   * Intended for the AI tick: no player identity, no command inbox.
   */
  queueVillageBuild(worldId: string, villageId: string, building: BuildingType): CommandResult {
    const published: StoredWorldEvent[] = [];
    let result!: CommandResult;
    this.withTransaction(() => {
      result = this.queueConstructionCore(
        worldId,
        villageId,
        building,
        `ai-build-${villageId}-${building}`,
        this.currentWorldVersion(worldId),
        published,
      );
    });
    this.publish(published);
    return result;
  }

  /**
   * Queue recruitment through the same core the player command uses.
   */
  queueVillageRecruit(worldId: string, villageId: string, troop: TroopType, quantity: number): CommandResult {
    const published: StoredWorldEvent[] = [];
    let result!: CommandResult;
    this.withTransaction(() => {
      result = this.queueRecruitmentCore(
        worldId,
        { villageId, troop, quantity },
        `ai-recruit-${villageId}-${troop}`,
        this.currentWorldVersion(worldId),
        published,
      );
    });
    this.publish(published);
    return result;
  }

  /**
   * Launch a scout or attack march through the same core the player command uses.
   */
  launchVillageMarch(
    worldId: string,
    kingdomId: string,
    payload: Extract<GameCommand, { type: "march.launch" }>["payload"],
  ): CommandResult {
    const published: StoredWorldEvent[] = [];
    let result!: CommandResult;
    this.withTransaction(() => {
      result = this.launchMarchCore(
        kingdomId,
        worldId,
        `ai-march-${payload.fromVillageId}-${payload.kind}`,
        payload,
        this.currentWorldVersion(worldId),
        published,
      );
    });
    this.publish(published);
    return result;
  }

  private queueConstruction(
    player: SessionPlayer,
    envelope: CommandEnvelope,
    payload: Extract<GameCommand, { type: "village.build.queue" }>["payload"],
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    const villageRow = this.db.prepare(`
      SELECT v.*, k.controller_player_id
      FROM local_villages v
      JOIN local_kingdoms k ON k.id = v.kingdom_id
      WHERE v.id = ? AND v.world_id = ?
    `).get(payload.villageId, envelope.worldId) as DbRow | undefined;
    if (!villageRow || String(villageRow.controller_player_id) !== player.id) {
      return this.reject(envelope.commandId, "FORBIDDEN", "The player does not own that village.", currentVersion);
    }
    return this.queueConstructionCore(
      envelope.worldId,
      payload.villageId,
      payload.building,
      envelope.commandId,
      currentVersion,
      published,
    );
  }

  private queueConstructionCore(
    worldId: string,
    villageId: string,
    building: BuildingType,
    commandId: string,
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    if (!BUILDING_TYPES.includes(building)) {
      return this.reject(commandId, "INVALID_COMMAND", "Unknown building type.", currentVersion);
    }
    const villageRow = this.db.prepare("SELECT * FROM local_villages WHERE id = ? AND world_id = ?")
      .get(villageId, worldId) as DbRow | undefined;
    if (!villageRow) {
      return this.reject(commandId, "FORBIDDEN", "The player does not own that village.", currentVersion);
    }
    // 'queued' is the job actually building; 'waiting' is one holding its
    // place until the village can pay for it. `completes_at` is NOT NULL in
    // the schema, so the status carries the distinction rather than a null.
    const pending = this.db.prepare(
      "SELECT building, target_level, status FROM local_construction_jobs WHERE village_id = ? AND status IN ('queued', 'waiting') ORDER BY rowid",
    ).all(villageId) as DbRow[];
    const resources = parseJson<ResourceStock>(villageRow.resources_json);
    const buildings = parseJson<BuildingLevels>(villageRow.buildings_json);
    const quote = quoteBuild(buildings, pending, building);
    if ("problem" in quote) return this.reject(commandId, quote.code, quote.problem, currentVersion);
    const currentLevel = quote.targetLevel - 1;
    const cost = quote.cost;

    // Resources are charged when a job STARTS, never when it is queued.
    // Adam's rule: line up what you want, and it goes ahead as production
    // covers it. Queueing is free; building is not.
    const runningJob = pending.some((job) => String(job.status) === "queued");
    // An idle crew can still have a lower level of this building waiting
    // behind an unfunded order. Starting the higher level first would let
    // that older job downgrade the completed building when the queue drains.
    const canStartNow = currentLevel === buildings[building] && !runningJob
      && !this.openBattleForVillage(villageId) && canAfford(resources, cost);
    const startedAt = this.now();
    let job: ConstructionJob;
    if (canStartNow) {
      resources.wood -= cost.wood;
      resources.stone -= cost.stone;
      resources.iron -= cost.iron;
      const durationMs = this.buildDurationMs || buildingDurationSeconds(building, currentLevel, buildings.hq) * 1000;
      job = {
        id: `construction-${randomUUID()}`,
        villageId,
        building,
        targetLevel: currentLevel + 1,
        startedAt: startedAt.toISOString(),
        completesAt: new Date(startedAt.getTime() + durationMs).toISOString(),
      };
      this.db.prepare("UPDATE local_villages SET resources_json = ?, state_version = state_version + 1 WHERE id = ?")
        .run(JSON.stringify(resources), villageId);
    } else {
      // Waiting: no completion time yet. `startNextConstruction` picks it up
      // the moment the village can pay, which is what makes the queue drain
      // by itself.
      // Waiting: `completesAt` is only a placeholder and means nothing until
      // startNextConstruction sets a real one. The 'waiting' status is what
      // keeps materializeDueJobs from ever completing an unpaid job.
      job = {
        id: `construction-${randomUUID()}`,
        villageId,
        building,
        targetLevel: currentLevel + 1,
        startedAt: startedAt.toISOString(),
        completesAt: startedAt.toISOString(),
      };
    }
    this.db.prepare(`
      INSERT INTO local_construction_jobs(id, world_id, village_id, building, target_level, started_at, completes_at, status)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?)
    `).run(job.id, worldId, job.villageId, job.building, job.targetLevel, job.startedAt, job.completesAt,
      canStartNow ? "queued" : "waiting");
    const worldVersion = this.incrementWorldVersion(worldId);
    const village = this.readVillage(villageId);
    published.push(this.insertEvent(worldId, worldVersion, "village.changed", { village, constructionJob: job }));
    return { type: "command.accepted", payload: { commandId, worldVersion, constructionJob: job } };
  }

  private launchMarchCore(
    kingdomId: string,
    worldId: string,
    commandId: string,
    payload: Extract<GameCommand, { type: "march.launch" }>["payload"],
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    const { fromVillageId, targetVillageId, kind, army, plan: launchPlan, route = "road" } = payload;
    if ((route !== "road" && route !== "woods") || (kind !== "attack" && payload.route !== undefined)) {
      return this.reject(commandId, "INVALID_ROUTE", "Choose the road or the woods for an attack.", currentVersion);
    }
    if (!isValidArmy(army) || armyUnitCount(army) < 1 || !["scout", "attack"].includes(kind)) {
      return this.reject(commandId, "INVALID_ARMY", "Send a valid scout or attack formation with at least one troop.", currentVersion);
    }
    if (kind === "scout" && (army.scout < 1 || TROOP_TYPES.some((troop) => troop !== "scout" && army[troop] > 0))) {
      return this.reject(commandId, "INVALID_ARMY", "Scouting marches may contain scouts only.", currentVersion);
    }
    if (kind === "attack" && TROOP_TYPES.every((troop) => TROOPS[troop].attack === 0 || army[troop] === 0)) {
      return this.reject(commandId, "INVALID_ARMY", "An attack needs at least one combat troop.", currentVersion);
    }
    if (kind === "attack" && !this.db.prepare("SELECT 1 FROM local_scout_reports WHERE kingdom_id = ? AND target_village_id = ? LIMIT 1").get(kingdomId, targetVillageId)) {
      return this.reject(commandId, "SCOUT_REQUIRED", "Scout this village before committing an attack march.", currentVersion);
    }
    // The plan is chosen when the attack is DESIGNED (spec SS5: at the war
    // table), not when it lands — otherwise an attack whose owner is offline
    // on arrival has no orders to be fought under and strands forever.
    if (launchPlan !== undefined && !isValidBattlePlan(launchPlan)) {
      return this.reject(commandId, "INVALID_PLAN", "The attack plan contains an unknown order.", currentVersion);
    }
    const from = this.kingdomVillageRow(worldId, fromVillageId, kingdomId);
    const target = this.db.prepare("SELECT * FROM local_villages WHERE id = ? AND world_id = ?").get(targetVillageId, worldId) as DbRow | undefined;
    if (!from) return this.reject(commandId, "FORBIDDEN", "The player does not own the departure village.", currentVersion);
    if (this.openBattleForVillage(fromVillageId)) {
      return this.reject(commandId, "SIEGE_IN_PROGRESS", "The village is under siege — its defenders must hold until the battle ends.", currentVersion);
    }
    if (!target || String(target.kingdom_id) === kingdomId || targetVillageId === fromVillageId) {
      return this.reject(commandId, "INVALID_TARGET", "Choose a foreign village in this world.", currentVersion);
    }
    const remaining = subtractArmy(parseJson<Army>(from.army_json), army);
    if (!remaining) return this.reject(commandId, "INSUFFICIENT_TROOPS", "Those troops are not available in the departure village.", currentVersion);
    const departedAt = this.now();
    const distance = distanceBetween({ x: Number(from.x), y: Number(from.y) }, { x: Number(target.x), y: Number(target.y) });
    // The army that marches decides the pace: a column moves at its slowest
    // unit, so one Trebuchet drags a Crusader raid to a third of its speed.
    const schedule = kind === "attack" ? attackSchedule(distance, army, route, this.marchDurationMs) : null;
    const durationMs = schedule?.travelMs ?? this.marchDurationMs ?? marchDurationSeconds(distance, kind, army) * 1000;
    const spottedAt = schedule ? new Date(departedAt.getTime() + schedule.sightingMs).toISOString() : null;
    const march: MarchState = {
      id: `march-${randomUUID()}`,
      worldId,
      kingdomId,
      fromVillageId,
      targetVillageId,
      kind,
      status: "outbound",
      ...(schedule && { route }),
      army,
      loot: { wood: 0, stone: 0, iron: 0 },
      departedAt: departedAt.toISOString(),
      arrivesAt: new Date(departedAt.getTime() + durationMs).toISOString(),
      battleId: null,
    };
    this.db.prepare("UPDATE local_villages SET army_json = ?, state_version = state_version + 1 WHERE id = ?")
      .run(JSON.stringify(remaining), fromVillageId);
    this.db.prepare(`
      INSERT INTO local_marches(id, world_id, kingdom_id, from_village_id, target_village_id, kind, status, army_json, loot_json, departed_at, arrives_at, battle_id, route, spotted_at)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, ?)
    `).run(march.id, march.worldId, march.kingdomId, march.fromVillageId, march.targetVillageId, march.kind, march.status, JSON.stringify(march.army), JSON.stringify(march.loot), march.departedAt, march.arrivesAt, march.route ?? null, spottedAt);
    if (kind === "attack") {
      // auto_resolve_at stays NULL until the march ARRIVES: the deadline is
      // how long the attacker has at the walls, not how long the road is.
      this.db.prepare("INSERT INTO local_march_plans(march_id, plan_json, auto_resolve_at) VALUES (?, ?, NULL)")
        .run(march.id, JSON.stringify(launchPlan ?? UNPLANNED_ATTACK_PLAN));
    }
    const worldVersion = this.incrementWorldVersion(worldId);
    published.push(this.insertEvent(worldId, worldVersion, "march.changed", { march, village: this.readVillage(fromVillageId) }));
    return { type: "command.accepted", payload: { commandId, worldVersion, march } };
  }

  private applyWarCommand(
    player: SessionPlayer,
    envelope: CommandEnvelope,
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    const command = envelope.command;
    if (command.type === "march.launch") {
      return this.launchMarchCore(
        player.kingdomId,
        envelope.worldId,
        envelope.commandId,
        command.payload,
        currentVersion,
        published,
      );
    }

    if (command.type === "march.cancel") {
      const row = this.db.prepare("SELECT * FROM local_marches WHERE id = ? AND world_id = ?")
        .get(String(command.payload.marchId), envelope.worldId) as DbRow | undefined;
      if (!row || String(row.kingdom_id) !== player.kingdomId) {
        return this.reject(envelope.commandId, "FORBIDDEN", "That march does not answer to you.", currentVersion);
      }
      if (String(row.status) !== "outbound") {
        return this.reject(envelope.commandId, "MARCH_COMMITTED", "They can see the walls — there is no turning back now.", currentVersion);
      }
      // Turn for home from where the column stands: the walk back costs
      // exactly what the walk out has cost so far. The march is still
      // outbound inside this transaction, so elapsed < the full duration.
      const cancelledAt = this.now();
      const { elapsedMs, homeMs } = recallSchedule(Date.parse(String(row.departed_at)), cancelledAt.getTime());
      const journeyMs = Date.parse(String(row.arrives_at)) - Date.parse(String(row.departed_at));
      const fraction = row.route && journeyMs > 0 ? Math.min(1, elapsedMs / journeyMs) : null;
      this.db.prepare("UPDATE local_marches SET status = 'returning', departed_at = ?, arrives_at = ?, return_from_fraction = ? WHERE id = ?")
        .run(cancelledAt.toISOString(), new Date(homeMs).toISOString(), fraction, String(row.id));
      const march = this.readMarch(String(row.id))!;
      const worldVersion = this.incrementWorldVersion(envelope.worldId);
      published.push(this.insertEvent(envelope.worldId, worldVersion, "march.changed", { march, village: this.readVillage(String(row.from_village_id)) }));
      this.insertNotification(envelope.worldId, player.kingdomId, "march",
        `${armyUnitCount(parseJson(String(row.army_json)))} troops turned for home.`, cancelledAt.toISOString());
      return { type: "command.accepted", payload: { commandId: envelope.commandId, worldVersion, march } };
    }

    if (command.type === "battle.open") {
      const marchRow = this.attackMarchRow(String(command.payload.marchId), envelope.worldId, player.kingdomId);
      if (!marchRow || String(marchRow.kind) !== "attack" || String(marchRow.status) !== "awaiting_battle") {
        return this.reject(envelope.commandId, "MARCH_NOT_READY", "That attack has not reached the target or already entered battle.", currentVersion);
      }
      // A pre-upgrade save can still have a waiting attack at a friendly
      // gate. An unchanged scout report is not permission to fight yourself.
      if (marchRow.defender_kingdom_id === player.kingdomId) {
        return this.reject(envelope.commandId, "INVALID_TARGET", "Your kingdom already holds this village.", currentVersion);
      }
      if (!this.intelIsCurrent(
        player.kingdomId,
        String(marchRow.target_village_id),
        Number(command.payload.targetVillageVersion),
        String(marchRow.defender_army_json),
        String(marchRow.defender_buildings_json),
      )) {
        return this.reject(envelope.commandId, "STALE_SCOUT_REPORT", "The defender changed after your report. Scout again before opening battle.", currentVersion);
      }
      const plan = command.payload.plan;
      if (!isValidBattlePlan(plan)) {
        return this.reject(envelope.commandId, "INVALID_PLAN", "The attack plan contains an unknown order.", currentVersion);
      }
      // Sequential sieges (audit finding 8.1): at most one open battle per
      // village. Two concurrent sessions each froze the full garrison and the
      // full stock - the defenders died once but fought twice, and the loot
      // duplicated.
      if (this.openBattleForVillage(String(marchRow.target_village_id))) {
        return this.reject(envelope.commandId, "SIEGE_IN_PROGRESS", "Another army holds the field — wait for their battle to end.", currentVersion);
      }
      const battleId = this.openBattleSession(envelope.worldId, String(command.payload.marchId), marchRow, player.kingdomId, plan);
      // Showing up buys time to command: one +3-minute extension past "now",
      // server-enforced (design 2026-08-23, red-team trimmed from 10 to 3).
      // battle.open is accepted at most once per march, so this cannot be
      // farmed, and MAX keeps an already-later deadline untouched. ISO-8601
      // strings compare lexicographically, which is what SQLite MAX does here.
      const graceUntil = new Date(this.now().getTime() + ATTENDED_GRACE_MS).toISOString();
      this.db.prepare("UPDATE local_march_plans SET auto_resolve_at = MAX(auto_resolve_at, ?) WHERE march_id = ?")
        .run(graceUntil, String(command.payload.marchId));
      const worldVersion = this.incrementWorldVersion(envelope.worldId);
      const battle = this.readBattle(battleId)!;
      published.push(this.insertEvent(envelope.worldId, worldVersion, "battle.started", { battle }));
      return { type: "command.accepted", payload: { commandId: envelope.commandId, worldVersion, battle } };
    }

    if (command.type === "battle.order") {
      const battle = this.db.prepare("SELECT status, attacker_kingdom_id FROM local_battle_sessions WHERE id = ? AND world_id = ?")
        .get(command.payload.battleId, envelope.worldId) as DbRow | undefined;
      const nextSequence = Number((this.db.prepare("SELECT COUNT(*) AS count FROM local_battle_orders WHERE battle_id = ?").get(command.payload.battleId) as DbRow).count) + 1;
      if (!battle || String(battle.attacker_kingdom_id) !== player.kingdomId || String(battle.status) !== "open") {
        return this.reject(envelope.commandId, "BATTLE_CLOSED", "That battle is not accepting field orders.", currentVersion);
      }
      const { sequence, squad, x, y, atMs } = command.payload;
      if (nextSequence > BATTLE_ORDER_CAP) {
        // Presence buys capacity, and this is all of it. The refusal is its
        // own code so the client can say "spent" rather than "wrong number".
        return this.reject(envelope.commandId, "ORDER_CAP_REACHED",
          `A battle accepts at most ${BATTLE_ORDER_CAP} field orders.`, currentVersion);
      }
      if (sequence !== nextSequence || !["vanguard", "archers", "riders"].includes(squad)
        || !Number.isFinite(x) || !Number.isFinite(y) || x < 0 || y < 0 || x > 5000 || y > 5000
        || !Number.isInteger(atMs) || atMs < 0 || atMs > 600_000) {
        return this.reject(envelope.commandId, "INVALID_ORDER", `The next valid battle order is sequence ${nextSequence}.`, currentVersion);
      }
      this.db.prepare("INSERT INTO local_battle_orders(battle_id, sequence, squad, x, y, at_ms, created_at) VALUES (?, ?, ?, ?, ?, ?, ?)")
        .run(command.payload.battleId, sequence, squad, x, y, atMs, this.now().toISOString());
      return { type: "command.accepted", payload: { commandId: envelope.commandId, worldVersion: currentVersion } };
    }

    if (command.type === "battle.retreat") {
      const row = this.battleResolutionRow(command.payload.battleId, envelope.worldId, player.kingdomId);
      if (!row || String(row.status) !== "open") return this.reject(envelope.commandId, "BATTLE_CLOSED", "That battle can no longer retreat.", currentVersion);
      const acceptedOrders = Number(row.order_count);
      if (command.payload.sequence !== acceptedOrders + 1) {
        return this.reject(envelope.commandId, "INVALID_ORDER", `The retreat must use sequence ${acceptedOrders + 1}.`, currentVersion);
      }
      // Exposure time is the battle's OWN clock, never the client's claim.
      // Audit 2026-08-29 finding 8.4: a client sending atMs=0 bought an 88%
      // survival rate where honest exposure pays as low as 50%. The payload
      // field is kept for wire compatibility and ignored.
      const retreatAtMs = Math.max(0, Math.min(600_000, this.now().getTime() - new Date(String(row.opened_at)).getTime()));
      const attacker = parseJson<Army>(row.attacker_army_json);
      const defender = parseJson<Army>(row.defender_army_json);
      const survivors = retreatSurvivors(attacker, retreatAtMs, acceptedOrders, String(row.seed));
      const outcome = {
        winner: "defender" as const,
        attackerSurvivors: survivors,
        defenderSurvivors: defender,
        attackerCasualties: armyCasualties(attacker, survivors),
        defenderCasualties: emptyArmy(),
        loot: { wood: 0, stone: 0, iron: 0 },
        planScore: battlePlanScore(parseJson(row.plan_json)),
        orderBonus: Math.min(0.12, acceptedOrders * 0.02),
        // Nobody yields to an army that ran away.
        yielded: emptyArmy(),
      };
      return this.finishBattle(envelope, row, outcome, "retreated", published);
    }

    if (command.type === "battle.resolve") {
      const row = this.battleResolutionRow(command.payload.battleId, envelope.worldId, player.kingdomId);
      if (!row || String(row.status) !== "open") return this.reject(envelope.commandId, "BATTLE_CLOSED", "That battle has already ended.", currentVersion);
      const outcome = resolveBattle({
        attacker: parseJson(row.attacker_army_json),
        defender: parseJson(row.defender_army_json),
        attackerLevels: parseJson(row.attacker_levels_json),
        defenderLevels: parseJson(row.defender_levels_json),
        defenderWallLevel: Number(row.defender_wall_level),
        defenderResources: parseJson(row.defender_resources_json),
        plan: parseJson(row.plan_json),
        acceptedOrders: Number(row.order_count),
        seed: String(row.seed),
      });
      return this.finishBattle(envelope, row, outcome, "resolved", published);
    }

    return this.reject(envelope.commandId, "INVALID_COMMAND", "That warfare command is not active.", currentVersion);
  }

  private queueRecruitment(
    player: SessionPlayer,
    envelope: CommandEnvelope,
    payload: Extract<GameCommand, { type: "village.recruit.queue" }>["payload"],
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    const villageRow = this.ownedVillageRow(player, envelope.worldId, payload.villageId);
    if (!villageRow) return this.reject(envelope.commandId, "FORBIDDEN", "The player does not own that village.", currentVersion);
    return this.queueRecruitmentCore(envelope.worldId, payload, envelope.commandId, currentVersion, published);
  }

  private queueRecruitmentCore(
    worldId: string,
    payload: Extract<GameCommand, { type: "village.recruit.queue" }>["payload"],
    commandId: string,
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    if (!TROOP_TYPES.includes(payload.troop) || !Number.isInteger(payload.quantity) || payload.quantity < 1 || payload.quantity > 100) {
      return this.reject(commandId, "INVALID_COMMAND", "Recruitment orders must contain 1–100 valid troops.", currentVersion);
    }
    const villageRow = this.db.prepare("SELECT * FROM local_villages WHERE id = ? AND world_id = ?")
      .get(payload.villageId, worldId) as DbRow | undefined;
    if (!villageRow) return this.reject(commandId, "FORBIDDEN", "The player does not own that village.", currentVersion);
    if (this.openBattleForVillage(payload.villageId)) {
      return this.reject(commandId, "SIEGE_IN_PROGRESS", "The village is under siege — training must wait until the battle ends.", currentVersion);
    }
    if (this.db.prepare("SELECT 1 FROM local_recruitment_jobs WHERE village_id = ? AND status = 'queued'").get(payload.villageId)) {
      return this.reject(commandId, "QUEUE_FULL", "That village already has an active recruitment order.", currentVersion);
    }
    const resources = parseJson<ResourceStock>(villageRow.resources_json);
    const buildings = parseJson<BuildingLevels>(villageRow.buildings_json);
    const army = parseJson<Army>(villageRow.army_json);
    const prerequisiteProblem = troopRequirementProblem(payload.troop, buildings);
    if (prerequisiteProblem) return this.reject(commandId, "PREREQUISITE_MISSING", prerequisiteProblem, currentVersion);
    // CAVALRY IS CONVERTED, NOT TRAINED. [Adam] "the stables is to add horses to
    // the troops to create cavalry." A Crusader is a Berserker you already hold
    // plus a horse, so it costs the time spent on the soldier AND the time the
    // Stable spent on the horse - which is what makes cavalry rate-limited
    // rather than cash-limited. No resource cost: you already paid for the man.
    const conversion = cavalryConversion(payload.troop);
    let horsesAfterConversion: number | undefined;
    if (conversion) {
      this.accrueHorses(payload.villageId, this.now());
      const horsesRow = this.db.prepare("SELECT horses FROM local_villages WHERE id = ?").get(payload.villageId) as DbRow;
      const horses = Number(horsesRow?.horses ?? 0);
      const plan = planConversion({
        unit: payload.troop,
        quantity: payload.quantity,
        soldiers: army[conversion.from],
        horses,
      });
      if (plan.converted < payload.quantity) {
        // Name WHICH one ran out. The first time a player reads "you have the
        // men, you are short of horses" is the moment a breeder becomes someone
        // worth knowing; a generic refusal would hide the whole profession.
        const message = plan.shortfall === "horses"
          ? `Not enough horses. ${payload.quantity} ${TROOPS[payload.troop].plural} need ${payload.quantity}, and the Stable holds ${horses}.`
          : `Not enough ${TROOPS[conversion.from].plural}. ${payload.quantity} ${TROOPS[payload.troop].plural} need ${payload.quantity}, and the village holds ${army[conversion.from]}.`;
        return this.reject(commandId, "INSUFFICIENT_TROOPS", message, currentVersion);
      }
      // Calculate the proposed army now, but do not spend it until every
      // validation passes. A normal command refusal commits its inbox record.
      army[conversion.from] -= plan.soldiersUsed;
      horsesAfterConversion = horses - plan.horsesUsed;
    }

    const cost = conversion ? { wood: 0, stone: 0, iron: 0 } : troopCost(payload.troop, payload.quantity);
    if (!canAfford(resources, cost)) return this.reject(commandId, "INSUFFICIENT_RESOURCES", "The village cannot afford that recruitment order.", currentVersion);
    const usedPopulation = armyPopulation(army) + this.queuedPopulation(payload.villageId);
    if (usedPopulation + TROOPS[payload.troop].population * payload.quantity > populationCapacity(buildings.farm)) {
      return this.reject(commandId, "POPULATION_FULL", "Upgrade the Farm before recruiting that many troops.", currentVersion);
    }
    if (horsesAfterConversion !== undefined) {
      this.db.prepare("UPDATE local_villages SET army_json = ?, horses = ?, state_version = state_version + 1 WHERE id = ?")
        .run(JSON.stringify(army), horsesAfterConversion, payload.villageId);
    }
    for (const kind of RESOURCE_KINDS) resources[kind] -= cost[kind];
    const startedAt = this.now();
    const durationMs = this.recruitDurationMs ?? troopTrainingDurationSeconds(payload.troop, payload.quantity, buildings) * 1000;
    const job: RecruitmentJob = {
      id: `recruitment-${randomUUID()}`,
      villageId: payload.villageId,
      troop: payload.troop,
      quantity: payload.quantity,
      startedAt: startedAt.toISOString(),
      completesAt: new Date(startedAt.getTime() + durationMs).toISOString(),
    };
    this.updateVillageResources(payload.villageId, resources);
    this.db.prepare(`
      INSERT INTO local_recruitment_jobs(id, world_id, village_id, troop, quantity, started_at, completes_at, status)
      VALUES (?, ?, ?, ?, ?, ?, ?, 'queued')
    `).run(job.id, worldId, job.villageId, job.troop, job.quantity, job.startedAt, job.completesAt);
    const worldVersion = this.incrementWorldVersion(worldId);
    published.push(this.insertEvent(worldId, worldVersion, "recruitment.queued", { villageId: payload.villageId, recruitmentJob: job }));
    return { type: "command.accepted", payload: { commandId, worldVersion, recruitmentJob: job } };
  }

  private queueResearch(
    player: SessionPlayer,
    envelope: CommandEnvelope,
    payload: Extract<GameCommand, { type: "kingdom.research.queue" }>["payload"],
    currentVersion: number,
    published: StoredWorldEvent[],
  ): CommandResult {
    if (!TROOP_TYPES.includes(payload.troop)) return this.reject(envelope.commandId, "INVALID_COMMAND", "Unknown troop research.", currentVersion);
    const villageRow = this.ownedVillageRow(player, envelope.worldId, payload.villageId);
    if (!villageRow) return this.reject(envelope.commandId, "FORBIDDEN", "The player does not own that village.", currentVersion);
    if (this.openBattleForVillage(payload.villageId)) {
      return this.reject(envelope.commandId, "SIEGE_IN_PROGRESS", "The village is under siege — research must wait until the battle ends.", currentVersion);
    }
    if (this.db.prepare("SELECT 1 FROM local_research_jobs WHERE kingdom_id = ? AND status = 'queued'").get(player.kingdomId)) {
      return this.reject(envelope.commandId, "QUEUE_FULL", "That kingdom already has active troop research.", currentVersion);
    }
    const kingdomRow = this.db.prepare("SELECT troop_levels_json FROM local_kingdoms WHERE id = ?").get(player.kingdomId) as DbRow;
    const troopLevels = parseJson<Record<TroopType, number>>(kingdomRow.troop_levels_json);
    if (payload.targetLevel !== troopLevels[payload.troop] + 1) {
      return this.reject(envelope.commandId, "INVALID_COMMAND", `The next ${TROOPS[payload.troop].name} research level is ${troopLevels[payload.troop] + 1}.`, currentVersion);
    }
    const resources = parseJson<ResourceStock>(villageRow.resources_json);
    const buildings = parseJson<BuildingLevels>(villageRow.buildings_json);
    const prerequisiteProblem = researchRequirementProblem(payload.troop, payload.targetLevel, buildings);
    if (prerequisiteProblem) return this.reject(envelope.commandId, "PREREQUISITE_MISSING", prerequisiteProblem, currentVersion);
    const cost = troopResearchCost(payload.troop, payload.targetLevel);
    if (!canAfford(resources, cost)) return this.reject(envelope.commandId, "INSUFFICIENT_RESOURCES", "The village cannot fund that research.", currentVersion);
    for (const kind of RESOURCE_KINDS) resources[kind] -= cost[kind];
    const startedAt = this.now();
    const durationMs = this.researchDurationMs ?? troopResearchDurationSeconds(payload.targetLevel, buildings.academy) * 1000;
    const job: ResearchJob = {
      id: `research-${randomUUID()}`,
      kingdomId: player.kingdomId,
      villageId: payload.villageId,
      troop: payload.troop,
      targetLevel: payload.targetLevel,
      startedAt: startedAt.toISOString(),
      completesAt: new Date(startedAt.getTime() + durationMs).toISOString(),
    };
    this.updateVillageResources(payload.villageId, resources);
    this.db.prepare(`
      INSERT INTO local_research_jobs(id, world_id, kingdom_id, village_id, troop, target_level, started_at, completes_at, status)
      VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'queued')
    `).run(job.id, envelope.worldId, job.kingdomId, job.villageId, job.troop, job.targetLevel, job.startedAt, job.completesAt);
    const worldVersion = this.incrementWorldVersion(envelope.worldId);
    published.push(this.insertEvent(envelope.worldId, worldVersion, "research.queued", { researchJob: job }));
    return { type: "command.accepted", payload: { commandId: envelope.commandId, worldVersion, researchJob: job } };
  }

  private battleResolutionRow(battleId: string, worldId: string, kingdomId: string): DbRow | undefined {
    return this.db.prepare(`
      SELECT b.*, m.from_village_id, m.target_village_id, v.state_version AS current_defender_version,
        (SELECT COUNT(*) FROM local_battle_orders o WHERE o.battle_id = b.id) AS order_count
      FROM local_battle_sessions b
      JOIN local_marches m ON m.id = b.march_id
      JOIN local_villages v ON v.id = b.defender_village_id
      WHERE b.id = ? AND b.world_id = ? AND b.attacker_kingdom_id = ?
    `).get(battleId, worldId, kingdomId) as DbRow | undefined;
  }

  /**
   * Is the intel this player holds still worth attacking on?
   *
   * NOT a version equality check, and deliberately so. `state_version` bumps
   * every time a village earns a single log of wood (see accrueVillage), so a
   * scout report goes "stale" within minutes of being written no matter what
   * the defender does. Enforcing version equality would mean an attacker could
   * essentially never open a battle in a live world, while an attacker who
   * simply did not show up would always get theirs fought by the deadline —
   * exactly backwards from "showing up matters" (spec SS5). Frozen-clock tests
   * hid this because nothing accrues when time does not move.
   *
   * The honest rule: the player must hold the report they claim (its version
   * is the receipt), and what that report actually promised — the garrison and
   * the wall an attack is planned around — must still be true. Resources the
   * defender earned in the meantime change nothing an attacker planned for,
   * and loot is taken from whatever is in the barn when the fight ends anyway.
   */
  private intelIsCurrent(
    kingdomId: string,
    villageId: string,
    claimedVersion: number,
    currentArmyJson: string,
    currentBuildingsJson: string,
  ): boolean {
    const row = this.db.prepare(`
      SELECT observed_army_json, observed_buildings_json FROM local_scout_reports
      WHERE kingdom_id = ? AND target_village_id = ? AND target_village_version = ?
      ORDER BY created_at DESC, id DESC LIMIT 1
    `).get(kingdomId, villageId, claimedVersion) as DbRow | undefined;
    if (!row) return false;
    const observedArmy = parseJson<Army>(row.observed_army_json);
    const currentArmy = parseJson<Army>(currentArmyJson);
    for (const troop of TROOP_TYPES) {
      if (observedArmy[troop] !== currentArmy[troop]) return false;
    }
    const observedWall = parseJson<BuildingLevels>(row.observed_buildings_json).wall;
    const currentWall = parseJson<BuildingLevels>(currentBuildingsJson).wall;
    return observedWall === currentWall;
  }

  /** The attack march joined to everything a battle needs from its target. */
  /** The one-open-battle-per-village invariant lives here (finding 8.1). */
  private openBattleForVillage(villageId: string): string | null {
    const row = this.db.prepare("SELECT id FROM local_battle_sessions WHERE defender_village_id = ? AND status = 'open' LIMIT 1")
      .get(villageId) as DbRow | undefined;
    return row ? String(row.id) : null;
  }

  private attackMarchRow(marchId: string, worldId: string, kingdomId: string): DbRow | undefined {
    return this.db.prepare(`
      SELECT m.*, v.state_version AS defender_version, v.kingdom_id AS defender_kingdom_id,
        v.army_json AS defender_army_json, v.resources_json AS defender_resources_json,
        v.buildings_json AS defender_buildings_json
      FROM local_marches m JOIN local_villages v ON v.id = m.target_village_id
      WHERE m.id = ? AND m.world_id = ? AND m.kingdom_id = ?
    `).get(marchId, worldId, kingdomId) as DbRow | undefined;
  }

  /**
   * Freeze a battle: both armies, both troop level sets, the wall and the
   * defender's stores as they stand right now. Shared by the player opening a
   * battle they are attending and by the server fighting one they are not, so
   * an unattended battle can never be scored off different numbers.
   */
  private openBattleSession(
    worldId: string, marchId: string, marchRow: DbRow, attackerKingdomId: string, plan: BattlePlan,
    at: Date = this.now(),
  ): string {
    const attackerKingdom = this.db.prepare("SELECT troop_levels_json FROM local_kingdoms WHERE id = ?").get(attackerKingdomId) as DbRow;
    const defenderKingdom = this.db.prepare("SELECT troop_levels_json FROM local_kingdoms WHERE id = ?").get(String(marchRow.defender_kingdom_id)) as DbRow;
    const defenderBuildings = parseJson<BuildingLevels>(marchRow.defender_buildings_json);
    const openedAt = at.toISOString();
    const battleId = `battle-${randomUUID()}`;
    const seed = createHash("sha256").update(`${worldId}:${marchId}:${openedAt}`).digest("hex").slice(0, 24);
    this.db.prepare(`
      INSERT INTO local_battle_sessions(
        id, march_id, world_id, attacker_kingdom_id, defender_kingdom_id, attacker_village_id, defender_village_id,
        defender_village_version, status, plan_json, seed, attacker_army_json, defender_army_json,
        attacker_levels_json, defender_levels_json, defender_wall_level, defender_resources_json, outcome_json, opened_at, resolved_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, 'open', ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, NULL)
    `).run(
      battleId, marchId, worldId, attackerKingdomId, String(marchRow.defender_kingdom_id),
      String(marchRow.from_village_id), String(marchRow.target_village_id), Number(marchRow.defender_version), JSON.stringify(plan), seed,
      String(marchRow.army_json), String(marchRow.defender_army_json), String(attackerKingdom.troop_levels_json),
      String(defenderKingdom.troop_levels_json), defenderBuildings.wall, String(marchRow.defender_resources_json), openedAt,
    );
    this.db.prepare("UPDATE local_marches SET battle_id = ? WHERE id = ?").run(battleId, marchId);
    return battleId;
  }

  /**
   * Attacks whose owner never showed up. Spec SS5: "If offline, the server
   * resolves it from the plan and stats... Offline attacks work; showing up
   * matters." Showing up still matters because attendance is the only way to
   * earn the accepted-orders bonus — the server gives whatever orders were
   * actually issued, which for an absent commander is none.
   *
   * Deliberately does NOT re-check scout-report freshness the way battle.open
   * does: that rule stops a PLAYER attacking on stale intel, and applying it
   * here would strand the army all over again for a defender who simply built
   * something while the march was on the road.
   */
  private materializeDueBattles(now: Date, published: StoredWorldEvent[]): void {
    const due = this.db.prepare(`
      SELECT m.id AS march_id, m.world_id, m.kingdom_id, m.battle_id, m.target_village_id, p.plan_json
      FROM local_marches m JOIN local_march_plans p ON p.march_id = m.id
      WHERE m.status = 'awaiting_battle' AND p.auto_resolve_at IS NOT NULL AND p.auto_resolve_at <= ?
      ORDER BY p.auto_resolve_at, m.id
    `).all(now.toISOString()) as DbRow[];
    for (const entry of due) {
      const worldId = String(entry.world_id);
      const kingdomId = String(entry.kingdom_id);
      const marchId = String(entry.march_id);
      const storedPlan = parseJson<BattlePlan>(entry.plan_json);
      const plan = isValidBattlePlan(storedPlan) ? storedPlan : UNPLANNED_ATTACK_PLAN;
      let battleId = entry.battle_id ? String(entry.battle_id) : null;
      this.accrueVillage(String(entry.target_village_id), now);
      if (!battleId) {
        const marchRow = this.attackMarchRow(marchId, worldId, kingdomId);
        // A conquest earlier in this same batch may have sent us home.
        if (!marchRow || marchRow.status !== "awaiting_battle") continue;
        if (marchRow.defender_kingdom_id === kingdomId) {
          this.returnFriendlyWave(marchRow, now, published);
          continue;
        }
        // Sequential sieges: if another army's battle is open on this
        // village, this one waits at the walls. Its deadline is pushed a
        // short beat forward so the next materialize pass retries; the open
        // battle's own deadline is bounded (one +3 min grace at most), so
        // the wait cannot be farmed forever.
        if (this.openBattleForVillage(String(marchRow.target_village_id))) {
          this.db.prepare("UPDATE local_march_plans SET auto_resolve_at = ? WHERE march_id = ?")
            .run(new Date(now.getTime() + SIEGE_RETRY_MS).toISOString(), marchId);
          continue;
        }
        battleId = this.openBattleSession(worldId, marchId, marchRow, kingdomId, plan, now);
        const worldVersion = this.incrementWorldVersion(worldId);
        published.push(this.insertEvent(worldId, worldVersion, "battle.started", { battle: this.readBattle(battleId) }));
      }
      const row = this.battleResolutionRow(battleId, worldId, kingdomId);
      if (!row || String(row.status) !== "open") continue;
      const outcome = resolveBattle({
        attacker: parseJson(row.attacker_army_json),
        defender: parseJson(row.defender_army_json),
        attackerLevels: parseJson(row.attacker_levels_json),
        defenderLevels: parseJson(row.defender_levels_json),
        defenderWallLevel: Number(row.defender_wall_level),
        defenderResources: parseJson(row.defender_resources_json),
        plan: parseJson(row.plan_json),
        acceptedOrders: Number(row.order_count),
        seed: String(row.seed),
      });
      this.settleBattle(worldId, row, outcome, "resolved", published, now);
    }
  }

  // Every column that reaches the target must travel back, including a
  // follow-up wave that has no enemy left to fight. The normal arrival
  // handler checks the owner of its home again before crediting the army.
  private startAttackReturn(marchId: string, army: Army, loot: ResourceStock, at: Date): void {
    const leg = this.db.prepare(`
      SELECT origin.x AS ox, origin.y AS oy, target.x, target.y
      FROM local_marches m
      JOIN local_villages origin ON origin.id = m.from_village_id
      JOIN local_villages target ON target.id = m.target_village_id
      WHERE m.id = ?
    `).get(marchId) as DbRow;
    const distance = distanceBetween({ x: Number(leg.ox), y: Number(leg.oy) }, { x: Number(leg.x), y: Number(leg.y) });
    const returnMs = this.returnDurationMs ?? marchDurationSeconds(distance, "return", army) * 1000;
    this.db.prepare(`
      UPDATE local_marches SET status = 'returning', kind = 'return', army_json = ?, loot_json = ?,
        departed_at = ?, arrives_at = ? WHERE id = ?
    `).run(JSON.stringify(army), JSON.stringify(loot), at.toISOString(), new Date(at.getTime() + returnMs).toISOString(), marchId);
    this.db.prepare("UPDATE local_march_plans SET auto_resolve_at = NULL WHERE march_id = ?").run(marchId);
  }

  private returnFriendlyWave(row: DbRow, at: Date, published: StoredWorldEvent[]): void {
    const marchId = String(row.id);
    const worldId = String(row.world_id);
    this.startAttackReturn(marchId, parseJson(row.army_json), { wood: 0, stone: 0, iron: 0 }, at);
    const message = `Your banner already flies at ${this.readVillage(String(row.target_village_id)).name}. Your troops are returning without a fight.`;
    this.insertNotification(worldId, String(row.kingdom_id), "march", message, at.toISOString());
    published.push(this.insertEvent(worldId, this.incrementWorldVersion(worldId), "march.changed", {
      march: this.readMarch(marchId), message,
    }));
  }

  /**
   * Apply an outcome to the world: defender losses, loot, war points, the
   * surrender absorption, the homeward march, both notifications, the event.
   * Takes a worldId rather than an envelope so the SERVER can settle a battle
   * nobody attended (materializeDueBattles) through exactly the same path a
   * player command uses - one settlement rule, not two.
   */
  private settleBattle(
    worldId: string,
    row: DbRow,
    outcome: BattleOutcome,
    status: "resolved" | "retreated",
    published: StoredWorldEvent[],
    resolvedAt: Date = this.now(),
  ): { battle: BattleSessionState; march: MarchState; worldVersion: number } {
    const loot = outcome.loot;
    const yieldedCount = armyUnitCount(outcome.yielded);
    let claim: BattleClaim = { kind: "held", countsSpent: 0 };
    let wallLevelsLost = 0;
    if (status === "resolved") {
      const currentDefender = this.db.prepare("SELECT army_json, resources_json FROM local_villages WHERE id = ?")
        .get(String(row.defender_village_id)) as DbRow;
      const defenderArmy = parseJson<Army>(currentDefender.army_json);
      for (const troop of TROOP_TYPES) {
        // Casualties AND anyone who laid down arms leave the garrison. Both are
        // floored at zero against the CURRENT army, which may have changed
        // while the march was on the road.
        defenderArmy[troop] = Math.max(0, defenderArmy[troop] - outcome.defenderCasualties[troop] - outcome.yielded[troop]);
      }
      const defenderResources = parseJson<ResourceStock>(currentDefender.resources_json);
      for (const kind of RESOURCE_KINDS) defenderResources[kind] = Math.max(0, defenderResources[kind] - loot[kind]);
      this.db.prepare("UPDATE local_villages SET army_json = ?, resources_json = ?, state_version = state_version + 1 WHERE id = ?")
        .run(JSON.stringify(defenderArmy), JSON.stringify(defenderResources), String(row.defender_village_id));

      // Phase 2 of the siege: the PERMANENT wall drop.
      //
      // Rams hit the wall twice [CONFIRMED]. The first hit happened inside
      // resolveBattle and was temporary - it decided what the battle was fought
      // against. This one sticks, has no half-cap, and can take a wall to zero.
      // Both are scored against the wall as it stood when the attack ARRIVED,
      // never against the temporarily-lowered one, which is why waves are
      // cheaper than one lump.
      const ramsSent = parseJson<Army>(String(row.attacker_army_json)).ram;
      if (ramsSent > 0) {
        const defenderStarted = armyUnitCount(parseJson<Army>(String(row.defender_army_json)));
        const defenderLost = armyUnitCount(outcome.defenderCasualties);
        const buildingsRow = this.db.prepare("SELECT buildings_json FROM local_villages WHERE id = ?")
          .get(String(row.defender_village_id)) as DbRow;
        const buildings = parseJson<BuildingLevels>(buildingsRow.buildings_json);
        const razedWall = ramWallAfterBattle({
          wallLevel: Number(row.defender_wall_level),
          ramsSent,
          ramsSurviving: outcome.attackerSurvivors.ram,
          attackerWon: outcome.winner === "attacker",
          defenderLossFraction: defenderStarted > 0 ? defenderLost / defenderStarted : 0,
        });
        // A paid wall upgrade may have completed during the battle. Apply
        // this siege's damage, not its old wall level, to the current wall.
        const wallAfterDamage = Math.max(0, buildings.wall - Math.max(0, Number(row.defender_wall_level) - razedWall));
        if (wallAfterDamage !== buildings.wall) {
          wallLevelsLost = buildings.wall - wallAfterDamage;
          buildings.wall = wallAfterDamage;
          this.db.prepare("UPDATE local_villages SET buildings_json = ?, state_version = state_version + 1 WHERE id = ?")
            .run(JSON.stringify(buildings), String(row.defender_village_id));
        }
      }

      if (outcome.winner === "attacker") {
        const points = Math.max(10, armyUnitCount(outcome.defenderCasualties) * 3);
        this.db.prepare("UPDATE local_kingdoms SET war_victory_points = war_victory_points + ? WHERE id = ?")
          .run(points, String(row.attacker_kingdom_id));
        claim = this.applyConquest(worldId, row, outcome, resolvedAt, published);
      }
    }
    // Whoever yielded marches home WITH the attacker, so the world never loses
    // or gains a soldier across a surrender - they change side, that is all.
    const homewardArmy = status === "resolved" ? addArmies(outcome.attackerSurvivors, outcome.yielded) : outcome.attackerSurvivors;
    // A Nobleman who seats himself as the new lord stays; he is the one soldier
    // a conquest genuinely spends.
    homewardArmy.noble = Math.max(0, homewardArmy.noble - claim.countsSpent);
    this.db.prepare("UPDATE local_battle_sessions SET status = ?, outcome_json = ?, resolved_at = ? WHERE id = ?")
      .run(status, JSON.stringify(outcome), resolvedAt.toISOString(), String(row.id));
    this.startAttackReturn(String(row.march_id), homewardArmy, loot, resolvedAt);
    if (claim.kind === "captured") {
      // Only our waves already at this gate turn now. Foreign columns stay
      // hostile. Columns still on the road check actual ownership on arrival.
      const waiting = this.db.prepare(`
        SELECT * FROM local_marches WHERE world_id = ? AND target_village_id = ? AND kingdom_id = ?
          AND kind = 'attack' AND status = 'awaiting_battle' AND battle_id IS NULL
        ORDER BY arrives_at, id
      `).all(worldId, String(row.defender_village_id), String(row.attacker_kingdom_id)) as DbRow[];
      for (const wave of waiting) this.returnFriendlyWave(wave, resolvedAt, published);
    }
    const returning = armyUnitCount(homewardArmy);
    const surrenderNote = yieldedCount > 0 ? ` ${yieldedCount} of their troops surrendered and march with you.` : "";
    const conquestNote = claim.kind === "captured" ? ` ${this.readVillage(String(row.defender_village_id)).name} is yours.` : "";
    const attackerMessage = status === "retreated"
      ? `${armyUnitCount(outcome.attackerSurvivors)} troops withdrew and are returning home.`
      : outcome.winner === "attacker"
        ? `Victory. ${returning} troops are returning with ${loot.wood + loot.stone + loot.iron} resources.${surrenderNote}${conquestNote}`
        : `Defeat. ${armyUnitCount(outcome.attackerSurvivors)} survivors are returning home.`;
    const defenderMessage = status === "retreated"
      ? "The attacking army withdrew from your walls."
      : outcome.winner === "attacker"
        ? (yieldedCount > 0
          ? `Your village defenses were defeated and ${yieldedCount} of your troops surrendered.`
          : "Your village defenses were defeated.")
        : "Your garrison held the village.";
    this.insertNotification(worldId, String(row.attacker_kingdom_id), "battle", attackerMessage, resolvedAt.toISOString());
    this.insertNotification(worldId, String(row.defender_kingdom_id), "battle", defenderMessage, resolvedAt.toISOString());
    const worldVersion = this.incrementWorldVersion(worldId);
    const march = this.readMarch(String(row.march_id))!;
    // Record the actual effects in the same transaction as the pure outcome.
    // A later conquest, wall repair or rerouted return cannot rewrite them.
    const settlement: BattleSettlement = { claim, returning, returnDue: march.arrivesAt, wallLevelsLost };
    this.db.prepare("UPDATE local_battle_sessions SET settlement_json = ? WHERE id = ?")
      .run(JSON.stringify(settlement), String(row.id));
    const battle = this.readBattle(String(row.id))!;
    published.push(this.insertEvent(worldId, worldVersion, status === "retreated" ? "battle.retreated" : "battle.resolved", { battle, march }));
    return { battle, march, worldVersion };
  }

  /**
   * Spec SS1: "take over the world one settlement at a time."
   *
   * Noblemen who SURVIVE a winning attack shake the target's loyalty by a
   * seed-derived amount, so the same battle always produces the same result.
   * At zero the village changes hands inside this same transaction as the rest
   * of the settlement, so a settlement can never half-belong to two realms.
   */
  /**
   * Realm of Power recovers +1% of maximum per hour [CONFIRMED], which is what
   * makes defence ACTIVE - a stalled campaign genuinely loses ground. Our
   * loyalty never recovered at all, so an attacker could take a year over it at
   * no cost.
   *
   * Applied lazily at the moment it is read rather than on a tick, the same way
   * resources accrue here: a world that nobody looked at for a week must not
   * owe a week of timer work.
   */
  private regeneratedRealmOfPower(village: DbRow, maximum: number, at: Date): number {
    const stored = Number(village.realm_of_power ?? 0);
    const since = village.realm_of_power_at ? Date.parse(String(village.realm_of_power_at)) : Number.NaN;
    if (!Number.isFinite(since)) return Math.min(maximum, stored > 0 ? stored : maximum);
    const hours = Math.max(0, (at.getTime() - since) / 3_600_000);
    return realmOfPowerRegen({ current: stored, maximum, hours });
  }

  private applyConquest(
    worldId: string,
    row: DbRow,
    outcome: BattleOutcome,
    resolvedAt: Date,
    published: StoredWorldEvent[],
  ): BattleClaim {
    const idle: BattleClaim = { kind: "held", countsSpent: 0 };
    const nobles = Math.max(0, Math.floor(outcome.attackerSurvivors.noble ?? 0));
    if (nobles < 1) return idle;

    const villageId = String(row.defender_village_id);
    const attackerKingdomId = String(row.attacker_kingdom_id);
    const village = this.db.prepare(
      "SELECT kingdom_id, name, is_capital, buildings_json, realm_of_power, realm_of_power_at FROM local_villages WHERE id = ?",
    ).get(villageId) as DbRow | undefined;
    if (!village) return idle;

    const defenderKingdomId = String(village.kingdom_id);
    // Never conquer your own ground: the village may have changed hands while
    // this army was still on the road.
    if (defenderKingdomId === attackerKingdomId) return idle;

    const seed = String(row.seed ?? row.id);
    const villageName = String(village.name);

    // The field result already decided who survived. The escort check
    // determines whether a surviving Count can press a claim.
    const sent = parseJson<Army>(String(row.attacker_army_json));
    const escortSent = armyUnitCount(sent) - sent.noble;
    const escortHome = armyUnitCount(outcome.attackerSurvivors) - nobles;
    if (!countSurvivesEscort({ sent: escortSent, survived: escortHome })) {
      const reason = escortSent === 0 ? "no_escort" : "escort_lost";
      const detail = reason === "no_escort" ? "A Count needs an escort." : "Too few guards survived.";
      this.insertNotification(worldId, attackerKingdomId, "battle",
        `No claim at ${villageName}. ${detail}`, resolvedAt.toISOString());
      return { kind: "held", countsSpent: 0, reason };
    }

    // Realm of Power. The settlement's own point score is the maximum, so a
    // developed settlement is genuinely harder to claim than a hamlet.
    const buildingsNow = parseJson<BuildingLevels>(village.buildings_json);
    const maximum = Math.max(1, settlementPoints(buildingsNow));
    const regenerated = this.regeneratedRealmOfPower(village, maximum, resolvedAt);

    // ONE Count per attack, whatever rode, and never more than half the
    // maximum in a single blow - so a settlement always takes at least two
    // separate attacks. Conquest is a campaign, not a purchase.
    const claim = applyRealmOfPower({ current: regenerated, maximum, survivingCounts: nobles, seed });

    if (claim.value > 0) {
      this.db.prepare("UPDATE local_villages SET realm_of_power = ?, realm_of_power_at = ?, state_version = state_version + 1 WHERE id = ?")
        .run(claim.value, resolvedAt.toISOString(), villageId);
      const percent = Math.round((claim.value / maximum) * 100);
      this.insertNotification(worldId, defenderKingdomId, "battle",
        `${villageName} was shaken. Its hold stands at ${claim.value} of ${maximum} (${percent}%).`, resolvedAt.toISOString());
      this.insertNotification(worldId, attackerKingdomId, "battle",
        `${villageName} holds at ${claim.value} of ${maximum}. One Count can never take more than half - come again.`, resolvedAt.toISOString());
      return { kind: "shaken", before: regenerated, remaining: claim.value, maximum, countsSpent: claim.countConsumed };
    }

    // --- The village changes hands. ---
    const wasCapital = Number(village.is_capital) === 1;
    const buildings = parseJson<BuildingLevels>(village.buildings_json);
    const developmentLevel = BUILDING_TYPES.reduce((total, building) => total + (buildings[building] ?? 0), 0);
    const defenderLevelsRow = this.db.prepare("SELECT troop_levels_json FROM local_kingdoms WHERE id = ?")
      .get(defenderKingdomId) as DbRow | undefined;
    const defenderLevels = defenderLevelsRow
      ? parseJson<TroopLevels>(defenderLevelsRow.troop_levels_json)
      : initialTroopLevels();
    const garrisonThatFought = addArmies(outcome.defenderCasualties, outcome.defenderSurvivors);
    const villagesHeld = (kingdomId: string) => Number((this.db.prepare(
      "SELECT COUNT(*) AS count FROM local_villages WHERE kingdom_id = ?",
    ).get(kingdomId) as DbRow).count);

    const points = conquestWarVictoryPoints({
      developmentLevel,
      defensePower: armyPower(garrisonThatFought, defenderLevels, "defense"),
      isCapital: wasCapital,
      attackerRealmPower: Math.max(1, villagesHeld(attackerKingdomId)),
      defenderRealmPower: Math.max(1, villagesHeld(defenderKingdomId)),
    });

    // The garrison disperses; a freshly taken village is fragile and can be
    // taken straight back off you.
    // [CONFIRMED] a taken settlement sits at 30% of maximum - fragile, not
    // fresh, so the taker can be taken straight back off.
    const newHold = Math.max(1, Math.round(maximum * REALM_OF_POWER_ON_CAPTURE));
    this.db.prepare(`
      UPDATE local_villages
      SET kingdom_id = ?, realm_of_power = ?, realm_of_power_at = ?, is_capital = 0, army_json = ?, state_version = state_version + 1
      WHERE id = ?
    `).run(
      attackerKingdomId,
      newHold,
      resolvedAt.toISOString(),
      JSON.stringify(emptyArmy()),
      villageId,
    );
    this.db.prepare(`
      UPDATE local_kingdoms
      SET war_victory_points = war_victory_points + ?, villages_conquered = villages_conquered + 1
      WHERE id = ?
    `).run(points, attackerKingdomId);

    // The loser: re-seat a capital, or fall.
    const remaining = this.db.prepare(
      "SELECT id FROM local_villages WHERE kingdom_id = ? ORDER BY id LIMIT 1",
    ).get(defenderKingdomId) as DbRow | undefined;
    if (!remaining) {
      this.db.prepare("UPDATE local_kingdoms SET alive = 0 WHERE id = ?").run(defenderKingdomId);
    } else if (wasCapital) {
      this.db.prepare("UPDATE local_villages SET is_capital = 1, state_version = state_version + 1 WHERE id = ?")
        .run(String(remaining.id));
      this.db.prepare("UPDATE local_kingdoms SET capital_village_id = ? WHERE id = ?")
        .run(String(remaining.id), defenderKingdomId);
    }

    const attackerName = String((this.db.prepare("SELECT name FROM local_kingdoms WHERE id = ?")
      .get(attackerKingdomId) as DbRow | undefined)?.name ?? "A rival realm");
    const defenderName = String((this.db.prepare("SELECT name FROM local_kingdoms WHERE id = ?")
      .get(defenderKingdomId) as DbRow | undefined)?.name ?? "a fallen realm");

    this.insertNotification(worldId, attackerKingdomId, "battle",
      `${villageName} is yours. +${points} war victory points.`, resolvedAt.toISOString());
    this.insertNotification(worldId, defenderKingdomId, "battle",
      `${villageName} has fallen to ${attackerName}.`, resolvedAt.toISOString());

    const worldVersion = this.incrementWorldVersion(worldId);
    published.push(this.insertEvent(worldId, worldVersion, "village.conquered", {
      village: this.readVillage(villageId),
      villageName,
      fromKingdomId: defenderKingdomId,
      fromKingdomName: defenderName,
      toKingdomId: attackerKingdomId,
      toKingdomName: attackerName,
      warVictoryPoints: points,
      wasCapital,
    }));

    return { kind: "captured", before: regenerated, remaining: 0, maximum, countsSpent: claim.countConsumed, newHold };
  }

  private finishBattle(
    envelope: CommandEnvelope,
    row: DbRow,
    outcome: BattleOutcome,
    status: "resolved" | "retreated",
    published: StoredWorldEvent[],
  ): CommandResult {
    const { battle, march, worldVersion } = this.settleBattle(envelope.worldId, row, outcome, status, published);
    return { type: "command.accepted", payload: { commandId: envelope.commandId, worldVersion, battle, march } };
  }

  // Forecast and payment must choose the same order. Keep the head unless
  // passive storage cannot supply a missing resource. Loot already banked
  // above the cap counts. Only the first requested warehouse can unblock it.
  private constructionCandidate(head: DbRow, levels: BuildingLevels, stock: ResourceStock, throughMs: number, allowBypass: boolean) {
    const building = String(head.building) as BuildingType;
    const requested = Date.parse(String(head.started_at));
    if (requested > throughMs || buildingRequirementProblem(building, levels)) return;
    const cost = buildingCost(building, Number(head.target_level) - 1);
    const cap = storageCapacity(levels.warehouse);
    if (!RESOURCE_KINDS.some(k => cost[k] > cap && stock[k] < cost[k])) {
      return { job: head, cost, requested };
    }
    if (!allowBypass || building === "warehouse" || buildingRequirementProblem("warehouse", levels)) return;
    const job = this.db.prepare(`
      SELECT id, building, target_level, started_at FROM local_construction_jobs
      WHERE village_id = ? AND status = 'waiting' AND building = 'warehouse' ORDER BY rowid LIMIT 1
    `).get(String(head.village_id)) as DbRow | undefined;
    if (!job || Number(job.target_level) !== levels.warehouse + 1) return;
    const earliest = Math.max(requested, Date.parse(String(job.started_at)));
    if (earliest > throughMs) return;
    return { job, cost: buildingCost("warehouse", levels.warehouse), requested: earliest };
  }

  /**
   * Start the next waiting construction job in a village, if it can be paid for.
   *
   * This is what makes the queue drain by itself. A job sits with no completion
   * time until the village can afford it; every time the world is read or a job
   * finishes, this runs and moves the queue along. Adam's rule, exactly: queue
   * as many as you like, and they go ahead as the resources arrive.
   *
   * Costed at START, against the level the job will actually reach - so a
   * stacked upgrade pays the price of the level it builds, not the one that was
   * standing when it was queued.
   */
  private startNextConstruction(villageId: string, at: Date, allowBypass = true): boolean {
    // The battle has committed its opening stock. Already-paid work and new
    // arrivals still complete, but another job cannot spend those same stores.
    if (this.openBattleForVillage(villageId)) return false;
    const running = this.db.prepare(
      "SELECT 1 FROM local_construction_jobs WHERE village_id = ? AND status = 'queued'",
    ).get(villageId);
    if (running) return false;

    const head = this.db.prepare(
      "SELECT id, village_id, building, target_level, started_at FROM local_construction_jobs WHERE village_id = ? AND status = 'waiting' ORDER BY rowid LIMIT 1",
    ).get(villageId) as DbRow | undefined;
    if (!head) return false;

    // Bring income up to the moment the job would start. A queue catching up
    // after an offline day must be paid for with the resources the village had
    // AT EACH POINT, not with today's balance.
    this.accrueVillage(villageId, at);
    const villageRow = this.db.prepare("SELECT resources_json, buildings_json FROM local_villages WHERE id = ?")
      .get(villageId) as DbRow | undefined;
    if (!villageRow) return false;

    const resources = parseJson<ResourceStock>(villageRow.resources_json);
    const buildings = parseJson<BuildingLevels>(villageRow.buildings_json);
    const candidate = this.constructionCandidate(head, buildings, resources, at.getTime(), allowBypass);
    if (!candidate || !canAfford(resources, candidate.cost)) return false;
    const { job: next, cost } = candidate;
    const building = String(next.building) as BuildingType;
    const fromLevel = Number(next.target_level) - 1;

    resources.wood -= cost.wood;
    resources.stone -= cost.stone;
    resources.iron -= cost.iron;
    const startedAt = at;
    const durationMs = this.buildDurationMs || buildingDurationSeconds(building, fromLevel, buildings.hq) * 1000;
    this.db.prepare("UPDATE local_villages SET resources_json = ?, state_version = state_version + 1 WHERE id = ?")
      .run(JSON.stringify(resources), villageId);
    this.db.prepare("UPDATE local_construction_jobs SET started_at = ?, completes_at = ?, status = 'queued' WHERE id = ?")
      .run(startedAt.toISOString(), new Date(startedAt.getTime() + durationMs).toISOString(), String(next.id));
    return true;
  }

  /**
   * Forecast the next eligible job of each idle, unfrozen queue using its stored
   * economy timestamp. A completed building, incoming loot or siege payment
   * can change the answer. Recompute after each earlier event instead of
   * persisting a forecast or replaying a heartbeat for every missed second.
   */
  private nextConstructionStart(horizonMs: number): { atMs: number; villageIds: string[] } | null {
    const heads = this.db.prepare(`
      SELECT j.village_id, j.building, j.target_level, j.started_at, v.buildings_json,
        v.resources_json, e.resource_carry_json, e.last_materialized_at
      FROM local_construction_jobs j
      JOIN local_villages v ON v.id = j.village_id
      JOIN local_village_economy e ON e.village_id = j.village_id
      WHERE j.rowid IN (
        SELECT MIN(rowid) FROM local_construction_jobs WHERE status = 'waiting' GROUP BY village_id
      )
      AND NOT EXISTS (SELECT 1 FROM local_construction_jobs active
        WHERE active.village_id = j.village_id AND active.status = 'queued')
      AND NOT EXISTS (SELECT 1 FROM local_battle_sessions b
        WHERE b.defender_village_id = j.village_id AND b.status = 'open')
      ORDER BY j.village_id
    `).all() as DbRow[];
    let earliest = Infinity;
    const villageIds: string[] = [];
    for (const row of heads) {
      const levels = parseJson<BuildingLevels>(row.buildings_json);
      const resources = parseJson<ResourceStock>(row.resources_json);
      const candidate = this.constructionCandidate(row, levels, resources, horizonMs, true);
      if (!candidate) continue;
      const { cost, requested } = candidate;
      const cap = storageCapacity(levels.warehouse);
      const carry = parseJson<ResourceStock>(row.resource_carry_json);
      const rates = productionRates(levels);
      const last = Date.parse(String(row.last_materialized_at));
      // For waiting jobs, started_at still holds the original request time.
      let atMs = Math.max(last, requested);
      for (const kind of RESOURCE_KINDS) {
        const deficit = cost[kind] - resources[kind];
        if (deficit <= 0) continue;
        if (cost[kind] > cap || rates[kind] <= 0) {
          atMs = Infinity; // Neither more polling nor more time can pay it.
          break;
        }
        const needed = deficit * RESOURCE_TICKS_PER_UNIT - resourceCarryTicks(carry[kind]);
        atMs = Math.max(atMs, last + Math.ceil(needed / rates[kind]));
      }
      if (!Number.isFinite(atMs) || atMs > horizonMs || atMs > earliest) continue;
      if (atMs < earliest) villageIds.length = 0;
      earliest = atMs;
      villageIds.push(String(row.village_id));
    }
    return villageIds.length ? { atMs: earliest, villageIds } : null;
  }

  materializeDueJobs(): StoredWorldEvent[] {
    // Capture one horizon. A pending arrival can schedule a battle, and that
    // battle can schedule a return, all before the first poll after an outage.
    // Resolve the earliest timestamp first. Do not let tomorrow's recruits
    // defend yesterday's battle or let a reader change its seed or deadline.
    const horizon = this.now();
    const next = this.db.prepare(`
      SELECT MIN(due) AS due FROM (
        SELECT MIN(completes_at) AS due FROM local_construction_jobs WHERE status = 'queued'
        UNION ALL SELECT MIN(completes_at) FROM local_recruitment_jobs WHERE status = 'queued'
        UNION ALL SELECT MIN(completes_at) FROM local_research_jobs WHERE status = 'queued'
        UNION ALL SELECT MIN(arrives_at) FROM local_marches WHERE status IN ('outbound', 'returning')
        UNION ALL SELECT MIN(p.auto_resolve_at) FROM local_march_plans p
          JOIN local_marches m ON m.id = p.march_id WHERE m.status = 'awaiting_battle'
      )
    `);
    const allPublished: StoredWorldEvent[] = [];
    let stalledAt: string | undefined;
    while (true) {
      const due = next.get()?.due;
      const funding = this.nextConstructionStart(horizon.getTime());
      // Existing completion, arrival and battle deadlines win exact ties.
      // A newly affordable start is a real spend but publishes no completion.
      if (funding && (typeof due !== "string" || funding.atMs < Date.parse(due))) {
        this.withTransaction(() => {
          const start = new Date(funding.atMs);
          for (const villageId of funding.villageIds) {
            if (!this.startNextConstruction(villageId, start)) {
              throw new StoreError("STALLED_DEADLINE", "A funded construction order did not start.", 500);
            }
          }
        });
        continue;
      }
      if (typeof due !== "string" || due > horizon.toISOString()) break;
      // A deferred siege moves its deadline without publishing an event.
      // Detect an invalid row that neither advances nor publishes, so it
      // cannot spin forever or incorrectly admit a command past a deadline.
      if (stalledAt === due) throw new StoreError("STALLED_DEADLINE", "A queued world event did not advance.", 500);
      const batch = this.materializeDuePass(new Date(due));
      stalledAt = batch.length === 0 ? due : undefined;
      allPublished.push(...batch);
    }
    this.withTransaction(() => {
      const villages = this.db.prepare("SELECT id FROM local_villages").all() as DbRow[];
      for (const village of villages) this.accrueVillage(String(village.id), horizon);
    });
    return allPublished;
  }

  // Equal timestamps retain the existing order: paid work, arrivals, then
  // battle deadlines. Persisted IDs resolve ties within each group.
  private materializeDuePass(now: Date): StoredWorldEvent[] {
    const due = [
      ...(this.db.prepare(`
        SELECT id, world_id, village_id, building AS item, target_level AS amount, completes_at, 'construction' AS kind
        FROM local_construction_jobs WHERE status = 'queued' AND completes_at <= ?
      `).all(now.toISOString()) as DbRow[]),
      ...(this.db.prepare(`
        SELECT id, world_id, village_id, troop AS item, quantity AS amount, completes_at, 'recruitment' AS kind
        FROM local_recruitment_jobs WHERE status = 'queued' AND completes_at <= ?
      `).all(now.toISOString()) as DbRow[]),
      ...(this.db.prepare(`
        SELECT id, world_id, village_id, kingdom_id, troop AS item, target_level AS amount, completes_at, 'research' AS kind
        FROM local_research_jobs WHERE status = 'queued' AND completes_at <= ?
      `).all(now.toISOString()) as DbRow[]),
    ].sort((left, right) => String(left.completes_at).localeCompare(String(right.completes_at)) || String(left.id).localeCompare(String(right.id)));
    const published: StoredWorldEvent[] = [];
    this.withTransaction(() => {
      for (const job of due) {
        const villageId = String(job.village_id);
        const worldId = String(job.world_id);
        this.accrueVillage(villageId, new Date(String(job.completes_at)));
        const row = this.db.prepare("SELECT kingdom_id, buildings_json, army_json FROM local_villages WHERE id = ?").get(villageId) as DbRow;
        const kingdomId = String(job.kingdom_id ?? row.kingdom_id);
        let eventType = "village.changed";
        let message = "";
        if (String(job.kind) === "construction") {
          const buildings = parseJson<BuildingLevels>(row.buildings_json);
          const building = String(job.item) as BuildingType;
          buildings[building] = Number(job.amount);
          this.db.prepare("UPDATE local_villages SET buildings_json = ?, state_version = state_version + 1 WHERE id = ?")
            .run(JSON.stringify(buildings), villageId);
          this.db.prepare("UPDATE local_construction_jobs SET status = 'complete' WHERE id = ?").run(String(job.id));
          // Start the next order the instant this one finished, not "now".
          // Otherwise a player away for a day comes back to ONE completed job
          // and a queue that only began ticking when they looked at it.
          // Preserve normal handoffs. A warehouse bypass must wait until
          // same-time arrivals and battles have had a chance to change stock.
          this.startNextConstruction(villageId, new Date(String(job.completes_at)), false);
          message = `${BUILDINGS[building].name} reached level ${job.amount}.`;
        } else if (String(job.kind) === "recruitment") {
          const army = parseJson<Army>(row.army_json);
          const troop = String(job.item) as TroopType;
          army[troop] += Number(job.amount);
          this.db.prepare("UPDATE local_villages SET army_json = ?, state_version = state_version + 1 WHERE id = ?")
            .run(JSON.stringify(army), villageId);
          this.db.prepare("UPDATE local_recruitment_jobs SET status = 'complete' WHERE id = ?").run(String(job.id));
          eventType = "recruitment.completed";
          message = `${job.amount} ${Number(job.amount) === 1 ? TROOPS[troop].name : TROOPS[troop].plural} joined the army.`;
        } else {
          const kingdomRow = this.db.prepare("SELECT troop_levels_json FROM local_kingdoms WHERE id = ?").get(kingdomId) as DbRow;
          const levels = parseJson<Record<TroopType, number>>(kingdomRow.troop_levels_json);
          const troop = String(job.item) as TroopType;
          levels[troop] = Number(job.amount);
          this.db.prepare("UPDATE local_kingdoms SET troop_levels_json = ? WHERE id = ?").run(JSON.stringify(levels), kingdomId);
          this.db.prepare("UPDATE local_research_jobs SET status = 'complete' WHERE id = ?").run(String(job.id));
          eventType = "troop.level.changed";
          message = `${TROOPS[troop].plural} reached kingdom level ${job.amount}.`;
        }
        this.insertNotification(worldId, kingdomId, String(job.kind) as KingdomNotification["kind"], message, String(job.completes_at));
        const worldVersion = this.incrementWorldVersion(worldId);
        published.push(this.insertEvent(worldId, worldVersion, eventType, {
          village: this.readVillage(villageId),
          completedJobId: String(job.id),
          message,
        }));
      }
      this.materializeDueMarches(now, published);
      this.materializeDueBattles(now, published);
    });
    this.publish(published);
    return published;
  }

  private materializeDueMarches(now: Date, published: StoredWorldEvent[]): void {
    const due = this.db.prepare(`
      SELECT * FROM local_marches
      WHERE status IN ('outbound', 'returning') AND arrives_at <= ?
      ORDER BY arrives_at, id
    `).all(now.toISOString()) as DbRow[];
    for (const row of due) {
      const marchId = String(row.id);
      const worldId = String(row.world_id);
      const kingdomId = String(row.kingdom_id);
      const status = String(row.status);
      const kind = String(row.kind);
      if (status === "returning") {
        this.accrueVillage(String(row.from_village_id), now);
        const village = this.db.prepare("SELECT kingdom_id, army_json, resources_json, x, y FROM local_villages WHERE id = ?")
          .get(String(row.from_village_id)) as DbRow;
        if (String(village.kingdom_id) !== kingdomId) {
          const fallback = this.db.prepare(`
            SELECT id, name, x, y FROM local_villages
            WHERE kingdom_id = ? AND world_id = ? ORDER BY is_capital DESC, id LIMIT 1
          `).get(kingdomId, worldId) as DbRow | undefined;
          if (fallback) {
            // They reached a fallen home, not a friendly garrison. Carry every
            // soldier and resource onward to an owned holding, with real travel.
            const distance = distanceBetween({ x: Number(village.x), y: Number(village.y) }, { x: Number(fallback.x), y: Number(fallback.y) });
            const travelMs = this.returnDurationMs ?? marchDurationSeconds(distance, "return", parseJson<Army>(row.army_json)) * 1000;
            // This road begins at the old gate at the scheduled arrival, even
            // if the server was asleep. The earlier recall fraction and hidden
            // approach only describe the original outbound leg.
            const departedAt = String(row.arrives_at);
            const arrivesAt = new Date(Date.parse(departedAt) + Math.max(1, travelMs)).toISOString();
            this.db.prepare(`
              UPDATE local_marches SET from_village_id = ?, target_village_id = ?, departed_at = ?, arrives_at = ?,
                kind = CASE WHEN kind = 'attack' THEN 'return' ELSE kind END,
                route = CASE WHEN route IS NOT NULL THEN 'road' END, return_from_fraction = NULL, spotted_at = NULL
              WHERE id = ?
            `).run(String(fallback.id), String(row.from_village_id), departedAt, arrivesAt, marchId);
            const message = `Home has fallen. ${armyUnitCount(parseJson(row.army_json))} troops are returning to ${String(fallback.name)} instead.`;
            this.insertNotification(worldId, kingdomId, "march", message, departedAt);
            const worldVersion = this.incrementWorldVersion(worldId);
            published.push(this.insertEvent(worldId, worldVersion, "march.changed", { march: this.readMarch(marchId), message }));
          } else {
            // A fallen realm has nowhere to receive its army. Preserve the
            // completed march as history and state the loss; never gift it to
            // the conqueror or leave an endlessly retrying return behind.
            this.db.prepare("UPDATE local_marches SET status = 'complete' WHERE id = ?").run(marchId);
            const message = `${armyUnitCount(parseJson(row.army_json))} returning troops and their carried resources were lost: your realm holds no settlement.`;
            this.insertNotification(worldId, kingdomId, "march", message, now.toISOString());
            const worldVersion = this.incrementWorldVersion(worldId);
            published.push(this.insertEvent(worldId, worldVersion, "march.completed", { march: this.readMarch(marchId), message }));
          }
          continue;
        }
        const army = addArmies(parseJson(village.army_json), parseJson(row.army_json));
        const resources = parseJson<ResourceStock>(village.resources_json);
        const loot = parseJson<ResourceStock>(row.loot_json);
        for (const resource of RESOURCE_KINDS) resources[resource] += loot[resource];
        this.db.prepare("UPDATE local_villages SET army_json = ?, resources_json = ?, state_version = state_version + 1 WHERE id = ?")
          .run(JSON.stringify(army), JSON.stringify(resources), String(row.from_village_id));
        this.db.prepare("UPDATE local_marches SET status = 'complete' WHERE id = ?").run(marchId);
        const destination = this.readVillage(String(row.from_village_id));
        // Loot is credited in full, but reaching storage capacity ends
        // passive progress even if a waiting crew spends it this same tick.
        const cap = storageCapacity(destination.buildings.warehouse);
        const filled = RESOURCE_KINDS.filter(k => loot[k] > 0 && resources[k] >= cap);
        if (filled.length > 0) {
          const economy = this.db.prepare("SELECT resource_carry_json FROM local_village_economy WHERE village_id = ?")
            .get(destination.id) as DbRow | undefined;
          if (economy) {
            const carry = parseJson<ResourceStock>(economy.resource_carry_json);
            for (const kind of filled) carry[kind] = 0;
            this.db.prepare("UPDATE local_village_economy SET resource_carry_json = ? WHERE village_id = ?")
              .run(JSON.stringify(carry), destination.id);
          }
        }
        const delivery = RESOURCE_KINDS.some((resource) => loot[resource] > 0)
          ? ` Delivered ${loot.wood} wood, ${loot.stone} stone and ${loot.iron} iron.` : "";
        const message = `${armyUnitCount(parseJson(row.army_json))} troops returned to ${destination.name}.${delivery}`;
        this.insertNotification(worldId, kingdomId, "march", message, String(row.arrives_at));
        const worldVersion = this.incrementWorldVersion(worldId);
        published.push(this.insertEvent(worldId, worldVersion, "march.completed", { march: this.readMarch(marchId), village: destination, message }));
        continue;
      }

      if (kind === "attack") {
        if (this.villageOwnerKingdomId(String(row.target_village_id)) === kingdomId) {
          this.returnFriendlyWave(row, now, published);
          continue;
        }
        this.db.prepare("UPDATE local_marches SET status = 'awaiting_battle' WHERE id = ?").run(marchId);
        // The clock at the walls starts on ARRIVAL. Marches launched before
        // this slice existed carry no plan row, so give them one here rather
        // than leaving them stranded with no deadline at all.
        const deadline = new Date(new Date(String(row.arrives_at)).getTime() + this.autoResolveMs).toISOString();
        this.db.prepare(`
          INSERT INTO local_march_plans(march_id, plan_json, auto_resolve_at) VALUES (?, ?, ?)
          ON CONFLICT(march_id) DO UPDATE SET auto_resolve_at = excluded.auto_resolve_at
        `).run(marchId, JSON.stringify(UNPLANNED_ATTACK_PLAN), deadline);
        const worldVersion = this.incrementWorldVersion(worldId);
        const march = this.readMarch(marchId)!;
        published.push(this.insertEvent(worldId, worldVersion, "march.arrived", { march }));
        continue;
      }

      if (kind === "scout") {
        this.accrueVillage(String(row.target_village_id), now);
        const target = this.db.prepare(`
          SELECT v.*, k.name AS kingdom_name, e.layout_json
          FROM local_villages v
          JOIN local_kingdoms k ON k.id = v.kingdom_id
          JOIN local_village_economy e ON e.village_id = v.id
          WHERE v.id = ?
        `).get(String(row.target_village_id)) as DbRow;
        const report: ScoutReportState = {
          id: `scout-report-${randomUUID()}`,
          marchId,
          worldId,
          kingdomId,
          targetVillageId: String(row.target_village_id),
          targetVillageVersion: Number(target.state_version),
          targetVillageName: String(target.name),
          targetKingdomName: String(target.kingdom_name),
          observedArmy: parseJson(target.army_json),
          observedResources: parseJson(target.resources_json),
          observedBuildings: parseJson(target.buildings_json),
          observedRealmOfPower: this.regeneratedRealmOfPower(
            target,
            Math.max(1, settlementPoints(parseJson<BuildingLevels>(target.buildings_json))),
            new Date(String(row.arrives_at)),
          ),
          observedRealmOfPowerMax: Math.max(1, settlementPoints(parseJson<BuildingLevels>(target.buildings_json))),
          layout: parseJson(target.layout_json),
          createdAt: String(row.arrives_at),
        };
        this.db.prepare(`
          INSERT INTO local_scout_reports(
            id, march_id, world_id, kingdom_id, target_village_id, target_village_version, target_village_name,
            target_kingdom_name, observed_army_json, observed_resources_json, observed_buildings_json, observed_realm_of_power, layout_json, created_at
          ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        `).run(
          report.id, report.marchId, report.worldId, report.kingdomId, report.targetVillageId, report.targetVillageVersion,
          report.targetVillageName, report.targetKingdomName, JSON.stringify(report.observedArmy), JSON.stringify(report.observedResources),
          JSON.stringify(report.observedBuildings), report.observedRealmOfPower, JSON.stringify(report.layout), report.createdAt,
        );
        const from = this.db.prepare("SELECT x, y FROM local_villages WHERE id = ?").get(String(row.from_village_id)) as DbRow;
        const distance = distanceBetween({ x: Number(from.x), y: Number(from.y) }, { x: Number(target.x), y: Number(target.y) });
        // Spies ride home at their own pace, like every other column.
        const returnMs = this.returnDurationMs
          ?? marchDurationSeconds(distance, "return", parseJson<Army>(String(row.army_json))) * 1000;
        this.db.prepare("UPDATE local_marches SET status = 'returning', departed_at = ?, arrives_at = ? WHERE id = ?")
          .run(report.createdAt, new Date(Date.parse(report.createdAt) + returnMs).toISOString(), marchId);
        this.insertNotification(worldId, kingdomId, "scout", `Scout report ready: ${report.targetVillageName}.`, report.createdAt);
        const worldVersion = this.incrementWorldVersion(worldId);
        published.push(this.insertEvent(worldId, worldVersion, "scout.report.ready", { report, march: this.readMarch(marchId) }));
      }
    }
  }

  private accrueVillage(villageId: string, target: Date): void {
    // The herd rides along with the economy tick: same lazy shape, so a village
    // nobody looked at for a week owes no timer work.
    this.accrueHorses(villageId, target);
    const row = this.db.prepare(`
      SELECT v.resources_json, v.buildings_json, e.last_materialized_at, e.resource_carry_json
      FROM local_villages v JOIN local_village_economy e ON e.village_id = v.id WHERE v.id = ?
    `).get(villageId) as DbRow | undefined;
    if (!row) return;
    const last = new Date(String(row.last_materialized_at));
    const elapsedMs = target.getTime() - last.getTime();
    if (elapsedMs <= 0) return;
    const resources = parseJson<ResourceStock>(row.resources_json);
    const buildings = parseJson<BuildingLevels>(row.buildings_json);
    const carry = parseJson<ResourceStock>(row.resource_carry_json);
    const cap = storageCapacity(buildings.warehouse);
    const production = productionRates(buildings);
    let changed = false;
    for (const kind of RESOURCE_KINDS) {
      if (resources[kind] >= cap) {
        // The warehouse caps passive production. Never erase loot already
        // credited by a returning army when another resource earns a unit.
        carry[kind] = 0;
        continue;
      }
      const ticks = resourceCarryTicks(carry[kind]) + production[kind] * elapsedMs;
      const whole = Math.floor(ticks / RESOURCE_TICKS_PER_UNIT);
      const accepted = Math.min(whole, cap - resources[kind]);
      resources[kind] += accepted;
      carry[kind] = resources[kind] >= cap ? 0 : (ticks % RESOURCE_TICKS_PER_UNIT) / RESOURCE_TICKS_PER_UNIT;
      changed ||= accepted > 0;
    }
    if (changed) {
      this.db.prepare("UPDATE local_villages SET resources_json = ?, state_version = state_version + 1 WHERE id = ?")
        .run(JSON.stringify(resources), villageId);
    }
    this.db.prepare("UPDATE local_village_economy SET last_materialized_at = ?, resource_carry_json = ? WHERE village_id = ?")
      .run(target.toISOString(), JSON.stringify(carry), villageId);
  }

  private readVillageEconomy(village: VillageState, pending: DbRow[]): VillageEconomy {
    const buildQuotes = {} as Record<BuildingType, BuildQuote>;
    for (const building of BUILDING_TYPES) buildQuotes[building] = quoteBuild(village.buildings, pending, building);
    return {
      buildQuotes,
      villageId: village.id,
      productionPerHour: productionRates(village.buildings),
      storageCapacity: storageCapacity(village.buildings.warehouse),
      populationUsed: armyPopulation(village.army) + this.queuedPopulation(village.id),
      populationCapacity: populationCapacity(village.buildings.farm),
    };
  }

  private queuedPopulation(villageId: string): number {
    return (this.db.prepare("SELECT troop, quantity FROM local_recruitment_jobs WHERE village_id = ? AND status = 'queued'").all(villageId) as DbRow[])
      .reduce((total, row) => total + TROOPS[String(row.troop) as TroopType].population * Number(row.quantity), 0);
  }

  private readRecruitmentJobs(worldId: string): RecruitmentJob[] {
    return (this.db.prepare(`
      SELECT id, village_id, troop, quantity, started_at, completes_at
      FROM local_recruitment_jobs WHERE world_id = ? AND status = 'queued' ORDER BY completes_at
    `).all(worldId) as DbRow[]).map((row) => ({
      id: String(row.id),
      villageId: String(row.village_id),
      troop: String(row.troop) as TroopType,
      quantity: Number(row.quantity),
      startedAt: String(row.started_at),
      completesAt: String(row.completes_at),
    }));
  }

  private readResearchJobs(worldId: string): ResearchJob[] {
    return (this.db.prepare(`
      SELECT id, kingdom_id, village_id, troop, target_level, started_at, completes_at
      FROM local_research_jobs WHERE world_id = ? AND status = 'queued' ORDER BY completes_at
    `).all(worldId) as DbRow[]).map((row) => ({
      id: String(row.id),
      kingdomId: String(row.kingdom_id),
      villageId: String(row.village_id),
      troop: String(row.troop) as TroopType,
      targetLevel: Number(row.target_level),
      startedAt: String(row.started_at),
      completesAt: String(row.completes_at),
    }));
  }

  // Read-time projection follows current ownership and disappears immediately
  // on recall or battle entry. No timers, event broadcast or polling per march.
  private readWatchReports(kingdomId: string, now: string): WatchReport[] {
    const rows = this.db.prepare(`
      SELECT m.target_village_id, m.status, m.arrives_at, origin.x AS ox, origin.y AS oy, target.x, target.y
      FROM local_marches m
      JOIN local_villages target ON target.id = m.target_village_id
      JOIN local_villages origin ON origin.id = m.from_village_id
      WHERE target.kingdom_id = ? AND m.kingdom_id <> ?
        AND m.kind = 'attack' AND m.status IN ('outbound', 'awaiting_battle')
        AND m.spotted_at <= ? AND m.battle_id IS NULL
      ORDER BY m.arrives_at, m.id LIMIT 30
    `).all(kingdomId, kingdomId, now) as DbRow[];
    return rows.map((row) => {
      const { earliestMs, latestMs } = watchWindow(Date.parse(String(row.arrives_at)));
      return {
        targetVillageId: String(row.target_village_id),
        direction: approachDirection({ x: Number(row.ox), y: Number(row.oy) }, { x: Number(row.x), y: Number(row.y) }),
        earliestArrival: new Date(earliestMs).toISOString(),
        latestArrival: new Date(latestMs).toISOString(),
        status: row.status === "awaiting_battle" ? "at_walls" : "approaching",
      };
    });
  }

  private mapMarch(row: DbRow): MarchState {
    return {
      id: String(row.id),
      worldId: String(row.world_id),
      kingdomId: String(row.kingdom_id),
      fromVillageId: String(row.from_village_id),
      targetVillageId: String(row.target_village_id),
      kind: String(row.kind) as MarchState["kind"],
      status: String(row.status) as MarchState["status"],
      ...(row.route === "road" || row.route === "woods" ? { route: row.route } : {}),
      ...(typeof row.return_from_fraction === "number" ? { returnFromFraction: row.return_from_fraction } : {}),
      army: parseJson(row.army_json),
      loot: parseJson(row.loot_json),
      departedAt: String(row.departed_at),
      arrivesAt: String(row.arrives_at),
      battleId: row.battle_id ? String(row.battle_id) : null,
    };
  }

  private readMarch(marchId: string): MarchState | null {
    const row = this.db.prepare("SELECT * FROM local_marches WHERE id = ?").get(marchId) as DbRow | undefined;
    return row ? this.mapMarch(row) : null;
  }

  private readMarches(kingdomId: string): MarchState[] {
    // Keep all active orders. The kingdom/status/arrival index can find the
    // latest completions even when a long trip started weeks ago. Preserve
    // the client's departure order across the combined result.
    return (this.db.prepare(`
      WITH history AS (
        SELECT * FROM local_marches WHERE kingdom_id = ? AND status = 'complete'
        ORDER BY arrives_at DESC, id DESC LIMIT 30
      )
      SELECT * FROM local_marches WHERE kingdom_id = ? AND status IN ('outbound', 'awaiting_battle', 'returning')
      UNION ALL SELECT * FROM history
      ORDER BY departed_at DESC, id DESC
    `).all(kingdomId, kingdomId) as DbRow[]).map((row) => this.mapMarch(row));
  }

  private mapScoutReport(row: DbRow): ScoutReportState {
    return {
      id: String(row.id),
      marchId: String(row.march_id),
      worldId: String(row.world_id),
      kingdomId: String(row.kingdom_id),
      targetVillageId: String(row.target_village_id),
      targetVillageVersion: Number(row.target_village_version),
      targetVillageName: String(row.target_village_name),
      targetKingdomName: String(row.target_kingdom_name),
      observedArmy: parseJson(row.observed_army_json),
      observedResources: parseJson(row.observed_resources_json),
      observedBuildings: parseJson(row.observed_buildings_json),
      observedRealmOfPower: Number(row.observed_realm_of_power ?? 0),
      // Derived, not stored: the maximum is a pure function of what the
      // scout saw standing.
      observedRealmOfPowerMax: Math.max(1, settlementPoints(parseJson<BuildingLevels>(row.observed_buildings_json))),
      layout: parseJson(row.layout_json),
      createdAt: String(row.created_at),
    };
  }

  private readScoutReports(kingdomId: string): ScoutReportState[] {
    return (this.db.prepare("SELECT * FROM local_scout_reports WHERE kingdom_id = ? ORDER BY created_at DESC, id DESC LIMIT 20")
      .all(kingdomId) as DbRow[]).map((row) => this.mapScoutReport(row));
  }

  private mapBattle(row: DbRow): BattleSessionState {
    return {
      id: String(row.id),
      marchId: String(row.march_id),
      worldId: String(row.world_id),
      attackerKingdomId: String(row.attacker_kingdom_id),
      defenderKingdomId: String(row.defender_kingdom_id),
      attackerVillageId: String(row.attacker_village_id),
      defenderVillageId: String(row.defender_village_id),
      status: String(row.status) as BattleSessionState["status"],
      plan: parseJson(row.plan_json),
      seed: String(row.seed),
      attackerArmy: parseJson(row.attacker_army_json),
      defenderArmy: parseJson(row.defender_army_json),
      acceptedOrders: Number(row.accepted_orders ?? 0),
      openedAt: String(row.opened_at),
      resolvedAt: row.resolved_at ? String(row.resolved_at) : null,
      outcome: row.outcome_json ? parseJson(row.outcome_json) : null,
      ...(row.settlement_json ? { settlement: parseJson<BattleSettlement>(row.settlement_json) } : {}),
    };
  }

  private readBattle(battleId: string): BattleSessionState | null {
    const row = this.db.prepare(`
      SELECT b.*, (SELECT COUNT(*) FROM local_battle_orders o WHERE o.battle_id = b.id) AS accepted_orders
      FROM local_battle_sessions b WHERE b.id = ?
    `).get(battleId) as DbRow | undefined;
    return row ? this.mapBattle(row) : null;
  }

  private readBattleSessions(kingdomId: string): BattleSessionState[] {
    // An attended field can outlast many later raids. Limit only finished
    // reports, by settlement time, so reconnecting never hides a live order.
    return (this.db.prepare(`
      WITH involved AS (
        SELECT id, status, resolved_at FROM local_battle_sessions WHERE attacker_kingdom_id = ? OR defender_kingdom_id = ?
      ), recent AS (
        SELECT id FROM involved WHERE status <> 'open' ORDER BY resolved_at DESC, id DESC LIMIT 20
      )
      SELECT b.*, (SELECT COUNT(*) FROM local_battle_orders o WHERE o.battle_id = b.id) AS accepted_orders
      FROM local_battle_sessions b
      WHERE b.id IN (SELECT id FROM involved WHERE status = 'open' UNION ALL SELECT id FROM recent)
      ORDER BY b.opened_at DESC, b.id DESC
    `).all(kingdomId, kingdomId) as DbRow[]).map((row) => this.mapBattle(row));
  }

  private ownedVillageRow(player: SessionPlayer, worldId: string, villageId: string): DbRow | undefined {
    return this.db.prepare(`
      SELECT v.*, k.controller_player_id FROM local_villages v
      JOIN local_kingdoms k ON k.id = v.kingdom_id
      WHERE v.id = ? AND v.world_id = ? AND k.controller_player_id = ?
    `).get(villageId, worldId, player.id) as DbRow | undefined;
  }

  private kingdomVillageRow(worldId: string, villageId: string, kingdomId: string): DbRow | undefined {
    return this.db.prepare(`
      SELECT * FROM local_villages WHERE id = ? AND world_id = ? AND kingdom_id = ?
    `).get(villageId, worldId, kingdomId) as DbRow | undefined;
  }

  private updateVillageResources(villageId: string, resources: ResourceStock): void {
    this.db.prepare("UPDATE local_villages SET resources_json = ?, state_version = state_version + 1 WHERE id = ?")
      .run(JSON.stringify(resources), villageId);
  }

  private insertNotification(
    worldId: string,
    kingdomId: string,
    kind: KingdomNotification["kind"],
    message: string,
    createdAt: string,
  ): void {
    this.db.prepare(`
      INSERT INTO local_kingdom_notifications(id, world_id, kingdom_id, kind, message, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
    `).run(`notification-${randomUUID()}`, worldId, kingdomId, kind, message, createdAt);
  }

  private readWorld(worldId: string): WorldState {
    const row = this.db.prepare("SELECT * FROM local_worlds WHERE id = ?").get(worldId) as DbRow | undefined;
    if (!row) throw new StoreError("WORLD_NOT_FOUND", "World not found.", 404);
    const kingdoms = (this.db.prepare("SELECT * FROM local_kingdoms WHERE world_id = ? ORDER BY id").all(worldId) as DbRow[])
      .map((kingdom) => this.mapKingdom(kingdom));
    const villages = (this.db.prepare("SELECT * FROM local_villages WHERE world_id = ? ORDER BY id").all(worldId) as DbRow[])
      .map((village) => this.mapVillage(village));
    return {
      id: String(row.id),
      contractVersion: GAME_CONTRACT_VERSION,
      version: Number(row.version),
      name: String(row.name),
      seed: String(row.seed),
      width: 50,
      height: 50,
      status: String(row.status) as WorldState["status"],
      createdAt: String(row.created_at),
      kingdoms,
      villages,
    };
  }

  private readVillage(villageId: string): VillageState {
    const row = this.db.prepare("SELECT * FROM local_villages WHERE id = ?").get(villageId) as DbRow | undefined;
    if (!row) throw new StoreError("VILLAGE_NOT_FOUND", "Village not found.", 404);
    return this.mapVillage(row);
  }

  private mapKingdom(row: DbRow): KingdomState {
    return {
      id: String(row.id),
      worldId: String(row.world_id),
      name: String(row.name),
      color: String(row.color),
      seatKind: String(row.seat_kind) as KingdomState["seatKind"],
      controllerPlayerId: row.controller_player_id ? String(row.controller_player_id) : null,
      capitalVillageId: String(row.capital_village_id),
      allianceId: null,
      troopLevels: parseJson(row.troop_levels_json),
      warVictoryPoints: Number(row.war_victory_points),
      villagesConquered: Number(row.villages_conquered),
      alive: Boolean(row.alive),
    };
  }

  /**
   * The ONE fog rule. Everything a rival could act on is zeroed: resources,
   * buildings, garrison, realm power (conquest progress) and the herd. A
   * scout report is the only honest way past this - audit 2026-08-29
   * findings 8.2/8.3 both came from paths that skipped it.
   */
  private fogVillageForKingdom(village: VillageState, kingdomId: string): VillageState {
    if (village.kingdomId === kingdomId) return village;
    return {
      ...village,
      resources: { wood: 0, stone: 0, iron: 0 },
      buildings: Object.fromEntries(BUILDING_TYPES.map((building) => [building, 0])) as BuildingLevels,
      army: emptyArmy(),
      realmOfPower: 0,
      realmOfPowerMax: 0,
      horses: 0,
      horsesMax: 0,
    };
  }

  private mapVillage(row: DbRow): VillageState {
    return {
      id: String(row.id),
      worldId: String(row.world_id),
      kingdomId: String(row.kingdom_id),
      name: String(row.name),
      x: Number(row.x),
      y: Number(row.y),
      isCapital: Boolean(row.is_capital),
      realmOfPower: Number(row.realm_of_power ?? 0),
      horses: Number(row.horses ?? 0),
      horsesMax: horseCapacity(parseJson<BuildingLevels>(row.buildings_json).stable ?? 0),
      realmOfPowerMax: Math.max(1, settlementPoints(parseJson<BuildingLevels>(row.buildings_json))),
      resources: parseJson(row.resources_json),
      buildings: parseJson(row.buildings_json),
      army: parseJson(row.army_json),
      stateVersion: Number(row.state_version),
    };
  }

  private storeRejected(player: SessionPlayer, envelope: CommandEnvelope, code: string, message: string): CommandResult {
    const result = this.reject(envelope.commandId, code, message, this.currentWorldVersion(envelope.worldId));
    this.withTransaction(() => this.insertCommand(player, envelope, result));
    return result;
  }

  private reject(commandId: string, code: string, message: string, currentWorldVersion: number): CommandResult {
    return { type: "command.rejected", payload: { commandId, code, message, currentWorldVersion } };
  }

  private insertCommand(player: SessionPlayer, envelope: CommandEnvelope, result: CommandResult): void {
    this.db.prepare(`
      INSERT INTO local_command_inbox(command_id, world_id, player_id, request_json, result_json, received_at)
      VALUES (?, ?, ?, ?, ?, ?)
    `).run(envelope.commandId, envelope.worldId, player.id, JSON.stringify(envelope), JSON.stringify(result), this.now().toISOString());
  }

  private insertEvent(worldId: string, worldVersion: number, type: string, payload: unknown): StoredWorldEvent {
    const event: StoredWorldEvent = {
      worldId,
      worldVersion,
      eventSequence: 0,
      type,
      payload,
      createdAt: this.now().toISOString(),
    };
    this.db.prepare(`
      INSERT INTO local_world_events(world_id, world_version, event_sequence, event_type, payload_json, created_at)
      VALUES (?, ?, ?, ?, ?, ?)
    `).run(event.worldId, event.worldVersion, event.eventSequence, event.type, JSON.stringify(event.payload), event.createdAt);
    return event;
  }

  private incrementWorldVersion(worldId: string): number {
    const updated = this.db.prepare("UPDATE local_worlds SET version = version + 1 WHERE id = ? RETURNING version")
      .get(worldId) as DbRow | undefined;
    if (!updated) throw new StoreError("WORLD_NOT_FOUND", "World not found.", 404);
    return Number(updated.version);
  }

  private currentWorldVersion(worldId: string): number {
    const row = this.db.prepare("SELECT version FROM local_worlds WHERE id = ?").get(worldId) as DbRow | undefined;
    return row ? Number(row.version) : 0;
  }

  // Practice receipts need a version without waking a world or reading
  // villages, scout intel, armies and active jobs for an unrelated drill.
  peekWorldVersionForKingdom(kingdomId: string): number {
    const row = this.db.prepare(`
      SELECT w.version FROM local_worlds w JOIN local_kingdoms k ON k.world_id = w.id
      WHERE k.id = ?
    `).get(kingdomId) as DbRow | undefined;
    if (!row) throw new StoreError("KINGDOM_NOT_FOUND", "Kingdom not found.", 404);
    return Number(row.version);
  }

  worldIdForKingdom(kingdomId: string): string {
    const row = this.db.prepare("SELECT world_id FROM local_kingdoms WHERE id = ?").get(kingdomId) as DbRow | undefined;
    if (!row) throw new StoreError("KINGDOM_NOT_FOUND", "Kingdom not found.", 404);
    return String(row.world_id);
  }

  private withTransaction<T>(work: () => T): T {
    this.db.exec("BEGIN IMMEDIATE");
    try {
      const result = work();
      this.db.exec("COMMIT");
      return result;
    } catch (error) {
      this.db.exec("ROLLBACK");
      throw error;
    }
  }
}
