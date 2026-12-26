# Kingsmarch | Three screens at Saltmarsh

**Private development exercise** · December 25, 2026 · `feat/merlin-siege-codex`

[Production plan](2026-12-25-the-watch-at-saltmarsh.md) · [Practice playtest](kingsmarch-merlin-playtest.md) · [Gate register](2026-09-07-player-first-decisions.md)

## Checkpoint after `0733c4d`

**Kestrel Run.** Enter the keep and head to the left side of the War Table. Toma keeps a kestrel on his glove. Move the bird on the practice map to give the Vanguard time to cross the field without taking fire. A clean approach lets you sew your actual turn into a green wall hanging. It is a local illustration for this visit. It spends and grants nothing.

* Run `node --experimental-strip-types --test server/test/merlin-trial.test.ts`. The actual planner, resolver and Roblox bridge exercise all 315 snapped bends. Eight are explicitly clear, 22 have zero losses without confirmed clearance, and three take fire from both towers. A reply for the wrong turn cannot certify success. Try both simulated orientations, the previous tap after resize, losing ownership and an incoming warning.
* Run `lune run roblox/scripts/toma-site-check.luau` and `lune run roblox/scripts/toma-sculpt-check.luau`. The original site intersected the rim. Measure the new stance, sightline and paths across levels 0–30. Check taking and withdrawing the prompt behind the hall and table controls, a turn toward the visitor, the bird settling in an alarm, no motion on the still setting, ten approaches and teardown. A missing cloth or figure must leave the War tab usable.
* Run `lune run roblox/scripts/war-table-check.luau` and `lune run roblox/scripts/order-feedback-check.luau`. A scout arriving while **Take field** waited could cause a second stale post followed by a cached instruction to scout again. The viewed report now binds both controls. A new report, even with the same village version, needs a fresh review. A confirmed stale refusal can retire. An accepted or uncertain order retains duplicate protection.
* Offline proof only, December 25, Codex with local synthetic fixtures. No Studio capture, phone, human timing or playtest is implied. The gate and hall observers still need the [uncoached walk before the guided repeat](saltmarsh/HANDBACK.md). No decision about saved progression, player protection or live combat has changed.

## Checkpoint after `8043b88`

**Arthur’s Bolt.** Finish the two Merlin rides at Ring Fort. Ask Arthur to lay his iron on the map. Revisit the two reports to find the first different event and put the bolt where the Riders entered. In this pair both gates opened and both east towers fell. The Riders’ turn changes step 9. The first ride lost 23 at a held fort. Waylight lost 15 taking it. The iron stays inside the story. No inventory, payment, permanent progress, third submission or city action. An incomplete or unrelated pair cannot supply this scene.

* Run `node --experimental-strip-types --test server/test/merlin-trial.test.ts`. This sends actual game-core reports to the Luau planner and the table callbacks, including wrong answers, a missing or broken figure, resize, interruption, replay, stale taps, altered reports, a shifted event index and restoration of the free draft. The fixed-height Echo test previously measured a jump of 83 pixels when the comparison disappeared. The timeline now precedes the changing art, caption and choices.
* Run `lune run roblox/scripts/arthur-vision-check.luau`. The three poses start from the previous movement's end. The hand withdraws the bolt sideways through the keeper before offering it. Four widths, 408 sampled poses, 115 parts per figure, a hidden page, reduced motion and a mid-motion rebuild. A finished movement stays finished during table refresh.
* Run `lune run roblox/scripts/practice-bridge-check.luau`. A contradictory Riders entry used to pass because it added no loss. An early entry could then reverse the lesson. Reject conflicting wall decisions, impossible loss attribution, entry through a held gate and late replies from an abandoned session. The TypeScript test also round-trips 375 combinations of default targets and defense through the real resolver and simulated Roblox bridge. The bridge checks the report's consistency. It never calculates who wins.
* These are offline results. Follow the [guided repeat](saltmarsh/HANDBACK.md) only after recording the uncoached visit. The capstone cannot certify that a new player understood the map. G-01 remains open.

## Checkpoint after `8311d28`

**Afterlight.** Merlin has called a patrol home. The lamp goes dark before anyone answers. The player has to advise Arthur in two possible futures. A party can be on its way home without a single rider standing at the gate. The scorched rail inside the settlement is a trace of the story, with the same two hooks in every outcome. There is no new order, inventory, reward, saved decision or change to the opening.

* Run `lune run roblox/scripts/afterlight-check.luau` for the two timelines, varied counts, fraction of a second margins and faulty clocks. The figures come from Last Light. At the second reading the raid could arrive in 13 seconds. If Ash turned, the twelve are 11 seconds from home. If both parties are riding out, Ash now needs 15 seconds. Oak can bring seven home in 11.
* Run `lune run roblox/scripts/merlin-story-check.luau` for the actual buttons, old choices, danger and distance interruptions, absent artwork and short landscape. On a simulated 568 × 320 viewport both tower labels previously fell outside the scroll window. Check the verdict first and both labelled towers after scrolling. Run `lune run roblox/scripts/afterlight-vision-check.luau` for 666 sampled poses projected at both 136 and 105 pixels high, still mode and cleanup. The final landscape scroll previously cropped both hooks. Check them with the hooves in one view. Run `lune run roblox/scripts/captain-elin-check.luau` for hook clearance, ownership and the unchanged wall budget. See the [native follow-up](saltmarsh/HANDBACK.md).
* Run `lune run roblox/scripts/order-feedback-check.luau` and `node --experimental-strip-types --test server/test/studio-drill.test.ts`. When recall succeeded and every response was lost, a subsequent conflict told the player to review the same recall. A stale tap could even suggest the column was at the walls. Only a matching receipt now confirms acceptance. Current owner observations can instead show a returning column or a completed journey. Neither requires issuing another command.
* The new local drill drops three responses after the command reaches the in-memory world. Its world clock stays at 24.999 seconds while the simulated transport times out. A second deliberate press meets a version conflict. The stale recall clears. The garrison has 0, 24 and 24 of the dispatched fighters at one millisecond before, exactly at and one millisecond after 49.998 seconds. Neither other seat receives an attack or private route. This checks ordering and a single return, not real network latency. Do not interrupt live connectivity to reproduce the test.

**One tap at the field.** In the steady drill, order one is already confirmed. The second order reaches the server, then its three responses are withheld. A second press from the stale panel used to send a fifth request carrying sequence three. It consumed a third slot. Now the refusal refreshes the count and stops at four requests. Both participants see two accepted orders, the witness sees no battle. No private coordinates or squad appear in the common view.

* Run `lune run roblox/scripts/field-order-check.luau` and `lune run roblox/scripts/order-feedback-check.luau`. A changed count mid-gesture cancels a ground tap. A new ground order, rally or retreat is bound to the reviewed count. The server chooses its own sequence. Changed counts, disconnection, repeat taps, dishonest hints and a previously paid rally are separate cases. A reviewed retreat is immediately usable after a stale refusal by the same commander.
* The local server drill also exits after three withheld scout replies. New Lune processes see the owner's private outbound march at 5.1 seconds and the linked report after return. No envelope or command ID is passed to them. Only the original three transport attempts hit the command endpoint. This covers fresh state reconstruction. Durable lookup of a particular unresolved intent across devices remains open.

## Checkpoint after `cb170a3`

**From the book to the gate.** A replacement camera left the open page bound to the previous viewport. In the 320-pixel portrait reproduction, the left edge of Close was already at x=438. In the other direction, both choices began below the 320-pixel screen. The panel now keeps the current leaf and tracks the new camera, including a gap with no camera. The old resize subscription retires on replacement and on exit.

* Run `lune run roblox/scripts/merlin-story-check.luau` for replacements, rotated screens, a one-tap close and the return to Elin. Run `lune run roblox/scripts/merlin-effigy-check.luau` and `lune run roblox/scripts/beacon-scene-check.luau` for reduced motion. Recheck the next cast with the preference off. The portrait and lit flames carry the same information in either mode.
* Run `node --experimental-strip-types --test server/test/merlin-trial.test.ts` for both scout calls, a wrong post, an old control, one return and the preserved free-practice draft. **Return to Elin** only appears after successfully answering both scouts in a lesson started with the captain. **Back to War** still works. No new order, account field, item, timer in the campaign or remote.
* Run `lune run roblox/scripts/elin-acting-check.luau` for the physical greeting. The owner-side actor has 1.5 seconds to accept the cue on the original enabled prompt. The look, lift and nod use the existing batch. The normal pose and story remain available without optional motion. A warning always wins.
* These are simulated controls, camera events and poses with the actual game modules. Record the [native repeat](saltmarsh/HANDBACK.md) separately. Phone reach, recognition of the gesture and the five unfamiliar players remain open.

## Checkpoint after `a7b739e`

**Lost scout reply.** A stale second tap could spend the last spy. In an isolated two-spy world, the first launch committed, all three answers were withheld, and a tap after the two-second receipt window hit a version conflict. The old correction generated a fresh launch. Five HTTP posts produced two departures. With the correction guard the fourth post receives the conflict, the player sees the changed roster and the server refuses to dispatch a second party. The first scout is on the road, one remains at home, and the other seat's private march list is empty.

* Run `node --experimental-strip-types --test --test-name-pattern="lost scout" server/test/studio-drill.test.ts` from the project root. The regression drives the War buttons, actual command bridge, loopback HTTP and in-memory SQLite. Buttons, players, post-commit loss and the retry clock are simulated. The regular Studio exercise still starts with one spy.
* Repeat `lune run roblox/scripts/war-table-check.luau`, `lune run roblox/scripts/order-feedback-check.luau` and `lune run roblox/scripts/connection-check.luau`. Check a stale second seat, roster replenishment, return, unrelated corrections and a new order after review. The Roblox server uses its own snapshots across the correction even when older clients omit their view. A client observation can only stop a launch. The world gets no roster observation or list of prior trips.
* The comparison covers active marches and the 30 most recent completed private marches, keyed by home, destination, kind and owner. A diverted return on a different road may require another look. The guard cannot reconstruct an order that aged out of this history. There is no new durable intent ledger. The world service still owns the order, timing and receipt.
* Native follow-up is in the [Studio handback](saltmarsh/HANDBACK.md). Inspect the route text with the phone viewport, and verify a scout away from home produces a return hint on a second tap. Studio transport, real devices and human comprehension remain open.

## Checkpoint after `02f361d`

Use the [current handback](saltmarsh/HANDBACK.md) first. Keep both games private and reserve Studio once. This pass targets Elin's gate court, the first lesson a defender takes away, and the trip home.

* **Elin at the gate.** The owner sees the captain offer the hinge. A warning for this settlement takes precedence and raises her shield. A second approach, a pause, a different owner or a missing costume must leave the chest prompt usable. Six optional Studio meshes fit within the original 26 visible-part slots. The default figure still acts when the fitting fails. Reduced motion retains the still captain.
* **Night watch.** Compare both posts in both waves. The first changed event is at the keep in one fight and the gate in the other. Elin offers two scout calls. Read the advancing force, place the guards and see the original resolved account. Try a mistake, a second call and a return to free practice. The outcome comes from the selected report. The lesson grants no ownership, preferences, inventory or rewards. Missing, mismatched and inconclusive reports cannot authorize the watch.
* **Regressions to repeat.** During Elin's defeat the old account congratulated the attacker. The defender now gets the observation and explicit attacking losses. A retained scroll offset could hide the next scout's verdict. The call now returns to the top. Recall confirmation could stay armed on screen after expiry, an old relief recommendation could miss the deadline and a recalled force could claim it had reached the target. Check all three during a long poll interval.
* **Reproduction.** From this revision with Node 24, Lune and Rojo on PATH use `node --test scripts/studio-turn.test.cjs`, `node --experimental-strip-types --test server/test/merlin-trial.test.ts`, `lune run roblox/scripts/war-table-check.luau`, `lune run roblox/scripts/elin-acting-check.luau` and `lune run roblox/scripts/elin-gallery-check.luau`. The full command is `npm run verify:kingsmarch`. The turn test uses two processes and a disposable parent directory. It never opens an editor.
* **Still open.** The actor and fittings run against a test double. The role checks use the actual practice resolver and simulated buttons. Neither gives native playback, five-player comprehension, physical touch evidence or release clearance. No live combat behavior or deployment setting changes here.

## Checkpoint after `17396ed`

Use the [current handback](saltmarsh/HANDBACK.md) first. Keep hands off any Studio session that belongs to a different game. This pass adds a private market memory, a Studio-only baker costume, movement tuning, warning recovery and a practice replay repair. All contact and interaction results below are offline Lune simulations. No native engine, device or human result is implied.

1. On a simulated seat with a built market, approach the brass bell on the end of the stalls near settlement offset (−32, +122). Cast **Far Sight** and choose the cart. Ring the bell, inspect the stores and leave. Look for one loaf on the lower shelf. The upper bundle is wrapped in linen. Approach again, wait for the bridge and ring the bell. Look for two loaves. The cart that left at 0:00 arrived at 5:11. The cart that waited until 2:00 arrived at 4:11, before the 4:40 bell. Reopening the same rack remembers the last bell until the local detail is replaced. Nothing is saved, spent or sent. The separate book version at Merlin still works without a market. Before changing buildings, walk to the ferry and read the oar. Rhys recalls the ford or the gift of bread depending on the outcome. No outcome is written to the public oar. A second player who has not visited their own rack sees the original inscription.
2. Try the map and footer separately. Tap the words Cart, Bridge, Ring and Stores at their centers. An earlier layout put three of the captions 21 pixels above the tap region. The corrected labels share their object’s target at 320 and 568 pixels in the layout simulation. Check that labels leave food and cart visible. Try sound off and reduced motion. Interrupt with a warning, walk beyond six studs and test a discarded button. The book should close. The market upgrade prompt must stay separate. Record where the controls first appear in Studio. The minimum measured separation of the two activation volumes at rest is only 0.313 studs. Check a single swing, a stationary clapper in reduced motion and a steady invitation when the reader stands exactly six studs away. The pose simulation measured a 0.1033 stud peak lip displacement. Test whether the panel obscures it on a phone.
3. At the gate, watch the baker carry the tray, offer it and take shelter. Record which model loaded and the first missed contact. Compare with and without Shoulder view. Check the space ahead moving left on a portrait screen and whether the brief landing movement is comfortable. The measured 19.4 extra pixels at 320 × 568 come from a projection. The seven optional pieces replace existing poses within a single 56-piece batch.
4. In **Practice siege**, select tap turns and try the plan. Start a swipe while the replay is moving. Release after the final event. The verdict should appear immediately and the plan should be unchanged. Repeat with a paused replay and a real drill warning. In War, scroll below the first screen before the next sighting. **↑ Watch** returns to the reports on demand. The older force at the walls must yield to the incoming countdown unless a timely recall takes priority. Separate hidden arrivals should be announced once per target and arrival window.

5. At the ferry look across the stern at dawn, then at noon and in reduced motion. Check for low wisps under the rail that never mask the oar, deck, warning or troops. This is a local art trial using three moving crests and the same 15 Hz batch. It stays off on viewports whose short side is below 400 pixels. A faint software projection cannot establish the native beam edges, cost or appearance. Check `saltmarsh-mist-check.luau` for the test envelope.

Reproduce from repository root with `npm run verify:kingsmarch`. For focused runs use `lune run roblox/scripts/<name>.luau` with baker-bell-check, baker-ring-check, studio-watch-check, merlin-story-check, baker-sculpt-check, baker-gallery-check, shoulder-view-check, walk-view-check, war-table-check and practice-wiring-check. The level 0–20 geometry sweep caught a crate and a counter cutting into the rack. Their revised placement leaves a clear aisle. The 51-piece market stays within the existing 120-piece limit. Keep native visibility, engine cost, comfort, device input and G-01 open.

## Checkpoint after `8485f77`

[Native Studio handback](saltmarsh/HANDBACK.md) · [Baseline audit and art direction](2026-12-25-saltmarsh-art-direction.md)

* Follow the cart tracks toward the market, then approach Merlin from both sides of the lane. At an assumed 16 studs/s the center invitation covered 0.70 seconds. The revised **Learn magic** radius gives 1.13 seconds in the center and 0.89 two studs to the left in the geometry test. The old left approach missed him. The warning, open field and waiting army should suppress the three story invitations while leaving city actions available. Try a retired prompt after an owner change.
* In Studio look at the grip, light, cuff, leaves, hood and beard from the side. Compare the reading lean with the interrupted pose. The high-detail version is local, optional and may fall back if resources or APIs are unavailable. Opening Ring Fort must still show the original independent portrait. Toggle reduced motion and walk out of range. Do not change permissions. The development and demo places now select Realistic lighting with distance favored as graphics quality decreases. Check the street at both extremes.
* With the synthetic seats, retire a Scout button, change the target ruler and reconnect. No retired press should commit a scout. The report can arrive while a spy is still travelling. Watch the age advance without closing a review. If the home falls, check the approach to its gate, then wait for authority to name the destination. Both field participants should read the accepted order count. Watch the leading standard dip once on receipt. It should stay still on rejoin and in reduced motion. Squad placement remains local.
* Run `lune run roblox/scripts/wayfarer-sculpt-check.luau`, `merlin-gallery-check.luau` and `court-yard-check.luau` from the same scripts directory using the repository root as the working directory. The actor test uses 6,205 vertices, 12,018 triangles, 98 closed shells and 69 poses. A control using the old reading pivot left just 11 of 453 forward beard points clear. Tapering the lining cleared six sampled near-closed overlaps. The optional conversion matched 55 paired poses, retained 15 direct parts and peaked at 27 with the book. Two courtyard sizes retained 80 pieces with at least 2.68 studs of measured clearance through 288 resident frames. The command-bar sampler has synthetic tests only. Use the handback for native takes.

## Checkpoint after `16cf494`

**Merlin's chair and the first ride.** Keep this section out of sight during the five independent first visits. Use the steps below in a separate guided exercise.

1. Approach Merlin from the gate. Stand still. The walking camera control must give the conversation prompt room. With a second prompt up at the barracks, dismiss just one and check again. Near the inside corner of either tower, a blocked camera shift should leave the native view in place. Test both 320 × 568 and 568 × 320.
2. Read the two-night story. Try the wrong road before each comparison. The decision and the clock should be in front of the list of eight tales. On a short screen rotate or scroll to the art. Leave it out of sight for four seconds before scrolling back. The ferry should still be waiting to play. Check Ring Fort, Last Light, Back and Close with touch and gamepad, including after a warning.
3. Only after both successful crossings, look for Arthur at the Round Table. Follow his hand as he draws the chair out and Rhys bows. Count twelve pale cups and a gold one. Compare the sun on the chair with the sun on the oar. Try the ending again from the public oar. It should never offer private lessons. A short landscape window may intentionally hide the picture. Confirm that the story still makes sense with just words. Turning on reduced motion should show the finished scene.
4. In Ring Fort, compare **Hold at EAST**, **Ride to WEST** and **Ride to GATE**. Echo rewinds the recorded ride. A landing changes a planned ride. No gold mark may claim a breach. Compare the first and revised ride only after the riders reach the wall. The caption, event and miniature should agree. Reject a course, leave and try again. No practice action should send soldiers.

**Reproduced offline.** Ten optional choices once occupied 274 pixels ahead of the story. A missed ferry put 398 pixels ahead of the verdict. The old hold cue extended over 32 pixels into the courtyard on a 320 × 568 board. A shifted view could focus 0.15 studs inside a gate tower. The scripted checks use real layout and model data with simulated input, projection and collision. Use `lune run roblox/scripts/chair-vision-check.luau` for the closing scene and `lune run roblox/scripts/walk-view-check.luau` for the gate. Studio fonts, native occlusion, physical controls, player understanding and performance remain open.

## Checkpoint after `c5366ef`

**At the stable.** In the local two-client drill, each fresh seat starts with 12 horses in a level-two stable. One animal represents them. Approach the rail at your own home and look sideways into the yard. Let it step, graze, lift its nose and shift back. Find the water inside the two iron bands and the rope on the bale. Look from the visitor's seat too. A visitor must never see another owner's private horse or stable fittings.

* The ten-piece silhouette is available first. Studio clients can attempt a locally shaped version of the same ten pieces with a split mane, ears, eyes, muzzle, pasterns and hooves. This is an art trial confined to Studio. It uses no uploaded mesh, external ID, inventory grant or change to breeding. If it cannot build, retain the simpler version. Do not enable services, change account permissions or publish to run this trial.
* Inspect startup and the first model change in Output and the performance tools. Note any stall, flash, color shift, missing surface, turned normals, floating foot, sunken nose or duplicate horse. Repeat at a distance, with reduced motion, during a fresh owner snapshot and on disconnect. Check that a revoked herd vanishes without waiting for pending artwork. Keep the animal visible in profile and record the first and worst frame times. Measure memory across ten visits before considering wider use.
* Run `lune run roblox/scripts/courser-check.luau` for the actual vertices and animated poses, `lune run roblox/scripts/paddock-gallery-check.luau` for the simulated engine handoff, and `lune run roblox/scripts/stable-yard-check.luau` for private geometry across levels 0 through 20. All run in `npm run verify:kingsmarch`.

**Offline evidence.** Each sculpt contains 2,302 vertices, 4,460 triangles and 36 closed shells. The original hoof sole drifted vertically by 0.0232 studs during a planted pose. Fitting the toe and heel to the pitch calculation reduced the largest measured gap to 0.0008 studs in the 192-pose sample. All 1,728 sampled joint contacts held. The separate building check reached 170 of 170 parts at level 20. The simulated engine refused an allocation, stopped during a pending build and failed the 49th replacement without leaving a partial herd. These checks do not establish native mesh availability, rendering quality, performance or input feel. Review footage uses an offline camera, renderer, lighting and shadows.

## Checkpoint after `3c1763b`

After the uncoached run, record these four scenes on a fresh local test. Keep the input and UI in frame.

1. Stand still in third person, clear of story and attack prompts. Tap **Shoulder view**. Walk out of the gate, turn the avatar under a stationary camera, try a narrow passage and return. Tap **Center view** while moving. Repeat with a warning, window switch, death, camera change, and first person. A competing view or tight space should give control straight back. Check whether the optional button covers a prompt or thumb control at 320 px. At the near bank, look toward the pennant to try **Look closer**. Turning on reduced motion removes the shoulder option and makes the voluntary bridge zoom immediate.
2. Visit your own stable only if the disposable seat has horses. Walk toward the rail near (+85, −69) from the settlement center. Keep a side view as a horse lowers its head, steps and shifts back. Look for a planted hoof sliding, a muzzle through the soil, or a collision with the trough. A reduced-motion visit should hold the pose. Counts are private and a herd of zero must leave the lot empty.
3. Follow the chair toward the tower and look behind the pennant. Check both banks for floating rock, a cut into the oar, a walkable face disguised by decoration, or a popping skyline. The new slate and turf are visual surfaces only. The existing slopes carry the player.
4. With two warnings, let one column reach the walls while a second holding still has time for recall. Check the destination carefully. Hold a press as the banner changes, then release it. A changed order requires a fresh press. Try touch, controller and keyboard separately. Enter a single open field twice in quick succession and step back out. The original return position must survive and the live field should be available again immediately. Repeat offline and after reconnect.

**Offline evidence.** A prior horse pose reversed by nearly 180 degrees in one step. The revised 30 Hz sweep measured at most 0.0021 studs of planted drift across eight horses, with one movement batch of 80 parts. The landscape check covered 4 and 180 paths in the two layouts. Simulated inputs reproduced an old warning becoming a different order, a hidden timely recall and duplicate field entry. Controlled tests now reject these cases. The camera uses synthetic input and collision responses. Native movement, camera clearance, handset performance, legibility and human comprehension remain unverified.

## Checkpoint after `c79a5bc`

* In the local drill, start a field as the attacker, choose **Walk the field** and tap **Rally** once. Note the squad and order count. Walk beyond the edge and compare a wide view with the last point in the field. Exiting or walking home must never steer the squad to a corner. Inside the same session, a respawn needs a deliberate **Rally** on the same squad at the field to resume it. The order count should stay the same. A full disconnect clears this local registration. Do not assume the order can resume free across sessions.
* The server sample and the animated squad now use the same horizontal limits. A test that returned the character home by 1,760 studs previously produced a believable movement to the corner. Test the exact corner, a step outside it, a removed avatar, a changed body during a refusal, and the moment the field closes. Verify on both screens. A frozen rally point still permits ordinary fighting. The underlying combat calculation has not changed.
* Walk toward each of the four residents from the front, then pass by the side. Check the baker during the turn and offer. A close face should stay attached to the head, should not float in profile and should never intercept a tap. Record when features appear or disappear. The 56 moving parts still use one batch. Four private face surfaces add 28 simple marks, with a near limit of 22 studs and a far cutoff of 24.
* Check the open book in the quiet street and again when a visitor or the watch interrupts it. Check for loose pages, a gap at the wrist, the book clipping through the cloak, or duplicate props after respawn. Reduced motion should give the original still pose.

The appearance checks above still need Studio and a physical phone. Software projections use sampled model transforms, approximate face surfaces, separate lighting, a review camera and illustrative sound. They do not measure performance or verify in-game graphics, sound or input.

## Checkpoint after `d79ba3b`

Add these observations after the first uncoached visit. Keep every command inside the disposable local drill. Leave real troops, player accounts and production saves alone.

| Where | Try | What to record |
|---|---|---|
| Hall court | Follow the baker through the first turn and watch the offering about twelve seconds into a quiet walk. Repeat with an approaching force. | Shoes clear one another, the board stays in his arms and he turns toward the hall. An alarm should interrupt the offer. No recipient, item exchange or reward exists. |
| Elin | Try each post against the same army. Revisit **Show first change**, switch posts, return to the full account and face the next army. | The open keep has the bent hinge in wave one. In wave two it moves to the open gate on the other side. The shield marks what held at that moment. Record whether the player can predict the next defense unaided. |
| Attacking field | Start overhead. Walk the field. Drag the camera, pinch, switch squads during a touch, then make one clean ground tap. Try a rejected order. | Only a deliberate tap should request a new order. The squad should move toward the point only after an accepted response. Check the order count and the selected squad. Closing the view does not end the fight. |
| Defending field | Open the same fight from the other seat. Rotate both screens, disconnect, rejoin and inspect the report. | The defender sees a live defense without attacker controls. The uninvolved seat sees neither. Record accidental commands, readability, safe insets and thumb access. |

**Offline evidence.** In controlled Luau input, touching down used to post before a drag and a refusal moved the squad. The new test includes stale Charge and Fall back callbacks, camera replacement, reconnect, a delayed receipt and layout bounds at six sizes. A 24 Hz geometry sample measures the baker’s turn and loaded board. These measurements are simulations. A real device, native camera, HUD insets and the feel of the controls still need observation.

The store regression suite assigns a new owner in disposable SQLite fixtures to inspect both the origin village on recall and a completed research job. The leaks were in filtered world events. A separate restart test opens a field and settles 21 later attacks. Both participants must still receive their active field in snapshots. The limit of twenty applies to completed reports. No live data, schema, combat formulas or defense settings change in this exercise.

## Checkpoint after `85d4e69`

Start with an uncoached run. Keep this section for the observer until the player has tried it. Record build, screen size, input, reduced motion setting and the first point of hesitation.

* Walk past Merlin, approach from the front and step out of sight again. He should raise the book to read, look toward a nearby visitor and turn to the gate for an approaching or at-walls warning at his own village. His feet, the base of the staff and the prompt should stay put. The later book pass adds a hinged leaf to the original fixed cover. Repeat after a respawn and with reduced motion on. The latter should leave him still.
* In Ring Fort, compare the first ride with a turn at WEST, then try GATE. After the Riders reach the wall, tap **First ride** and **Waylight**. Watch the horse on the miniature, then ask which turn mattered. The board keeps the latest orders. **Gate** and **East** hide the later comparison, **End** restores the account and **Turn back time** restores the original plan. Choosing EAST again gives identical routes, so there is no extra choice. Revisit a moment with reduced motion enabled. The horse should be visible without the expanding ring.
* Try a board swipe while a second finger touches **Turn back time**. Release, scroll and try a deliberate rewind. Check whether the comparison and miniature stay visible together at phone width. Note any view jump, obscured label or unintended second order.
* Walk both banks at the crossing. Look up at the oak braces, doorway and lantern above the railing. Check the lens, the oar and the nearest woodland column for overlap. The lower part of the lantern sits behind the rail. The door is scenery.
* In the isolated drill, losing the session after an order refusal must not issue a new order under a fresh identifier. Check current orders after reconnecting. A timed-out command may have landed. Do not blindly send it again.

The branch tests exercise real game-core reports with simulated Luau controls, private poses, projected geometry, modeled paths and interrupted requests. These checks do not establish phone legibility, animation quality, usable warning time or a human playtest result. G01, G02 and release decisions remain open.

## What to open

Use the local development place. The single-player launcher is for exploring the town and the alternate **Multiplayer Test** launcher is for this exercise. Stop the first test and close its local server before switching. Both use port 4178. The drill refuses to displace a running service. It keeps the entire test realm in memory, accepts only its preset synthetic player numbers and discards everything on exit. Do not publish either development place. A choice in the real War Table commits test troops inside this isolated world. The Ring Fort practice never spends those troops.

If you have the launcher, extract all files together on Windows and run **Multiplayer Test.cmd**. It expects Git access to this repository, Node 24, Rojo on PATH and Roblox Studio. Keep the console open. The launcher checks that its tested commit belongs to the feature branch and uses a fresh folder every time. Leave your normal checkout alone.

### Without the launcher

From a clean feature checkout with those same tools, run the following in PowerShell. The local drill reads the existing public development fixture used by Studio. This does not require a production secret. The place goes into a new temporary folder. The server stays attached to this console until Ctrl+C.

```powershell
$scene = Join-Path ([System.IO.Path]::GetTempPath()) ("Kingsmarch-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $scene | Out-Null
$place = Join-Path $scene "Kingsmarch-Dev.rbxlx"
rojo build roblox/default.project.json -o $place
if ($LASTEXITCODE -ne 0) { throw "Rojo build failed" }
$boot = Get-Content -Raw roblox/start-dev.ps1
$fixture = [regex]::Match($boot, "KINGSAGE_ROBLOX_KEY='([^']+)'")
if (-not $fixture.Success) { throw "Missing local development settings" }
$previous = $env:KINGSAGE_ROBLOX_KEY
try {
    $env:KINGSAGE_ROBLOX_KEY = $fixture.Groups[1].Value
    Write-Output $place
    node --experimental-strip-types server/src/studio-drill.ts
} finally {
    $env:KINGSAGE_ROBLOX_KEY = $previous
}
```

Wait for the loopback listening message, then open the printed place in Studio. Use the **Server & Clients** test with two simulated players. Add a third for privacy. The fixture uses the following assignments even if the clients arrive in reverse order. If a seat is unavailable or Studio supplies an unsupported ID, record that failure. Never relax the account checks to get a recording.

| Test seat | Role | First action |
|---|---|---|
| −1 · Rowan | Attacker in the first capital | Take a scout report on Elin using one scout |
| −2 · Elin | Defender in the fifth capital | Watch the table. Hold recruitment during the baseline run |
| −3 · Bryn | Independent observer in the second capital | Keep a separate screen and check that neither order appears |

## The first run

1. With no attack pending, look at Merlin's staff, the hall shield and the two street lamps. Walk between buildings and verify that the table, doors, folk and prompts have all arrived. Rejoin during first load and make sure there is one set of prompts. Check from another player's view for owner-only details.
2. In practice, change the Riders' bend at Ring Fort. Pause an Echo and use a second finger while scrolling. The first vision must stay visible until a deliberate order changes it. Ask the player to describe the route and whose army fought. Record their explanation without offering the answer.
3. At the public crossing, stop on the approach with the tower in view. **Look closer** should appear only with a clear view and enough distance from the oar. Walk to release it. Repeat while moving, reading the carving, opening the menu, losing focus, or receiving an attack alert. Record a stuck field of view as a failure. Check from the boat looking home. Look for a low bend in the mooring and water moving past the hull. With reduced motion the punt should be still. Read the oar, hear Rhys, then cast Second Sight. Try woods on the first night and road on the second. Watch where the twelve stop. Rewind each night to get them through. Check that putting the oar back closes the scene immediately, with no new city orders.
4. As Rowan, scout Elin. Once the report returns, choose the woods and review 24 axemen. Read the remaining guard, risk and target before confirming. A double tap must never send a second force. Have Elin watch her own capital. Record the countdown at the first readable warning. Bryn should receive no private watch, order or research levels. Try an early recall on the first run. If the owner is watching, look for a continuous turn of the banner at the road bend. March timing comes from the server. The legs can slide on accelerated routes.
5. Start a fresh drill, repeat and let this one arrive. Check the field report, losses and return under the existing battle rules. The arrival clock and the battle resolution clock are separate. When contact arrives, try Take field while the scout report is current. If the defender rejoins, keep the server running. Closing the server deliberately erases this fixture.
6. In a separate drill, let Elin recruit a militia while Rowan scouts. Compare the report timestamp with the completion of recruitment. When the guard changes after the report, a stale report must never be treated as a reliable current count. Record the refusal. With the original army still at the walls, scout again from War, wait for the fresh report, and choose Take field. Check that only one battle opens and that the defender’s warning clears. Close a notice deliberately and verify that the tap sends no order behind it. Keep this trial separate from the baseline.
7. Stop the Studio clients. Stop the local server with Ctrl+C. Do not attach account identifiers, private records, secret configuration or an entire workspace to the test report.

## What the offline evidence means

At `98c6c81` the district, private delivery, warning and replay changes passed the offline cycle. The follow-up adds the standalone developer drill, sightline controls, hills and local wildlife. Use the exact checkout under test for every new record. The HTTP tests run the actual Luau command path using simulated players and a loopback server. The controlled 34-second woods march first shows a legal signal at 22 seconds. One reader saw it at 24.999 seconds and an intentionally late one at 31.999 seconds. Those timings describe a controlled sample phase. A person may see a later warning. The ordinary non-Studio cadence is unchanged.

| Evidence to record | Still open |
|---|---|
| Studio | Exact commit, operator, client count, fresh vs returning seat, arrival frame, first displayed warning, outcome, recovery and private views |
| Phone | Device, orientation, safe area, graphics, frame spikes, time to first action, missed taps, zoom release and text readability |
| Unfamiliar players | Four of five complete and explain their changed route without coaching. All five identify practice troops correctly. Include failures. |
| Release decisions | First-war protection and consent, admission, defense persistence, recovery, public operations, moderation, trading and paid features remain gated |

Keep the development drill separate from public admission. Local checks do not verify Studio networking, real-device performance or any public launch criterion.
