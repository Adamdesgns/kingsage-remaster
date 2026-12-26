# Last watch at Saltmarsh

December 26, 2026 · `feat/merlin-siege-codex` · follows [Rhys’s landing](../rhys-landing/HANDBACK.md) at `da99829a85e646dde3b358ca93404d2325523d00`.

## Two fixes to check

- **Merlin’s book.** A choice released just after leaving Merlin could still turn a page before the next interruption check. Road choices, story links, illustrated actions, the Ring Fort shortcut and Second Sight now use the existing readiness and range checks at release. Old page callbacks cannot dismiss the next conversation. The oar remains public and the baker’s rack keeps its own check.
- **Rhys’s punt.** A water sheet can disappear and return lower between animation ticks. With a 0.015 stud drop, a keel corner cleared the surface. The boat now samples the current height of the same sheet each update. It keeps the existing 20 Hz ceiling, one movement batch and no extra parts or searches.

## Offline reproduction

Run from the repository root with Lune 0.11.2 and Rojo on PATH.

1. `lune run roblox/scripts/merlin-story-check.luau` exercises six delayed releases, a visitor stepping beyond the oar, fresh pages and unchanged practice call counts. The first release left the old book open on the parent.
2. `lune run roblox/scripts/moored-punt-check.luau` checks the original waterline, 90 lowered poses without an intervening heartbeat during detachment, restoration and a separate loss that the renderer observes. The original four-corner clearance limits apply throughout.
3. `npm run verify:kingsmarch` runs the repository gates. No server code, authority, real orders, saves or camera checks changed.

## Open play checks

In an isolated unpublished place, hold a choice while walking away and release it just outside the prompt radius. Reopen and confirm one tap advances one page. Try the carving as a visitor. From the boards, check the hull through a full swell, then leave and return with streaming enabled. Confirm phone touch, frame pacing and the owner/visitor split in actual multiplayer. The offline fixtures simulate input and streaming. They cannot establish Studio appearance or human acceptance.
