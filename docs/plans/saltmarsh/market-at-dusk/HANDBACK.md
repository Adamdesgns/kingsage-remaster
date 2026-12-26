# Market at dusk

December 26, 2026 · `feat/merlin-siege-codex` · builds on [The gold trail](../the-gold-trail/HANDBACK.md) at `8a38c654f`

## Walk it

From the gate, watch the stalls across the street from Rowan. A shopper turns and checks her basket. The fishmonger raises his catch toward the stalls before turning north. Watch the outside foot take the weight. A warning takes priority over either gesture. The stalls are scenery and nobody buys or sells anything.

Ask Rowan about the missing saw. Follow the gold, step past the last mark and walk along the front of the bench. Pick **A plane**, then **Cast True Sight**. Look at the carpenter as the sun appears. His eyes move first, then he turns toward the rack and returns to the plane. His hands stay on the grips. Walk from end to end, then choose **Find Merlin**. Going behind the rack or heading back into the street loses the close view. A stale tap cannot cast.

The local sky now takes the distant hills from cool mist through an amber sunset to blue night. The existing gate light fades with its glass. Two viewers at the same instant now get the same lamp threshold even if one just arrived. The market still uses one batch of 56 parts. The new glances and offers respect reduced motion. There are no new lights, parts, listeners, commands, saves or changes to troops.

## Reproduce offline

Use Lune 0.11.2 and Rojo. Run `npm run verify:kingsmarch` from the root. For focused checks run `lune run roblox/scripts/<name>.luau` with the following names.

- `saltmarsh-lens-check` compares the same client excerpt in LF and CRLF form, then runs the actual state and mount logic. Only the test parser normalizes CRLF. The literal end marker, alert handoff and camera checks remain mandatory.
- `emberfall-check` covers a full day, late lighting, arrival at second 1613, private windows, the gate pool and teardown.
- `village-life-check` samples loaded turns, a missed leg, reduced motion, evacuation and return. The 24 Hz simulated corner sweep went from 0.1587 studs of planted-foot slip per sampled frame to below 0.005.
- `merlin-story-check` with `--rowan` walks past the seal to the plane, repeats the inspection ten times per motion setting, approaches from the side and interrupts a cast.
- `timber-craft-check` checks grips, cap and rack clearance through a cut at two origins. `timber-yard-check` tests a real local flare, early close, a second cast, motion preference, alerts and ownership.

## Open checks

In an unpublished place, try the approach in first and third person, including a tall avatar and another player standing in the sightline. Check low graphics at dusk, narrow phone lettering, gestures during a warning and a second client's view of the private yard. The tests simulate signals, time, cameras and poses. They do not establish Studio appearance, device performance, live multiplayer behavior or whether a new player understands the clue. Practice comprehension and phone acceptance remain open.
