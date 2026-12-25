# Kingsmarch | The Silver Pennant

**December 25, 2026** · `feat/merlin-siege-codex` · Built on `0891551`

**Merlin → The Silver Pennant.** Cast **Slow Time**. Choose red, silver or gold for Arthur’s lance. Elin always chooses silver. The middle mark lets both riders catch a ribbon at the rail. Choose **Ride clear → Watch** to see the pass from the stands. Rewind to try the other two marks. [At the rail and riding clear](docs/verification/silver-pennant.svg).

The private story plays three decisions from a single offline joust. The proposed cues are at 1, 2 and 3 seconds, with contact at 4 and recovery at 7. The referee accepts a mark from 1.8 seconds up to but excluding 2.4 seconds. A rider who leaves before contact cancels the exercise. At contact the referee records both results first. The spectator can leave at any time. There is no actual mount, leaderboard or reward. The projected scenes use fixed poses. The separate geometry test checks the two lanes and sightlines, without a running Roblox camera.

**March map.** A full group of six arrivals used to leave the map empty until the next snapshot, even with other columns underway. Expiring trails and markers now yield to the next arrivals on the same clock. A revised survivor count or troop mix refreshes the formation while reusing its route. Run `lune run roblox/scripts/march-path-check.luau` for 1,024 private marches, including six simultaneous deadlines and a skipped interval. The map shows up to six routes and the landscape draws up to two nearby formations.

**Smithy.** At a development settlement with a built smithy, choose **Village → Smithy research**. Start an affordable study and walk to the forge. The bellows pump and the hearth warms on the owner's local model. Work uses the accepted research window and the shared clock. The props reset at the projected deadline, upon loss of ownership or on disconnect. Only the report confirms completion.

Run `lune run roblox/scripts/smithy-work-check.luau` for simulated poses, replacements and cleanup. The SQLite research test checks the owner and neighbor views and reopens at the exact deadline. The animation samples at up to 12 updates per second. Studio sightlines and physical device performance are open.

Walk to Merlin and choose **The Guest at the Bridge**. Cast **Trace**. The two stones show an oar and a gate. Try Elin and Merlin before inviting Rhys. Take the seat, sign the card and fold it again. End supper or leave the card blank from the start. The chair empties and the bridge stays. The story uses an illustrated hall and a fixed, private exercise. The actual book callbacks and projected art ran at simulated sizes.

The offline council checks the completed repair by replaying both contributions. The invitation requires a contributor outside the fighting roster. Revocation cancels an outstanding invitation. A block prevents an invitation or clears the seat. Permission to list a name on the bridge does not authorize a place card. Run `node --experimental-strip-types --test packages/game-core/test/round-table-rehearsal.test.ts`. The session uses fictional roles and a trusted writer. No shared chat, permissions service, clan roster or live rewards.

Choose **Play as Merlin → Ring Fort** and cast **Second Sight**. Cast **Echo** on **Gate**, **East**, then **Riders**. The gate opens on step 4. The east tower falls on step 6. The Riders still hit the stone on step 9. Choose **End**, then select GATE as the landing and cast **Waylight**. Echo now shows the same gate and tower events, but this time the Riders enter on step 9. **Turn back time** restores the first vision. Echo reads the accepted report without sending a second order. The button tests use the actual resolver at 320 and 390 pixels.

**War → Practice siege.** Try the default routes. Pause at the first wall event. GATE changes to OPEN on a successful gate attack or SHUT if it holds or no team went there. Back restores the original label. Selecting another squad or switching between taps and drawing keeps the paused explanation. The final scorecard used to appear before the first event. Now it waits for the last step or Show all. On a second run, First change reveals the two outcomes and the first differing event together.

Walk to Merlin and open **The Empty Saddle**. Try **Keep pair → Rewind → Send pair → Far Sight → Compare**. The horses leave Rowan’s mill after 10 seconds and reach Elin’s fort at 50 seconds. The bell rings at 60. [Compare the two stables](docs/verification/empty-saddle.svg). The drawing stays at the bell while Merlin asks when Rowan can send two more messengers. From the first request, his level-one stable needs 2h 30m for one horse and 5h for a pair, even from empty.

Only the offline rehearsal handles a sale. One writer reserves two fictional horses and six test tokens, settles on arrival and releases both reservations if the buyer’s stable is full or the delivery misses the bell. That refund is immediate. No return trip is modeled. The private story sends no order, grants no reward and changes no city. Prices, timing and the reserve policy are examples for discussion.

**Watch and recall.** A queued second activation of an old War button could recall a column on the first offer. The current confirmation must belong to the visible row and match the same march and warning. The march list has a separate confirmation. A changed window, a lost connection, a returning column or a new battle at the banner blocks the old tap. The client checks the latest snapshot at the tap. Run `lune run roblox/scripts/war-table-check.luau` for the simulated callbacks.

**First war, offline proposal only.** Run `node --experimental-strip-types --test packages/game-core/test/first-war-rehearsal.test.ts`. Two fictional founders in one region see the same map, their own departing force and guard, and a warning that both shields end only at joint acceptance. A single trusted writer rechecks both cities on confirmation. A withdrawal, changed guard or deadline prevents departure. The proposal expires even if a stale reply arrives exactly at the deadline. When both confirm, each receives a private receipt with the same departure and their own travel and sighting times. Lost replies recover those receipts.

This exercise assumes a public map in place of hostile scouting, a fixed pair of drafts and no reservation while waiting. It ends at departure. The question for Adam is whether the reciprocal challenge can satisfy the scout requirement. D-02, G-05, real battle rules and production persistence remain open.

**Great Hall, offline only.** Run `node --experimental-strip-types --test packages/game-core/test/great-hall-rehearsal.test.ts`. Rowan’s board matches a founder and city before showing the survey, supplies, pending jobs and next action. Read the report when it arrives. While Timber 2 or the first militia is still outstanding, the guide suggests practice over optional spending. On return, the board offers the actual Barracks cost when affordable. The exercise uses the fixed budget with passive production off. The trusted harness holds the whole ledger and gives the player only their view.

An offline preference starts at Guard gate. A stale revision cannot replace Hold keep. Compare both against Elin’s first army. The same attack reaches the keep in both cases. At step 12 the reserve holds the fort. This exercise has no saved live orders or Roblox Hall screen.

**Old Road, offline only.** Run `node --experimental-strip-types --test packages/game-core/test/old-road-rehearsal.test.ts`. Toma’s party visits the milepost on the safe approach, even for a seventh newcomer after every Freehold is claimed. The proposed 90-second survey runs alongside training and construction. A lost reply, a read one millisecond early or a return tomorrow leaves the original deadline intact. The report stays ready until read and can be read again. The exercise uses separate in-memory founder states and JSON snapshots. There is no Roblox survey button, persistent mission, authenticated service, new settlement, reward or scout intel.

A damaged opening clock serialized as null replayed the first militia order. The rehearsal now rejects the invalid clock before any training or building can complete. A second regression check lands the survey and Timber 2 together and compares both the prompt and next-day returns with a building-only control.

Choose **War → Practice siege**. The attacker’s flag and assigned target share a gold rim. The old 328-pixel square was clipped by a 148-pixel scroll window on a simulated 568×320 screen. At that size the whole 256-pixel board now stays on the left with 288 pixels of controls on the right. Rotation cancels an incomplete gesture and keeps the earlier plan. The brown obstacle uses the resolver’s actual bounds. BLOCK becomes CLEAR on a confirmed success and changes back on rewind.

The separate board needs at least 464×224 usable pixels after insets, HUD and margins. Taller screens keep the square in the scroll. On very small screens that cannot fit either arrangement the board still scrolls. Try tap turns to split a route across gestures.

Walk to Merlin and choose **The King Who Waited**. Pick **Guard gate**, seal the orders, cast **First Light**, then **Read ashes**. The first attack breaks at the gate on step 5 and 36 defenders survive. Next night, try the same orders before rewinding to **Hold keep**. The gate falls either way. The last stand on step 12 saves 13 with the keep reserve. [Supper and dawn](docs/verification/cold-supper.svg) shows the same empty chair after the candle burns down.

The two nights play Elin’s drills in reverse order. These are private, prepared stories. `node --experimental-strip-types scripts/check-standing-practice.mjs` compares all four Luau orders against the resolver and the same sealed rehearsal restored after the bell and dawn. The saved event list belongs to a disposable simulation. Closing the book resets the story. City orders, attendance rules and live battle saves stay separate.

For **The Lake’s Debt**, cast **Water Sight**. Tap the mill or the river to spend Elin’s one story stone. Try the bridge first, then **Ride later**, cast again and mend the wall. Both trips take 2:11 with the bridge. In the later telling the north rider reaches the stones 4.609 seconds after the water clears. Mending the wall preserves the flour and the north rider arrives in 2:11. The south rider still needs 5:11. [Compare both endings](docs/verification/lakes-debt.svg).

The route calculation now runs through the same crossing in both directions. The two repairs are alternatives inside a story. There is no player donation, stored choice or real mill upgrade. An incoming sighting, open battle or army waiting at the wall blocks practice and stories even if the warning has yet to appear.

For another route challenge, choose **The Winter Road**. Take the first letter through Ring Fort. Cast **Rain Sight** and guide the next rider by tapping a landmark or the time below it. The first ride stays at 2:11. The same stones flood on the second journey. The oak gets the letter to Pendragon Beacon with thirteen seconds left. Read the two letters together.

The nine-region atlas supplies the routes. The memory carries fixed, tested travel times with no added network request, live weather, city action or real cargo. Only the center crossing is delayed. The offline rehearsal holds a rider on the near bank for three minutes starting 25.070 seconds into the trip. All 311,001 millisecond samples were compared with a dry journey plus that wait. The map is a schematic. No real geography or enemy data is shown.

Also available in the same book are **Ring Fort** and **The Last Light**. Choosing a road in Saltmarsh still starts **The Thirteenth Chair**. Find Captain Elin at the gate for defense practice. Use **War → Practice siege** to draw freely. On foot, tap **Orders** or **Reports** for the Herald.

Run `npm run verify:kingsmarch` with Node, Lune and Rojo. The last complete pass covered 209 core tests, 178 server tests including 78 Roblox checks, 89 Luau files, 35 connection checks and all three place builds. Both map and story callbacks ran at simulated sizes with no real players. Finish the [field test](docs/verification/2026-12-25-ring-fort.md) in Studio and on a phone before accepting the planner. G-01 still needs a captioned recording and five unfamiliar players. Main and published worlds remain untouched.

At the bottom of the practice board the full 44-pixel flag target now stays on the canvas. A stationary press preserves the route. An explicit gate touch after a one-step wobble along the tower run used to leave the gate behind the wall in 33 of 240 simulated traces. The expanded sweep now matches gate entry and victor in all 420 cases at seven widths. Larger detours still count. See the [map study](docs/verification/winter-road.svg) for four projected Winter Road layouts.

Offline only, two distinct fictional contributors can rebuild the crossing. In rain, the next trip takes 131 seconds instead of 311. A trip already accepted keeps its time. The plaque shows the year and only the names still opted in. Stock and receipts stay private. This single-writer simulation has no account or economy connection.

Walking away from an open book or lesson now closes it even when the player was already moving. The existing quarter-second check uses the prompt’s own radius and current ownership. The War Table has no dependency on Merlin’s distance. Next, check the toughest small-screen layouts in Studio and run the no-coaching field test. For offline work, rehearse a clan escort request that expires while the officer is away. Check the live-code planner under a missed response and a battle warning during replay. Keep live transfer, rewards, ownership decisions, mobile sign-off and starter settings separate. Dated entries below are earlier checkpoints.

---

# Kingsmarch | Cast from the beacon towers

**December 25, 2026** · `feat/merlin-siege-codex` · Built on `abf2b08`

**Merlin → The Last Light.** Tap a tower in the scene to light it. The labeled buttons still work. A shared chart compares the trip home against the earliest raid. Wind the bell back once and the Ash riders tie the warning. Once more saves all twelve. A delayed touch from an earlier page cannot cast on the new one. All of this happens inside a memory.

**War → Practice siege.** The first changed event and the paused replay are described below. Captain Elin offers the defense exercise at the gate. **Orders** or **Reports** opens the private Herald while walking.

## Verification

Run `npm run verify:kingsmarch` with Node, Lune and Rojo. The development, demo and spike builds matched their sources. The pass covered 151 core tests, 178 server tests including 78 Roblox checks, 68 Luau syntax checks and 15 simulated planner scenarios. Local practice left SQLite rows and files unchanged. The two tap zones were checked against projected bowl locations at three viewport widths. See the [field test](docs/verification/2026-12-25-ring-fort.md) for the missing Studio, phone, recording and five-player evidence.

For a 1,024-march simulated scene, the client now builds camera-facing transforms for only the nearest two visible columns. The full-sort reference agrees across camera movement, ties, recalls, expiry and range edges. The table can still display the next six arrivals. The test measures selection and calls, not physical frame rates. Active paths are still checked each frame. Large snapshots still need a real network budget.

The offline convoy rehearsal sends one test load through Ring Fort to Pendragon Beacon. Empty endpoints and a day-late read yield the recorded delivery once. The sender and recipient can read the receipt. A spectator sees only a destination and a completed delivery. One trusted writer and an unchanged recipient are assumed. No live region transition, trade, refund, troop or inventory action is enabled.

## Continue

Prioritize remaining practice failures that can be proven locally. For the frontier, the next offline experiment is a weather forecast that affects new estimates, preserves accepted trips and always leaves a usable alternative. Keep the [opening decisions](docs/plans/2026-09-07-player-first-decisions.md) provisional. Keep G-01 open until the required play evidence exists. Earlier entries below are history and their suggested next steps may already be complete.

---

# Kingsmarch | See the turn that changed the siege

**December 25, 2026** · `feat/merlin-siege-codex` · Built on `e61222a`

Open **War → Practice siege**. Run the default assault, choose Riders, switch to tap turns, and undo the last turn. Tap GATE, then the spot directly above EAST at (72,48). Submit again. Tap **First change** to freeze the second replay where the reports differ. The blue diamond marks the earlier stop at EAST. The circle marks arrival through GATE. The Riders now enter. The fort falls with 15 losses instead of holding with 23.

The comparison uses the last two accepted practice results in this open session. Identical events get a plain explanation. A rejected reply does not replace the previous accepted plan. Reset or leaving clears the comparison. The ordinary draft and paused frame still survive visiting Merlin and Elin. Real warnings take priority.

- Drawing a six-point route all the way to KEEP no longer erases a legal turn through GATE. Brief corrections can no longer leave identical neighboring points after simplification.
- Losing focus, cancelling, tapping a flag or leaving while paused preserves the matching event number, status and visible tower range. Watching again uses the same report.
- Same-time private receipts follow insertion order. An indexed history query keeps every active order and the latest 30 completed trips by arrival. A local synthetic query with 20,000 historical and 33 active marches measured median reads of about 21.5 ms before and 0.21 ms after over 31 runs. This measures one SQL query only.

Run `npm run verify:kingsmarch`. The [field test](docs/verification/2026-12-25-ring-fort.md) includes the new steps. Still required for G-01 are Studio, real phone gestures, recording and five unfamiliar players. No new permanent powers, real orders, deployment or publishing.

Next, review the on-foot march renderer under a large active army and continue the offline frontier delivery exercise. Keep live transfers and trade disabled.

---

# Kingsmarch | Find your army after time away

**December 25, 2026** · `feat/merlin-siege-codex` · Built on `172de3e`

While walking, tap **Orders** in the upper right, or **Reports** when the timers are idle. The Herald has two pages. Reports includes the last 12 private messages. Orders includes active construction, recruitment, research and marches. Real results come from the world server. A clock at zero means **Checking**. Waiting jobs without a running timer do not appear. A disconnected player cannot read a stale ledger as live.

## How to check a return

- Start different jobs. Check the first due time against Orders. Let a timer reach zero before the next snapshot. Read Reports after reconnecting. No order may replay from opening a page.
- In a disposable war fixture, have one party return with loot, one reach a lost city with another safe holding available, and one lose its last village. Only the successful deposit names delivered goods. Without a War Table the player can still read the message. Check that the other player cannot read it.
- During a private report reconnect with an incoming warning. The banner takes priority. Change orientation, enter Merlin's book and step up to a table. The ledger should never remain over those views. Check both 320 and 390 widths and real touch.
- Use the [Ring Fort field test](docs/verification/2026-12-25-ring-fort.md) for the siege and the two magic lessons.

## What changed

Thirty newer completed journeys used to hide an active army. The server now separates that history limit from active marches. A successful deposit names its cargo in the existing notice. A failed batch used to leave the client offline on its first fresh snapshot, long enough to lose a short warning. Recovery now sends the current status with the fresh snapshot. Simulations check 51 linked identities across two batches, departure mid-request and a five-troop recall offered before expiry.

The offline reunion exercise covers one commander at a matched border. One serial ledger records up to eight attempts. The source keeps the commander until the destination attaches before the deadline. A late attachment, replay or missing reply cannot transfer a second time. No live world, account, remote instance, durable transfer, capacity or network concurrency claim follows from this exercise.

Run `npm run verify:kingsmarch` from the root. Every packaged script is checked for placement and class. Game sources are compared with their files, excluding the local secret configuration. Three deliberately damaged temporary builds also failed the check as intended. The new tests use SQLite copies, live local HTTP and simulated Roblox services. Studio, a physical phone and the five unfamiliar players are still required for G-01. Main, deployed worlds, balance proposals and starter rules are unchanged.

Next, compare two free practice runs directly at their first changed event. Keep that comparison private, throw it away between training sessions and preserve warnings. Avoid inferring which choice caused a difference if multiple inputs changed.

---

# Kingsmarch | Gate captain and the offline clock

**December 25, 2026** · `feat/merlin-siege-codex` · Built on `828c10c`

[Ring Fort field test and blank player observations](docs/verification/2026-12-25-ring-fort.md) · [Living world roadmap](docs/plans/2026-12-25-kingsmarch-living-world.md) · [Decisions still open](docs/plans/2026-09-07-player-first-decisions.md)

## Where to play

1. On the street near the gate, approach Captain Elin, the guard carrying a bent hinge. Choose **Defend Ring Fort**. Alternatively, open an owned War Table and choose **War → Train defense**.
2. Face the same attack twice. **Guard gate** falls on the first wave. **Hold keep** saves it. The first different event is at the keep. Switch to wave two. Now the gate guard wins, while a smaller guard loses the gate. The first difference moves forward to the wall. Both posts field 43 defenders. The routes do not change between the two posts within a wave.
3. Merlin stands farther up the street. Choose **Ring Fort** to command his staff on the training map, then **Defend the fort with Elin** to face the same winning attack from the inside. Choose **The Last Light** to call the riders home across the beacon hills. Road and Woods still begin **The Thirteenth Chair**.
4. For unassisted drawing use **War → Practice siege**. An incoming watch takes priority. Training cannot launch a real army or change the city's defense. Real warfare still uses the existing system.

## World and server changes

- Capturing a village dismisses a waiting wave from the new owner. A later friendly arrival turns back with all troops and zero new loot. The next rival still fights. Existing historical battles already marked open remain untouched.
- A queued building now begins when production first covers its price, even while everyone is away. Income changes, an earlier delivery, siege locks and exact ties are covered by restart tests. A failed payment and start roll back together.
- Practice obtains only the linked kingdom's version. A three-attempt comparison uses no world snapshot and changes no permanent rows.
- The offline frontier prototype follows up to eight explicit crossings with one journey-wide schedule. Its two-region example follows the atlas through Ring Fort to Pendragon Beacon. The next region is still a rehearsal, with no live teleport, infinite terrain or cross-region combat.

## Verify and continue

Run `npm run verify:kingsmarch` at the repository root. Build the manual development place with `rojo build roblox/default.project.json -o Kingsmarch-dev.rbxlx` and use the same revision for the local server. The self-driving demo takes over walking. For Studio on Windows the existing `roblox/start-dev.ps1 -Fresh -Play` launcher creates a disposable database and can stop the service on its local port. Use an isolated session.

The automated evidence covers isolated worlds, real local HTTP, persistent database copies, Luau callback simulations and geometric projections. The refreshed Studio place, physical phone, recording and five-player comprehension observations still need evidence. G-01 and the opening design contract remain open. Elin's comparison is temporary. No saved city preference, permanent starter grant or new PvP shield is active. No changes to the published game, main branch or production world.

Next, verify the delivery and return experiences on the branch. A useful safe increment is a read-only report of the player's actual overdue queue and march results using the existing private snapshot. Prioritize meaning to the returning player and do not add a second world clock. Keep the provisional opening and region spending rules isolated until the listed decisions are settled.

---

# Kingsmarch | The Last Light

**December 25, 2026** · `feat/merlin-siege-codex` · Previous checkpoint `26456a8`

Walk to Merlin and scroll his book. **The Gate That Stood** takes you to siege training. **The Last Light** lets you cast a warning across Pendragon Beacon. The scene is private. It does not change a real order or use the player's army. The street figures and place still use the ordinary avatar.

### Play the beacon

- Light Ash first. Twelve riders may arrive two seconds too late. Oak can bring seven home safely.
- Rewind one second. Ash ties the first possible raid bell. The watch cannot promise safety in a tie.
- Rewind one more second. Ash brings all twelve back with two seconds to spare. One second earlier means one more second before danger and one less second riding home.
- Try the other flame, reset the memory or return to the book. The prior Saltmarsh page survives. An actual warning closes the memory.

The lantern choices come from the world service using the live recall duration and five-second arrival window on a fixed historical march. The Luau test compares the recommended party to the actual War Table relief selector. The private scene uses at most 87 parts, with camera projection and reset tests at three panel widths. Unfamiliar players, Studio and real touch are still needed for G-01.

### Run one cycle

Run `npm run verify:kingsmarch` with Node, TypeScript, Lune and Rojo on the path. It builds three places in a temporary directory, inspects the two game places for required modules, runs type and architecture checks, core, server, Luau, Roblox checks, the SQLite persistence probe and atlas verification. It never starts live hosting. For a playable file, build the development place separately as described below.

### Rehearsals and economy

The opening-v1 experiments in `founding-rehearsal.ts` and `opening-rehearsal.ts` are offline and deliberately absent from the runtime barrel. Their proposed guard, starter crate, shield marker, placement and 32-human budget remain choices to review. Existing holdings stay intact. A region can run out of usable land before it runs out of slots. No automatic expansion, persistent gift or change to live admission. The rehearsal models serialized joins, not database contention.

Ten-second, minute and offline polling now agree through a Timber upgrade. Old save fractions are rounded down by less than one resource tick when necessary. The development choice for returned loot is to keep the quantity already awarded, pause passive production at or above capacity, and resume once spent below the cap. Unrelated production must never delete delivered loot. No new schema in this increment.

Next useful work includes reversible training comparisons of a gate guard versus a keep reserve with identical routes, without setting a real city's defense. Keep G-01 and G-02 open. No external deployment, release or public player data.

---

# Kingsmarch | The Gate That Stood

**December 25, 2026** · `feat/merlin-siege-codex` · Built on integrated checkpoint `8a78ad2`

### Play as Merlin

Walk to Merlin at the keep. Open his book and choose **Play as Merlin**. Alternatively, walk to an owned War Table and choose **War → Play as Merlin**. You control Merlin's magic on the private practice board. The character in the shared world stays at the keep. His portrait uses the local scholar's actual model and a short staff flare.

1. Cast **Second Sight**. The world service plays the original siege. A tower can fall while the stone below still stands. The default fort holds and 23 of the supplied practice soldiers are lost.
2. Touch WEST, GATE or EAST on the wall or use the named buttons. **Waylight** bends only the Riders' path after EAST. Previewing costs nothing. Cast to ask the service to resolve that exact version. Staying at EAST repeats the first plan. WEST still misses the door. GATE sends riders through and takes the fort with 15 losses.
3. **Turn back time** revisits the original response locally, even while a new response is pending. No clock, army, reward or server order changes. Start over to ask for a fresh first vision. Back to War restores the ordinary planner draft.
4. Try the same plan without the spell. In Practice siege select Riders → Switch to tap turns → Clear route. Tap EAST, GATE and then (72,48) above EAST. The keep is joined automatically. The contract test proves that these taps and the spell produce the very same order and outcome. Freehand needs only a legal gate crossing, not the exact coordinate. Watch the ordered reasons or pause and step through them. A highlighted ring marks the current event.
5. Test interruption. Swipe away from the selected flag to scroll. Leave mid-drag and return. Try a pending spell just as a true watch warning arrives. A warning interrupts the memory even when the table has hidden the banner. An interrupted draw restores the last complete route. Neither mode has an attack launch or city reward.

The ordinary planner's roster, geometry and actual requests are checked against game-core. `server/test/merlin-trial.test.ts` passes the real Luau button output to the TypeScript resolver and the responses back to the same UI harness at 320 and 390 widths. The separate command bridge gate covers real loopback HTTP. The tests exercise code and simulated inputs. No Studio render, actual phone input, tester study, or new gameplay recording yet. G-01 remains open.

### Offline recovery

The world now consumes due work in stored timestamp order. Paid jobs precede arrivals and then battle deadlines at a tie. A scout return, the unattended fight and a commander's expired grace period can all finish before the first reconnect. Battle seeds use the scheduled opening. `server/test/road-offline-recovery.test.ts` forks closed, temporary SQLite saves and compares multiple first readers, late wakeups, simultaneous attacks, reinforcements one millisecond either side and attended disconnects. Generated row IDs and bookkeeping versions need not match between independent database forks. No production throughput or hosting claim.

### Where to continue

Use fresh disposable worlds. Re-run the full checks and build the current development place. Keep the G-01 phone and comprehension protocol in the decision register open. Continue with further stateless memories and offline rehearsals while those human checks and the opening policy review are outstanding. Do not let the rehearsal create real grants, remove protection, change conquest, open public access, or publish a place.

---

# Kingsmarch | Ring Fort integration

**December 25, 2026** · Development branch `feat/merlin-siege-codex` · Saltmarsh `d7990e1` and practice `add2cd2`

War Table → War → Practice siege opens the supplied training squads in an owned village. Scout reports, warnings, route choice and two-tap live orders remain separate. Opening practice cancels a pending attack review. Merlin and the Thirteenth Chair remain in the street. The September planning records describe the earlier practice branch. Use this handback for current branch behavior.

- Gate entry uses the last point before crossing into the courtyard. A squad can follow the wall from a tower to the open gate. Towers only affect fire. Reaching a gate or tower from behind the wall does not qualify. Luau and the external resolver check matching geometry.
- Try the supplied plan. Then change only Riders by drawing from R to EAST, along the wall to GATE, then toward the keep. Reset and repeat the first plan. See the controlled examples in the core practice tests.
- The two experimental branches both used migration number 13. Migration tests cover the original, road-only and horse-only histories on disposable databases. Preserve existing saves. The hosting runbook remains at the Saltmarsh revision. Follow the versioned integration tests here for local migration behavior.
- Run `npm run check:types`, `npm run test:core`, `npm run test:server`, `npm run test:luau`, `npm run check:practice-persistence` and `npm run check:atlas`. Build the development place using `rojo build roblox/default.project.json -o Kingsmarch-dev.rbxlx`. Use the matching local world as described below.
- G-01 remains open for the matching Studio build, actual touch, capture and five unfamiliar players. The proposed opening, persistent founding grant and shield are still design work. No external alpha, changes to production data, paid service or release. Earlier evidence in this file applies to the named revision only.

---

# Kingsmarch | Merlin and the Thirteenth Chair

**December 25, 2026** · Development branch `feat/road-to-saltmarsh-codex` · Previous checkpoint `61edaee`

[Living world roadmap](docs/plans/2026-12-25-kingsmarch-living-world.md) · [Atlas](docs/plans/arthurs-marches.svg) · [World design and edge cases](docs/plans/kingsmarch-world-contract.md) · [Playtest](docs/plans/kingsmarch-merlin-playtest.md)

## What changed

- The same private settlement that receives the War Table now receives a 32-part Merlin. One light, no character controller and no independent server loop. From the gate walk up the street toward the keep. He stands seven studs to your right at local Z 70. Stop near him and use E, gamepad X or the on-screen prompt.
- Try the **woods** on the first night to miss the ferry. Switch to the **road** to catch it. On the second night try the **road** first, then the **woods**. Compare travel time with time in sight. There is no clock on reading and no reward or cost. A real warning takes priority. Reopening starts the memory over.
- The memory is a fixed escort of twelve Berserkers on the original Saltmarsh route. The world service projects the same exercise for everyone using the actual schedule function. The ferry and chain are fictional practice conditions only. No schema changes in this increment. No model service, assets uploaded, third-party characters or external calls from the book.
- On the left verge coming from the first keep, just before the stone bridge, approach the oak chair. Read the oar for the ferryman's version. This static public object needs no Merlin completion. A different map can lack the bridge.
- On real attack review, Merlin points out a different name in the scout report, an empty home guard or the extra time through woods. Reports without a usable timestamp show an unknown time. Updated review fields cover the ruler, most recent report, estimated duration and remaining guard. Normal launches still go through the external world server.
- Unconfirmed orders no longer claim that nothing was spent. The adapter recognizes matching, correctly shaped receipts. Check orders on a fresh snapshot before repeating. There is no cross-session pending-order recovery yet.
- The versioned frontier generator and illustrated map are offline prototypes. They have no influence on admission, live Emberfall, combat, teleport or storage. Regenerate the atlas with `node --experimental-strip-types scripts/draw-frontier.mjs`.

## Run and verify

Use the normal local place and disposable seeded world described in **Play the branch** below. Keep the same revision on both sides. A world server from before this revision will not supply the exercise timings. Avoid the self-driving demo for hands-on tests. The Saltmarsh development world does not include the planned beginner shield. Keep real attack tests confined to consenting test identities and throwaway data.

Run `npm run check:merlin`, `npm run check:marches`, `npm run check:atlas` and `lune run roblox/scripts/order-feedback-check.luau` from the root. The full checks below used Node 24.24.0, Lune 0.10.5 and Rojo 7.8.1 on Linux, with test-only HTTP services on loopback.

| Check | Local evidence |
|---|---|
| Shared TypeScript and server | Type check passed. 103 core and 121 server tests passed with zero skips, including the 62 Roblox adapter tests |
| Luau | 47 files compile, 81 rule checks and seven spike checks. March, chair, Merlin, UI and receipt drills also passed |
| Places and architecture | Default, demo and spike Rojo builds. Architecture checks A through D |
| Frontier | 968 directed border comparisons across two seeds, frozen samples, negative coordinates, limits and reverse visits. Nine-region map matches the generator |
| Visual review | Offline reconstruction from real level-14 settlement parts to inspect stance, robe, staff and book grip. Approximate materials, lighting and camera. No Studio rendering or device measurements |

The original roadmap and practice fort on `feat/practice-siege-codex` remain separate. First test whether someone unfamiliar can find Merlin, explain both nights and react to a real warning without help. Then reconcile the fixed-fort gate lesson and complete real phone evidence before the starter-city and protection work. No live changes, new permissions, publication or merge. To back out this increment on a development copy, run both sides from `61edaee`. The existing Saltmarsh migration remains in place.

---

# Kingsmarch | The road to Saltmarsh

Work on `feat/road-to-saltmarsh-codex` started from `main` at `9b478db`. This is the first playable change toward a persistent, expanding multiplayer world. The earlier Phase A handback follows for reference.

## Play the branch

Use the existing Studio setup in [roblox/README.md](roblox/README.md). Run the world server and the place from the same checkout. Keep the local SecretConfig out of Git and make sure it points to the local development server. No live server configuration or allowlist changes are required.

From a configured Windows checkout with port 4178 free, launch a fresh, disposable seeded world with manual controls.

```powershell
.\roblox\start-dev.ps1 -Fresh -Play
```

The launcher creates another database, and can stop an existing local world server on that port. Leave any ongoing session to finish before using it. Press F5 in Studio.

1. At the first starting keep, use the war table. Select Saltmarsh Freehold at (18, 44) on the map or inspect it in War. Send a spy. Once the report arrives, inspect the age and observed garrison.
2. Cycle All to Half. Compare the road and woods times. Select Road, press Review and then Send now. With the fresh drill's 120 Berserkers this sends 60 fighters and leaves 60. Spies stay home. Counts stay home unless you explicitly enable conquest.
3. Watch the route arrow on the map or step out through the south gate to see the standard and marching formation. The first keep at (19, 33) has a physical road to Saltmarsh. The causeway and lookout mark one quarter of the outbound road. On a repeat run try the woods, or recall an army before it reaches the walls and watch it retrace its path.
4. To test warnings, target a second player's keep after scouting it. The neutral Freehold has no human defender. In two independent sessions on the same test world, the defender sees a direction and five-second arrival window. If a force sent out from that keep can still get home before the earliest estimate, the warning offers a two-tap recall. A third kingdom should see no private order.
5. Disconnect before contact, leave the world service running, then return after the resolution deadline. Compare both reports and confirm survivors and loot return once. Use the automated HTTP drill below for a repeatable version that also restarts the service.

## Behavior and decisions

- The world server owns all deadlines, sightings, casualties and transfers. Attackers can now send all, half or a quarter of each fighter type, rounded down per type. Counts are controlled separately. A changed force requires a fresh review. The Roblox server rebuilds the force from its snapshot and checks the order again on a version conflict.
- Initial balance settings preserve the original road duration. Woods take 35% longer, rounded up to whole seconds. The watch spots road travelers at 25% elapsed and woodland travelers at 70%, with at least 12 seconds of warning on normal woodland trips. A state pull takes place every 10 seconds plus network time, so a short warning can be missed. These are playtest values. Detection is based on progress along a route, independent of visual line of sight.
- The map displays up to six of the owner's next arrivals. On foot, up to two nearby columns each show up to 12 representative soldiers. Remote armies remain timed records. Only the owner sees the formation. The warning never exposes army size, source village, route, private plan or an exact timestamp.
- The public Saltmarsh landmark is specific to the current Emberfall layout. The shallow marsh is scenery over the existing walkable floor. The lookout is decorative. Other journeys use visual paths around settlements and may intersect scattered trees. The route selection works across the region, while the constructed road is limited to the first approach.
- SQLite migration 0013 adds route, sighting time and recall progress to local_marches. Older marches keep their existing deadlines and have no fabricated route. Test on a copy of any important save. No active world was migrated by this work.

## Implementation and verification

Shared rules are in game-core contracts and warfare. The store persists the route and projects observations for the current owner. The command protocol documents the wire format. Buildings and CommandService handle selection and validation. MarchBriefing, MarchPath, MarchColumns, MarchMap and the existing client implement the new views. SettlementBuilder adds SaltmarshRoad once during wilderness construction.

Run `npm run check:types`, `npm run test:core`, `npm run test:server` and `npm run test:luau` with Lune on PATH. Run the focused drills with `node --experimental-strip-types --test server/test/road-to-saltmarsh.test.ts` and `npm run check:marches`.

- Local results include 95 core tests and 120 server tests, zero skips. The 61 Roblox adapter tests are a subset of the server total. Type checks, all four architecture checks, Luau compilation, 81 rules, seven spike checks and the focused march drills passed. Rojo built the default, demo and spike places.
- The paired HTTP test uses real scouting, the normal clocks and a ten-second polling cadence with injected time. Twenty of 24 defenders are away. The road warning lets all 24 defend and win. The woods delay the warning until only four can defend and the raid wins. Other tests cover private state, early recall, migration, offline settlement, duplicate commands and conservation of troops and loot.
- Luau tests exercise the actual rendering logic and callbacks with simulated Roblox services, including route clearance, review expiry, invalidated orders, and 2,703 road samples. No Studio visual inspection, physical phone profile or hosted two-instance session has been completed. Do those before release. No deployment or published place changes.

## Next milestone

Check whether players notice the warning in time on real phones. Measure first sighting to visible alert and the time remaining at confirmation. Then extend region identity, neighboring terrain and transfer recovery to a second region before scaling population. This branch does not yet add an endless frontier, new settlement slots, alliances, caravans or a trade market.

---

# HANDBACK — Phase A: "fully functioning"

Branch: `feat/fully-functional-phase-a` (from `main` @ `c9e1e5c`).
Written 2026-08-29, evening session, on Adam's word ("Ok let's get it
fully functioning so we can see what it can do"). Plan:
`docs/superpowers/plans/2026-08-29-fully-functional-phase-a.md`. Executes
the critical path of `docs/audits/kingsage-functionality-audit.md`
(same session). Supersedes the slice-4 handback that stood here — that
one's claim "never committed to main" had gone stale anyway (slice 4 is
`main~1`); its content lives on in git history.

## Built (every item test-first; gate counts below)

- **Empty/malformed commandIds die at the door** (audit 8.5): both command
  routes require a 1–128 char string id and a typed command object (400),
  the store guards the same as defence-in-depth, and a non-string chat
  body refuses instead of crashing. Before: an integration that forgot
  commandId had every later command silently "accepted" as a replay of
  its first.
- **Retreat exposure is the battle's own clock** (8.4): `atMs` is derived
  server-side from `opened_at`; the client field is ignored and no longer
  sent. `atMs=0` no longer buys 88% survivors.
- **Fog covers realm power and herds** (8.3): snapshots zero
  `realmOfPower(+Max)` / `horses(+Max)` for foreign villages; the scout
  report now carries `observedRealmOfPower` (+ derived max) — migration
  **0011**, conditional per the 0008–0010 pattern.
- **The event stream is fogged per reader** (8.2): one
  `filterEventForKingdom` drops private events (marches, scout reports,
  queue orders, battles you're not in) for other readers and fogs the
  village inside public ones, failing closed on unknown event types.
  Replay route and live SSE both go through it.
- **Sequential sieges** (8.1, the P0): at most one open battle per
  village. Attended open against a held field → `SIEGE_IN_PROGRESS`; a
  deadline firing during someone's open battle waits a 30s beat and
  retries. Three-scenario test proves loot conservation and
  survivors-not-copies. Before: two attackers each fought the FULL
  garrison and looted the same stock twice.
- **Rate limits** (12.4): token bucket, injectable clock.
  register+login 5/min/address (429), roblox commands 30/min/player
  (refused in the `command.rejected` shape the client already renders).
  The state heartbeat is deliberately never limited.
- **`march.cancel`**: an OUTBOUND march you own turns for home from where
  it stands; the walk back costs what the walk out cost. Arrived =
  `MARCH_COMMITTED`; rivals = `FORBIDDEN`; replays return the stored
  result.
- **Open seats** (11.4 / Grok handback deviation): migration **0012**
  widens `seat_kind` with `'open'` (table rebuild per 0007; backfill by
  the seed's naming rule, proven against a fabricated pre-0012 DB).
  findOpenSeat hands out the two fresh seats first, then named kingdoms
  (capacity still 6); **the AI tick never develops an open seat**.
- **The AI is ON in the dev loop**: `start-dev.ps1` sets
  `KINGSAGE_AI_TICK_MS=45000`. Live drill (scratch world, 2s tick, zero
  player action): all four named kingdoms queued farm upgrades + 12
  Squires within seconds; the open seat got nothing.
- **The snapshot carries a `troopCatalog`** (server-built: costs,
  population, prerequisites, research levels + next step) so the client
  renders numbers from server truth — no Luau mirror of economy.ts.
- **Roblox client wiring**: full 11-troop recruitment picker with costs,
  prerequisites and an x1/x5/x25 batch cycle (Counts stay
  one-at-a-time); **Smithy research section** (the server path existed
  with NO interface); **Recall** on outbound marches (two-tap armed);
  **THE HERALD** — the realm's notifications finally render (they were
  written to the DB and shown to nobody).
- **Hosting is config** (11.1): `KINGSAGE_BIND` (default loopback);
  SecretConfig gains optional `BASE_URL`; a missing secret warns loudly
  once a minute instead of silently hanging every player (8.6).
- **Docs truth pass**: AI-TEAM-BRIEFING's dead "80/81 known fail"
  instruction replaced with the real bar; README now says the Roblox game
  is the product; `docs/ops/vps-runbook.md` written (Adam's 15-minute
  part listed first; everything else is SSH-runnable).

## Gates (all green, run on this branch)

- `npm run check:types` — clean.
- `npm run test:server` — **114/114** (baseline was 97; +17 new).
- `npm run test:core` — 92/92.
- `npm run test:luau` — syntax + **72 rules** (63 + 9 new, the recruit
  clamp rule mutation-checked live) + 7 spike sims.

## Not built / honest limits

- **No live Studio look at the new village-tab and war-tab UI yet.** The
  Luau compiles and 9 rules pin the wiring, but no human (or demo run)
  has seen the recruit picker, research rows, Recall or Herald rendered.
  That is the next Studio session's first job.
- Phase B (the VPS itself) needs Adam's account + card; runbook is ready.
- Retention/pruning of events/inbox/notifications still unbounded (audit
  P2) — deliberately out of Phase A scope.
- Trebuchets and night bonus remain wired-to-nothing stubs; alliances /
  market / trade remain missing — Phase C+ scope, listed in the audit's
  §14 build order. Adam's nine §16 decisions still stand open.
- The rate-limit defaults (5/min auth, 30/min commands) are judgment
  calls, tunable via injection; nobody has played against them yet.
- `contracts.test.ts:21` still pins the fixture's nominal two-human
  seats (the store overwrites them to 'open' now) — left alone: it tests
  the fixture, and the new freeholds tests pin the world.

## How to run

- Dev loop: `roblox/start-dev.ps1 -Fresh` — now boots a LIVING world
  (AI on). Everything else unchanged.
- Full gates: `npm run check:types && npm run test:server && npm run
  test:core && npm run test:luau`.
- Hosting: `docs/ops/vps-runbook.md`.
