# The iron and the bell

December 26, 2026 · `feat/merlin-siege-codex` · follows [Market day](../market-day/HANDBACK.md) at `2daf19be9`

## What to play

- At the market, read **The Baker’s Bell**. The lower shelf is for this watch. The wrapped loaf is for the next. Cast **Far Sight**, compare the flooded ford with the repair and the ride, then pick **Take ford** or **Wait 2:00**. Ring the bell and open the stores. Rewind to try the other road. Check the shelf before looking for Rhys’s oar. Both the in-scene buttons and the footer use the same actions. These are private story choices.
- Walk to the crossing from Merlin. Look over the parapet, then walk along the bank toward the moored punt. There should be water under the boat, broken ripples near the hull and a connected flock overhead. The crossing still uses its existing floor. Nothing here provides a new way to travel or reveals another player.
- Finish both qualifying practice rides. Choose **Arthur’s Bolt**. Look for the first change, then place the bolt. Watch Arthur look toward the gate and turn back to the reader. His hands, shoulders, hair and face are cut from solids that retain their dimensions in Roblox. The handoff is a story beat. There is no item, order or change to the battle outcome.
- In an isolated warning fixture, interrupt a villager mid-stride, during a turn and while offering a load. Withdraw the warning quickly. The owner’s walkers keep their footing, start moving immediately and lower their goods. The first prototype rewound the interrupted turn just before the errand resumed. A turn now fades once while a straight walking stride can be retraced.

## Checks

Run `npm run verify:kingsmarch` from the repository root with Lune 0.11.2 and Rojo on PATH. For a focused check use `lune run roblox/scripts/<name>.luau`.

- `village-life-check` samples 13 interruptions at 30, 60 and 120 Hz, including the end of the return after a short warning. The previous first-warning jump reached 1.25 studs. The new sampled maximum was below 0.001. The same 56 parts move in one batch.
- `arthur-vision-check` checks the grip, gaze, solid contacts, page seams, camera bounds and reduced motion across 408 poses with at most 115 parts. Widths range from 212 to 432 pixels.
- `baker-ring-check` and `baker-bell-check` test the two travel times, both verdicts, rewind, 42 panel widths, all 21 market levels and the same 51 market pieces.
- `saltmarsh-road-check`, `saltmarsh-current-check` and `marsh-gulls-check` cover the boardwalk and shoreline, 240 current updates and 1,152 bird poses. Three water pieces, 20 ripple pieces and 24 bird pieces remain. The only server edit is public scenery in SaltmarshRoad. No command, persistence, visibility or collision rules changed.

## Still open

The checks use simulated time, projected bounds and local fixtures. In an unpublished Studio place, compare the working camera, clipping, small lettering, weather and low graphics. Try the mill with a finger on a phone, check frame pacing and compare a visitor with the owner in separate clients. Use fixtures for alerts and never send a real army. Newcomer comprehension, phone acceptance and multiplayer play remain open.
