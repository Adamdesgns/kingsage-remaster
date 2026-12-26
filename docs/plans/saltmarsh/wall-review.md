# Ring Fort | Walk the wall

On the free Practice siege board, try the default routes. After the last event, choose **Walk the wall**. Switch from Vanguard to Riders. Both towers can fall while the wall still stops the Riders. **Full report** returns to the same place in the report.

Choose **Add GATE turn for Riders**. This changes the draft only. Keep the east tower and the next bend. Retry the plan. The original holds with 23 practice troops lost. The revised attack takes the fort with 15 lost. Use **Undo GATE turn** to recover the old line. An extra turn can draw more fire on other routes.

## Offline checks

* Run `node --experimental-strip-types --test server/test/merlin-trial.test.ts` for the actual resolver and simulated controls. Change orientation, edit the Archers before undoing the Riders, interrupt the board and retry.
* Run `npm run check:practice-client` for the optional carving, a shut gate, a full line, a protected target and a retry in which no Riders reach the wall. The fixture projects 96 views from 11 reports. The engine tests distinguish a gatepost at 56 from a miss at 56.02 and cover a short barricade graze.
* Run `lune run roblox/scripts/merlin-story-check.luau --rowan` for the carpenter. The old question covered the plane in 41 of 41 sampled portrait frames. The new question and answers leave the moving tool visible from the test camera. Try **Look** and **Back** before casting True Sight.

These checks use simulated inputs and projected geometry. Real Studio rendering, physical touch and unaided player understanding still need observation. Keep the walkthrough for a guided repeat after the first visit.
