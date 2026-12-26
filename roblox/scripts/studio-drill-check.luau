--!strict
-- Driven by server/test/studio-drill.test.ts on an ephemeral loopback port.
-- Real transport policy, WorldSession and CommandService. Player objects,
-- RemoteEvents, and the HttpService implementation are simulated in Lune.
local fs, luau, net = require("@lune/fs"), require("@lune/luau"), require("@lune/net")
local serde, date = require("@lune/serde"), require("@lune/datetime")
local base, phase = table.unpack(require("@lune/process").args)
assert(base:match("^http://127%.0%.0%.1:%d+$") and (phase == "scout" or phase == "attack"))
local function signal()
	return { Connect = function(self, callback) self.fire = callback end }
end
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return {} end }
local remotes, delivered, posts = {}, {}, {}
local function instance()
	local obj = {
		Fire = function() end,
		FireClient = function(remote, player, message)
			assert(remote.Name == "StateSync" and message.status == "online")
			assert(message.snapshot.player.username == "roblox:" .. tostring(player.UserId))
			delivered[player] = message.snapshot
		end,
	}
	table.insert(remotes, obj)
	return obj
end
local function child(_, key) return key end
local services = {
	Players = players, RunService = { IsStudio = function() return true end },
	ProximityPromptService = { PromptTriggered = signal() },
	ReplicatedStorage = { WaitForChild = function(_, name)
		if name == "WorldShared" then return { WaitForChild = child } end
		assert(name == "WorldRemotes")
		return { WaitForChild = function(_, key)
			for _, remote in remotes do if remote.Name == key then return remote end end
			error("missing " .. key)
		end }
	end },
	HttpService = {
		GenerateGUID = function() return "drill-" .. phase .. "-" .. tostring(#posts + 1) end,
		JSONEncode = function(_, v) return serde.encode("json", v) end,
		JSONDecode = function(_, v) return serde.decode("json", v) end,
		RequestAsync = function(_, req)
			local prefix = base .. "/api/roblox/"
			assert(req.Method == "POST" and req.Url:sub(1, #prefix) == prefix)
			if req.Url == base .. "/api/roblox/commands" then table.insert(posts, serde.decode("json", req.Body)) end
			local res = net.request({ url = req.Url, method = req.Method, headers = req.Headers, body = req.Body })
			return { StatusCode = res.statusCode, Body = res.body }
		end,
	},
}
local modules = { Config = { CONTRACT_VERSION = 1, HEARTBEAT_SECONDS = 10, API_BASE = base } }
local environment = {
	Color3 = require("@lune/roblox").Color3,
	game = { GetService = function(_, key) return assert(services[key], key) end },
	script = { Parent = { WaitForChild = child, GetAttribute = function(_, key)
		assert(key == "WorldEnvironment")
		return "development"
	end } },
	Instance = { new = instance },
	workspace = { GetServerTimeNow = os.clock },
	DateTime = { fromIsoDate = function(value)
		return { UnixTimestampMillis = date.fromIsoDate(value).unixTimestampMillis }
	end },
	task = {
		-- Run the actual join callbacks, leaving the repeating heartbeat parked.
		spawn = function(fn, ...) if select("#", ...) > 0 then fn(...) end end,
		wait = function() error("unexpected retry") end,
	},
	require = function(name) return assert(modules[name], name) end,
	print = function() end, warn = function() end,
}
local function load(folder, names)
	for _, name in names do
		modules[name] = luau.load(fs.readFile("roblox/src/" .. folder .. "/" .. name .. ".luau"), { environment = environment })()
	end
end
load("shared", { "TimeUtil", "Buildings", "BattleConfig", "OrderFeedback", "PracticeSiegeConfig", "MarchBriefing" })
load("server", { "ConnectionPolicy", "ApiClient", "WorldSession", "CommandService" })
local queue = services.ReplicatedStorage:WaitForChild("WorldRemotes"):WaitForChild("QueueCommand").OnServerInvoke
local function join(id)
	local player = { UserId = id, Name = "Fixture", DisplayName = "Fixture", Parent = players }
	players.PlayerAdded.fire(player)
	assert(modules.WorldSession.getIdentity(player).robloxUserId == id)
	assert(delivered[player] == modules.WorldSession.getState(player))
	return player
end
local a, b
if phase == "scout" then a, b = join(-1), join(-2) else b, a = join(-2), join(-1) end
local here, there = delivered[a].kingdom.capitalVillageId, delivered[b].kingdom.capitalVillageId
assert(here ~= there)
assert(not queue(a, { kind = "scout", villageId = there, targetVillageId = here, robloxUserId = -2 }).ok and #posts == 0)
local order: any = { kind = phase, villageId = here, targetVillageId = there, robloxUserId = -2 }
if phase == "attack" then
	local report = delivered[a].scoutReports[1]
	assert(report.targetVillageId == there and #delivered[b].scoutReports == 0)
	order.expectedOwner, order.expectedReport = delivered[b].kingdom.id, report.id
	order.route, order.musterDivisor = "woods", 1
	for _, city in delivered[a].world.villages do
		if city.id == here then order.expectedArmy = modules.Buildings.musterFrom(city.army, false, 1) end
	end
end
local result = queue(a, order)
assert(result.ok, result.message)
queue(a, order) -- double tap, now with an empty garrison or a cached receipt
assert(#posts == 1 and posts[1].robloxUserId == -1)
assert(posts[1].command.type == "march.launch" and posts[1].command.payload.kind == phase)
assert(#delivered[a].marches > 0)
if phase == "scout" then
	-- B's local snapshot predates A's march. Exercise a real conflict retry.
	local levy = queue(b, { kind = "recruit", villageId = there, troop = "militia", quantity = 1 })
	assert(levy.ok, levy.message)
	assert(#posts == 3 and posts[2].robloxUserId == -2 and posts[3].robloxUserId == -2)
	assert(#delivered[b].recruitmentJobs == 1 and #delivered[b].marches == 0)
end
print("PASS  two simulated clients issued " .. phase .. " through the real command bridge")
