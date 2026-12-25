# Kingsmarch • From one crossing to a living realm

**Engineering companion to [The Thirteenth Chair](2026-12-25-kingsmarch-living-world.md)**

This is a proposed implementation sequence. Only the items explicitly labeled **current** are in this branch. It adds no approval for schemas, PvP exceptions, integration, hosting or publication. Use [D-01 through D-15 and G-01 through G-07](https://github.com/Adamdesgns/kingsage-remaster/blob/add2cd2c76eb20cb54ef290ba00ceb3e1c437948/docs/plans/2026-09-07-player-first-decisions.md) for release decisions.

## 1. Keep one source of truth

The external Node world service owns durable time, map identity, fog, admission, actions, combat, inventories and results. Shared TypeScript rules take explicit inputs. The Roblox server forwards verified identities and the narrowest allowed intent. The Roblox client controls camera, local movement, drawing, feedback and hypothetical choices. A player's frame rate, camera visibility and current Roblox job never decide the world outcome.

| Current file | Responsibility | Test that must fail if removed |
|---|---|---|
| [merlin.ts](../../packages/game-core/src/merlin.ts) | Reference escort on a fixed historical route using the real attack schedule | Compare the seeded capitals, both durations, sightings and both strict deadlines |
| [store.ts](../../server/src/store.ts) | Adds the same read-only `merlinMemory` object to snapshots | Two different kingdoms read it over HTTP, one with siege engines. No writes, actionable intel, marches or alerts |
| [MerlinWayfarer](../../roblox/src/server/MerlinWayfarer.luau) and [WarTable](../../roblox/src/server/WarTable.luau) | Private detail for the table settlement. Main street stays walkable | Spawn, levels 0/1/20, model replacement, staff grip, reach, one prompt, ownership loss |
| [SaltmarshRoad](../../roblox/src/server/SaltmarshRoad.luau) | One public landmark with an independent, readable object | Locate the crossing, sample the whole road, check the oar and dry ground, reject a shifted fixture |
| [MerlinStory](../../roblox/src/client/MerlinStory.luau) and [MerlinCouncil](../../roblox/src/client/MerlinCouncil.luau) | State transitions, story text, visual bars, neutral alternatives and private UI | Actual event and button closures, both options, invalid memory, replay and interruptions |
| [Client](../../roblox/src/client/init.client.luau) and [CommandService](../../roblox/src/server/CommandService.luau) | Warn on changed plan, refuse stale review, distinguish refusal from an uncertain response | Change the home guard without changing the marching force, change owner/report during a version retry, simulate a lost response |
| [frontier.ts](../../packages/game-core/src/frontier.ts) and [draw-frontier.mjs](../../scripts/draw-frontier.mjs) | Offline deterministic topology and an illustrated sheet derived from it | Generate in reverse order, compare seams, freeze sample road and regenerate SVG byte for byte |

The real deployment path already routes client intent through the Roblox server. Keep that boundary. The story has no endpoint for progression. A client can play it a hundred times and the store has no new job to process.

## 2. Make a march explainable

**Current.** The planning screen uses the travel coefficients in the current snapshot. The external service computes actual departure, arrival and detection. Under normal tuning, road sighting occurs one quarter into the trip. Woods take 35% longer, rounded up to whole seconds, and aim for detection at 70% while leaving a minimum 12 seconds of simulated warning on a normal march. A 10-second state heartbeat plus network overhead can erase almost all of a short warning. A nominal 12-second window does not prove a player had 12 seconds to respond.

The war screen accepts only the selected roster, route and plan. A changed roster, count setting, target, report identity, known owner, reviewed travel time or remaining fighter count requires a fresh review on repaint. A stale confirmation cannot reuse a different review object. The adapter checks the roster and the supplied guard, report and ruler again before retrying after a version conflict. This protects the newer review flow. Legacy tools lack some fields. The world service remains responsible for legality. Ruler-name comparison in dialogue is a clue, never a ruling on ownership.

**Proposed lifecycle for the next siege system.** Write actual durations into a reviewed rules version. A planning UI cannot decide the lock time.

| Phase | Durable facts and edits | Feedback and recovery |
|---|---|---|
| Scouted | Capture target, owner, observation version, time and allowed detail | Display age and source. A survey or memory does not unlock a real attack |
| Drafted | Keep unsent route, squads and objectives local. No reservation | Undo, clear or leave. Warn when expected facts change |
| Committed | In one transaction check actor, shield, legal target, known intel, guard, availability and versions. Reserve units once. Store command receipt, plan version and route | Show order ID, troops away, remaining guard and deadlines. Recover the receipt on reply loss |
| Marching | Advance by timestamps. Initial candidate allows only a server-checked recall before contact | Animate the current fraction locally. A recall starts where the column actually turned, with a new return deadline |
| Warned | Issue a defender-only observation at the due instant. Keep private order ID out of public payloads | Indicate direction, target and an approximate window. Repeat without duplicating alert sounds. Late clients see the current state |
| Locked | Freeze defense priority and participating local forces at the agreed cutoff. Version the fort, garrison, terrain and rules | Valid late edits affect a future siege. Explicitly explain which plan will defend this one |
| Resolving | Use a single settlement writer and one recorded order for ties. Record the first consequential differences and final apply marker | Live view and replay read the same event list. If the viewer disconnects, resolution still runs |
| Returning | Record survivors, surrendered units, captured stock and destination owner. Check ownership again at delivery | If the home changed hands, hold at safe muster pending the approved fallback. Never silently credit a new owner |
| Reported | Commit applied outcome, participant reports, return receipt and any public fact separately | Recover by order ID. Show casualties, loot, claim, ownership, returns and a useful next action |

**Candidate tie rule for review.** At a single timestamp complete already due jobs and arrivals, close defense edits, then resolve conflicts in stable launch sequence within a target. A command arriving exactly at the edit cutoff is late. For an outage, replay due work in deadline order with a saved tie breaker. Test the ordinary uninterrupted run against a restart across several mixed deadlines. Today's store processes work in grouped passes and can defer a competing siege. Do not infer global chronological equivalence from a successful single-raid test.

**Receipt risk.** The current adapter reuses the same command ID inside transport retries and suppresses immediate identical repeats. Lost, malformed and mismatched final answers are shown as unconfirmed. A later fresh click can still become a fresh order. Before city loss, persist a client-visible pending intent scoped to the actor, look up its original receipt on reconnect and return the existing outcome. Never send another order while resolving that uncertainty. A recorded refusal can authorize a new, reviewed attempt. Verify lost success, retry after a restart, old client and two sessions for the same owner.

## 3. Protection before public war

**Locked direction, absent from this prototype.** A beginner has no expiry timer. Protection ends only at accepted, deliberately confirmed first real PvP launch. A tutorial action, practice win, ordinary visit, cancellation of a draft, rejection or interruption before commit cannot spend a shield. A lost acceptance reply must return the already recorded result. Keep the current prototype in a disposable test world. A Saltmarsh Freehold is a real target with real consequences.

| Situation | Test candidate | Decision required |
|---|---|---|
| Every human starts protected | Leave the peaceful city and practice loop usable indefinitely. No timers or forced targets | D-02 and OPEN-21 need a lawful way for two willing peers to begin |
| Two willing protected players | Offer a reciprocal challenge with an identical public map and explicit terms. Each reviews and confirms their own genuine outgoing attack. One atomic server decision accepts both or neither | Owner approval required for paired targeting, scout prerequisite, defense, cancellation and first-attack semantics |
| One accepts, one cancels, times out or becomes ineligible | Expire the uncommitted pair. No units leave. No shield changes. Recheck both states on the second confirmation | Decide reservation policy and whether to permit another proposal while waiting |
| Protected scouting, gifts or reinforcements | Keep them out of the opening. Provide a separate harmless NPC survey | Settle target privacy, scouting advantage, trade and assistance before exposure |
| Target changes owner in flight | Revalidate protection and diplomacy at contact. Proposed safe outcome is return with an explanation if the new owner cannot legally be attacked | Decide the cost, return timing and compensation. Add the identical case for AI |
| Final city falls | Offer an independently defined, viable recovery city with identity and history intact | D-03 must handle pending jobs, horses, clan, resources, troops, repeat losses, location and protection without a second tradable founding grant |

Do not put the proposed reciprocal challenge behind a working button before that decision. The first permission is to a specific pair of actions. The player needs to understand what will be open to other opponents afterward.

## 4. Connect eleven units to three orders

**Current** class totals drive real outcomes. Positions of individual visual soldiers provide no simulation input. The three fixed practice squads are another representation. The following is a compatibility experiment for D-04. Preserve the earlier data until matched fixtures justify any migration.

| Existing types | Candidate treatment | Regression drill |
|---|---|---|
| Militia, spear, sword, axe | Vanguard, retaining individual speed, defense counters and losses | Hold the headcount constant and swap unit mix. Check totals, pace, combat and remaining guard |
| Archer | Archers with explicit legal fire objectives | Behind a closed gate versus walking through an opened gate. Verify exposure changes for a modeled reason |
| Light and heavy cavalry | Riders with the same research and horse consumption | Add a slow ram to fast riders. Verify column speed, delivery of survivors and no horse duplication |
| Spy | Real scouting remains a separate command | Check scout return, intel visibility and the player's actual attacking roster |
| Ram and trebuchet | Retain equipment counts and pacing. Assign approved gate or structure effects only once | No breach from tower removal, no double damage from legacy and new rules |
| Count | Preserve explicit conquest opt-in and the current claim ledger as the baseline | Compare a raid, a battle won without a Count, a surviving Count, a fallen Count and a final transfer |

For D-05, report field victory and taking title separately. For D-06, only a real gate opening permits passage in the first fort. A tower's fire can stop while the wall remains. For D-07, choose whether old fights drain first or stay pinned to their original resolver. Reject incompatible writes, preserve read access and rehearse rollback with pending arrivals.

## 5. A world beyond one Roblox instance

**Current offline experiment.** A region has a versioned ID, signed coordinates, 50 × 50 local tiles, a landscape, one landmark junction and up to four exits. Neighboring regions derive each shared crossing from the western or northern endpoint, so visit order cannot move it. Four country types cluster in tracts of three by three regions. Twelve recurring marks belong to these landscapes. The generator bounds each axis at ±1,000,000, closes outer edges and creates only requested records. The bound is a coordinate convention. It conveys no tested population or hosting capacity.

| Identity | Durable key | Keep out of the key |
|---|---|---|
| World | World ID with immutable seed and generator version | Process lifetime, player name |
| Region | World plus region ID, signed X and Y | Roblox job or instance ID |
| Location | World, region and bounded local tile | Camera position, current player count |
| March | World and immutable order ID with route segments | Number of viewers |
| View | A short-lived Roblox session authorized for a region | Any permanent land ownership |

1. **Admission.** Inside one transaction, find an existing seat by world and Roblox identity or allocate an unoccupied eligible site. Apply a versioned starter grant once. Preserve existing developed players. Exclude designated AI, Freeholds, reservations, roads and hazards from new allocations. When capacity is reached, reject cleanly with no partial grant. Test the seventh newcomer, duplicate concurrent joins, two players racing for the last seat, re-entry after timeout and an old save.
2. **Geography.** Keep authored Emberfall unchanged. Define how its exits connect to generated edges before joining them. Reject roads intersecting an occupied lot or impassable terrain. Separate immutable base terrain from sparse world edits. Key bridge repairs and claim history by the canonical crossing identity. Maintain a unique authored registry for singular sites.
3. **Streaming.** Use region-local studs. Hydrate near structures on demand, keep foreign shells fog-safe and publish detailed city replicas only to the owner. Keep one commander, one visible home shortcut and distant map markers. Do not send the full atlas in each ten-second snapshot. Profile a player owning 50+ settlements.
4. **Transfer.** When a traveler steps across, ask the service to verify the current region, adjacency, destination availability and a unique transfer attempt. Store source, destination, expiry and a single-use handoff. Resume pending transfers from the ledger on reconnect. If the destination never attaches, resolve once to safe ground on the recorded side. A collision with a border or client-supplied coordinate cannot create a new region.
5. **Remote marches.** At launch store a bounded itinerary, durations, crossing versions and final deadline. Render only visible segments. Exactly one service settles the arrival, even with zero Roblox jobs in either region. Preserve local travel at existing duration until a signed-off balance experiment changes it. Keep the same transaction boundary for the first two-region test.
6. **Sparse growth.** Retain the seed, generator version and actual changes. Evict unused render models and preview data. Bound requested radius, number of map markers and returned history. A fresh view rebuilds the public road from that world’s same record. Measure database busy time, due-work backlog, bytes per heartbeat and memory before choosing a distributed design.

## 6. Receipts, fairness and release drills

| Failure injected | Required observation |
|---|---|
| Input repeated inside a frame and after a reconnect | One accepted launch, one deduction and the original receipt |
| Two sieges share a deadline | Same recorded order and outcomes whether clients reconnect A then B or B then A |
| A wall completes, the defense changes, reinforcements arrive | Just before, at and just after cutoff, reports cite exactly which state took effect |
| Owner and visitor trade places while a city streams | Public shell survives. Former owner loses private detail, planner, notices and local prompts |
| 10-second poll misses the watch window | The client reports contact or current state, never a stale recall. Measure the failure before tuning |
| Server shuts down after departure, at contact and after application | The restart conserves actual units, accepted losses, yielded troops, loot and one-time transfers |
| A horse delivery is accepted twice, cancelled at settlement or received with a full stable | Exactly one disposition of each animal and payment. Both parties receive an explanation |
| A new rules build meets old commands | A version check refuses incompatible writes. Confirm old active battles and reports still resolve and render consistently |
| A provider or disk problem prevents writes | Readiness reflects the failed store. Stop admitting new orders, preserve pending IDs and exercise clean restore on isolated infrastructure |

**Observability for the first test.** Log only test identities, build ID, scenario, accepted world version, simulated time, observed local time, event count and receipt IDs needed for reconciliation. Keep private scout reports, chat, credentials and personal data out of public screenshots and diagnostics. Calculate actual warning time as contact minus first visible warning and record missed warnings separately. Measure how often a player chooses a route for the right reason. Never infer understanding from a completed click path.

**Rollback.** For the Merlin change, restore the prior branch build on both sides in a local test and rerun Saltmarsh. There is no additional migration for the memory. Saltmarsh itself carries migration 0013. Do not downgrade or remove a migrated real database. Future changes must name a compatible old resolver, a preflight, a disposable restore rehearsal, an account of in-flight actions and a point at which new admissions can safely resume.
