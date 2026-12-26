# The Last Banner

At the War Table choose **Play as Merlin**. Cast Second Sight and turn the Riders at the gate with Waylight. At **Arthur’s Bolt** choose Riders and Gate. Choose **Lead the Archers**. Touch a numbered turn on the map or use the buttons beside it. Choose both turns, then cast Waylight. **Change line** keeps both choices for another try. **Back to Arthur** restores the two rides. Leaving the lesson restores the separate practice draft.

Arthur already captured Ring Fort. Can you bring more of the fourteen Archers home? Turning at either tower leaves seven. Gate then Middle leaves nine. Gate then Left or Right leaves eleven. Compare the gold standard and the returned losses. Only the Archers change. The server resolves a fresh practice plan without storing progress, spending troops or dispatching a march.

## Checks

- Run `node --experimental-strip-types --test server/test/merlin-trial.test.ts` with Lune on PATH. The nine plans use the siege resolver. The simulated client covers portrait, landscape, stale controls, missing art, lost and mismatched replies and restored drafts. Moving past a physical lesson’s range before sending or receiving used to leave a brief window for a cast. Check both directions and the interruption before the next poll.
- Run `npm run check:practice-client` to check the barricade, both flanks, hidden and detached views, reduced motion and 387 projected poses. The six targets must sit above the gate and include the printed numbers inside their tap regions.
- Run `npm run verify:kingsmarch` before a branch checkpoint.

## Still to observe

Use the [Studio handback](../HANDBACK.md) with simulated seats. During a guided repeat, compare the lowered standard at the timber with the two upright crossings. Turn a physical phone mid-cast, leave the prompt while waiting, and interrupt the lesson with a warning. Confirm with a new player that the map explains how a victorious attack can still leave Archers behind. Offline simulations cannot verify rendering, touch comfort or understanding.
