--!strict
-- lune run roblox/scripts/war-table-check.luau
-- Exercise actual War/Map buttons through QueueCommand without starting
-- the rest of the LocalScript. This checks interaction, not Studio layout.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local source = fs.readFile("roblox/src/client/init.client.luau")
local function section(first: string, after: string): string
	local start = assert(source:find(first, 1, true), "Missing " .. first)
	local stop = assert(source:find(after, start, true), "Missing " .. after)
	return source:sub(start, stop - 1)
end
local scriptText = table.concat({
	"local buildTablePanel, tablePanel, myVillage; local inTableView, activeTab = true, 'war'; local inBattleView = false",
	section("local function myKingdomId(", "local gui = Instance.new"),
	section("local function makeLabel(", "\nend") .. "\nend",
	section("local attackPlan:", "local function openTableView("),
	section("local function exitBattle()", "-- WALK THE FIELD"),
	section("local watchRecallId:", "-- One listener also handles"),
	section("battleCall.Activated:Connect(function(", "-- QA/demo hook, twin"),
	section("local seenReports:", "local function economyForVillage("),
	section("local function tick(rows:", "task.spawn(function()"),
	"enterBattle = function(battle) inBattleView = true; recordEntry(battle.id); return true end",
	"return buildTablePanel, refreshBattleCall, function(view) inTableView, inBattleView = view, false end, exitBattle, announceNewReports, tick, function(face) watchCall.face = face end",
}, "\n")

local home: any = { id = "home", name = "Keep", x = 4, y = 4, kingdomId = "ours", isCapital = true,
	army = { spear = 13, archer = 7, ram = 1, scout = 3, noble = 2 } }
local travel = { baseSeconds = 10, perTile = 1, referenceSpeed = 18, woodsPercent = 150,
	speeds = { spear = 18, archer = 18, ram = 36, noble = 54 } }
local snapshot: any = {
	kingdom = { id = "ours" },
	world = { width = 50, height = 50, kingdoms = {
		{ id = "theirs", name = "Hill" }, { id = "other", name = "Fen" },
	}, villages = {
		home,
		{ id = "unknown", name = "Harbor", kingdomId = "theirs", x = 9, y = 4 },
		{ id = "salt", name = "Saltmarsh", kingdomId = "theirs", x = 14, y = 4 },
	} },
	scoutReports = { { id = "scout1", targetKingdomName = "Hill", targetVillageId = "salt", targetVillageName = "Saltmarsh", observedArmy = { spear = 5 } } },
	attackTravel = travel,
}

-- Hold only the live panel. A captured callback can still be invoked after
-- rebuild to simulate a second activation already queued on the old button.
local objects: { any } = {}
local function newInstance(class: string): any
	local obj: any = { ClassName = class, Activated = {} }
	if class == "ScrollingFrame" then obj.CanvasPosition = rb.Vector2.zero end
	function obj.Activated:Connect(callback) obj.click = callback end
	function obj:FindFirstChild(name)
		for _, item in objects do
			if item.Parent == self and item.Name == name then return item end
		end
		return nil
	end
	function obj:SetAttribute(key, value) self[key] = value end
	function obj:GetAttribute(key) return self[key] end
	function obj:IsA(name) return self.ClassName == name end
	function obj:Destroy() table.clear(objects) end
	table.insert(objects, obj)
	return obj
end
local function button(label: string): any
	for _, obj in objects do
		if obj.ClassName ~= "TextButton" then continue end
		local name = obj.Parent:FindFirstChild("Name")
		if obj.Text == label or obj.Name == label or (name and name.Text:find(label, 1, true)) then return obj end
	end
	return nil
end
local function press(label: string)
	local obj = assert(button(label), "Missing button " .. label)
	obj.click()
end

local now = 100
local requests: { any } = {}
local messages = {}
local function hasText(text: string): boolean
	for _, obj in objects do
		if obj.Text and obj.Text:find(text, 1, true) then return true end
	end
	return false
end
local timers: { () -> () } = {}
local queued: (() -> ())? = nil
local suspend = false
local function noop() end
local banner: any = { Activated = {}, InputBegan = {} }
local entries = {}
local input = { InputBegan = {} }
function input.InputBegan:Connect(callback) input.down = callback end
function banner.Activated:Connect(callback) banner.click = callback end
function banner.InputBegan:Connect(callback) banner.down = callback end
local environment = {
	battleCall = banner,
	UserInputService = input, BattleScene = { stop = noop }, refreshHudModeVisibility = noop, refreshLocalPromptAvailability = noop,
	recordEntry = function(id) table.insert(entries, id) end,
	Buildings = require("../src/shared/Buildings"), MarchBriefing = require("../src/shared/MarchBriefing"),
	-- The fixture uses decimal seconds for world timestamps.
	TimeUtil = { isoToEpoch = tonumber }, nowServerSeconds = function() return now end,
	MarchMap = { draw = noop }, practiceSiege = { hide = noop },
	MerlinStory = require("../src/client/MerlinStory"), OrderFeedback = require("../src/shared/OrderFeedback"),
	latest = { snapshot = snapshot, status = "online" }, panelRows = {}, resourceBar = { Visible = false },
	camera = { ViewportSize = rb.Vector2.new(390, 844) },
	GuiService = { GetGuiInset = function() return rb.Vector2.zero, rb.Vector2.zero end },
	Instance = { new = newInstance }, Color3 = rb.Color3, Vector2 = rb.Vector2, Enum = rb.Enum,
	UDim = rb.UDim, UDim2 = rb.UDim2, addCorner = noop, addStroke = noop, toast = function(line) table.insert(messages, line) end,
	os = { clock = function() return now end },
	task = {
		spawn = function(callback)
			if suspend then queued = callback else callback() end
		end,
		defer = function(callback) callback() end,
		delay = function(_, callback) table.insert(timers, callback) end,
	},
	queueCommand = { InvokeServer = function(_, request)
		table.insert(requests, request)
		return { ok = true, message = "Accepted" }
	end },
}
local refresh, paintWatch, setTable, leaveField, announce, tick = luau.load(scriptText, { environment = environment, debugName = "WarTable" })()
do
	-- Reading down the War tab as the 34s woods march comes into sight.
	-- The defender gets only the rounded private window, never an army ID.
	local viewport, start = environment.camera.ViewportSize, now
	environment.camera.ViewportSize = rb.Vector2.new(844, 390)
	local function body()
		return assert(button("war").Parent.Parent:FindFirstChild("Body"))
	end
	now = start + 21.999
	refresh()
	body().CanvasPosition = rb.Vector2.new(0, 180)
	press("War")
	assert(body().CanvasPosition.Y == 180, "a quiet tab lost the reader's place")
	now = start + 24.999
	snapshot.watchReports = { { targetVillageId = "home", direction = "N", status = "approaching",
		earliestArrival = "130", latestArrival = "135" } }
	paintWatch()
	refresh()
	assert(not banner.Visible and hasText("WATCH FIRES") and hasText("5–11s") and body().CanvasPosition.Y == 180)
	local jump = assert(button("war")).click
	jump()
	assert(body().CanvasPosition.Y == 0, "tapping the active War tab did not reach the warning")
	assert(button("↑ Watch") and hasText("WATCH FIRES"))
	body().CanvasPosition = rb.Vector2.new(0, 180)
	jump()
	assert(body().CanvasPosition.Y == 180, "a retired warning moved the new panel")
	local current = assert(button("↑ Watch")).click
	setTable(false)
	current()
	assert(body().CanvasPosition.Y == 180, "a hidden table still accepted a tap")
	setTable(true)
	press("Map")
	assert(button("War  !") and not button("↑ Watch"), "inactive War tab lost its danger marker")
	press("War  !")
	assert(body().CanvasPosition.Y == 0 and button("↑ Watch"))
	body().CanvasPosition = rb.Vector2.new(0, 180)
	local cleared = assert(button("↑ Watch")).click
	snapshot.watchReports = nil
	cleared()
	assert(body().CanvasPosition.Y == 180, "a cleared warning moved the panel")
	assert(#requests == 0 and #entries == 0, "reading a warning sent an order or entered a battle")
	environment.camera.ViewportSize, now = viewport, start
	print("PASS  active War tab reaches a watch on demand, keeping scroll for quiet, retired and cleared alerts")
end
do
	-- No fresh heartbeat. The six-second confirmation should retire on
	-- the clock without silently eating taps for the rest of this poll.
	local start = now
	local large = { id = "first", kind = "attack", kingdomId = "ours", status = "outbound",
		fromVillageId = "home", targetVillageId = "salt", route = "woods", army = { axe = 9 },
		departedAt = "100", arrivesAt = "134" }
	snapshot.marches = { large }
	now = 104
	refresh()
	press("Recall")
	local held = assert(button("RECALL - sure?"))
	local body = button("war").Parent.Parent:FindFirstChild("Body")
	body.CanvasPosition = rb.Vector2.new(0, 180)
	now = 109.999
	tick(environment.panelRows, now, "  ")
	assert(button("RECALL - sure?") == held)
	now = 110
	tick(environment.panelRows, now, "  ")
	assert(button("Recall") and not button("RECALL - sure?"), "expired confirmation left a dead button")
	assert(button("war").Parent.Parent:FindFirstChild("Body").CanvasPosition.Y == 180)
	held.click()
	press("Recall")
	assert(#requests == 0 and button("RECALL - sure?"))
	press("RECALL - sure?")
	assert(#requests == 1 and requests[1].marchId == large.id)
	table.clear(requests)
	press("Recall")
	now = 116
	press("RECALL - sure?")
	assert(button("Recall") and #requests == 0 and messages[#messages]:find("expired"),
		"a tap between the confirmation deadline and the next tick was lost")
	now = 133.75
	refresh()
	press("Recall")
	local late = assert(button("RECALL - sure?")).click
	now = 134
	tick(environment.panelRows, now, "  ")
	late()
	assert(not button("Recall") and not button("RECALL - sure?") and #requests == 0,
		"a column at the walls was still offered for recall")
	snapshot.marches, now = nil, start
	print("PASS  expired and committed recall controls retire without a heartbeat, fresh confirmations still work")
end
do
	-- At 114.5 the larger column can only tie the earliest arrival.
	-- A smaller force still has time until 116. No new poll is needed.
	local start = now
	snapshot.watchReports = { { targetVillageId = "home", direction = "W", status = "approaching",
		earliestArrival = "120", latestArrival = "125" } }
	snapshot.marches = {
		{ id = "large", kind = "attack", kingdomId = "ours", status = "outbound", fromVillageId = "home",
			targetVillageId = "salt", army = { axe = 9 }, departedAt = "109", arrivesAt = "143" },
		{ id = "small", kind = "attack", kingdomId = "ours", status = "outbound", fromVillageId = "home",
			targetVillageId = "unknown", army = { axe = 5 }, departedAt = "112", arrivesAt = "146" },
	}
	now = 114
	refresh()
	press("9 bound for Saltmarsh")
	local large = assert(button("Turn back?"))
	now = 114.499
	tick(environment.panelRows, now, "  ")
	assert(button("Turn back?") == large)
	now = 114.5
	tick(environment.panelRows, now, "  ")
	assert(not button("Turn back?") and button("5 bound for Harbor"), "stale relief hid the smaller timely force")
	large.click()
	press("5 bound for Harbor")
	assert(#requests == 0)
	press("Turn back?")
	assert(#requests == 1 and requests[1].marchId == "small")
	now = 116
	tick(environment.panelRows, now, "  ")
	assert(not button("5 bound for Harbor") and button("Recall"), "late relief and ordinary recall were conflated")
	table.clear(requests)
	snapshot.watchReports, snapshot.marches, now = nil, nil, start
	print("PASS  relief switches at the precise tie, requires new consent and expires before ordinary recall")
end
refresh()
do
	local harbor = snapshot.world.villages[2]
	local retired = assert(button("Scout")).click
	press("Inspect")
	retired()
	assert(#requests == 0, "a retired destination row sent a scout")
	local old = assert(button("Scout")).click
	harbor.kingdomId = "other"
	old()
	assert(#requests == 0, "Scout crossed a change of ruler")
	refresh()
	old()
	assert(#requests == 0, "an old inspection sent a scout")
	local current = assert(button("Scout")).click
	environment.latest.status = "offline"
	paintWatch()
	environment.latest.status = "online"
	paintWatch()
	current()
	assert(#requests == 0, "a held scouting order crossed a disconnect")
	refresh()
	-- The roster changed but enough spies remain for a second launch.
	local withThree = assert(button("Scout")).click
	home.army.scout = 2
	withThree()
	assert(#requests == 0 and messages[#messages]:find("Review"), "retired spy count dispatched a second party")
	refresh()
	press("Scout")
	assert(#requests == 1 and requests[1].kind == "scout" and requests[1].targetVillageId == "unknown"
		and requests[1].expectedOwner == "other" and requests[1].quantity == 1 and requests[1].expectedScouts == 2)
	table.clear(requests)
	harbor.kingdomId = "theirs"
	press("Back")
	press("Scout")
	assert(#requests == 1 and requests[1].expectedOwner == "theirs" and requests[1].expectedScouts == 2)
	table.clear(requests)
	local replenished = assert(button("Scout")).click
	snapshot.marches = { { kind = "scout", id = "new-spy", kingdomId = "ours", status = "outbound",
		fromVillageId = "home", targetVillageId = "unknown", arrivesAt = tostring(now + 12) } }
	replenished()
	assert(#requests == 0 and messages[#messages]:find("Review"), "a replacement spy hid a departure")
	refresh()
	assert(hasText("Scout party on the road"))
	press("Scout")
	assert(#requests == 1 and requests[1].expectedDepartures["new-spy"] and requests[1].expectedScouts == 2)
	table.clear(requests)
	home.army.scout = 0
	refresh()
	press("Scout")
	assert(#requests == 0 and messages[#messages]:find("On the March"), "an outbound spy was treated as missing")
	snapshot.marches = { { kind = "scout", kingdomId = "ours", status = "returning",
		fromVillageId = "home", targetVillageId = "unknown", arrivesAt = tostring(now + 12) } }
	press("Scout")
	assert(#requests == 0 and messages[#messages]:find("return"), "an absent scout was sent or treated as missing")
	snapshot.marches[1].fromVillageId = "another"
	press("Scout")
	assert(#requests == 0 and messages[#messages]:find("Train spies"), "another keep promised a returning spy")
	home.army.scout, snapshot.marches = 3, nil
	press("Inspect")
	print("PASS  retired scout buttons yield to new panels, changed rulers and reconnect, fresh scouts still ride")
end
assert(not button("Review") and not button("Send now"), "Unscouted target offered an attack")
press("Back")
press("Plan")
-- Keep the observation clock running on both copies while the network
-- is quiet. Passage of time alone must not decide whether intel is usable.
do
	local intel = snapshot.scoutReports[1]
	intel.createdAt = tostring(now - 44)
	refresh()
	local review = button("Review")
	assert(hasText("Scout saw Hill  ·  44s ago") and hasText("seen 44s ago"), "a whole march old still reads as just now")
	tick(environment.panelRows, now + 15, "  ")
	assert(hasText("Scout saw Hill  ·  59s ago") and hasText("seen 59s ago"))
	tick(environment.panelRows, now + 16, "  ")
	assert(hasText("seen 1 min ago") and not hasText("59s ago") and button("Review") == review)
	intel.createdAt = "bad date"
	refresh()
	assert(hasText("seen time unknown"))
	intel.createdAt = tostring(now + 5)
	refresh()
	assert(hasText("seen time unknown") and not hasText("seen just now"))
	intel.createdAt = tostring(now - 3600)
	refresh()
	assert(hasText("seen 1 h ago") and button("Review"))
	press("Review")
	snapshot.scoutReports = {}
	refresh()
	assert(not button("Send now") and not button("Review") and not hasText("Scout saw Hill"))
	snapshot.scoutReports = { intel }
	refresh()
	assert(button("Review") and not button("Send now"), "an absent report silently revived approval")
	print("PASS  report age ticks without a rebuild or expiry, but losing the report cancels approval")
end
press("Review")
assert(hasText("Every fighter here") and not hasText("trees cost"))
press("21 march")
press("Review")
assert(hasText("road saves 10s") and not hasText("Every fighter here"))
press("Woods")
press("Review")
assert(button("Send now") and #requests == 0, "Review must not dispatch")
assert(hasText("trees cost 10s") and hasText("Merlin") and not hasText("different ruler"))
local captured = assert(button("Send now")).click
snapshot.world.villages[3].kingdomId = "other"
refresh()
captured()
assert(#requests == 0 and button("Review"), "Reused approval for a new owner")
press("Review")
assert(hasText("different ruler"))
assert(hasText("Scout saw Hill") and hasText("Map shows Fen"), "the old observation lost its ruler")
assert(hasText("Scout saw Hill  ·  1 h ago") and not hasText("Map shows Fen  ·  1 h ago"))
assert(hasText("Scout saw Hill") and hasText("Current map: Fen"), "the historical card lacks the current map name")
snapshot.scoutReports[1].id = "scout2"
refresh()
assert(button("Review"), "Reused approval for new intelligence")
snapshot.world.villages[3].kingdomId = "unknown"
refresh()
assert(hasText("Scout saw Hill") and not hasText("Current map:") and not hasText("Map shows"))
snapshot.world.villages[3].kingdomId = "theirs"
refresh()
assert(not hasText("Map shows Fen") and not hasText("Current map: Fen"))
assert(hasText("Scout saw Hill"))
press("Review")
home.army.ram = 0
refresh()
assert(button("Review"), "Reused approval with fewer troops guarding home")
home.army.ram = 1
press("Review")
travel.woodsPercent = 140
refresh()
assert(button("Review"), "Reused approval with a new ETA")
travel.woodsPercent = 150
refresh()
press("Review")
print("PASS  Merlin uses known facts and a change of ruler, report, time or guard disarms the order")
assert(button("9 march") and button("12 guard"), "Partial force did not preserve the home guard")
assert(button("Woods").Text:find("0:30", 1, true), "A ram left at home slowed the march")
print("PASS  scout gate, target selection, half muster, home guard and woods ETA")

-- Troops trained during a lost reply can restore the same force count.
-- A new departure to this castle is still a reason to look again.
do
	local first = assert(button("Send now")).click
	snapshot.marches = { { id = "another", kind = "attack", kingdomId = "ours", fromVillageId = "home",
		targetVillageId = "salt", status = "complete" } }
	refresh()
	first()
	assert(button("Review") and not button("Send now") and #requests == 0, "unseen attack kept prior approval")
	snapshot.marches[1].status = "outbound"
	snapshot.marches[1].army = { axe = 7 }
	snapshot.marches[1].arrivesAt = tostring(now + 20)
	refresh()
	assert(hasText("Another force") and button("Review"))
	press("Review")
	refresh()
	assert(button("Send now"), "an already reviewed march keeps resetting consent")
	snapshot.marches = nil
end
-- A heartbeat preserves a valid confirmation. A different roster of the
-- same size must invalidate it, even if the user still has nine fighters.
refresh()
assert(button("Send now"))
home.army.spear, home.army.archer = 15, 5
refresh()
assert(button("Review") and not button("Send now"), "Different troop mix inherited confirmation")
press("Review")
local garrison = home.army
home.army = {}
refresh()
home.army = garrison
refresh()
assert(button("Review"), "Confirmation revived after the garrison emptied")
press("Review")
snapshot.attackTravel = nil
refresh()
snapshot.attackTravel = travel
refresh()
assert(button("Review"), "Confirmation revived after the forecast disappeared")
print("PASS  heartbeat, changed roster, empty garrison and missing forecast")

for _, change in { "Road", "Woods", "Ride", "Stand down", "Approach" } do
	press("Review")
	press(change)
	assert(button("Review") and not button("Send now"), "Stale approval after " .. change)
end
press("Review")
press("Map")
assert(not button("PlanAt_home"), "Own keep offered as a target")
press("PlanAt_salt")
assert(button("Review") and not button("Send now"), "Map re-used War approval")
press("Review")
now += 9
press("Send now") -- expired even if the delayed repaint has not fired
for _, timer in timers do timer() end
assert(button("Review") and #requests == 0, "Review did not expire safely")
print("PASS  changing route, conquest, plan or tab and waiting invalidate review")

press("Review")
local early = assert(button("Send now")).click
environment.latest.status = "offline"
early()
assert(#requests == 0, "an offline confirmation launched an attack")
environment.latest.status = "online"
refresh()
assert(button("Review"), "review survived a lost connection")
local staleReview = assert(button("Review")).click
refresh()
staleReview()
assert(not button("Send now"), "a replaced review button armed the order")
press("Review")
local staleSend = assert(button("Send now")).click
refresh()
staleSend()
assert(#requests == 0 and button("Send now"), "an old panel launched the attack")
suspend = true
press("Send now")
assert(queued and #requests == 0)
environment.latest.outdated = true
assert(queued)()
assert(#requests == 0, "a queued confirmation survived an incompatible client")
environment.latest.outdated = false
refresh()
press("Review")
press("Send now")
environment.latest.status = "offline"
paintWatch()
environment.latest.status = "online"
paintWatch()
assert(queued)()
assert(#requests == 0, "a queued confirmation survived a disconnect and rejoin")
suspend = false
refresh()
assert(button("Review"))
press("Review")
local send = assert(button("Send now")).click
send()
send()
assert(#requests == 1 and button("Review") and not button("Send now"), "Double tap sent or rearmed twice")
local order = requests[1]
assert(order.kind == "attack" and order.villageId == "home" and order.targetVillageId == "salt")
assert(order.route == "woods" and order.musterDivisor == 2 and order.withNobles == false)
assert(order.expectedGuard == 12 and order.expectedOwner == "theirs" and order.expectedReport == "scout2")
assert(order.expectedTravelSeconds == 30, "the reviewed woods ETA was missing")
local army = order.expectedArmy
assert(army.spear == 7 and army.archer == 2 and army.scout == 0 and army.ram == 0 and army.noble == 0)
print("PASS  only a current review launches, including after a panel replacement or connection change")

-- Defending players only get a recall suggestion while the column can
-- still turn in time. Check timing again at the tap, between heartbeats.
snapshot.marches = { {
	id = "column", kingdomId = "ours", fromVillageId = "home", targetVillageId = "salt",
	kind = "attack", status = "outbound", route = "woods", army = army,
	departedAt = "106", arrivesAt = "180",
} }
snapshot.watchReports = { {
	targetVillageId = "home", direction = "N", status = "approaching",
	earliestArrival = "120", latestArrival = "135",
} }
refresh()
assert(not button("Practice siege") and not button("Train defense") and not button("Play as Merlin"),
	"practice must yield to a real watch warning")
press("9 bound for Saltmarsh")
assert(button("Turn back?") and #requests == 1, "Recall must require confirmation")
now = 114
press("Turn back?")
assert(not button("9 bound for Saltmarsh") and #requests == 1, "Late relief was ordered")
now = 116
snapshot.watchReports[1].earliestArrival = "130"
refresh()
press("9 bound for Saltmarsh")
press("Turn back?")
assert(#requests == 2 and requests[2].kind == "marchCancel" and requests[2].marchId == "column")
assert(requests[2].expectedRecallKey == environment.MarchBriefing.recallKey(snapshot.marches[1]))
print("PASS  watch recall checks its deadline again before sending an order")

-- An input queued on a destroyed button must never stand in for an explicit
-- second tap on the confirmation visible to the player.
local beforeRecall = #requests
press("9 bound for Saltmarsh")
snapshot.marches[1].army = { spear = 8, archer = 2 }
press("Turn back?")
assert(#requests == beforeRecall and not button("Turn back?"), "an altered column reused a warning confirmation")
snapshot.marches[1].army = army
refresh()
local firstTap = assert(button("9 bound for Saltmarsh")).click
firstTap()
firstTap()
assert(#requests == beforeRecall and button("Turn back?"), "a double tap on the old button recalled the army")
local staleConfirm = assert(button("Turn back?")).click
snapshot.watchReports[1].earliestArrival = "135"
refresh()
staleConfirm()
assert(#requests == beforeRecall, "a changed warning reused a stale confirmation")
press("9 bound for Saltmarsh")
assert(#requests == beforeRecall and button("Turn back?"))
snapshot.marches[1].status = "returning"
press("Turn back?")
assert(#requests == beforeRecall, "a returning force was recalled again")
snapshot.marches[1].status = "outbound"
refresh()
press("9 bound for Saltmarsh")
assert(#requests == beforeRecall, "the vanished warning left a recall armed")
local confirm = assert(button("Turn back?")).click
confirm()
confirm()
assert(#requests == beforeRecall + 1 and not button("Turn back?"))
print("PASS  only a fresh confirmation for the current warning recalls a still outbound column")

setTable(false)
paintWatch()
assert(banner.Visible and banner.Text:find("Recall 9"))
banner.click()
assert(banner.Text:find("Confirm") and #requests == beforeRecall + 1)
snapshot.marches[1].army = { spear = 8, archer = 2 }
banner.click()
assert(#requests == beforeRecall + 1, "changed troops reused the banner confirmation")
snapshot.marches[1].army = army
paintWatch()
banner.click()
snapshot.watchReports[1].direction = "S"
banner.click()
assert(#requests == beforeRecall + 1, "a new sighting reused old consent")
paintWatch()
banner.click()
assert(banner.Text:find("Confirm"))
environment.latest.status = "offline"
paintWatch()
assert(not banner.Visible)
environment.latest.status = "online"
paintWatch()
assert(not banner.Text:find("Confirm"))
banner.click()
snapshot.marches[2] = { id = "later", status = "awaiting_battle", targetVillageId = "salt" }
banner.click()
assert(#requests == beforeRecall + 1 and banner.Text:find("waits"), "recall opened a real battle")
snapshot.marches[2] = nil
paintWatch()
banner.click()
if banner.Text:find("Confirm") then banner.click() end
assert(#requests == beforeRecall + 2 and requests[#requests].kind == "marchCancel")
local overlapCount = #requests
local incoming = snapshot.watchReports[1]
local harbor = snapshot.world.villages[2]
harbor.kingdomId = "ours"
local contact = { targetVillageId = "unknown", direction = "E", status = "at_walls",
	earliestArrival = "110", latestArrival = "115" }
snapshot.watchReports = { contact }
paintWatch()
assert(banner.Text:find("Harbor"))
snapshot.marches[2] = { id = "arrived", status = "awaiting_battle", targetVillageId = "salt" }
banner.click()
assert(#requests == overlapCount and banner.Text:find("waits"), "an old watch tap opened an arriving battle")
local finger = { UserInputType = rb.Enum.UserInputType.Touch }
banner.down(finger)
snapshot.marches[2].id = "other-wave"
paintWatch()
banner.click(finger)
assert(#requests == overlapCount, "a finger down on a different wave opened battle")
banner.down(finger)
snapshot.scoutReports[1].id = "before-paint"
banner.click(finger)
assert(#requests == overlapCount, "an old banner opened battle before repaint")
banner.down(finger)
snapshot.scoutReports[1].id = "fresh-at-gate"
paintWatch()
banner.click(finger)
assert(#requests == overlapCount, "holding a press across a scout report change opened battle")
do
	local before = #requests
	local restored = banner.Text
	banner.down(finger)
	snapshot.battleSessions = { { id = "at-home", status = "open", defenderVillageId = "home" } }
	paintWatch()
	assert(banner.Visible and banner.Text ~= restored and banner.Text:find("Take the field"))
	snapshot.battleSessions = {}
	paintWatch()
	assert(banner.Visible and banner.Text == restored)
	banner.click(finger)
	assert(#requests == before, "held touch opened a march after a different field took and released priority")
end
banner.down(finger)
paintWatch()
banner.click(finger)
assert(#requests == overlapCount + 1 and requests[#requests].marchId == "other-wave")
assert(requests[#requests].expectedReport == "fresh-at-gate")
setTable(true)
refresh()
press("Take field")
assert(#requests == overlapCount + 2 and requests[#requests].expectedReport == "fresh-at-gate")
overlapCount += 1
setTable(false)
paintWatch()
print("PASS  a held field call cannot change reports, fresh War and banner taps carry the report in view")
local mouse = { UserInputType = rb.Enum.UserInputType.MouseButton1 }
banner.down(mouse)
environment.latest.status = "offline"
paintWatch()
environment.latest.status = "online"
paintWatch()
banner.click(table.clone(mouse))
assert(#requests == overlapCount + 1, "holding a press through reconnect opened battle")
environment.GuiService.SelectedObject = banner
for _, key in { rb.Enum.KeyCode.ButtonA, rb.Enum.KeyCode.Return, rb.Enum.KeyCode.Space, rb.Enum.KeyCode.KeypadEnter } do
	local event = { UserInputType = if key == rb.Enum.KeyCode.ButtonA then rb.Enum.UserInputType.Gamepad1 else rb.Enum.UserInputType.Keyboard, KeyCode = key }
	local before = #requests
	input.down(event)
	snapshot.marches[2].id = key.Name
	paintWatch()
	banner.click(table.clone(event))
	assert(#requests == before, key.Name .. " opened a different march on release")
	input.down(event)
	paintWatch()
	banner.click(table.clone(event))
	assert(#requests == before + 1 and requests[#requests].marchId == key.Name)
	overlapCount += 1
end
environment.GuiService.SelectedObject = nil
local second = table.clone(finger)
banner.down(finger)
banner.down(second)
banner.click(finger)
assert(#requests == overlapCount + 1, "a replaced finger fired the current action")
banner.click(second)
assert(#requests == overlapCount + 2, "an old finger consumed the current tap")
overlapCount += 1
print("PASS  held controller and keyboard presses cannot change orders, fresh presses and touches still work")
snapshot.marches[2] = nil
snapshot.watchReports = { contact, incoming }
paintWatch()
assert(banner.Text:find("Keep") and banner.Text:find("Recall 9"), "a blocked gate hid a timely recall at the keep")
banner.click()
assert(banner.Text:find("Confirm") and banner.Text:find("Keep"))
do
	local before = #requests
	banner.down(finger)
	setTable(true)
	paintWatch()
	assert(not banner.Visible)
	setTable(false)
	paintWatch()
	assert(banner.Visible and not banner.Text:find("Confirm"))
	banner.click(finger)
	assert(#requests == before, "held confirmation recalled a real army after the War Table hid it")
	banner.click()
	assert(banner.Text:find("Confirm"))
end
home.kingdomId = "theirs"
banner.click()
assert(#requests == overlapCount + 1 and banner.Text:find("Harbor"), "a lost holding kept its relief offer")
home.kingdomId = "ours"
paintWatch()
banner.click()
assert(banner.Text:find("Confirm"))
banner.down(finger)
snapshot.marches[2] = { id = "arrived", status = "awaiting_battle", targetVillageId = "salt" }
paintWatch()
banner.click(finger)
assert(#requests == overlapCount + 1, "a repaint turned a recall confirmation into a field order")
snapshot.marches[2] = nil
paintWatch()
assert(not banner.Text:find("Confirm"), "an interrupted offer resumed armed")
banner.click()
banner.click()
assert(#requests == overlapCount + 2 and requests[#requests].marchId == "column")
snapshot.battleSessions = { { id = "first", status = "open", defenderVillageId = "salt" } }
paintWatch()
banner.click()
banner.click()
assert(not banner.Visible and #entries == 1 and entries[1] == "first", "a stale battle button reopened the same field")
snapshot.watchReports = {}
leaveField()
assert(banner.Visible and banner.Text:find("Saltmarsh"), "an active battle vanished on exit until the next network update")
banner.click()
environment.latest.status = "offline"
paintWatch()
leaveField()
assert(not banner.Visible, "a disconnected field reopened on exit")
environment.latest.status = "online"
paintWatch()
assert(banner.Visible and #entries == 2)
snapshot.battleSessions, snapshot.watchReports, harbor.kingdomId = {}, { incoming }, "theirs"
print("PASS  overlapping sightings show a timely recall and cannot turn a held tap into another order")
setTable(true)
refresh()
print("PASS  the watch banner rechecks the sighting, connection and battle before recalling")

local manualCount = #requests
press("9 bound for Saltmarsh")
assert(button("Turn back?") and button("Recall"), "a warning must not arm the ordinary march list")
local manual = assert(button("Recall")).click
manual()
manual()
assert(#requests == manualCount and button("RECALL - sure?"))
snapshot.marches[1].arrivesAt = "190"
press("RECALL - sure?")
assert(#requests == manualCount and not button("RECALL - sure?"), "changed timing reused a march confirmation")
snapshot.watchReports = {}
refresh()
press("Recall")
assert(button("RECALL - sure?"))
snapshot.marches[1].arrivesAt = tostring(now)
press("RECALL - sure?")
assert(#requests == manualCount, "the original march already arrived")
snapshot.marches[1].arrivesAt = "180"
snapshot.watchReports = {}
refresh()
press("Recall")
assert(#requests == manualCount)
press("RECALL - sure?")
assert(#requests == manualCount + 1 and requests[#requests].marchId == "column")
print("PASS  the march list requires its own confirmation and never recalls at contact")

-- A lost reply may mean the command already ran. Never invite a blind retry.
environment.queueCommand.InvokeServer = function() error("lost reply") end
press("Review")
press("Send now")
assert(messages[#messages] == environment.OrderFeedback.UNCERTAIN)
print("PASS  lost remote response uses the unconfirmed-order warning")

-- The same settled receipt must read correctly on opposite sides. A
-- surrender does not replace the date or put loot in the home stores.
snapshot.marches = {}
snapshot.scoutReports = {}
local result = {
	winner = "attacker", attackerCasualties = { spear = 2 }, defenderCasualties = { axe = 4 },
	yielded = { archer = 3 }, orderBonus = 0.06, loot = { wood = 11, stone = 2, iron = 0 },
}
local report = { id = "battle", marchId = "homeward", status = "resolved", resolvedAt = "10", defenderVillageId = "salt",
	attackerKingdomId = "ours", defenderKingdomId = "theirs", acceptedOrders = 3, outcome = result }
snapshot.battleSessions = { report }
refresh()
assert(hasText("Victory") and hasText("3 soldiers surrendered") and hasText("1 min ago"))
assert(hasText("3 orders") and hasText("+6%") and hasText("13 resources taken"))
assert(not hasText("Ownership changed") and not hasText("Hold after"))
report.settlement = {
	claim = { kind = "shaken", before = 100, remaining = 60, maximum = 100, countsSpent = 1 },
	returning = 8, returnDue = "160", wallLevelsLost = 2,
}
snapshot.marches = { {
	id = "homeward", status = "returning", kind = "return", targetVillageId = "salt", arrivesAt = "160",
} }
refresh()
assert(hasText("Hold after battle") and hasText("100 → 60") and hasText("2 wall levels lost"))
assert(hasText("8 sent home") and hasText("44s") and not hasText("Ownership changed"))
for _, row in environment.panelRows do
	if row.refresh then row.refresh(117) end
end
assert(hasText("43s to return") and not hasText("44s to return"))
-- Home can change hands while survivors and carried loot are en route.
-- Until the realm supplies a new road, this ETA reaches a hostile gate.
do
	local force = snapshot.marches[1]
	local harbor = snapshot.world.villages[2]
	force.fromVillageId = "unknown"
	report.resolvedAt = tostring(now - 44)
	refresh()
	assert(not hasText("44s to return"), "a hostile gate promised a return to the garrison")
	assert(hasText("Harbor has fallen") and hasText("44s to the gate") and hasText("Battle · 44s ago"))
	tick(environment.panelRows, now + 1, "  ")
	assert(hasText("43s to the gate") and hasText("Battle · 45s ago"))
	tick(environment.panelRows, 160, "  ")
	assert(not hasText("44s to the gate") and not hasText("Delivered") and hasText("Awaiting news"))
	report.resolvedAt = "10"
	force.fromVillageId, force.targetVillageId = "home", harbor.id
	force.arrivesAt = "190"
	refresh()
	assert(hasText("74s to return to Keep") and not hasText("Harbor has fallen"))
	force.targetVillageId = "salt"
	print("PASS  a fallen gate is not a troop delivery and the next return uses only the refreshed road")
end
snapshot.marches[1].arrivesAt = "190"
refresh()
assert(hasText("74s to return") and not hasText("44s to return"))
snapshot.marches = {}
refresh()
assert(hasText("8 sent home") and not hasText("to return"))
snapshot.marches = { {
	id = "homeward", status = "returning", kind = "return", targetVillageId = "salt", arrivesAt = "160",
} }
report.settlement.claim = { kind = "captured", before = 40, remaining = 0, maximum = 100, countsSpent = 1, newHold = 30 }
refresh()
assert(hasText("Ownership changed") and hasText("New hold 30 / 100") and not hasText("Hold after battle"))
assert(hasText("Map now: Hill") and hasText("at capture"), "historical capture looked like current ownership")
now = 160
refresh()
assert(hasText("8 sent home") and not hasText("44s") and not hasText("Delivered"))
now = 116
snapshot.marches = {}
report.defenderKingdomId, report.attackerKingdomId = "ours", "theirs"
refresh()
assert(hasText("Defeat") and hasText("3 soldiers surrendered") and hasText("1 min ago"))
assert(hasText("3 orders") and hasText("+6%") and hasText("13 resources lost"))
assert(hasText("Ownership changed") and not hasText("8 sent home") and not hasText("44s"))
report.settlement.claim = { kind = "held", countsSpent = 0 }
report.settlement.wallLevelsLost = 0
refresh()
assert(hasText("Ownership held") and not hasText("2 wall levels lost"))
assert(not hasText("needs an escort"))
report.settlement.claim.reason = "no_escort"
refresh()
assert(hasText("needs an escort") and not hasText("Count fell"))
report.settlement.claim.reason = "escort_lost"
refresh()
assert(hasText("Too few guards") and not hasText("needs an escort"))
report.settlement.claim.reason = nil
report.status, result.loot, result.yielded = "retreated", {}, {}
refresh()
assert(hasText("They withdrew") and hasText("1 min ago") and not hasText("+6%"))
report.defenderKingdomId = "other"
refresh()
assert(not button("Watch it play out") and not hasText("They withdrew"))
print("PASS  reports retain the date, distinguish capture of loot from delivery, and show only participant battles")

-- The report lands at the foreign village before the spy's journey home.
do
	local before = #messages
	snapshot.scoutReports = { { id = "old", targetVillageName = "Harbor" } }
	announce(snapshot)
	assert(#messages == before, "rejoining announced an old scout report")
	snapshot.marches = { { id = "spy", kind = "scout", fromVillageId = "home", targetVillageId = "salt",
		kingdomId = "ours", status = "returning", departedAt = tostring(now), arrivesAt = tostring(now + 12) } }
	table.insert(snapshot.scoutReports, 1, { id = "fresh", marchId = "spy", targetVillageId = "salt",
		targetVillageName = "Saltmarsh", createdAt = tostring(now) })
	announce(snapshot)
	announce(snapshot)
	assert(#messages == before + 1 and messages[#messages]:find("report") and messages[#messages]:find("Saltmarsh"),
		"the returning spy was described as home: " .. tostring(messages[#messages]))
	print("PASS  a new scout report announces intelligence once without claiming troops have returned")
end

-- Fresh HUD outside the table. An earlier column can remain at Harbor
-- for two minutes while the Keep comes under attack. No army can recall.
do
	local _, repaint, view, _, notify = luau.load(scriptText, { environment = environment, debugName = "RejoinWatch" })()
	view(false)
	local before, dispatched = #messages, #requests
	harbor.kingdomId = "ours"
	snapshot.marches, snapshot.battleSessions = {}, {}
	local blocked = { targetVillageId = "unknown", direction = "E", status = "at_walls",
		earliestArrival = "110", latestArrival = "115" }
	local incomingKeep = { targetVillageId = "home", direction = "N", status = "approaching",
		earliestArrival = "120", latestArrival = "125" }
	local secondWave = { targetVillageId = "unknown", direction = "W", status = "approaching",
		earliestArrival = "125", latestArrival = "130" }
	local function publish(reports)
		snapshot.watchReports = reports
		notify(snapshot)
		repaint()
	end
	now = 116
	publish({ blocked })
	assert(banner.Visible and banner.Text:find("Harbor") and #messages == before)
	publish({ blocked, incomingKeep })
	assert(banner.Text:find("Keep") and banner.Text:find("4–9s") and #messages == before,
		"an older siege hid a second holding's approaching watch: " .. banner.Text)
	publish({ blocked, incomingKeep, secondWave })
	publish({ blocked, incomingKeep, secondWave })
	assert(#messages == before + 1 and messages[#messages]:find("Harbor") and messages[#messages]:find("from W"),
		"the second approaching wave should alert exactly once behind the active countdown")
	-- A late packet still says "approaching". The ordinary watch tick can
	-- pick the next live window without guessing the earlier outcome.
	now = 125
	repaint()
	assert(banner.Text:find("Harbor") and banner.Text:find("any moment"))
	incomingKeep.status = "at_walls"
	publish({ blocked, incomingKeep, secondWave })
	assert(banner.Text:find("from W") and #messages == before + 1)
	publish({ blocked, incomingKeep })
	assert(banner.Text:find("at the walls"))
	harbor.kingdomId = "theirs"
	publish({ blocked, incomingKeep, secondWave })
	assert(banner.Text:find("Keep") and #messages == before + 1, "a fallen holding leaked a watch")
	publish({})
	assert(not banner.Visible and #requests == dispatched)
	print("PASS  older contacts yield to the next countdown and a hidden incoming wave alerts once")
end

-- Rejoin with just the current owner snapshot. A recall turns on the road
-- without reaching Saltmarsh. These troops are absent from the home guard.
do
	local rebuild, _, _, _, _, advance = luau.load(scriptText, { environment = environment, debugName = "RejoinReturn" })()
	home.army = { axe = 12 }
	snapshot.scoutReports, snapshot.watchReports, snapshot.battleSessions = {}, {}, {}
	local returning: any = { id = "woods", kind = "attack", status = "returning", kingdomId = "ours",
		fromVillageId = "home", targetVillageId = "salt", route = "woods", returnFromFraction = 0.2,
		army = { axe = 12 }, departedAt = "106.8", arrivesAt = "113.6" }
	snapshot.marches = { returning }
	now = 110
	rebuild()
	advance(environment.panelRows, now, "  ")
	assert(not hasText("returning from Saltmarsh"), "a recall 20% down the road claimed to reach the target")
	assert(hasText("Woods · Recalled before Saltmarsh") and hasText("returning to Keep") and hasText("On the road · 12 Berserkers")
		and hasText("0:04") and not button("Recall"))
	advance(environment.panelRows, 113.6, "  ")
	assert(hasText("12 Berserkers") and not hasText("Delivered") and home.army.axe == 12)
	-- A new destination supplied by the server replaces the old road.
	returning.kind, returning.returnFromFraction, returning.route = "return", nil, "road"
	returning.targetVillageId, returning.arrivesAt = "unknown", "149"
	rebuild()
	assert(not hasText("Recalled") and hasText("returning from Harbor to Keep") and hasText("12 Berserkers"))
	returning.kingdomId = "theirs"
	rebuild()
	assert(not hasText("returning from Harbor") and not hasText("12 Berserkers"), "foreign column appeared on the road")
	print("PASS  rejoining a recalled force shows who is travelling and the current road, never a false arrival")
end

-- Exercise the actual optional face and real call callbacks. A label
-- replacement cannot authorize an order or retain the other village’s roll.
do
	local _, paint, view, _, _, _, install = luau.load(scriptText,
		{ environment = environment, debugName = "WatchOnFoot" })()
	view(false)
	local before = #requests
	local flags = luau.load(fs.readFile("roblox/src/client/WatchSigil.luau"),{environment={
		Instance=rb.Instance, UDim2=rb.UDim2, Color3=rb.Color3, Vector2=rb.Vector2,
	}})()
	local skin = fs.readFile("roblox/src/client/WatchRibbon.luau")
	local button = rb.Instance.new("TextButton")
	button.Size = rb.UDim2.fromOffset(308,52)
	local function bind(symbols)
		local module = luau.load(skin,{environment={
			Enum=rb.Enum, ColorSequence=rb.ColorSequence, UDim2=rb.UDim2, UDim=rb.UDim, Instance=rb.Instance, Color3=rb.Color3,
			script={Parent={FindFirstChild=function(_,name) assert(name=="WatchSigil"); return symbols end}},
			require=function(value) return value end,
		}})()
		local face = module.new(button)
		install(face)
		return face
	end
	local api = bind(flags)
	local frame = button.WatchRibbon
	local watch = { targetVillageId="unknown", direction="SW", earliestArrival="125", latestArrival="131",status="approaching" }
	snapshot.watchReports, snapshot.marches = {watch}, {}
	home.army, harbor.army, harbor.kingdomId = {ram=88}, {axe=24, scout=1}, "ours"
	now=120
	local function tap()
		banner.down(finger)
		banner.click(finger)
	end
	paint()
	assert(banner.Visible and frame.Visible and frame.Target.Text=="Watch! Harbor" and frame.Verb.Text=="See troops")
	assert(frame.Timing.Text=="From SW  ·  5–11s" and frame.Insignia.Visible)
	assert(frame.Insignia.WatchSigil:GetAttribute("Mode")=="watch" and button.TextTransparency==1)
	local crest = frame.Insignia.WatchSigil
	banner.down(finger)
	now=121
	paint()
	banner.click(finger)
	assert(frame.Roster.Visible and button:GetAttribute("RollOpen"))
	assert(frame.Roster.Text=="At home    24 Berserkers, 1 Spy" and frame.Timing.Text:find("4–10s"))
	harbor.army.axe = 1
	paint()
	assert(frame.Roster.Text:find("1 Berserker, 1 Spy",1,true) and not banner.Text:find("88"))
	local count = #button:GetDescendants()
	for _=1,40 do paint() end
	assert(#button:GetDescendants()==count and crest==frame.Insignia.WatchSigil)
	for _, child in button:GetDescendants() do
		if child:IsA("GuiObject") then assert(not child.Active and not child.Selectable and not child.Interactable) end
	end
	tap()
	assert(not button:GetAttribute("RollOpen") and frame.Roster.Text=="")
	tap()
	harbor.kingdomId="theirs"
	paint()
	assert(not banner.Visible and banner.Text=="" and not button:GetAttribute("RollOpen") and frame.Roster.Text=="")
	harbor.kingdomId="ours"
	harbor.army=nil
	paint()
	tap()
	assert(frame.Roster.Text:find("Roster unavailable") and not frame.Roster.Text:find("88"))
	harbor.army={}
	paint()
	assert(frame.Roster.Text:find("no troops at home"))
	for _,id in environment.Buildings.TROOP_ORDER do harbor.army[id]=42 end
	paint()
	assert(frame.Roster.Text:find("9 other troop types"))
	watch.status="at_walls"
	paint()
	assert(not frame.Roster.Visible and frame.Timing.Text=="SW  ·  at the walls")
	assert(frame.Insignia.WatchSigil:GetAttribute("Mode")=="walls")
	tap()
	environment.latest.sessionError="Session ended"
	paint()
	assert(not banner.Visible and not frame.Visible and not button:GetAttribute("RollOpen"))
	environment.latest.sessionError=nil
	watch.status="approaching"
	snapshot.marches={{id="guard",kingdomId="ours",fromVillageId="unknown",targetVillageId="salt",
		kind="attack",status="outbound",departedAt="120",arrivesAt="150",army={axe=12}}}
	paint()
	assert(frame.Verb.Text=="Recall 12" and not frame.Roster.Visible)
	tap()
	assert(frame.Verb.Text=="Confirm 12" and frame.Action.Hint.Text=="~1s home")
	assert(frame.Timing.Text=="From SW  ·  4–10s" and frame.Insignia.WatchSigil:GetAttribute("Mode")=="recall")
	now=122.5
	paint()
	assert(frame.Verb.Text=="See troops" and not frame.Action.Hint.Visible)
	snapshot.marches[1].status="awaiting_battle"
	paint()
	assert(frame.Verb.Text=="Start battle" and frame.Insignia.WatchSigil:GetAttribute("Mode")=="battle")
	snapshot.battleSessions={{id="field",status="open",defenderVillageId="unknown"}}
	paint()
	assert(frame.Verb.Text=="Enter field" and frame.Target.Text=="Harbor")
	api.close()
	snapshot.marches,snapshot.battleSessions={},{}
	api=bind(nil)
	paint()
	assert(button.WatchRibbon.Visible and not button.WatchRibbon.Insignia.Visible)
	assert(button.WatchRibbon.Target.Position.X.Offset<20)
	install({show=function() error("art unavailable") end,close=api.close})
	paint()
	assert(not button:FindFirstChild("WatchRibbon") and banner.TextTransparency==0 and banner.Text:find("Watch! Harbor"))
	assert(#requests==before)
	print("PASS  roster stays with the threatened holding, watch clock, field and recall, lost ownership, missing art and expiry")
end
