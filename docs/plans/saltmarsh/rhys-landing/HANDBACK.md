# Rhys’s landing

December 26, 2026 · `feat/merlin-siege-codex` · follows [The iron and the bell](../the-iron-and-the-bell/HANDBACK.md) and the interrupted turn fix at `8fe0f9b08`

## What to play

- Open **The Guest at the Bridge** in Merlin’s book. Trace the makers’ marks, try both wrong invitations and seat Rhys. The gate and oar now sit on individual stones in the same order as the choices. Follow the final clue to **Read the carving** at Saltmarsh. Check the two blades against their own shafts above the chair.
- From the keep, walk along the causeway. Just before the bridge, follow the worn verge by the chair onto the boards. Look across the reed beds and back at the watchtower. The shaded alders have joined crowns. Four gently sloping bars interrupt the edge of the channel. The two wear marks and four bars reuse pieces from the bank rushes. All are inert. The existing floor, ranks and road remain in place.
- Watch the moored punt from the boards during a full swell. Check the keel, deck, folds of cloth and tie line. The renderer now waits for the correct water surface and limits combined pitch, roll and rise. The boat stays decorative.
- In **The Silver Pennant**, cast Slow Time. Lower at red, silver and gold on separate attempts. Compare the chosen time through contact, recovery and the view from the stands. Rewind and check the three times return. Both stories now fill the subtitle on every page. The simulated book rejects missing text on initial assignment.
- Use an isolated stable fixture to change 85 horses to 84, then restore the count. The horses that remain should keep walking or grazing. Vacated stalls, lost ownership and a different world do not inherit those poses. No live horse order is needed.

## Offline checks

Run `npm run verify:kingsmarch` with Lune 0.11.2 and Rojo on PATH. For one fixture, run `lune run roblox/scripts/<name>-check.luau`.

- `merlin-story`, `supper-scene` and `pennant-scene` cover the book interactions, labels, seven bridge widths and the spectator view.
- `saltmarsh-road`, `saltmarsh-banks`, `saltmarsh-woodland` and `saltmarsh-current` check rush roots, 183 trail samples, wet and dry edges, 180 route clearances, both world layouts and 240 current updates. The banks still use 65 pieces and the hillside trees use 48.
- `moored-punt` checks all four floor corners at 721 poses, then 91 more on a changed surface. The old centre-only check missed 448 dry-corner poses. The same 20 Hz ceiling and single movement batch apply.
- `paddock-motion` checks pose continuity and reset with at most 80 moving parts. The original count change displaced a surviving horse part by 4.28 studs.

## Still open

No new mechanic, remote, server rule, real order, persistence, ownership or visibility change. Server edits only dress public scenery. The offline geometry and replay fixtures cannot establish real device frame time or Studio appearance. In an unpublished place, check the clue on a narrow phone, approach from both directions at dusk and compare a visitor’s view with the owner’s. Check shadows, the waterline at low graphics, streaming and frame pacing. Studio, phone, multiplayer and human acceptance remain open.
