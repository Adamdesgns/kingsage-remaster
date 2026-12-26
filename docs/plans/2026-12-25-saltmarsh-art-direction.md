# Kingsmarch | The light in Merlin’s hand

Art direction, baseline audit and production decisions for the playable stretch from Emberfall’s gate to the ferry at Saltmarsh. Pair this with [the production plan](2026-12-25-the-watch-at-saltmarsh.md), [development log and Studio route](2026-12-25-saltmarsh-studio-drill.md) and [release decisions](2026-09-07-player-first-decisions.md).

## What should stay in a player's head

A man is reading on the same stretch of pavement where the baker works. Come closer and he tucks the book away. Try his spell. Put the lost company through a different gate. Follow the little brass sun to a boat with one empty chair. On a second visit a real warning interrupts the encounter. The book closes for an entirely different reason. The player can follow his eyes to the gate and act. Someone on another screen made that happen.

Keep the memory and the present distinct. Only a player who has received the warning can see private reactions. Walking away is always a valid decision. No camera cut, required dialogue or permanent reward should make the decision for them.

## What we inspected

The recoverable reference for this direction is [8485f7746aafcb9a3953f4636b49caf3a4b4d03d](https://github.com/Adamdesgns/kingsage-remaster/tree/8485f7746aafcb9a3953f4636b49caf3a4b4d03d) on the feature history. Compare in a detached, disposable local checkout. Do not rewind the working branch. At this revision the recursive tree has 468 tracked files. The coverage pass matched content to the Git objects, indexed 86,999 lines of text including 95 Markdown files, checked 34 raster images and the integrity of the 28-entry visual archive. The source review concentrated on the four place trees, their constructors, scripts and simulations, the authority, its 15 migrations, the design decisions and original visual audit. This is a whole-tree inventory with focused human-readable review of the player path. It cannot establish that every line works.

The seven August screenshots document that build alone. Its art targets, the Merlin study and the separate phone prototype are reference material. The generated development place is the object under review. We evaluated the source, focused Lune and Node scenarios and offline projections. No current Studio capture, device frame trace or independent play session contributed to these scores.

## Starting scores

Scores represent judgment about readiness for a finished playable scene at the reference revision. A 1 means absent, 4 means recognizably unfinished, 6 means a coherent working path with significant gaps and 9 requires convincing device and player evidence. The next column describes something to try to disprove. Keep these baseline scores fixed when recording later attempts.

| Area | /10 | Evidence at the reference | Test before raising it |
|---|---:|---|---|
| First impressions | 5 | The staff competes with the early drill prompt, three resource chips and a long paved walk. | Record where a newcomer first turns and why. |
| Spawn | 6 | SettlementBuilder retries arrival and rescues falls. First landing sits at local z160, respawn at z184. | Compare both views at level 1, at night and with a late detail copy. |
| Gameplay mechanics | 6 | Scout, route, reserve, recall and loss have real consequences. Live field scoring still uses a preferred plan and order count. | Check whether a player can distinguish practice bends from live order effects. |
| Character appearance | 4 | The 26-piece commander costume supports R6 and R15. At full reading only 11 of 453 sampled forward beard points in the new model cleared the old pose. | Compare the same reading frame, profile, raised hand and elbow at walking height. |
| Movement and responsiveness | 4 | Native traversal remains. The costume lacks weight shifts and tailored landing feedback. Motion can immediately dismiss a story. | Walk, reverse, stop, strafe, jump, land and climb the bank on touch, keyboard and pad. |
| Camera behavior | 6 | Shoulder offset, three clearance checks and voluntary zoom yield to urgent interactions. The overhead practice view cuts abruptly. | Interrupt the switch on a stair, by a wall, at first person and after a respawn. |
| Environmental detail | 5 | The trough, hanging lantern and market have supports and uses. Much of the first paving reads blank. | Follow the cart tracks and identify where they were going without labels. |
| Architecture | 5 | Plinths, open fronts, beams and sills are present. The thirteen lots share a roof and wall vocabulary with repeated annexes. | Distinguish stable, market and warehouse from silhouettes at dusk. |
| Terrain | 4 | Authored banks and rocky caps work at the ford. The wider ground is tiled and tree crowns repeat on a grid. | Walk both banks in both supported world layouts. Look for seams and straight verges. |
| Lighting and shadows | 6 | EmberSky samples a shared 36-minute day with staggered hearths. Practical lamps omit shadows. Older places specify legacy lighting. | Inspect faces, shafts, gate and stair at low/high quality at noon, dusk and midnight. |
| Materials and textures | 4 | WorldStyle separates cloth, metal, slate and wood. Grass doubles as thatch. The shallows use a plastic plate and there are no tailored surface maps. | Compare dry and wet stone, visible grain direction and cloth folds up close. |
| Environmental storytelling | 7 | The moored punt, empty chair, red cloak, sun on the oar and bent hinge have specific owners and stories. | Ask someone to connect the empty chair to the choice they made. |
| Sound design | 1 | No authored spatial audio objects in the running Roblox source. Separate study tracks do not ship with the game. | Hear the book, crossing and work without a duplicated loop. Pass the same decisions on mute. |
| NPC behavior | 6 | Four walkers turn, carry goods, mourn and seek shelter. They share one short circuit. | Follow one delivery both ways, including an interruption, without a collision or reset in sight. |
| World interactivity | 5 | A chair opens a memory, the gate can frame the field and a held order can be recalled. Most scenery remains inert. | Try one physical action with an observable recovery and no fabricated living-world effect. |
| Physics | 5 | Staff plants, arm reach, hoof stance and static walkable banks have tests. Real slopes, doors and avatar contact need physical observation. | Try a narrow turn into a door and a jump onto the bank carrying full costume. |
| Interface | 6 | Phone practice uses large actions and editable routes. A 34-pixel battle action and tiny income text remain. Hidden danger can leave unusable prompts. | Let a warning land beneath a held thumb and rotate while drawing a route. |
| Emotional engagement | 5 | A ferryman and a missing guest ground Arthur’s absence. We have no evidence players care yet. | After a pause, ask who was missing and whose choice mattered. |
| Replayability | 6 | The second crossing changes the correct decision. Echo and the two defenses support comparisons. Familiar answers may become rote. | Ten visits, different starting errors, one fresh line. Record what still teaches a choice. |
| Multiplayer | 6 | Receipt, fog, ownership, concurrent raids and empty-server restart checks exist. One 34-second woods test left 2.001 seconds at a late sample. | Independently record warning, decision and acknowledgement on three Studio clients, then test lag. |
| Mobile performance | 5 | Capped parts, a 15 Hz actor, a 12 Hz forge and responsive layout probes are useful. No current device timing or heat data. | Collect p50, p95, worst frame, memory, touch errors and 20-minute drift on a real phone. |

## Visual rules for the district

| Layer | Direction | Failure to fix |
|---|---|---|
| Stone and earth | Warm limestone #A8A092, shadow #7A746A, chalk #D8CEB8. Wear is deepest at wheel tracks, steps, hinges and splash height. | Random damage, paper-thin walls, unbroken lawns, floating stairs, flat-painted holes. |
| Timber and slate | Oak #5C422C, cut edge #7E5C3C, slate #4E5058, red tile #7A3E30. Each roof bears on a lintel and post. Put darker material beneath overhangs. | An unsupported ridge, grain across a beam, a drain pointing uphill or an identical roof on every trade. |
| People | Preserve the player rig. Read a person by silhouette, gait and object before facial detail. Indigo #353D63 for Merlin, madder #913930 for the commander. A distinct hand must visibly support a prop. | A rotating statue, a hand sliding off a book, gliding feet, identical pauses, a clothing layer through a knee. |
| Light | Amber #FFB868 at the staff and door, cool outdoor fill, low-intensity haze across distant stone. Keep the warning text readable with all post effects off. | Neon masonry, bloom across the page, mandatory cinematic blur or a black exit at midnight. |
| Weather | First weather study should show a brief river mist and dark waterline. Pull it back from the ford and let treetops and pennants share one wind direction. | A local weather cue changes detection, collision, battle outcomes or the arrival clock. |
| Camera | At the gate put one object near the lens, one working person across the path and one destination in the distance. Use native follow as the reference. Reframe only by invitation. | A forced cut to show a clue, a collision through stone or a story consuming the return input. |
| Meaning | Repeat the sun at Merlin, the road and the chair. Averted eyes, turned furniture and displaced objects should imply a person did something. | A prop added to fill space, an unexplained light or a clue available only to a paid player. |

## Production order

1. **Earn the first minute.** Widen the discovery corridor safely. Bring the hands, face and clothing up to the quality of the illuminated book. Turn an urgent interruption into a readable change of attention. Keep every existing route available with simple geometry.
2. **Make an order legible.** Pin scouting to the ruler seen, date the observation, make a lost destination honest and let both participants recognize a confirmed order without revealing private movement to a visitor. The external authority alone resolves it.
3. **Make walking satisfying.** Measure the entrance before changing it. Trial visual acceleration, directional lean and a soft landing on the optional close camera and compatible local rig. Preserve the first frame of steering, jump control, touch aim, seating, tool use, native recovery, reduced motion and server movement bounds. Reject the trial if it makes a reversal slower.
4. **Connect work to the crossing.** Carry bread past a worn threshold. Let the witness at the ferry remember a missing delivery in the private story. Use ambient location audio and captioned one-shots. No irreversible inventory decision in the memory.
5. **Prove the return.** Compare clocked attack, withdrawal, diversion and safe re-entry at three seats. Refresh while the player is reading and again during a press. Log the arrival of the first readable warning. Keep region expansion and persistent real-army tactics gated by the design register.

## Asset and device queue

* **Original model source.** The client-side Wayfarer and Courser data are stud-space geometry with local palettes. Inspect normals, fingers, plant height and seams before producing any permanent mesh. A custom mesh failing to allocate must leave the simpler figure usable. Keep the full pose chain even if the mesh is unavailable.
* **Material sample.** Make one one-meter tile of fitted stone and one straight-grain oak board. Author 1024 × 1024 color, roughness, metalness and tangent-space normal maps from original material, plus a 512-pixel review set. Fit to a measured facade in WorldStyle and inspect the same camera at low settings first. Real IDs require approved asset ownership and a separate publishing decision.
* **Sound sample.** Prepare mono 48 kHz PCM masters for page turn (0.45 s), binding closing (0.32 s), staff settling (0.25 s), timber step and stone step (three variants each), plus a seamless ferry wash (12 s). Trigger local Foley from the first fold, closed position and foot contact, never every tick. Anchor the ferry wash at the mooring, cap duplicate voices at one per cause and stop on unload. No sound is required to understand an order. Keep unreleased files local. An authorized upload and final spatial mix are separate tasks.
* **Measurement.** During local Play use the client command bar to run [the frame sampler](../../roblox/scripts/studio-frames.luau). Return focus during the lead. Keep the camera and window intact during the 12-second take. Record viewport, device, graphics and event beside the result. Discard unfocused or interrupted takes. Compare startup, walking, the first costume change and two attacks. A Studio emulator is a layout check. Hardware timing needs real hardware.

## Technical reference

Roblox Creator Hub, reviewed for this pass. [Global lighting](https://create.roblox.com/docs/environment/lighting) and [LightingStyle](https://create.roblox.com/docs/reference/engine/enums/LightingStyle) guide the development place selection. [EditableMesh](https://create.roblox.com/docs/reference/engine/classes/EditableMesh) and [AssetService](https://create.roblox.com/docs/reference/engine/classes/AssetService) guide local mesh conversion and graceful failure. [RunService](https://create.roblox.com/docs/reference/engine/classes/RunService) supplies the optional frame sample. [Audio objects](https://create.roblox.com/docs/audio/objects) describes the future spatial mix.
