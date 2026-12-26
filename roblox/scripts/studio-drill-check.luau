--!strict
-- Driven by server/test/studio-drill.test.ts on an ephemeral loopback port.
-- Real transport policy, WorldSession and CommandService. Player objects,
-- RemoteEvents, and the HttpService implementation are simulated in Lune.
local fs, luau, net = require("@lune/fs"), require("@lune/luau"), require("@lune/net")
local serde, date = require("@lune/serde"), require("@lune/datetime")
local base, phase, drill = table.unpack(require("@lune/process").args)
assert(base:match("^http://127%.0%.0%.1:%d+$") and table.find({ "scout", "attack", "contact", "recover", "recall", "rejoin", "settled", "field" }, phase))
local function signal()
	return { Connect = function(self, callback) self.fire = callback end }
end
local players = { PlayerAdded = signal(), PlayerRemoving = signal(), GetPlayers = function() return {} end }
local remotes, delivered, posts = {}, {}, {}
local receipt
local inspecting = phase == "rejoin" or phase == "settled"
local lost, clock = drill == "lost" or phase == "recall" or phase == "field" or (drill == "switch" and phase == "scout"), 0
local firstBody: string? = nil
local withheld = 0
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
		-- Each fresh process has a distinct phase and command ID namespace.
		GenerateGUID = function() return "drill-" .. phase .. "-" .. tostring(#posts + 1) end,
		JSONEncode = function(_, v) return serde.encode("json", v) end,
		JSONDecode = function(_, v) return serde.decode("json", v) end,
		RequestAsync = function(_, req)
			local prefix = base .. "/api/roblox/"
			assert(req.Method == "POST" and req.Url:sub(1, #prefix) == prefix)
			if req.Url == base .. "/api/roblox/commands" then table.insert(posts, serde.decode("json", req.Body)) end
			local res = net.request({ url = req.Url, method = req.Method, headers = req.Headers, body = req.Body })
			if req.Url == base .. "/api/roblox/commands" then
				receipt = serde.decode("json", res.body)
				if lost and #posts <= 3 then
					firstBody = firstBody or req.Body
					assert(req.Body == firstBody and receipt.type == "command.accepted")
					withheld += 1
					error("Simulated reply loss after commit")
				end
			end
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
		wait = function(seconds)
			assert(lost and (seconds == 1 or seconds == 2), "unexpected retry")
			clock += seconds
		end,
	},
	require = function(name) return assert(modules[name], name) end,
	print = function() end, warn = function() end,
}
if lost then environment.os = { clock = function() return clock end } end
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
-- The second join can itself advance the world. Drop the reply only
-- after the first player has a current panel to dispatch from.
if lost then assert(modules.WorldSession.refetch(a)) end
local here, there = delivered[a].kingdom.capitalVillageId, delivered[b].kingdom.capitalVillageId
assert(here ~= there)
if not inspecting then
	assert(not queue(a, { kind = "scout", villageId = there, targetVillageId = here, robloxUserId = -2 }).ok and #posts == 0)
end
if phase == "field" then
	local battle = delivered[a].battleSessions[1]
	assert(battle.status == "open" and battle.acceptedOrders == 1)
	local tap = { kind = "battleOrder", battleId = battle.id, squad = "vanguard",
		x = 3017, y = 1473, atMs = 0, expectedOrders = 1 }
	local missing = queue(a, tap)
	assert(not missing.ok and missing.message == modules.OrderFeedback.UNCERTAIN)
	assert(withheld == 3 and #posts == 3 and posts[1].command.payload.sequence == 2)
	assert(not queue(a, tap).ok and #posts == 3)
	clock += 2.1 -- Past local receipt reuse, before the next poll.
	local stale = queue(a, tap)
	assert(not stale.ok and #posts == 4,
		string.format("stale field tap sent %d posts, last sequence %d", #posts, posts[#posts].command.payload.sequence))
	assert(posts[4].commandId ~= posts[1].commandId and posts[4].command.payload.sequence == 2)
	assert(receipt.payload.code == "INVALID_ORDER" and stale.message:find("Review"))
	assert(delivered[a].battleSessions[1].acceptedOrders == 2)
	assert(not queue(a, tap).ok and #posts == 4, "old control spent a third order after refresh")
	print("PASS  two simulated clients, a lost field receipt and a stale tap spent one order")
	return
end
-- Drive the real War tab. Only the widget tree, layout and input are stubs.
local rb = require("@lune/roblox")
local source = fs.readFile("roblox/src/client/init.client.luau")
local function section(first: string, after: string): string
	local start = assert(source:find(first, 1, true), "Missing " .. first)
	local stop = assert(source:find(after, start, true), "Missing " .. after)
	return source:sub(start, stop - 1)
end
local scriptText = table.concat({
	"local buildTablePanel, tablePanel, myVillage; local inTableView, activeTab = true, 'war'",
	section("local function myKingdomId(", "local gui = Instance.new"),
	section("local function makeLabel(", "\nend") .. "\nend",
	section("local attackPlan:", "local function openTableView("),
	"return buildTablePanel",
}, "\n")
local actor = a
local snapshot = delivered[a]
local latest = { snapshot = snapshot, status = "online" }
local objects: { any } = {}
local function newInstance(class: string): any
	local obj: any = { ClassName = class, Activated = {} }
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
local function press(label, rowName)
	for _, obj in objects do
		if obj.ClassName ~= "TextButton" then continue end
		local row = if obj.Parent.Name == "Actions" then obj.Parent.Parent else obj.Parent
		local name = row:FindFirstChild("Name")
		local matches = obj.Text == label or (name and name.Text:find(label, 1, true))
		if matches and (not rowName or (name and name.Text:find(rowName, 1, true))) then
			obj.click()
			return obj.click
		end
	end
	error("Missing War action " .. label)
end
local function hasText(text)
	for _, obj in objects do
		if obj.Text and obj.Text:find(text, 1, true) then return true end
	end
	return false
end
local function noop() end
local function run(fn) fn() end
local result, feedback
local refresh = luau.load(scriptText, { debugName = "DrillWarTable", environment = {
	Buildings = modules.Buildings, MarchBriefing = modules.MarchBriefing, OrderFeedback = modules.OrderFeedback,
	TimeUtil = modules.TimeUtil, nowServerSeconds = function() return modules.TimeUtil.isoToEpoch(latest.snapshot.serverTime) end,
	MerlinStory = require("../src/client/MerlinStory"),
	latest = latest, panelRows = {}, resourceBar = { Visible = false }, practiceSiege = { hide = noop },
	camera = { ViewportSize = rb.Vector2.new(390, 844) },
	GuiService = { GetGuiInset = function() return rb.Vector2.zero, rb.Vector2.zero end },
	Instance = { new = newInstance }, Color3 = rb.Color3, Vector2 = rb.Vector2, Enum = rb.Enum,
	UDim = rb.UDim, UDim2 = rb.UDim2, addCorner = noop, addStroke = noop,
	toast = function(message, good) feedback = { message = message, ok = good } end,
	task = { spawn = run, defer = run, delay = noop },
	queueCommand = { InvokeServer = function(_, request)
		request.robloxUserId = if actor == a then -2 else -1 -- spoofed actor must not replace the caller
		result = queue(actor, request)
		return result
	end },
} })()
refresh()
if inspecting then
	local trip = snapshot.marches[1]
	assert(#snapshot.marches == 1 and trip.kind == "scout" and trip.kingdomId == snapshot.kingdom.id)
	assert(trip.fromVillageId == here and trip.targetVillageId == there)
	if phase == "rejoin" then
		assert(trip.status == "outbound" and hasText("Scout party on the road"))
	else
		assert(trip.status == "complete" and not hasText("Scout party on the road"))
		assert(#snapshot.scoutReports == 1 and snapshot.scoutReports[1].marchId == trip.id and hasText("Scout saw"))
	end
	assert(#delivered[b].marches == 0 and #delivered[b].scoutReports == 0)
	assert(not serde.encode("json", delivered[b]):find(trip.id, 1, true))
	assert(#posts == 0 and result == nil and receipt == nil)
	print("PASS  private state only, no new command")
	return
elseif phase == "recall" then
	local wave
	for _, march in snapshot.marches do
		if march.kind == "attack" and march.status == "outbound" then wave = march end
	end
	assert(wave and #delivered[b].watchReports == 1)
	local function recall()
		press("Recall")
		press("RECALL - sure?")
	end
	recall()
	assert(withheld == 3 and clock == 3 and #posts == 3)
	assert(posts[1].command.type == "march.cancel" and posts[1].command.payload.marchId == wave.id)
	assert(posts[1].robloxUserId == -1 and receipt.payload.commandId == posts[1].commandId)
	assert(receipt.payload.march.id == wave.id and receipt.payload.march.status == "returning")
	assert(not result.ok and feedback.message == modules.OrderFeedback.UNCERTAIN)
	assert(delivered[a] == snapshot and wave.status == "outbound")
	recall()
	assert(#posts == 3 and feedback.message == modules.OrderFeedback.UNCERTAIN)
	clock += 2.1
	recall()
	assert(#posts == 4 and posts[4].commandId ~= posts[1].commandId)
	assert(posts[4].command.type == "march.cancel" and posts[4].command.payload.marchId == wave.id)
	assert(receipt.payload.code == "WORLD_VERSION_CONFLICT" and not result.ok and not feedback.ok)
	assert(feedback.message:find("returning") and not feedback.message:find("walls")
		and not feedback.message:find("home") and not feedback.message:find("accepted"), feedback.message)
	latest.snapshot = delivered[a]
	refresh()
	assert(hasText("Recalled before"))
	for _, obj in objects do
		assert(obj.Text ~= "Recall" and obj.Text ~= "RECALL - sure?", "returning party still offered a recall")
	end
	assert(modules.WorldSession.refetch(b))
	assert(#delivered[b].watchReports == 0 and #delivered[b].marches == 0)
elseif phase == "contact" or phase == "recover" then
	-- A tap queued on a previous panel must not spend an order after a
	-- rebuild. The current menu remains usable without leaving the table.
	local stale
	for _, item in objects do
		if item.Text == "Take field" then stale = item.click end
	end
	assert(stale)
	refresh()
	stale()
	assert(#posts == 0, "retired panel opened a battle")
	press("Take field")
	assert(#posts == 1 and posts[1].robloxUserId == -1 and posts[1].command.type == "battle.open")
	if drill == "levy" and phase == "contact" then
		assert(not result.ok and receipt.type == "command.rejected" and receipt.payload.code == "STALE_SCOUT_REPORT")
		assert(not feedback.ok and feedback.message == modules.OrderFeedback.STALE_SCOUT_REPORT, feedback.message)
		-- Only this explicit tap should spend a scout. The original fighters
		-- remain at the walls until the authority receives a valid order.
		press("Scout", delivered[b].kingdom.name)
		assert(result.ok and #posts == 2 and posts[2].command.type == "march.launch")
		assert(posts[2].command.payload.kind == "scout" and posts[2].command.payload.targetVillageId == there)
	else
		assert(result.ok and receipt.type == "command.accepted", result.message)
		assert(feedback.ok)
	end
else
	local target
	for _, village in snapshot.world.villages do
		if village.id == there then target = village.name; break end
	end
	assert(target, "missing target")
	local again = press(if phase == "scout" then "Scout" else "Plan", target)
	if lost then
		assert(not result.ok and feedback.message == modules.OrderFeedback.UNCERTAIN and clock == 3)
		assert(withheld == 3 and receipt.type == "command.accepted", tostring(receipt.payload.code))
		assert(posts[1].command.payload.targetVillageId == there, "wrong scout target")
		assert(#posts == 3 and #delivered[a].marches == 0 and #delivered[b].marches == 0)
		if drill == "switch" then
			print("PASS  three lost receipts, one departure, close before refresh")
			return
		end
		again()
		assert(#posts == 3 and not result.ok)
		clock += 2.1 -- Beyond receipt reuse, still before the normal poll.
		again()
		assert(#posts == 4 and posts[4].commandId ~= posts[1].commandId,
			string.format("%d posts, %s, %s, %d orders", #posts, tostring(receipt.payload.code), tostring(feedback.message), #delivered[a].marches))
		assert(receipt.payload.code == "WORLD_VERSION_CONFLICT" and not result.ok and feedback.message:find("Review"))
		assert(#delivered[a].marches == 1 and #delivered[b].marches == 0)
		latest.snapshot = delivered[a]
		refresh()
		assert(hasText("Scout party on the road"))
		print("PASS  three lost receipts, one departure, visible review and no second dispatch")
		return
	end
	if phase == "attack" then
		assert(snapshot.scoutReports[1].targetVillageId == there and #delivered[b].scoutReports == 0)
		press("Woods")
		press("Review")
		assert(#posts == 0 and hasText("24 fighters") and hasText("0 fighters remain"))
		again = press("Send now")
	end
	assert(result.ok, result.message)
	again() -- Double tap the same callback after the first order.
	assert(#posts == 1 and posts[1].robloxUserId == -1)
	assert(posts[1].command.type == "march.launch" and posts[1].command.payload.kind == phase)
	assert(#delivered[a].marches > 0)
end
if phase == "scout" and drill == "levy" then
	-- B's local snapshot predates A's march. Exercise a real conflict retry.
	actor, latest.snapshot = b, delivered[b]
	press("Village")
	press("x1", "Farmer's Militia")
	assert(result.ok, result.message)
	assert(#posts == 3 and posts[2].robloxUserId == -2 and posts[3].robloxUserId == -2)
	assert(#delivered[b].recruitmentJobs == 1 and #delivered[b].marches == 0)
end
print("PASS  two simulated clients issued " .. phase .. " through the real command bridge")
