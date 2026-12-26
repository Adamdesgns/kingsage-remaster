# Watch fires at Saltmarsh

The incoming call replaces the stores row. The village, bearing and estimated arrival remain visible during a recall decision. The brazier signals a sighting, the green pennant a possible return, the portcullis contact and the swords a field. Each has a text action. The ordinary call works if the art is missing.

Without a timely recall, **See troops** reads the threatened village's current roster. It lists units at home, including noncombatants. It never orders a sortie or counts troops on the road. Changing sightings or losing the village closes the roll. A recall requires a fresh confirmation for the same column. A press held while the call is replaced or hidden cannot be used when it reappears.

## Reproduce offline

- Run `npm run check:marches` with Lune on PATH. Hold a waiting march across another battle taking priority. Hold a recall across a table visit. Both used to issue orders on release. Repaint only the countdown and the held input should still work. Try the roster from a second holding, loss of ownership, an absent crest and a failed face.
- The layout check uses six simulated viewport and inset cases. In the old layout the field call was 34 pixels tall behind the table. The new 52-pixel call has its own row above the tabs. A roster expands it by 40 pixels on foot. The checks project bounds and measure clearance for two minimum-height notices. They cannot measure native text wrapping.
- Run `npm run check:client-audit` to reproduce two refused orders arriving after a warning. Run `lune run roblox/scripts/studio-watch-check.luau` to check both visible label formats, clipping, cancellation and redaction. Run `npm run verify:kingsmarch` before a checkpoint.

## Still to observe

Use the [local Studio route](../HANDBACK.md) on an unpublished place. Have one simulated seat scout and send a column through the woods. Interrupt a lesson on the defender, check the roster, rotate to landscape and open the table. Observe whether the call is legible when contact occurs and which action the defender thinks it offers. Keep a third seat idle and verify it sees no private warning. Measure dispatch and first readable frame separately. Test a longer place name, two wrapped notices, a physical phone and uncoached play. No Studio, device or player sign-off is implied.
