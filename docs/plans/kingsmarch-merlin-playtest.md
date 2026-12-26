# Field test • The Thirteenth Chair

**Build target** · Use the reviewed revision of `feat/merlin-siege-codex` from the [private Studio handback](saltmarsh/HANDBACK.md). Follow [The Watch at Saltmarsh](2026-12-25-the-watch-at-saltmarsh.md) for the current build order. This branch contains both the crossing and Ring Fort. Score them separately.

**Question** — After hearing Merlin, can an unfamiliar player explain when to choose the woods, keep troops home and recognize the difference between an old story and a real march?

## Preparation

- Record checkout SHA, server build, local seed, place, device class, resolution, input, poll settings, clock overrides and whether AI is active. Use only the unpublished loopback drill and synthetic Studio seats.
- Use **Multiplayer Test.cmd** from the reviewed kit. Let the launcher reserve the shared Studio turn. If a Studio session, reservation or loopback port is busy, leave it alone. The self-driving demo can mask a bad interaction.
- Capture actual gameplay, server receipts and only the participant views relevant to the exercise. Never publish a local configuration, private roster, chat, real identity or credential.
- The default dev seed is a powerful starting army for testing. Do not cite its gameplay as evidence that the planned beginner city is balanced or protected. Use the first keep to test its authored road.
- Use the same starting state for each comparison. Capture observations before evaluating them. A visible prompt proves only that a prompt appeared.

## Separate Ring Fort check

Keep the [G-01 requirements](2026-09-07-player-first-decisions.md) separate from the chair story below. For an approved uncoached session, begin with five unfamiliar participants on the same revision. Use a fresh synthetic seat for each. Do not show the walkthrough, the answer key or someone else's attempt. Ask each person to try the fort, change one route, predict what will change and explain what happened. Ask how their city army was affected.

Record one anonymous row per session. Include input, screen size, elapsed time, invalid submissions, help requests, whether anyone coached them, completion or abandonment, prediction, observed change, explanation and city troop answer. Retain only sanitized evidence. Four of the five must each complete the exercise without coaching **and** explain the changed route. All five must know the drill spends no city troops. A simulated seat or an automated run cannot act as a person.

For the controlled follow-up, inspect the three squad routes, a rejected plan, a failed attempt, reset, a successful retry and a pair differing at just one bend. Verify that an open gate allows entry and a downed tower alone does not. Collect the physical phone, interruption and native Studio checks separately. The headcount alone cannot clear this gate.

## Uncoached chair pass

Read only this instruction to the participant.

> “Walk into town. Find out who the extra chair was for. Then tell me when taking the long way would help you.”

Give them time to read. Do not point at the scholar, explain the deadline or press the second button for them. Record the first hesitation and the first action that disagreed with their prediction. If they find the chair first, preserve that path. Ask what the numbers on each night mean, how many of their own troops they spent and whether the real kingdom paused. Then ask where they would go to inspect a real route without sending anyone.

The first proposed usability target is four of five unfamiliar players explaining the tradeoff unaided and five of five distinguishing practice from risk. Mistaking the story for an order, accidentally sending an army or missing a genuine attack because of dialogue is a blocking failure. This small study would inform the encounter. It cannot clear the separate G-01 practice siege gate.

## Controlled pass

| Run | Intervention | Expected evidence |
|---|---|---|
| M01 | Pass Merlin without touching a prompt. Open the War Table and walk away | No panel, forced camera, automatic quest or order. Ordinary prompts still work |
| M02 | Stop on the main street. Read the first page through two state heartbeats without choosing | The twelve places and one gold mark remain visible. No page advance, army movement or invisible deadline |
| M03 | Start fresh, choose Road on night one | Ferry caught by 5 s. Compare with Woods. Miss by 4 s. Return to Road and get the same first result |
| M04 | Advance to night two. Choose Road, try Woods, then Road again | Exposure reads 18.75 s, 12 s and 18.75 s. Road misses by 3.75 s each time. Woods win by 3 s |
| M05 | Finish, replay and close with a stale activation queued | Old buttons never advance a new page. The final text mentions Rhys. No reward, scout intel, shield mutation, march or deduction |
| M06 | Approach via the old road from (19, 33), find the left bank before the bridge and examine the oar first | The ferryman has his own line. The story still starts normally. A visitor sees no private city model |
| M07 | Turn away, respawn, unload a landmark, lose the session, then reconnect | No stranded panel or stuck selection. When eligible, interact again from the first page. A missing memory never gives fabricated times |
| M08 | Receive a legitimate watch warning while the story is open | Story closes. The warning is actionable if a lawful recall is still possible. No alert is silently consumed by the book |
| M09 | Scout in the test world, review All, then Half. Switch between Road and Woods | Guard warning changes to the actual difference in seconds where applicable. No commitment from Review. A new owner or scout report invalidates confirmation |
| M10 | Use the [isolated lost-reply regression](2026-12-25-saltmarsh-studio-drill.md) for a committed order. Leave the native session connected | The player sees an unconfirmed action if all receipt attempts fail. Check actual march count and roster before pressing anything again. Preserve the original ID in the test log |
| M11 | Repeat a request with the original ID, separately simulate a version conflict and change the home guard by one | One recorded effect for the repeated ID. A changed guard that leaves the rounded attack identical still requires review |
| M12 | Bring the book up just as a building finishes and the owner detail refreshes | At most one scholar, one available prompt, a usable close path and the actual completed building after republish |

## Device and camera checks

1. Test a lower-powered physical phone in both orientations, touch tablet, mouse/keyboard and gamepad. The scripted 320×568, 568×320, 390×844 and 1024×768 rectangles are a geometry check only. On hardware inspect safe insets, system overlays, chat, jump control and thumb reach.
2. Verify E, gamepad X and direct prompt activation. Check touch scrolling against accidental choices, gamepad focus after redraw, close, movement and opening a nearby unrelated prompt. The button text compares the same unit shown in the heading. A player can always exit on the current screen.
3. Look from spawn, a child-height avatar, a tall avatar and a side approach. Check the amber staff against the tower light. The hand should close around the shaft. Check feet, book contact, coat overlap, seating on the bank, oar clearance and whether the road remains passable with two people abreast. Repeat at low graphics, silent and reduced effects.
4. With battle activity nearby, measure a quiet baseline and compare frame time and memory across 20 open/close cycles. Record time from input to visible response, missing UI, clipping and any growth after the scene closes. Keep the first failing frame. A low part count is a budget check, not a frame-rate measurement.

## Multiplayer and offline checks

Arrange an attacker, defender and uninvolved observer across independent sessions on the same test world. Record authoritative contact and the first visible warning relative to one server clock. Compare the attacker's departure and march, the defender's warning window and the observer's empty private state. Deliberately delay a state pull and attempt the same recall just before and just after the cutoff. Leave the service running while both participants disconnect. Repeat on a copy where the service restarts across the deadline. Verify one outcome, one return, conserved armies and one application of loot. A late warning is a failure to investigate even if the underlying combat was correct.

## Checklist for recording a result

| Field | Record |
|---|---|
| Date, revision, device class and anonymous run number | Pending actual session |
| Scenario and prediction | Write before pressing the button |
| First observed divergence and timestamp | Include adjacent control and no-input run |
| Evidence | Participant view, server receipt, return or reconnect view |
| Verdict | Pass, fail or unverified, with the exact scope |
| Smallest correction and retest | Repeat A, change one input for B, reset to A |

**Current evidence** — local TypeScript and HTTP tests, Lune simulations with Roblox datatypes and stand-in services, the reproducible atlas and Rojo packaging. Studio display, actual input, sightlines, performance, hosted multiplayer and unfamiliar-player results remain unverified.
