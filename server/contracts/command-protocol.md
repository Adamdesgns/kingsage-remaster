# KingSage command and event protocol — v1

## Authority

The world service is the only authority for resources, buildings, queues, troops, marches, battle snapshots, casualties, loot, loyalty, ownership, alliances and victory. Clients render a snapshot plus committed events and may optimistically animate, but a client value never becomes true merely because the browser sent it.

The shared TypeScript source is `packages/game-core/src/contracts.ts`. Every envelope carries `contractVersion: 1`.

## Command envelope

```json
{
  "contractVersion": 1,
  "commandId": "01J...",
  "worldId": "019...",
  "actorPlayerId": "019...",
  "expectedWorldVersion": 412,
  "issuedAt": "2026-08-16T18:00:00.000Z",
  "command": {
    "type": "march.launch",
    "payload": {
      "fromVillageId": "019...",
      "targetVillageId": "019...",
      "kind": "attack",
      "route": "woods",
      "army": { "militia": 0, "spear": 20, "sword": 0, "axe": 0, "archer": 10, "scout": 0, "lightCavalry": 0, "heavyCavalry": 0, "ram": 0, "trebuchet": 0, "noble": 0 }
    }
  }
}
```

`actorPlayerId` is repeated in the envelope for auditing, but authentication wins. If the session player and envelope actor differ, reject the command.

## Kingsmarch attack routes

For an attack, the optional `route` is `road` by default or `woods`. Other routes and route fields on scouts are rejected. The Roblox server derives the full eleven-key formation from the current garrison and the selected fraction, checks it against the confirmation, then submits the formation to the world server. Only the world server commits troops and calculates timestamps. The snapshot supplies `attackTravel` for display estimates.

The open road uses the existing slowest-unit duration. Woods take 135% of that time rounded up to seconds. The defender's watch detects road attacks after 25% of travel and wooded attacks after 70%, subject to a 12-second minimum remaining warning on normal wooded journeys. These are initial balance settings. Network delay and polling reduce the actual time available to respond.

The target's current owner receives `watchReports` on the usual state pull. Each entry contains only the target village ID, direction of origin, a five-second arrival interval and a status of `approaching` or `at_walls`. A report disappears on recall or entry into combat. It is a live observation, so detection alone does not increment the world version. Other clients never receive the march through this projection.

For attack columns, `departedAt` and `arrivesAt` describe the current travel leg. A recalled attack keeps its original route and gets `returnFromFraction`, the fraction of the outbound path reached when recalled. Survivors returning from combat have a fresh departure time and traverse the entire route in reverse at the normal return pace. Pre-migration orders keep their original deadlines and no route is invented for them.

## Private return reports

The current kingdom's snapshot includes all its active marches and up to 30 marches selected by most recent completion time and ID, ordered together by departure and ID descending. The private notification list contains up to 12 recent notices, newest first. Notices at the same millisecond use reverse insertion order. There is no persistent unread count. A completed march can also be an army that lost its last home. Only the delivery notice confirms credit. New deliveries carrying loot name the amounts actually deposited. Historical messages are preserved.

The Herald reads this projection, current construction, recruitment and research jobs. An expired countdown waits for the next authoritative result. Orders waiting for materials have no live construction timer. Opening reports, changing pages and closing the panel issue no commands.

## Merlin and order review in Roblox

The additive snapshot field `merlinMemory` has `version: 1`, `ferryMs`, `chainMs` and two legs named `road` and `woods`. Each leg has `arrivalMs` and `spottedMs` relative to departure. The ferry leaves at `ferryMs` from departure. The watch needs `chainMs` after spotting the column to close the ford. Ties miss the deadline. This fixed historical example uses `attackSchedule` without debug clock overrides. It has no command, reward, real scout report, shield change or progress write. An absent or incompatible example disables the exercise. The carving can be read on its own.

A reviewed Roblox attack sends its expected roster, remaining fighter count, target kingdom ID and report ID to the Roblox adapter. These are consistency checks for the selected order, including a version retry. They stay out of the world command payload. Older tools can omit review metadata. The world service validates its own state and the actual submitted command.

A matching `commandId` and success receipt (200) confirm acceptance. A matching refusal (409, or 429 with `RATE_LIMITED`) confirms rejection. A final transport failure, malformed receipt or mismatched identifier leaves the result unconfirmed. The client asks the player to check orders before retrying. Transport retries use the original ID. The UI does not yet recover an unknown receipt across sessions.

### Training and recovery on the Merlin integration branch

- The additive `merlinBeacon` version 1 exercise provides three fixed moments. Each contains `remainingMs`, `latestMs`, the recommended `best` party and an `oak` and `ash` record with count, return duration and margin. A zero margin is an unsafe tie. The chapter is optional and has no command, real scout input or progress write.
- The linked Roblox command `practice.siege.resolve` accepts only version 1, routes, objectives and defensePlan. The default is `guardGate`. Elin also demonstrates `holdKeep`. The authenticated server uses the ordinary rate limiter, reads only a version after identity lookup and calls the pure resolver. It never writes the command inbox or advances overdue world events. A matching accepted envelope contains `practiceSiege`. Malformed plans receive 400 and `INVALID_PRACTICE_SIEGE`. The bridge checks the echoed plan, outcome and final event. Retrying the same request is safe.
- Second Sight submits the supplied plan. Waylight changes only a Riders waypoint. Rewind revisits a local receipt. A defense comparison changes only the post. No spell, shield, gift or saved preference is an order field.
- Real deadlines are consumed in time order. Existing paid jobs, arrivals and battle deadlines precede a newly affordable waiting job on an exact tie. A follow-up attack at a village that has become friendly returns without creating combat, gaining points or carrying loot. The server applies the normal travel time and checks home ownership again on return.

## Supported Gate A commands

- `village.build.queue`
- `village.recruit.queue`
- `kingdom.research.queue`
- `march.launch`
- `march.cancel`
- `battle.open`
- `battle.order`
- `battle.retreat`
- `alliance.create`
- `alliance.join`
- `alliance.leave`
- `chat.send`

Adding a command requires a shared contract type, authorization rule, deterministic transition, database transaction test and at least one emitted event.

## Transaction algorithm

For every mutating command, the service performs this exact sequence:

1. Authenticate the session and resolve its player ID.
2. Validate the JSON envelope and contract version.
3. Begin a database transaction.
4. Insert `command_inbox.command_id`. If it already exists, return its stored result without applying the command again.
5. Lock the target `worlds` row with `SELECT ... FOR UPDATE` so commands for one world are serialized.
6. Compare `expectedWorldVersion` with `worlds.version`. Reject stale commands with the current version and no partial writes.
7. Prove ownership/membership from database rows; never trust a submitted kingdom or village owner.
8. Materialize due queues and marches up to the authoritative server timestamp.
9. Apply the shared game-core transition and all invariant checks.
10. Increment `worlds.version` exactly once.
11. Append one or more `world_events` at that version with increasing `event_sequence`.
12. Store the accepted or rejected result in `command_inbox` and commit.
13. Publish committed events over the world's realtime channel after commit.

## Idempotency and conflicts

- `commandId` is globally unique and retained. Retrying the same ID returns the original response.
- A new command ID with an old `expectedWorldVersion` receives `WORLD_VERSION_CONFLICT` and the current version.
- Queue completions and march arrivals use unique job/march IDs and status transitions inside the same world lock.
- Quantities are non-negative integers. A troop moves from exactly one village army into exactly one march in one transaction.
- Resources are checked and deducted in the same transaction that creates a build or recruitment job.

## Accepted response

```json
{
  "type": "command.accepted",
  "payload": { "commandId": "01J...", "worldVersion": 413 }
}
```

## Rejected response

```json
{
  "type": "command.rejected",
  "payload": {
    "commandId": "01J...",
    "code": "WORLD_VERSION_CONFLICT",
    "message": "The world changed before this command was applied.",
    "currentWorldVersion": 413
  }
}
```

Other stable codes include `UNAUTHENTICATED`, `FORBIDDEN`, `INVALID_CONTRACT`, `INVALID_COMMAND`, `INSUFFICIENT_RESOURCES`, `INSUFFICIENT_TROOPS`, `QUEUE_FULL`, `TARGET_CHANGED`, `BATTLE_SEQUENCE_CONFLICT` and `WORLD_PAUSED`.

## Progression and War Victory Points

- A new kingdom begins with a level-1 Barracks and basic infantry. Stable, Workshop, Smithy, Academy and Market are built through the same authoritative resource/queue rules as every other building.
- Barracks/Stable/Workshop levels unlock unit families and improve training capacity. Smithy/Academy prerequisites gate kingdom-wide troop research.
- Every troop type begins at level 1 and can research through level 10. The server reads `kingdom_troop_levels`; the client cannot submit attack, defense or health values.
- A village conquest awards War Victory Points from development, defending power, capital status and relative realm strength using the shared deterministic formula.
- `village_conquests` allows a kingdom to score a specific village only once per world. Recapturing a village already scored by that kingdom awards zero, preventing two accounts from trading one village repeatedly.
- Weak targets apply a severe relative-strength reduction; defended capitals pay the largest award.
- Points update the kingdom's world score and the controlling player's active arena season in the same conquest transaction.
- Global, world and alliance chat messages display the sender's server-derived arena tier. Rank/tier is never accepted from a chat payload.

## Snapshot and reconnect

1. Client requests a world snapshot and receives `snapshotVersion`.
2. Client subscribes to the world's event channel from that version.
3. Server sends events strictly ordered by `(world_version, event_sequence)`.
4. If retained events do not cover the requested version, server returns `SNAPSHOT_REQUIRED` and the client fetches a new snapshot.
5. Reconnect never repeats a local mutation automatically with a new command ID. It retries the original ID or asks the player to issue a fresh command against current state.

## Battle authority

Interactive battle is not trusted client combat.

1. `battle.open` locks the arriving march and current defender village version.
2. Server creates a `battle_sessions` row containing a server seed, attacker snapshot, defender snapshot, plan and rules version.
3. The client renders those values in Phaser and submits sequential `battle.order` or `battle.retreat` commands.
4. Orders must have the next exact sequence number, valid squad, bounded coordinates and monotonic battle time.
5. When the battle ends, the server replays the deterministic shared simulation from the stored seed and order log.
6. Only the replay result writes casualties, loot, loyalty, return marches or conquest.
7. Defender layout and garrison are versioned. A changed target produces `TARGET_CHANGED` before the session begins, never midway through a validated battle.

Closed alpha may stream the replay through one world worker, but the contract must not be weakened into accepting a client-submitted winner or casualty total.

## Realtime channels

- `world:{worldId}` — public map changes, marches visible to the receiving player, standings and world events.
- `player:{playerId}` — private scouting, incoming attacks, queue completions and command results.
- `alliance:{allianceId}` — alliance chat, support and alliance events.
- `battle:{battleId}` — battle session state and accepted order sequence.

Every delivered event includes its committed world version. Chat has its own message sequence but still checks active alliance membership at send and read time.
