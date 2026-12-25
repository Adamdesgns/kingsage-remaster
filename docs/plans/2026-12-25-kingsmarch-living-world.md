# Kingsmarch • The Thirteenth Chair

**Living world plan** · December 25, 2026 · Development branch `feat/road-to-saltmarsh-codex`

> “They say I saved a king. I saw twelve wet lads and a man in a very fine coat. I charged him for thirteen.”
>
> Rhys, ferryman of Saltmarsh

A player who raises horses for a living deserves a place at the Round Table. Let a clan find out why when its last cavalry relief column needs fresh mounts on the far side of a broken bridge.

That is the game I would build. Arthur has gone west. His roads, obligations and unfinished arguments remain. Each player inherits a small place along those roads. Who feeds a town, who keeps a crossing open, who takes the hill and who makes it home will be decided by the people playing. **Merlin remembers the last kingdom. Players decide what the next one becomes.**

[First build and tests](../../HANDBACK.md) · [Frontier atlas](arthurs-marches.svg) · [Engineering and failure cases](kingsmarch-world-contract.md) · [Playtest script](kingsmarch-merlin-playtest.md)

## Where the work stands

| Evidence | What it covers | Boundary |
|---|---|---|
| Saltmarsh checkpoint `61edaee` | Private march review, road or woods, home guard, travel clocks, watch reports, recalls, owner columns and one built crossing | Existing combat and world. Reviewed here as a development prototype |
| This branch | A physical Merlin, his two-night practice story, the ferryman's answer in the landscape, factual advice during a real march review, safer order feedback | Local tests and place builds. No Studio or device sign-off. The story grants nothing and stores no progress |
| Generated atlas | A working offline generator and a nine-region sheet from its output | Geography only. No server transfer, occupied neighboring realms or increase in seat capacity |
| Separate practice branch | Fixed-fort work and Adam's updated priorities for the opening | Remains separate. Neither its acceptance nor its presence in this checkout is assumed |
| Future proposals below | Lore, sequencing and candidate systems for testing | No new ownership rules, shield exceptions, live changes, purchases or publication implied |

The [canonical brief](../design/CANONICAL-BRIEF.md) and [team briefing](../AI-TEAM-BRIEFING.md) establish the architecture. For player-facing choices use the later [player-first roadmap](https://github.com/Adamdesgns/kingsage-remaster/blob/add2cd2c76eb20cb54ef290ba00ceb3e1c437948/docs/plans/2026-09-04-player-first-roadmap.md), [decision register](https://github.com/Adamdesgns/kingsage-remaster/blob/add2cd2c76eb20cb54ef290ba00ceb3e1c437948/docs/plans/2026-09-07-player-first-decisions.md) and [opening specification](https://github.com/Adamdesgns/kingsage-remaster/blob/add2cd2c76eb20cb54ef290ba00ceb3e1c437948/docs/superpowers/specs/2026-09-07-player-first-opening.md). The intended audience is 9+, phone first, no gore. Any future purchases are cosmetic only. The opening numbers and guide names in that specification are proposals. This plan keeps those decisions visible across branches.

## The first thing to play

**The first decision** is which way to send twelve people. A new player should be able to tell a friend why the slower path can be the right one.

1. Walk from the gate toward the keep. A man in faded indigo holds a small book against his coat. He has a sun pinned at his shoulder. His staff throws a little amber light onto the stones. Stop beside him or walk past.
2. Choose **Hear Arthur’s story**. Merlin set thirteen places for the king’s guests. There were only twelve guards. He offers the crossing twice, under two different conditions. The memory waits while the player reads. The real world keeps moving.
3. On night one the last ferry leaves in 30 seconds. On night two the watch needs 15 seconds after spotting the column to lift a chain across the ford. Read both bars, make a call and see how much time was left or lost. Try the other way with a single tap. No city troops, resources, permanent achievements, attack prerequisite or protection changes.
4. Learn why Arthur pulled out the thirteenth chair for the ferryman. Follow the old road south from the keep at (19, 33) in the Emberfall test world. Eight studs before the bridge, look left. Two cuts mark the oar. The pin matches Merlin’s. **Read the carving** to hear Rhys tell it his way. This clue works first, last or on its own.
5. At the real War Table, scout a target in the development world. Try All and Half. On Review Merlin uses the visible guard, route comparison and scout's recorded ruler. He cannot give away a hidden army or sign an order. This is a separate real command. Sending it risks the selected troops.

| From the same start | Arrival | First sighting | Time exposed | Night one | Night two |
|---|---:|---:|---:|---|---|
| Road | 25 s | 6.25 s | 18.75 s | Aboard with 5 s left | Chain already up by 3.75 s |
| Woods | 34 s | 22 s | 12 s | Miss by 4 s | Clear with 3 s left |

These are the current server rules for this **specific historical escort and distance**. The ferry and chain belong to the memory. Real-world warning delivery also depends on polling and network delay. Cover never promises invisibility. The story does not substitute for the separate three-squad practice siege.

![Merlin in a weathered blue mantle with his staff and book](merlin-model-study.jpg)

*Offline model study. The 32 parts and nearby settlement geometry come from the Luau builders. Camera, lighting and shaders are approximate. Roblox Studio and physical phone views still need review.*

## The people who make it feel like a kingdom

| Person | What the player needs from them | What makes them human |
|---|---|---|
| Steward Rowan | Show the city, shield, stores, work in progress and one legal next action | Knows who is still waiting for a roof. Barely looks up when a knight passes |
| Captain Elin | Explain walls, choose a saved priority, show how the same assault changes under a different defense | Carries the bent hinge from the first gate she lost |
| Scout Toma | Read the map, distinguish observation from rumor and explain when a report went stale | Will cross a flooded road twice before calling it passable |
| Merlin | Revisit a consequential choice, read clues in the landscape and question a plan before commitment | Remembers the names of ferrymen better than the order of kings |
| Rhys | Leave evidence a traveler can discover without a quest marker | Charged the king full fare and kept the tally |
| Arthur | Give places a shared past. Let contradictory firsthand accounts survive | We first learn what kind of king he was by watching him offer somebody a chair |

Only Merlin and the words of Rhys appear in this branch. The Steward still leads the planned opening. A player should be able to ignore every legend and remain competitive.

### Merlin's rules

- **Magic reveals a possibility.** Wind ripples through a map, an old ford reappears, a watch fire burns backward. These future effects illustrate a hypothetical or a replay. They cannot change a clock, resurrect troops or reveal players through fog.
- **He gets one useful observation at a time.** At the table, a conflicting scout identity comes before home-guard risk, then the route difference. Ordinary advice can be ignored. The authority still validates the order.
- **Let him be wrong about people.** Let the ferryman disagree with his telling. Numbers, receipt status, protection, costs and attack legality must remain exact.
- **Use authored lines backed by facts.** No free-form model, microphone, external chat service, paid oracle, forced cinematic, damage buff or endless dialogue tree. A disconnected client has no new information.
- **Let him fall silent.** A real watch warning, a battle, movement away, respawn or loss of the scene takes priority. Closing the book never accepts a real action.

### A small library of future memories

Each new memory must teach a different decision using a system that already works. A record contains an authored location, one fixed situation, the rule version, alternatives, observable consequences and an optional object in the world. If the underlying mechanic is missing, keep the memory on paper.

| Memory and place | Question | What the world must prove first | What the traveler finds |
|---|---|---|---|
| **The Thirteenth Chair**, Saltmarsh | Can the slower road save twelve people? | Current march and watch schedules | Rhys's answer under the oar |
| **The Gate That Stood**, Ring Fort | If the tower falls, can your riders enter? | Same gate rule in planner, resolver and replay | A gate bolt still in its socket beneath the empty tower |
| **The Last Light**, Pendragon Beacon | Can you recall a column before the earliest credible arrival? | Timely warnings, stale-window handling and accepted recall receipts | Two lamp hooks, one burned through |
| **The Empty Saddle**, a market stable | Keep the last breeding pair or sell to a desperate ally? | Breeding, capacity, real escrow and an honest delivery clock | A saddle bearing two households' maker marks |
| **The Lake's Debt**, a flooded well | Spend stone repairing your own wall or reopen a shared road? | Contribution receipts and measurable routing changes for both sides | A high-water mark above a sword cut into stone |
| **The King Who Waited**, a ruined hall | Can a standing defense save the keep while its ruler is away? | Matching online and offline results, a locked plan and a recoverable replay | A cold meal at the head of the table |

## How a real evening should unfold

*Future multiplayer acceptance scenario.* A breeder in the uplands has enough horses for one escort. A clan wants them at Ring Fort before a hostile march arrives. The northern causeway is quick and visible. A wooded path gives cover but misses the convoy. Someone has to leave a guard at home.

The breeder accepts a priced delivery. A commander chooses the road and sends half the fighters. A defender on another Roblox instance receives a direction and an arrival window. Their strongest column may still turn back. One tap shows the return estimate. A second tap asks the world to recall. The defender loses connection before the reply.

Back at the fort, the Defense Captain follows the last accepted orders. One deadline passes with nobody in the place. When the players return, each can see what happened from their side. The breeder sees delivery or a specific settlement of the failed contract. The commander sees survivors and return time. The defender sees the receipt and the moment the gate changed hands. A neighboring player sees the repaired road and a public account of the day after the fighting ends. Nobody gets to inspect someone else's pending orders.

**Pass condition** — remove the last connected Roblox client halfway through, restart the world service across a deadline, reconnect in reverse order, and recover the same outcome, inventory and ownership exactly once.

## Build order

### 0. Preserve the two experiments

Keep Saltmarsh and the separate fixed-fort branch reviewable. First compare changes in the client, snapshot projection, command versioning, private detail models, package scripts and migration numbers. Run both branches against separate disposable databases. Bring compatible work into a new integration branch only when the owner chooses that integration. Retain one copy of each rule. Never reset a real world to make a demo pass.

**Exit** — record a build ID for both starting points, successful baseline tests and the first divergent behavior. A broken optional scholar, lighting pass or landmark must not prevent spawning or opening the War Table.

### 1. Prove practice before teaching it

Keep the fixed fort, supplied squads, map, route drawing, objective selection, Undo, Clear and deterministic reasons. Resolve D-06 in favor of the actual gate rule for the first test. Removing a tower can alter exposure. Entry requires an opened gate until a breach is modeled. Use a gate symbol, a wall line and a tower range with distinct shapes. Make a tap-by-tap waypoint route available as a test alternative to drawing.

Hold the fort and all but one route constant. Ask a newcomer which squad will reach the gate. Replay, show the first event that explains the difference, then let them change one line. Practice must leave the real army, resources, intel, notices and shield untouched. For G-01, at least four of five unfamiliar players should finish and explain a changed route without coaching. All five must understand whose troops they used. Real phone input and failure recovery remain required.

### 2. Give every newcomer a home

Follow the opening specification after G-01 and G-02. Budget roughly 12–18 active minutes as a usability target, with no timer on reading. Teach tasks through real objects. Let orders run in parallel.

| Beat | Player action | Evidence on return |
|---|---|---|
| Arrival | Meet the Steward, identify the city, shield and route home | Existing owner returns to the same city. A second join never grants a second crate |
| Stores and timber | Claim the founding crate, improve Timber Camp | One inventory receipt and the actual queue state or completion |
| Barracks | Inspect the founding guard, recruit one militia | The guard persists and one new recruit appears once |
| Captain | Save Guard the gate or Hold the keep, compare the same practice attack | A versioned preference and an observable defensive difference in practice |
| War Table | Have the Scout explain a fort and draw three routes | Rejected routes stay editable. A successful practice result changes no city |
| Old road | Send a harmless NPC survey while a job runs. Merlin is optional | Server-timed orientation report with no spy intel, even if every Freehold was claimed |
| Great Hall | Inspect what finished, what remains and the next affordable action | One useful objective based on actual stock, prerequisites and queues |

A short 3–5 minute return should allow one meaningful order. A 15–25 minute return should allow one changed practice plan, one defense comparison and progress toward an unlock. No player needs a friend, chat, a purchase or a daily streak. Before external alpha prove a seventh unique newcomer, simultaneous admission, repeat sign-in, full capacity, migration and restore.

### 3. Make distance matter in real war

A hand-drawn siege begins only after practice, the protected opening and the external-alpha gate. Keep the current Count and Realm of Power system as the comparison point until the capture decision. Track tactical result, claim, ownership, damage, loot and return separately.

Test approach, outer defenses, gate, courtyard, keep door and control with a visible point of failure at every step. The player who logs back in deserves a short answer to three questions. What happened? What did my standing orders do? What can I change? Merlin can interpret one verified event while the Captain owns defense controls.

The [world contract](kingsmarch-world-contract.md) covers clock order, protection, the first-war deadlock, actual unit mapping, attack failures and the offline proof. Keep real conquest behind G-05.

### 4. Give the Round Table a purpose

Start with clan membership, permissions and a physical table in the Hall. A member can offer help, request an escort or point to a discovered location with a preset. An officer may coordinate a rally. Each owner still commits their own troops. Revoking an officer's role removes the next privileged action immediately.

Reserve a temporary thirteenth place for someone outside the fighting roster who contributed to a completed shared effort. Start with a cited delivery receipt or a finished public repair. No stat bonus. Keep the seat honorific and any display optional. Show only approved public facts. Cooperation works with chat disabled. Use supported communication and filtering for eligible players. G-06 includes a blocked-user and revoked-role test.

### 5. Let ordinary life show through

A working smithy gives a bellows stroke when a real order advances. The stable shows its actual herd. A departing column leaves an emptier square. A returning one walks the final road before the report is read. Time and sound make the city legible, and all important information has a quiet visual equivalent.

Start one tourney with spectator sightlines, a safe exit and equal equipment. Test reins, lance clearance, recovery and the spectator camera on a phone before adding brackets. Guard clothing, house colors, pennants and barding can mark achievement without affecting unit math.

### 6. Let the ferryman make a living

Pick horses first. A breeder can reserve a breeding pair, quote a quantity and price, and see what delivery would leave at home. A buyer funds the contract. At acceptance reserve the same animals and currency once. Escrow, dispatch, transfer and settlement each need an auditable receipt. Test a full stable, late delivery, interrupted acceptance and two buyers competing for the last pair.

Open one corridor and one market before adding timber, stone, iron, provisions or convoy interception. A launch requires agreed rules for failed contracts, abuse, provenance, losses and refunds. A protected trade lane must not become hidden war assistance. Hold paid products and player transfers for G-07.

### 7. Expand the frontier by one crossing at a time

![A generated atlas with the two crossings south from the Round Table carving to Pendragon Beacon](arthurs-marches.svg)

This sheet is reproducible from the actual offline generator. Start at (2, 2). Follow the stepping stones south to Ring Fort, then the Roman causeway to Pendragon Beacon. The other Ring Fort on the sheet is a different ruin. A region coordinate distinguishes repeated landmark types. Unique sites such as Camelot need one authored world record.

1. **First crossing.** Generate two adjacent regions and a reversible route. Preserve the live Emberfall map as an authored region. Place the road inside the streaming radius only where the player is standing.
2. **First reunion.** Let two independent sessions agree on the same crossing. Walk out, interrupt transfer and return on the same side or resume at the recorded destination. Never duplicate a commander.
3. **First convoy.** Send a column across while both endpoints are empty. The far instance can start after the convoy arrives and must still show the right ledger and reports.
4. **First winter.** Forecast heavy rain. Publish a future change at a known crossing. New route estimates account for it. Already accepted journeys retain their committed deadlines in the first experiment. Close no route without an alternative and a visible explanation.
5. **First history.** After a public repair, the new bridge carries its year and the names of consenting contributors. A late joiner sees the change without replaying an entire season. Keep old personal reports private. No automatic wipe.

A far horizon works when there is a reason to cross the next ridge and a reason to ride back. The first two regions must be interesting enough to revisit before multiplying them.

## Decisions worth making after the playtest

| Decision | Recommendation for the next experiment | Evidence that would change it |
|---|---|---|
| How magical should Merlin feel? | Let him show two possible histories and remember the landscape. Keep combat grounded | Players mistake the memory for a real deployment or ask him for hidden data |
| What is the first unmistakable Arthurian place? | A useful Round Table in the Great Hall with a chair for the person who helped | New players cannot find the Steward or mistake the table for a paid rank |
| How does war start in an entirely protected world? | Prototype two mutually confirmed opposing launches on paper, with all terms visible and both protections intact until atomic acceptance | Either player can be surprised, one side can be charged alone or scouting creates an unfair advantage |
| What happens after taking a keep? | Preserve a distinct claim step and explain it in both reports | Repeated tests show the winner cannot understand what they earned |
| What survives the loss of a last city? | Preserve identity and history, offer a viable protected return under a separately approved recovery contract | Restarting transfers wealth or makes deliberate losses profitable |

**Next milestone** — walk past Merlin once, play the story once, then try the fixed fort with an unfamiliar player. Ask why the road lost on the second night and whether knocking down a tower opens the gate. If either answer comes from a tooltip they never saw, fix that moment before building another province.
