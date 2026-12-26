--!strict
-- Exercise the real queue with a scripted transport at the ApiClient boundary.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Buildings = require("../src/shared/Buildings")
local OrderFeedback = require("../src/shared/OrderFeedback")
local army = { axe = 16 }
local state = {
	world = { version = 1, villages = {
		{ id = "home", kingdomId = "ours", army = army, x = 0, y = 0 },
		{ id = "salt", kingdomId = "theirs", x = 6, y = 8 },
	} },
	attackTravel = { baseSeconds = 10, perTile = 1, referenceSpeed = 18, woodsPercent = 150, speeds = { axe = 18 } },
	scoutReports = { { targetVillageId = "salt" } },
	battleSessions = { { id = "field", status = "open" } },
}
local posts, logs, replies = {}, {}, {} :: { any }
local refetches, guid = 0, 0
local now = 0
local function log(line) table.insert(logs, line) end
local owner = { kingdomId = "ours", robloxUserId = 1 }
local modules: any = {
	Buildings = Buildings, OrderFeedback = OrderFeedback, MarchBriefing = require("../src/shared/MarchBriefing"),
	BattleConfig = { SQUADS = { { id = "vanguard" } }, ORDER_CAP = 5, ORDER_SPACE = 5000 },
	WorldSession = {
		getStatus = function() return "online" end,
		getIdentity = function() return owner end,
		getState = function() return state end,
		refetch = function() refetches += 1 end,
	},
	ApiClient = { postFull = function(_, request)
		table.insert(posts, request)
		return replies[#posts](request.commandId)
	end },
}
local stub = {
	GenerateGUID = function() guid += 1 return "id-" .. guid end,
	PromptTriggered = { Connect = function() end },
	WaitForChild = function(self, key) return modules[key] or self end,
}
local service = luau.load(fs.readFile("roblox/src/server/CommandService.luau"), {
	environment = {
		os = { clock = function() return now end },
		game = { GetService = function() return stub end }, script = { Parent = stub },
		require = function(module) return module end, warn = log, print = log,
	},
})()
local function accept(id)
	return true, 200, { type = "command.accepted", payload = { commandId = id, worldVersion = 2 } }
end
local function reject(code, message, status)
	return function(id)
		return true, status or 409, { type = "command.rejected", payload = {
			commandId = id, code = code, message = message, currentWorldVersion = 1,
		} }
	end
end
local attack = { kind = "attack", villageId = "home", targetVillageId = "salt",
	route = "woods", musterDivisor = 2, expectedArmy = Buildings.musterFrom(army, false, 2) }
local function send(request, responses, outcome, message, pulls, localOnly: boolean?)
	local player = { Name = "Warden" }
	table.clear(posts)
	table.clear(logs)
	refetches, replies = 0, responses
	local result = service.queue(player, request)
	assert(#posts == #responses and refetches == pulls, "unexpected retry or state pull")
	assert(result.ok == (outcome == "accepted") and result.message == message, result.message)
	if localOnly then assert(#logs == 0 and #posts == 0); return end
	assert(#logs == 1 and logs[1]:find("[World] " .. outcome .. " ", 1, true), tostring(logs[1]))
	for _, private in { player.Name, "home", "salt", message } do
		assert(not logs[1]:find(private, 1, true), "the diagnostic included private order detail")
	end
	if request == attack then
		assert(posts[1].command.type == "march.launch" and posts[1].command.payload.army.axe == 8)
		assert(service.queue(player, request) == result and #posts == #responses, "repeat submitted another march")
	end
end

assert(OrderFeedback.UNCERTAIN == "Order unconfirmed. Check your orders before trying again.")
for _, broken in {
	function() return false, nil, "UNREACHABLE" end,
	function() return true, 200, "BAD_JSON" end,
	function() return true, 503, { error = { code = "ROBLOX_DISABLED" } } end,
	function() return true, 200, { type = "command.accepted" } end,
	function() return accept("other") end,
	function() return reject("WORLD_VERSION_CONFLICT", "Wrong receipt")("other") end,
	function(id) return reject("SCOUT_REQUIRED", "Wrong status", 500)(id) end,
} do
	send(attack, { broken }, "unconfirmed", OrderFeedback.UNCERTAIN, 0)
end
print("PASS  lost, malformed and mismatched march replies remain unconfirmed without resubmission")

send(attack, { accept }, "accepted", "The army marches.", 1)
send(attack, { reject("SCOUT_REQUIRED", "Scout first.") }, "refused", "Scout first.", 0)
send(attack, { reject("RATE_LIMITED", "Slow down.", 429) }, "refused", "Slow down.", 0)
send(attack, { reject("WORLD_VERSION_CONFLICT", "World changed."), accept }, "accepted", "The army marches.", 2)
assert(posts[1].commandId ~= posts[2].commandId)
print("PASS  confirmed acceptance, refusals, rate limit and unrelated world version retry")

-- A version conflict may mean another device already ordered the level
-- on screen. Repeating village.build.queue then spends on the NEXT level.
do
	local home = state.world.villages[1]
	home.buildings = { timber = 1 }
	local stale = "Construction changed. Check the level and orders again."
	local intent = { kind = "build", villageId = "home", building = "timber", expectedLevel = 2 }
	local conflict = reject("WORLD_VERSION_CONFLICT", "World changed.")
	for _, change in { "started", "waiting", "finished", "capture", "other", "prior" } do
		local job = { villageId = "home", building = "timber", targetLevel = 2 }
		local request = table.clone(intent)
		if change == "prior" then request.expectedLevel = nil end
		local function bump(id)
			if change == "capture" then home.kingdomId = "theirs"
			elseif change == "finished" then home.buildings.timber = 2
			elseif change == "waiting" then state.waitingConstructionJobs = { job }
			else
				if change == "other" then job.villageId = "salt" end
				state.constructionJobs = { job }
			end
			return conflict(id)
		end
		if change == "other" then
			send(request, { bump, accept }, "accepted", "By your order.", 2)
			local data = posts[2].command.payload
			assert(data.villageId == "home" and data.building == "timber" and data.expectedLevel == nil)
		else
			send(request, { bump }, "refused", if change == "capture" then "That is not your village." else stale, 1)
			if change ~= "capture" then send(intent, {}, "refused", stale, 0, true) end
		end
		home.buildings.timber, home.kingdomId = 1, "ours"
		state.constructionJobs, state.waitingConstructionJobs = nil, nil
	end
	local player = {}
	table.clear(posts)
	replies = { accept, accept }
	assert(service.queue(player, intent).ok)
	assert(service.queue(player, intent).ok and #posts == 1)
	state.waitingConstructionJobs = { { villageId = "home", building = "timber", targetLevel = 2 } }
	assert(not service.queue(player, intent).ok and #posts == 1)
	local nextOrder = table.clone(intent)
	nextOrder.expectedLevel = 3
	assert(service.queue(player, nextOrder).ok and #posts == 2)
	state.waitingConstructionJobs = nil
	home.buildings = nil
	print("PASS  building retries respect the selected level through waits, completions, captures and other holdings")
end

local fieldChanged = "Field order refused. Review the order count before trying again."
do
	local open = state.battleSessions[1]
	local current = { id = "bridge", status = "open", acceptedOrders = 0 }
	state.battleSessions = { current }
	local point = { kind = "battleOrder", battleId = "bridge", squad = "vanguard", expectedOrders = 0 }
	local retreat = { kind = "battleRetreat", battleId = "bridge", expectedOrders = 0 }
	for _, request in { point, retreat } do
		send(request, { reject("INVALID_ORDER", "The next valid battle order is sequence 2.") }, "refused", fieldChanged, 1)
		assert(posts[1].command.payload.sequence == 1 and posts[1].command.payload.expectedOrders == nil)
		send(request, { reject("INVALID_ORDER", "Changed.") }, "refused", fieldChanged, 1)
		assert(posts[1].command.payload.sequence == 1, "refusal advanced the field count")
	end
	current.acceptedOrders = 1
	send(point, {}, "refused", fieldChanged, 0, true)
	send(retreat, {}, "refused", fieldChanged, 0, true)
	for _, forged in { -1, 0.5, 0/0, "1", false, 2, 9 } do
		send({ kind = "battleOrder", battleId = "bridge", squad = "vanguard", expectedOrders = forged },
			{}, "refused", fieldChanged, 0, true)
	end
	local fresh = table.clone(point)
	fresh.expectedOrders = 1
	send(fresh, { accept }, "accepted", "Order carried.", 1)
	assert(posts[1].command.payload.sequence == 2)
	send(fresh, {}, "refused", fieldChanged, 0, true) -- known receipt leads the last snapshot
	-- The same player can review a newly confirmed count immediately.
	-- Do not replay the previous retreat refusal on this new decision.
	local player = { Name = "Warden" }
	state.battleSessions = { { id = "ford", status = "open", acceptedOrders = 0 } }
	local originalPull = modules.WorldSession.refetch
	modules.WorldSession.refetch = function() state.battleSessions[1].acceptedOrders = 1 end
	table.clear(posts)
	replies = { reject("INVALID_ORDER", "The retreat must use sequence 2."), accept }
	local leave = { kind = "battleRetreat", battleId = "ford", expectedOrders = 0 }
	assert(not service.queue(player, leave).ok and #posts == 1)
	assert(not service.queue(player, leave).ok and #posts == 1)
	local reviewed = table.clone(leave)
	reviewed.expectedOrders = 1
	assert(service.queue(player, reviewed).ok and #posts == 2, "fresh retreat replayed the stale refusal")
	assert(posts[1].command.payload.sequence == 1 and posts[2].command.payload.sequence == 2)
	assert(not service.queue(player, reviewed).ok and #posts == 2)
	modules.WorldSession.refetch = originalPull
	state.battleSessions = { open }
	print("PASS  stale taps, forged counts and retreat refusals never advance a slot. A fresh tap can.")
end

state.marches = { { id = "at-gate", kingdomId = "ours", targetVillageId = "salt", status = "awaiting_battle" } }
state.scoutReports[1].kingdomId, state.scoutReports[1].targetVillageVersion = "ours", 1
local takeField = { kind = "battleOpen", marchId = "at-gate" }
assert(OrderFeedback.STALE_SCOUT_REPORT:find("Scout") and OrderFeedback.STALE_SCOUT_REPORT:find("Take field"))
send(takeField, { reject("STALE_SCOUT_REPORT", "Old report.") }, "refused", OrderFeedback.STALE_SCOUT_REPORT, 0)
send(takeField, { reject("STALE_SCOUT_REPORT", "Old report.", 500) }, "unconfirmed", OrderFeedback.UNCERTAIN, 0)
send(takeField, { reject("MARCH_NOT_READY", "No army waiting.") }, "refused", "No army waiting.", 0)
print("PASS  only a confirmed stale report directs the player to scout again, without issuing a new order")

-- Another spy can reach the gate between Take field and its reply.
-- Never resubmit the stale claim or silently substitute a different report.
do
	local waiting = state.marches[1]
	local scout = { kind = "scout", kingdomId = "ours", targetVillageId = "salt", status = "outbound" }
	local stale = reject("STALE_SCOUT_REPORT", "Old report.")
	local conflict = reject("WORLD_VERSION_CONFLICT", "Refresh.")
	local oldPull = modules.WorldSession.refetch
	local changed = "Scout report changed. Review it in War, then try Take field."
	local pending = "Scout already sent. Check War for the report, then try Take field."
	state.scoutReports[1].id = "later"
	local delayed = table.clone(takeField)
	delayed.expectedReport = "earlier"
	send(delayed, {}, "refused", changed, 0, true)
	delayed.expectedReport = "later"
	send(delayed, { accept }, "accepted", "The lines are drawn.", 1)
	assert(posts[1].command.payload.expectedReport == nil, "local review hint escaped to the world")
	-- Two scouts can find the same garrison while carrying different seals.
	-- A review attached to the old one cannot roll over a version conflict.
	do
		local player = { Name="Warden" }
		table.clear(posts)
		modules.WorldSession.refetch = function() state.scoutReports[1].id = "new seal" end
		replies = { conflict, accept }
		local refused = service.queue(player, delayed)
		assert(not refused.ok and refused.message==changed and #posts==1, "a different report silently replaced the one under review")
		delayed.expectedReport = "new seal"
		assert(service.queue(player, delayed).ok and #posts==2)
		state.scoutReports[1].id, delayed.expectedReport = "later", "later"
		assert(service.queue(player, delayed).ok and #posts==2, "accepted call must stay protected")
	end
	for _, scenario in { "conflict", "late refusal", "still outbound" } do
		local player = { Name = "Warden" }
		state.marches = { waiting, scout }
		state.scoutReports[1].targetVillageVersion = 1
		local function arrived()
			state.world.version += 1
			state.marches = { waiting }
			state.scoutReports[1].targetVillageVersion = 2
		end
		modules.WorldSession.refetch = function()
			if scenario == "conflict" then arrived() end
		end
		table.clear(posts)
		replies = { function(id)
			if scenario == "late refusal" then arrived() end
			if scenario == "conflict" then return conflict(id) end
			return stale(id)
		end, accept }
		local first = service.queue(player, takeField)
		assert(not first.ok and #posts == 1, "stale claim retried without fresh consent")
		assert(first.message == (if scenario == "still outbound" then pending else changed), first.message)
		if scenario == "still outbound" then
			assert(service.queue(player, takeField) == first and #posts == 1)
			arrived()
		end
		assert(service.queue(player, takeField).ok and #posts == 2, "new report replayed an old refusal")
		assert(posts[1].command.payload.targetVillageVersion == 1 and posts[2].command.payload.targetVillageVersion == 2)
		assert(posts[2].command.type == "battle.open" and posts[2].command.payload.marchId == waiting.id)
	end
	modules.WorldSession.refetch = oldPull
	for key, value in { status = "returning", targetVillageId = "other", kingdomId = "foreign", kind = "attack" } do
		local unrelated = table.clone(scout)
		unrelated[key] = value
		state.marches = { waiting, unrelated }
		send(takeField, { stale }, "refused", OrderFeedback.STALE_SCOUT_REPORT, 0)
	end
	state.marches = { waiting }
	send(takeField, { conflict, accept }, "accepted", "The lines are drawn.", 2)
	-- No report or outbound-scout guidance from a replaced session or wave.
	send(takeField, { function(id)
		owner.connectionRevision = 1
		return stale(id)
	end }, "refused", "Connection changed. Review the order again.", 0)
	owner.connectionRevision = nil
	send(takeField, { function(id)
		state.marches = { scout }
		return stale(id)
	end }, "refused", "Check On the March before taking the field again.", 0)
	state.marches = { waiting }
	-- A second observation never unlocks a duplicate after uncertain delivery or success.
	for _, reply in { accept, function() return false end } do
		local player = { Name = "Warden" }
		table.clear(posts)
		replies = { reply }
		local receipt = service.queue(player, takeField)
		state.scoutReports[1].targetVillageVersion += 1
		assert(service.queue(player, takeField) == receipt and #posts == 1)
	end
	print("PASS  Take field respects a replacement report and an outbound scout without spending another order")
end

-- The sent force stays identical in each case. A snapshot refresh can
-- still change what the player believed they were leaving or attacking.
local watched = table.clone(attack)
watched.expectedOwner, watched.expectedReport, watched.expectedGuard = "theirs", "report", 8
watched.expectedTravelSeconds = 30
for _, change in { "owner", "scout", "guard", "speed", "distance", "missing", "unrelated" } do
	state.attackTravel = { baseSeconds = 10, perTile = 1, referenceSpeed = 18, woodsPercent = 150, speeds = { axe = 18 } }
	state.world.villages[2].x = 6
	state.scoutReports[1].id = "report"
	state.world.villages[2].kingdomId = "theirs"
	army.axe = 16
	table.clear(posts)
	table.clear(logs)
	modules.WorldSession.refetch = function()
		if change == "owner" then state.world.villages[2].kingdomId = "third"
		elseif change == "scout" then state.scoutReports[1].id = "newer"
		elseif change == "guard" then army.axe = 17
		elseif change == "speed" then state.attackTravel.woodsPercent = 140
		elseif change == "distance" then state.world.villages[2].x = 10
		elseif change == "missing" then state.attackTravel = nil end
		state.world.version += 1
	end
	replies = { reject("WORLD_VERSION_CONFLICT", "Refresh."), accept }
	local current = service.queue({ Name = "Commander" }, watched)
	if change == "unrelated" then
		assert(current.ok and #posts == 2)
		assert(posts[2].command.payload.expectedTravelSeconds == nil, "a local review became a submitted duration")
	else
		assert(not current.ok and current.message:find("Review") and #posts == 1, change)
	end
end
print("PASS  version retry checks target, intelligence, guard and travel even with the same eight fighters")
for _, seconds in { 29, 31, -1, "30" } do
	table.clear(posts)
	local changed = table.clone(watched)
	changed.expectedTravelSeconds = seconds
	local result = service.queue({ Name = "Commander" }, changed)
	assert(not result.ok and result.message:find("Review") and #posts == 0, "bad ETA reached the transport")
end
print("PASS  a changed or malformed estimate needs a fresh review before the first post")

table.clear(logs)
local denied = service.queue({ Name = "Commander" }, { kind = "attack", villageId = "salt", targetVillageId = "home" })
assert(not denied.ok and #logs == 1)
assert(not logs[1]:find("salt") and not logs[1]:find("ours") and not logs[1]:find("theirs"))
print("PASS  diagnostics record the result without naming the ruler, villages or private feedback")

-- The server can learn about a departure before the client sees the
-- replacement view. Enough scouts for another party does not imply consent.
do
	local scout = { kind = "scout", villageId = "home", targetVillageId = "salt", quantity = 1, expectedOwner = "theirs" }
	army.scout = 1
	for _, seen in { 2, 0, -1, "1", 1.25 } do
		local order = table.clone(scout)
		order.expectedScouts = seen
		table.clear(posts)
		replies = {accept}
		local result = service.queue({Name="Commander"}, order)
		assert(not result.ok and #posts == 0 and result.message:find("Review"), "stale scout count spent another spy")
	end
	scout.expectedScouts = 1
	state.marches = { { kind="scout", kingdomId="ours", id="new", fromVillageId="home", targetVillageId="salt", status="complete" } }
	for _, seen in { {}, {old=true}, {new=1}, "new" } do
		scout.expectedDepartures = seen
		table.clear(posts)
		replies = {accept}
		local stale = service.queue({Name="Commander"}, scout)
		assert(not stale.ok and #posts == 0 and stale.message:find("Review"), "restored count bypassed review")
	end
	army.scout = 0
	state.marches[1].status = "outbound"
	scout.expectedDepartures = {}
	table.clear(posts)
	local missing = service.queue({Name="Commander"}, scout)
	assert(not missing.ok and missing.message:find("Review") and #posts == 0, "the departed scout was treated as missing")
	army.scout = 1
	scout.expectedDepartures = {new=true}
	table.clear(posts)
	replies = {accept}
	local fresh = service.queue({Name="Commander"}, scout)
	assert(fresh.ok and #posts == 1 and posts[1].command.payload.army.scout == 1)
	assert(posts[1].command.payload.expectedScouts == nil and posts[1].expectedScouts == nil)
	assert(posts[1].command.payload.expectedDepartures == nil and posts[1].expectedDepartures == nil)
	state.marches = nil
	army.scout = nil
	print("PASS  Scout honors the displayed count before the first post, and a newly reviewed spy may leave")
end

-- A conflict can mean that a different ruler now holds the target. A
-- scout is a real troop even if the visible spy count has not changed.
do
	local scout = { kind = "scout", villageId = "home", targetVillageId = "salt", quantity = 1, expectedOwner = "theirs" }
	local home, target = state.world.villages[1], state.world.villages[2]
	local original = modules.WorldSession.refetch
	for _, change in { "target", "legacy", "departure", "spy", "unrelated" } do
		army.scout, home.kingdomId, target.kingdomId = 2, "ours", "theirs"
		local intent = table.clone(scout)
		if change == "legacy" then intent.expectedOwner = nil end
		modules.WorldSession.refetch = function()
			state.world.version += 1
			if change == "target" or change == "legacy" then target.kingdomId = "third"
			elseif change == "departure" then home.kingdomId = "third"
			elseif change == "spy" then army.scout = 0 end
		end
		table.clear(posts)
		replies = { reject("WORLD_VERSION_CONFLICT", "Refresh."), accept }
		local current = service.queue({ Name = "Commander" }, intent)
		if change == "unrelated" then
			assert(current.ok and #posts == 2 and posts[2].command.payload.army.scout == 1)
			assert(not posts[2].command.payload.expectedOwner)
		else
			assert(not current.ok and #posts == 1, "Scout retried after " .. change .. " changed")
		end
	end
	modules.WorldSession.refetch = original
	target.kingdomId = "third"
	table.clear(posts)
	replies = { accept }
	local old = service.queue({ Name = "Commander" }, scout)
	assert(not old.ok and #posts == 0 and old.message:find("Review"), "A stale scout tap reached the world")
	scout.expectedOwner = "third"
	local officer = { Name = "Commander" }
	assert(service.queue(officer, scout).ok and service.queue(officer, scout).ok and #posts == 1)
	target.kingdomId, army.scout = "theirs", nil
	print("PASS  scouts stay bound to the observed owner on dispatch and corrective retries")
end

-- Two scouts at home. The first leaves, but the reply is lost. The
-- two-second replay window cannot protect a stale second seat, or a
-- retry after it expires but before the next heartbeat.
do
	local scout = { kind = "scout", villageId = "home", targetVillageId = "salt", quantity = 1, expectedOwner = "theirs" }
	local original = modules.WorldSession.refetch
	local old = { id = "prior", kingdomId = "ours", fromVillageId = "home", targetVillageId = "salt",
		kind = "scout", status = "outbound", army = { scout = 1 } }
	for _, scenario in { "late", "second", "returning", "complete", "replenished attack",
		"known", "home again", "aged out", "other target", "other home", "other kind", "other ruler" } do
		local officer, second = { Name = "Officer" }, { Name = "New seat" }
		local intent = if scenario == "replenished attack" then watched else scout
		local seen = table.clone(old)
		seen.id = "unexpected"
		local block = true
		if scenario == "returning" or scenario == "complete" then seen.status = scenario
		elseif scenario == "replenished attack" then seen.kind, seen.army = "attack", { axe = 8 }
		elseif scenario == "known" then seen.id, seen.status, block = old.id, "returning", false
		elseif scenario == "home again" or scenario == "aged out" then seen.id, seen.status, block = old.id, "complete", false
		elseif scenario == "other target" then seen.targetVillageId, block = "south", false
		elseif scenario == "other home" then seen.fromVillageId, block = "north", false
		elseif scenario == "other kind" then seen.kind, block = "attack", false
		elseif scenario == "other ruler" then seen.kingdomId, block = "theirs", false end
		army.scout = 2
		state.marches = if scenario == "aged out" then { seen } elseif seen.id == old.id then { old } else {}
		table.clear(posts)
		local pulls = 0
		modules.WorldSession.refetch = function()
			pulls += 1
			state.world.version += 1
			if scenario == "late" or scenario == "second" or scenario == "returning" then army.scout = 1 end
			state.marches = if scenario == "aged out" then {} else { seen }
		end
		replies = {
			function() return false, nil, "UNREACHABLE" end,
			reject("WORLD_VERSION_CONFLICT", "Refresh."), accept,
		}
		local lost = service.queue(officer, intent)
		assert(not lost.ok and lost.message == OrderFeedback.UNCERTAIN and pulls == 0)
		assert(service.queue(officer, intent) == lost and #posts == 1)
		local retry = if scenario == "second" then second else officer
		if retry == officer then now += 2.1 end
		local result = service.queue(retry, intent)
		assert(posts[1].commandId ~= posts[2].commandId)
		if block then
			assert(not result.ok and result.message:find("Review") and #posts == 2 and pulls == 1,
				scenario .. " resubmitted a newly visible march")
			assert(service.queue(retry, intent) == result and #posts == 2)
			now += 2.1
			-- After review, a fresh order can send a matching party.
			assert(service.queue(retry, intent).ok and #posts == 3)
		else
			assert(result.ok and #posts == 3, scenario .. " incorrectly suppressed the correction")
		end
		assert(posts[3].commandId ~= posts[2].commandId and posts[3].expectedWorldVersion == posts[2].expectedWorldVersion + 1)
	end
	modules.WorldSession.refetch = original
	army.scout = nil
	print("PASS  newly seen launches require review across lost replies, stale seats and returns; fresh and unrelated orders proceed")
end

local column = {
	id = "column", kingdomId = "ours", fromVillageId = "home", targetVillageId = "salt", kind = "attack",
	route = "woods", status = "outbound", army = { axe = 8, spear = 2 }, departedAt = "100", arrivesAt = "130",
}
state.marches = { column }
local order = { kind = "marchCancel", marchId = column.id, expectedRecallKey = modules.MarchBriefing.recallKey(column) }
local function recall()
	table.clear(posts)
	return service.queue({ Name = "Warden" }, order)
end
column.army = { spear = 2, axe = 8 }
local function recalled(id)
	local turned = table.clone(column)
	turned.status = "returning"
	return true, 200, { type = "command.accepted", payload = { commandId = id, worldVersion = state.world.version + 1, march = turned } }
end
replies = { recalled }
local acceptedRecall = recall()
assert(acceptedRecall.ok and #posts == 1 and posts[1].command.type == "march.cancel")
assert(acceptedRecall.message == "Recall accepted. The column turned back.")
assert(posts[1].command.payload.expectedRecallKey == nil)
column.army = { axe = 7, spear = 3 }
assert(not recall().ok and #posts == 0, "an equal-sized change of roster reached the world")
column.army = { axe = 8, spear = 2 }
column.arrivesAt = "131"
assert(not recall().ok and #posts == 0, "a changed deadline reached the world")
column.arrivesAt, column.kingdomId = "130", "rival"
assert(not recall().ok and #posts == 0, "a different kingdom could recall the column")
column.kingdomId = "ours"
replies = { reject("WORLD_VERSION_CONFLICT", "The watch has changed."), accept }
local changed = recall()
assert(not changed.ok and changed.message:find("Review") and #posts == 1, "a recall retried without renewed consent")
table.clear(posts)
local legacy = service.queue({ Name = "Warden" }, { kind = "marchCancel", marchId = column.id })
assert(not legacy.ok and legacy.message:find("Review") and #posts == 1, "legacy recall auto-retried")
print("PASS  a recall is bound to the actual column and never retried on a version conflict")

-- A receipt proves that this column turned, never that it got home.
-- A matching command ID alone cannot rescue a malformed result.
do
	local original = modules.WorldSession.refetch
	for _, bad in { "absent", "other id", "other owner", "outbound", "old version", "identity changed", "rejoined" } do
		local player = { Name = "Warden" }
		local pulls = 0
		modules.WorldSession.refetch = function()
			pulls += 1
			if bad == "rejoined" then modules.WorldSession.getIdentity = function() return table.clone(owner) end end
		end
		table.clear(posts)
		replies = { function(id)
			local answered, status, body = recalled(id)
			local march = body.payload.march
			if bad == "absent" then body.payload.march = nil
			elseif bad == "other id" then march.id = "another"
			elseif bad == "other owner" then march.kingdomId = "rival"
			elseif bad == "identity changed" then modules.WorldSession.getIdentity = function() return nil end
			elseif bad == "old version" then body.payload.worldVersion = state.world.version
			elseif bad == "outbound" then march.status = "outbound" end
			return answered, status, body
		end }
		local result = service.queue(player, order)
		assert(not result.ok and result.message == OrderFeedback.UNCERTAIN and #posts == 1, bad)
		assert(pulls == (if bad == "rejoined" then 1 else 0), bad)
		modules.WorldSession.getIdentity = function() return owner end
	end

	-- Same outbound row, lost reply, fresh command after the short repeat
	-- window, then a definitive version refusal. A refresh can show where
	-- the column went without proving which command made it turn.
	local player = { Name = "Warden" }
	table.clear(posts)
	local pulls = 0
	local returning = table.clone(column)
	returning.status = "returning"
	modules.WorldSession.refetch = function()
		pulls += 1
		state.marches = { returning }
		state.world.version += 1
	end
	replies = { function() return false, nil, "UNREACHABLE" end, reject("WORLD_VERSION_CONFLICT", "Changed.") }
	local lost = service.queue(player, order)
	assert(not lost.ok and lost.message == OrderFeedback.UNCERTAIN and pulls == 0)
	assert(service.queue(player, order) == lost and #posts == 1)
	now += 2.1
	local retry = service.queue(player, order)
	assert(not retry.ok and retry.message:find("returning") and #posts == 2 and pulls == 1, retry.message)
	assert(posts[1].commandId ~= posts[2].commandId)

	for _, phase in { "returning", "diverted", "complete", "awaiting_battle", "missing", "foreign" } do
		local march = table.clone(column)
		march.status = phase
		if phase == "diverted" then
			march.status, march.kind, march.fromVillageId, march.targetVillageId = "returning", "return", "elsewhere", "home"
		elseif phase == "foreign" then march.status, march.kingdomId = "returning", "theirs" end
		local journeys = if phase == "missing" then {} else { march }
		state.marches = journeys
		local localResult = recall()
		assert(not localResult.ok and #posts == 0)
		local expected = if phase == "awaiting_battle" then "walls" elseif phase == "complete" then "ended"
			elseif phase == "returning" or phase == "diverted" then "returning" else "unavailable"
		assert(localResult.message:find(expected) and not localResult.message:find("home")
			and not localResult.message:find("accepted"), phase .. ": " .. localResult.message)
		state.marches = { column }
		modules.WorldSession.refetch = function() state.world.version += 1 state.marches = journeys end
		replies = { reject("WORLD_VERSION_CONFLICT", "Changed.") }
		local refreshed = recall()
		assert(not refreshed.ok and refreshed.message == localResult.message and #posts == 1, phase)
	end
	state.marches = { column }
	modules.WorldSession.refetch = original
	print("PASS  recall receipts prove the turn only, and late recalls report the owner's latest phase without resubmission")
end

-- These retries get a NEW commandId. The player can leave during either
-- the original HTTP request or the refresh after a version conflict.
for _, boundary in { "field", "refresh", "offline", "recovered", "replacement" } do
	local linked, status = true, "online"
	local identity = { kingdomId = "ours", robloxUserId = 1, connectionRevision = 0 }
	modules.WorldSession.getIdentity = function() return if linked then identity else nil end
	modules.WorldSession.getStatus = function() return status end
	modules.WorldSession.getState = function() return if linked then state else nil end
	modules.WorldSession.refetch = function()
		if boundary == "refresh" then linked = false
		elseif boundary == "replacement" then identity = table.clone(identity)
		elseif boundary == "recovered" then identity.connectionRevision += 1
		else status = "offline" end
		return false
	end
	local field = { kind = "battleOrder", battleId = "field", squad = "vanguard" }
	local function refused(id)
		if boundary == "field" then
			linked = false
			return reject("INVALID_ORDER", "The next valid battle order is sequence 3.")(id)
		end
		return reject("WORLD_VERSION_CONFLICT", "World changed.")(id)
	end
	replies = { refused, accept }
	table.clear(posts)
	local result = service.queue({ Name = "Warden" }, if boundary == "field" then field else attack)
	assert(not result.ok and #posts == 1, boundary .. " retried after a disconnect: " .. #posts .. " posts")
	assert(result.message:find("Review"), result.message)
end
print("PASS  losing the commander or the realm blocks new orders after a confirmed refusal")

-- A refresh may time out, or lose a race to the owner's newer watch.
-- Only the latter has a usable snapshot for a corrective retry.
for _, watchWon in { false, true } do
	local version = state.world.version + 1
	modules.WorldSession.getIdentity = function() return owner end
	modules.WorldSession.getStatus = function() return "online" end
	modules.WorldSession.getState = function() return state end
	modules.WorldSession.refetch = function()
		if watchWon then state.world.version = version end
		return false
	end
	replies = { function(id)
		local answered, status, receipt = reject("WORLD_VERSION_CONFLICT", "World changed.")(id)
		receipt.payload.currentWorldVersion = version
		return answered, status, receipt
	end, accept }
	table.clear(posts)
	local result = service.queue({ Name = "Warden" }, attack)
	if watchWon then
		assert(result.ok and #posts == 2 and posts[2].expectedWorldVersion == version)
	else
		assert(not result.ok and #posts == 1, "a timed-out refresh resubmitted the known stale version")
	end
end
print("PASS  a newer watch can rescue a failed refresh but a stale cache cannot")

-- A respawn during HTTP cannot turn an already-paid rally into a new
-- steering command from home. Resuming on the field costs no extra order.
local knight: any = { Character = {} }
local originalBody = knight.Character
local atGate = true
local tracked, sequence
local session = modules.WorldSession
session.fieldPointFor = function()
	if atGate then return 2500, 4333 end
	return nil, nil
end
session.registerRally = function(player, battleId, seq, squad, character)
	assert(player == knight and battleId == "field" and squad == "vanguard")
	tracked, sequence = character, seq
end
session.rallyFor = function() return sequence end
session.refetch = function()
	knight.Character = {}
	atGate = false
end
local rally = { kind = "battleRally", battleId = "field", squad = "vanguard" }
table.clear(posts)
replies = { accept }
assert(service.queue(knight, rally).ok and #posts == 1)
assert(not service.queue(knight, rally).ok and #posts == 1, "a previous rally claimed success from home")
assert(tracked == originalBody, "a delayed response bound an unrequested respawn")
atGate = true
assert(service.queue(knight, rally).ok and #posts == 1 and tracked == knight.Character)
assert(sequence == posts[1].command.payload.sequence)
print("PASS  an accepted rally requires a live commander to resume and never spends a second order")

-- A version correction creates a fresh command ID. A body
-- that left or was replaced during HTTP cannot authorize a new rally.
for _, boundary in { "left", "respawn", "sequence", "stale", "present" } do
	local commander: any = { Character = {} }
	atGate = true
	sequence = nil
	session.registerRally = function() end
	session.refetch = function()
		if boundary == "left" then atGate = false
		elseif boundary == "respawn" then commander.Character = {} end
	end
	local function correction(id)
		if boundary == "sequence" or boundary == "stale" then
			atGate = boundary == "stale"
			return reject("INVALID_ORDER", "The next valid battle order is sequence 5.")(id)
		end
		return reject("WORLD_VERSION_CONFLICT", "Refresh.")(id)
	end
	replies = { correction, accept }
	table.clear(posts)
	local response = service.queue(commander, rally)
	if boundary == "present" then assert(response.ok and #posts == 2)
	elseif boundary == "stale" then assert(not response.ok and #posts == 1 and response.message == fieldChanged)
	else assert(not response.ok and #posts == 1, boundary .. " corrected a rally without a present commander") end
end
print("PASS  only the original commander on the battlefield can retry a refused rally")
