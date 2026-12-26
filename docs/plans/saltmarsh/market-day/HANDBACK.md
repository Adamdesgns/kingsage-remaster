# Market day

December 26, 2026 · `feat/merlin-siege-codex` · builds on [Market at dusk](../market-at-dusk/HANDBACK.md) at `1b934e8ba`

## Walk the street

Start at the gate and look across at the three stalls. Follow the blue hem to the catch and the baker’s rack. Find the hanging display between the greens and the tall plum hamper. Step up to the bell, then back out into the lane. Check that the posts meet the cloth and that nothing hides the bell or its prompt.

Look for the tilted red cap and the plank riding on a raised arm. The shopper in a linen coif checks her basket. The fishmonger in an ochre cap raises his crate. Near the keep, watch the baker turn with his tray. Try both the plain baker and the optional Studio costume. The four walkers still use one 56-part batch. The stalls trade six concealed crates for contrasting hems and loaded hampers at the same 51 parts.

A warning for the owner starts the walk to shelter immediately. Withdrawing it mid-step used to switch the supporting foot even without advancing time. The stride now keeps its position on the same path while the shoulders turn. There are no new listeners, lights, commands, trades, persistent changes or army actions.

## Reproduce offline

Use Lune 0.11.2 and Rojo. Run `npm run verify:kingsmarch` at the root. For a focused pass use `lune run roblox/scripts/<name>.luau` with these names.

- `village-life-check` checks sphere and cylinder dimensions plus contact at the hat, coat, sleeves, timber, hips and boots throughout a street walk and interrupted evacuation. It also drops and restores a simulated warning mid-stride at 30, 60 and 120 Hz, measures all 56 parts before time advances and limits the first shoe step.
- `baker-bell-check` checks levels 0 through 20, including six canopy supports, the hanging display, counter clearance, six street sightlines and the bell prompt.
- `baker-sculpt-check`, `baker-gallery-check` and `court-yard-check` cover the optional costume, its fallback and the walking lanes.

## Open checks

In an unpublished Studio place, compare the hats and hems at low graphics, check the sleeve against the plank from both sides and look for clipping in the turns. Check the prompt and frame pacing on a narrow phone. Use isolated fixtures to compare the owner and a visitor during a warning and a withdrawal. Never send a real march for this check. Simulated geometry and camera studies cannot establish Studio appearance, physical device performance or live multiplayer behavior.
