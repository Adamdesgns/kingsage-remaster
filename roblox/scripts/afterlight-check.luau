--!strict
-- Resolve the two dispatch times with game-core, then play the actual
-- book. No simulated clock can make a call land while the reader thinks.
local process, serde = require("@lune/process"), require("@lune/serde")
local Beacon = require("../src/client/BeaconMemory")
local Story = require("../src/client/MerlinStory")
local result = process.exec("node", {"--experimental-strip-types","--input-type=module","-e",[[
	import { MERLIN_BEACON, MERLIN_MEMORY } from './packages/game-core/src/merlin.ts';
	import { watchWindow, recallSchedule } from './packages/game-core/src/warfare.ts';
	const first = 10000, checked = 12000;
	const { earliestMs } = watchWindow(MERLIN_MEMORY.road.arrivalMs);
	const turned = recallSchedule(-3000, first), late = recallSchedule(-3000, checked);
	const oak = recallSchedule(1000, checked);
	console.log(JSON.stringify({memory: MERLIN_BEACON, delay: checked-first, remaining: earliestMs-checked,
		riding: turned.homeMs-checked, early: earliestMs-turned.homeMs, short: late.homeMs-earliestMs,
		oak: oak.elapsedMs, ash: late.elapsedMs, spare: earliestMs-oak.homeMs}));
]]})
assert(result.ok, result.stderr)
local f = serde.decode("json",result.stdout)
local memory, time = f.memory, Story.time
local function begin()
	return assert(Beacon.begin(memory,time))
end
local b, other = begin(), begin()
local function act(id: string)
	assert(b.choose(id),"missed " .. id)
	return b.page()
end
local function unchanged(id: string)
	local before = b.page()
	assert(not b.choose(id), "illegal action " .. id)
	local after = b.page()
	assert(after.prompt == before.prompt and after.line == before.line and after.afterlight == before.afterlight)
end
local function has(p, word)
	return string.find(p.line .. " " .. p.prompt,word,1,true) ~= nil
end
local function scene(stage)
	local p = b.page()
	assert(p.afterlight == stage and #p.actions <= 3 and not p.lit and not p.clock)
	assert(not p.routes and not p.marches and not p.watchReports)
	return p
end
for i=1,3 do
	unchanged("afterlight")
	for _, id in {"oak","ash"} do
		local p = act(id)
		if i ~= 3 or id ~= "ash" then
			assert(not p.offerAfterlight)
			unchanged("afterlight")
			act("retry")
		else
			assert(p.offerAfterlight, "no way to revisit the silent signal")
		end
	end
	if i < 3 then act("earlier") end
end
local original = serde.encode("json",memory)
for _=1,2 do
	act("afterlight")
	local quiet = scene("silence")
	assert(has(quiet,time(f.delay)) and has(quiet,"No answer"))
	assert(not has(quiet,"returning") and not has(quiet,"11s") and not has(quiet,"riding out"))
	for _, key in {"earlier","retry","resetBell","oak","ash","readHome","chooseOak","chooseAsh"} do unchanged(key) end
	for _, wrong in {"assumeTurn","assumeLoss"} do
		act(wrong)
		assert(has(scene("silence"), "silence"))
	end
	act("tracks")
	local marching = scene("turn")
	assert(has(marching,"On the March") and has(marching,time(f.riding)) and has(marching,time(f.remaining)))
	unchanged("tracks")
	act("countHome")
	assert(has(scene("turn"),"still riding"))
	act("readHome")
	local arrived = scene("home")
	assert(has(arrived,time(f.early)) and has(arrived,"12"))
	unchanged("countHome")
	act("otherNight")
	local lost = scene("lost")
	assert(has(lost,time(f.oak)) and has(lost,time(f.ash)) and has(lost,time(f.remaining)))
	unchanged("tracks")
	act("chooseAsh")
	assert(has(scene("late"),time(f.short)) and has(b.page(),"could"))
	unchanged("chooseOak")
	act("retrySpark")
	assert(scene("lost").line == lost.line)
	act("chooseOak")
	local safe = scene("oak")
	assert(has(safe,"7") and has(safe,time(f.spare)) and has(safe,"hook"))
	unchanged("retrySpark")
	assert(other.page().moment == 1 and not other.page().lit and not other.page().afterlight)
	act("againLight")
	assert(b.page().offerAfterlight and b.page().lit=="ash")
end
assert(serde.encode("json",memory)==original)
act("resetBell")
assert(b.page().moment == 1 and not b.page().afterlight and not b.page().lit)
print("PASS  two silent recalls, 11s still riding, early and late turn, replay, isolation and stale actions")
-- Prove that the book consults both moments instead of filling in numbers from this example.
local edited = serde.decode("json",original)
for _, clock in edited.moments do
	clock.ash.count, clock.oak.count = 19,5
	clock.oak.returnMs += 500
	clock.oak.marginMs -= 500
end
b = assert(Beacon.begin(edited,time))
act("earlier"); act("earlier"); act("ash"); act("afterlight"); act("tracks")
assert(has(scene("turn"),"19"))
act("readHome"); act("otherNight")
assert(has(scene("lost"),"11.5s"))
act("chooseOak")
assert(has(scene("oak"),"5") and has(scene("oak"),"1.5s"))
edited.moments[2].ash.marginMs = 1
assert(Beacon.begin(edited,time)==nil)
print("PASS  supplied counts, half-second variation and inconsistent clock rejection")
