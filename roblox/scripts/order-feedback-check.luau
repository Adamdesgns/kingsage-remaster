--!strict
-- Exercise the real queue with a scripted transport at the ApiClient boundary.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Buildings = require("../src/shared/Buildings")
local OrderFeedback = require("../src/shared/OrderFeedback")
local army = { axe = 16 }
local state = {
	world = { version = 1, villages = {
		{ id = "home", kingdomId = "ours", army = army }, { id = "salt", kingdomId = "theirs" },
	} },
	scoutReports = { { targetVillageId = "salt" } },
	battleSessions = { { id = "field", status = "open" } },
}
local posts, logs, replies = {}, {}, {} :: { any }
local refetches, guid = 0, 0
local function log(line) table.insert(logs, line) end
local modules: any = {
	Buildings = Buildings, OrderFeedback = OrderFeedback,
	BattleConfig = { SQUADS = { { id = "vanguard" } }, ORDER_CAP = 5, ORDER_SPACE = 5000 },
	WorldSession = {
		getStatus = function() return "online" end,
		getIdentity = function() return { kingdomId = "ours", robloxUserId = 1 } end,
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
local function send(request, responses, outcome, message, pulls)
	local player = { Name = "Warden" }
	table.clear(posts)
	table.clear(logs)
	refetches, replies = 0, responses
	local result = service.queue(player, request)
	assert(#posts == #responses and refetches == pulls, "unexpected retry or state pull")
	assert(result.ok == (outcome == "accepted") and result.message == message, result.message)
	assert(#logs == 1 and logs[1]:find("[World] " .. outcome .. " ", 1, true), tostring(logs[1]))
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
send({ kind = "battleOrder", battleId = "field", squad = "vanguard" },
	{ reject("INVALID_ORDER", "The next valid battle order is sequence 2."), accept }, "accepted", "Order carried.", 1)
assert(posts[1].command.payload.sequence == 1 and posts[2].command.payload.sequence == 2)
print("PASS  confirmed acceptance, refusals, rate limit, version and field sequence retries")

-- The sent force stays identical in each case. A snapshot refresh can
-- still change what the player believed they were leaving or attacking.
local watched = table.clone(attack)
watched.expectedOwner, watched.expectedReport, watched.expectedGuard = "theirs", "report", 8
for _, change in { "owner", "scout", "guard", "unrelated" } do
	state.scoutReports[1].id = "report"
	state.world.villages[2].kingdomId = "theirs"
	army.axe = 16
	table.clear(posts)
	table.clear(logs)
	modules.WorldSession.refetch = function()
		if change == "owner" then state.world.villages[2].kingdomId = "third"
		elseif change == "scout" then state.scoutReports[1].id = "newer"
		elseif change == "guard" then army.axe = 17 end
		state.world.version += 1
	end
	replies = { reject("WORLD_VERSION_CONFLICT", "Refresh."), accept }
	local current = service.queue({ Name = "Commander" }, watched)
	if change == "unrelated" then
		assert(current.ok and #posts == 2)
	else
		assert(not current.ok and current.message:find("Review") and #posts == 1, change)
	end
end
print("PASS  version retry checks target, intelligence and guard even with the same eight fighters")
