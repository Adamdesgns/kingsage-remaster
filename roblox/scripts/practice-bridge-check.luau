--!strict
-- Execute the complete CommandService against the real practice validator and
-- fake Roblox services. No HTTP, live world, or Studio state is used here.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local Config = luau.load(fs.readFile("roblox/src/shared/PracticeSiegeConfig.luau"))()
local source = fs.readFile("roblox/src/server/CommandService.luau")
local checks = 0
local function check(name: string, condition: boolean)
	assert(condition, name)
	checks += 1
	print("PASS  " .. name)
end

local function request(): any
	local routes, objectives = Config.defaults()
	return { kind = "practiceSiege", version = Config.VERSION, routes = routes, objectives = objectives, defensePlan = Config.DEFENSE_PLAN }
end

local function harness(response: any, options: any?): any
	options = options or {}
	local sent = {}
	local statistics = { refetches = 0, guids = 0 }
	local player = { Name = "Practitioner", UserId = 42 }
	local identity = { robloxUserId = 42, kingdomId = "mine", outdated = options.outdated == true }
	local snapshot = { world = { version = 37, villages = { { id = "owned", kingdomId = "mine", buildings = { warehouse = 1 } } } } }
	local api = {
		postFull = function(path, body)
			local entry = { path = path, body = body }
			table.insert(sent, entry)
			local reply = if typeof(response) == "function" then response(body, #sent) else response
			entry.reply = reply
			if options.onPost then options.onPost() end
			return options.answered ~= false, options.statusCode or 200, reply
		end,
	}
	local session = setmetatable({
		getStatus = function() return options.status or "online" end,
		getIdentity = function() return if options.noIdentity then nil else identity end,
		getState = function() return if options.noSnapshot then nil else snapshot end,
		refetch = function() statistics.refetches += 1 end,
	}, { __index = function(_, key) error("unexpected production session operation: " .. tostring(key)) end })
	local modules = {
		Buildings = require("../src/shared/Buildings"),
		BattleConfig = setmetatable({}, { __index = function() error("practice consulted production battle rules") end }),
		PracticeSiegeConfig = Config,
		MarchBriefing = require("../src/shared/MarchBriefing"),
		OrderFeedback = require("../src/shared/OrderFeedback"),
		ApiClient = api,
		WorldSession = session,
	}
	local shared = { WaitForChild = function(_self, name) assert(modules[name]); return name end }
	local remote = {}
	local remotes = { WaitForChild = function(_self, name)
		if name == "QueueCommand" then return remote end
		assert(name == "Toast")
		return { FireClient = function() error("unexpected toast") end }
	end }
	local services = {
		HttpService = { GenerateGUID = function(_self, braces)
			assert(braces == false)
			statistics.guids += 1
			return "practice-guid-" .. statistics.guids
		end },
		ProximityPromptService = { PromptTriggered = { Connect = function() end } },
		ReplicatedStorage = { WaitForChild = function(_self, name)
			if name == "WorldShared" then return shared end
			assert(name == "WorldRemotes")
			return remotes
		end },
	}
	local service = luau.load(source, { environment = {
		game = { GetService = function(_self, name) return assert(services[name], name) end },
		script = { Parent = shared },
		require = function(name) return assert(modules[name], name) end,
		os = { clock = function() return options.now or 0 end },
		print = function() end,
		warn = function() end,
	} })()
	return { service = service, remote = remote, sent = sent, statistics = statistics, player = player, identity = identity, snapshot = snapshot }
end

-- Round-trip the cartesian product of the planner's own default routes
-- through game-core. No synthetic win or combat calculation in the bridge.
local kestrel = process.args[1] == "--kestrel"
if process.args[1] == "--plans" or process.args[1] == "--results" or kestrel then
	local plans = {}
	for _, defensePlan in (if kestrel then {} else Config.DEFENSE_PLANS) do
		for _, v in Config.OBJECTIVES do
			for _, a in Config.OBJECTIVES do
				for _, r in Config.OBJECTIVES do
					local objectives = { vanguard = v.id, archers = a.id, riders = r.id }
					local routes = {}
					for id, objective in objectives do routes[id] = Config.defaultRoute(id, objective) end
					table.insert(plans, { version = Config.VERSION, defensePlan = defensePlan, routes = routes, objectives = objectives })
				end
			end
		end
	end
	if process.args[1] == "--plans" then
		print(serde.encode("json", plans))
		return
	end
	local records = serde.decode("json", require("@lune/stdio").readToEnd())
	if kestrel then
		local flight = require("../src/client/KestrelRun")
		local seen, clear, nearMiss, crossfire = {}, 0, 0, 0
		for _,record in records do
			local order = record.validated
			local pt = order.routes.vanguard[2]
			local bend = assert(flight.point(pt))
			local key = bend.x .. "/" .. bend.y
			assert(not seen[key] and order.defensePlan=="towerCrossfire")
			seen[key]=true
			local result = assert(flight.read(record,Config),key)
			if result.clear then clear+=1
			elseif result.lost==0 then nearMiss+=1
			elseif string.find(result.line,"Both towers") then crossfire+=1 end
			table.insert(plans,order)
		end
		assert(#plans==315 and clear==8 and nearMiss==22 and crossfire==3)
		local wrong = records[1]
		local events = wrong.phaseEvents
		table.insert(events,1,{phase="approach",code="outsideTowerRange",squad="vanguard",casualties=0})
		table.insert(events,2,{phase="approach",code="towerFire",squad="vanguard",feature="westTower",casualties=1})
		assert(not flight.read(wrong,Config),"ambiguous report awarded a clear line")
		table.remove(events,2)
		table.remove(events,1)
	end
	assert(#records == #plans)
	local bridge = harness(function(body, index)
		assert(body.command.type == "practice.siege.resolve")
		return { type = "command.accepted", payload = {
			commandId = body.commandId, worldVersion = 37, practiceSiege = records[index],
		} }
	end)
	for index, plan in plans do
		local order = table.clone(plan)
		order.kind = "practiceSiege"
		local outcome = bridge.remote.OnServerInvoke(bridge.player, order)
		assert(outcome.ok and outcome.practiceSiege == records[index], "report rejected at case " .. index)
	end
	assert(#bridge.sent == #records and bridge.statistics.refetches == 0)
	print("PASS  " .. #records .. " unchanged resolver reports")
	return
end

-- For the HTTP contract test, emit the actual command on one pass and
-- feed the unmodified world response back with the same GUID on the next.
if process.args[1] == "--envelope" or process.args[1] == "--receipt" then
	local emit = process.args[1] == "--envelope"
	local reply = if emit then nil else serde.decode("json", process.args[2])
	local bridge = harness(reply)
	local result = bridge.remote.OnServerInvoke(bridge.player, request())
	assert(#bridge.sent == 1 and bridge.statistics.refetches == 0)
	if emit then
		print(serde.encode("json", bridge.sent[1].body))
	else
		assert(result.ok and result.practiceSiege == reply.payload.practiceSiege, result.message)
		print(serde.encode("json", result.practiceSiege))
	end
	return
end

local function accepted(body: any): any
	local payload: any = { commandId = body.commandId, worldVersion = 9999 }
	if body.command.type == "practice.siege.resolve" then
		payload.practiceSiege = {
			mode = "practice", outcome = "attackerWin", validated = body.command.payload,
			attackerCasualties = { vanguard = 1, archers = 1, riders = 2, total = 4 },
			phaseEvents = {
				{ phase = "wall", feature = "gate", code = "objectiveWon", text = "The gate opened.", position = { x = 50, y = 34 }, casualties = 0 },
				{ phase = "wall", squad = "vanguard", code = "enteredFort", text = "Vanguard entered.", position = { x = 50, y = 34 }, casualties = 0 },
				{ phase = "wall", squad = "archers", code = "blockedAtWall", text = "Archers stopped.", position = { x = 28, y = 34 }, casualties = 1 },
				{ phase = "wall", squad = "riders", code = "blockedAtWall", text = "Riders stopped.", position = { x = 72, y = 34 }, casualties = 2 },
				{ phase = "keep", code = "siegeWon", text = "The practice fort is yours.", casualties = 1 },
			},
		}
	end
	return { type = "command.accepted", payload = payload }
end
local bridge = harness(accepted)
local plan = request()
-- These caller claims must not redirect the command or enter its pure payload.
plan.robloxUserId = 999
plan.battleId = "foreign-battle"
plan.villageId = "foreign-village"
local before = serde.encode("json", bridge.snapshot)
local result = bridge.remote.OnServerInvoke(bridge.player, plan)
check("non-village practice request returns the exact server result", result.ok == true and result.practiceSiege == bridge.sent[1].reply.payload.practiceSiege)
check("practice uses existing Roblox command endpoint and session identity", #bridge.sent == 1 and bridge.sent[1].path == "/api/roblox/commands" and bridge.sent[1].body.robloxUserId == 42)
local envelope = bridge.sent[1].body
check("practice receives a command ID and does not invent a version", envelope.commandId == "practice-guid-1" and envelope.expectedWorldVersion == 37)
local payload = envelope.command.payload
check("bridge forwards only the pure-core practice payload", envelope.command.type == "practice.siege.resolve"
	and payload.version == Config.VERSION and payload.routes == plan.routes and payload.objectives == plan.objectives
	and payload.defensePlan == plan.defensePlan and payload.kind == nil and payload.villageId == nil and payload.battleId == nil and payload.robloxUserId == nil)
check("practice acceptance neither refetches nor changes live world/session state", bridge.statistics.refetches == 0 and serde.encode("json", bridge.snapshot) == before and bridge.identity.kingdomId == "mine")
local replay = bridge.service.queue(bridge.player, plan)
check("same-intent protection retains the exact accepted practice result", replay == result and #bridge.sent == 1)
plan.routes.vanguard[1].x = 48
local changed = bridge.service.queue(bridge.player, plan)
check("a changed route is a new intent even inside the repeat window", changed.ok and #bridge.sent == 2 and bridge.sent[2].body.commandId == "practice-guid-2")

for _, code in { "INVALID_PRACTICE_SIEGE", "WORLD_VERSION_CONFLICT", "INVALID_ORDER", "RATE_LIMITED" } do
	local message = "Exact realm refusal for " .. code .. ": sequence 7 — try another route."
	local status = if code == "INVALID_PRACTICE_SIEGE" then 400 elseif code == "RATE_LIMITED" then 429 else 409
	local refused = harness({ type = "command.rejected", payload = {
		commandId = "practice-guid-1", code = code, message = message, currentWorldVersion = 444,
	} }, { statusCode = status })
	local rejectedPlan = request()
	rejectedPlan.battleId = "forged-live-battle"
	local refusal = refused.service.queue(refused.player, rejectedPlan)
	check(code .. " keeps the server message and does not enter live battle/version retries", not refusal.ok and refusal.message == message and refusal.practiceSiege == nil and #refused.sent == 1 and refused.statistics.refetches == 0 and refused.snapshot.world.version == 37)
end

for _, malformed in {
	function(plan) plan.version = 999 end,
	function(plan) plan.routes.vanguard = nil end,
	function(plan) plan.routes.archers[1].x = 10.5 end,
	function(plan) plan.objectives.riders = "unknown-target" end,
	function(plan) plan.routes.vanguard[1].y = 101 end,
} do
	local invalid = request()
	malformed(invalid)
	local valid, reason = Config.validateRequest({ version = invalid.version, routes = invalid.routes, objectives = invalid.objectives, defensePlan = invalid.defensePlan })
	local localBridge = harness(accepted)
	local refusal = localBridge.service.queue(localBridge.player, invalid)
	check("shared validation refuses malformed practice before HTTP: " .. tostring(reason), not valid and not refusal.ok and refusal.message == reason and #localBridge.sent == 0)
end

for _, body in { {}, { type = "command.accepted", payload = {} }, { type = "command.accepted", payload = { practiceSiege = "bad" } }, { error = { code = "BAD_KEY" } } } do
	local malformedBridge = harness(body)
	local badResult = malformedBridge.service.queue(malformedBridge.player, request())
	check("missing/invalid result and auth errors cannot masquerade as practice success", not badResult.ok and badResult.practiceSiege == nil and malformedBridge.statistics.refetches == 0)
end
for _, sample in {
	{ "missing receipt ID", function(payload) payload.commandId = nil end },
	{ "unrelated receipt ID", function(payload) payload.commandId = "previous" end },
	{ "missing world version", function(payload) payload.worldVersion = nil end },
	{ "missing practice data", function(payload) payload.practiceSiege = nil end },
	{ "non-practice data", function(payload) payload.practiceSiege.mode = "battle" end },
	{ "outcome missing", function(payload) payload.practiceSiege.outcome = nil end },
	{ "incomplete casualties", function(payload) payload.practiceSiege.attackerCasualties.riders = nil end },
	{ "inconsistent score", function(payload) payload.practiceSiege.attackerCasualties.total = 3 end },
	{ "losses exceed the supplied force", function(payload)
		local receipt = payload.practiceSiege
		receipt.attackerCasualties = { vanguard = 1, archers = 1, riders = 11, total = 13 }
		receipt.phaseEvents[4].casualties = 11
	end },
	{ "a missing event loss", function(payload) payload.practiceSiege.phaseEvents[1].casualties = nil end },
	{ "a negative event loss", function(payload)
		payload.practiceSiege.phaseEvents[3].casualties = -1
		payload.practiceSiege.phaseEvents[4].casualties = 4
	end },
	{ "a replay with different losses", function(payload) payload.practiceSiege.phaseEvents[5].casualties = 2 end },
	-- These contradictions preserve the echoed plan, outcome and total loss.
	{ "a second Riders verdict from a different vision", function(payload)
		local events = payload.practiceSiege.phaseEvents
		local entry = table.clone(events[2])
		entry.squad, entry.text = "riders", "Riders entered."
		table.insert(events, 4, entry)
	end },
	{ "a win with every squad stopped", function(payload)
		local events = payload.practiceSiege.phaseEvents
		events[2].code, events[2].casualties, events[5].casualties = "blockedAtWall", 1, 0
	end },
	{ "entry through a held gate", function(payload) payload.practiceSiege.phaseEvents[1].code = "objectiveHeld" end },
	{ "a missing gate decision", function(payload) table.remove(payload.practiceSiege.phaseEvents, 1) end },
	{ "a second gate decision", function(payload)
		local events = payload.practiceSiege.phaseEvents
		table.insert(events, 2, table.clone(events[1]))
	end },
	{ "a missing surviving squad", function(payload) table.remove(payload.practiceSiege.phaseEvents, 2) end },
	{ "a false wall loss assigned to another squad", function(payload)
		local events = payload.practiceSiege.phaseEvents
		events[2].squad, events[4].squad = "riders", "vanguard"
	end },
	{ "a gate entry with wall losses", function(payload) payload.practiceSiege.phaseEvents[4].code = "enteredFort" end },
	{ "a wall decision arriving during the approach", function(payload) payload.practiceSiege.phaseEvents[2].phase = "approach" end },
	{ "an off-board marker", function(payload) payload.practiceSiege.phaseEvents[1].position.x = 101 end },
	{ "an invalid marker", function(payload) payload.practiceSiege.phaseEvents[1].position.y = 0 / 0 end },
	{ "wrong result for this outcome", function(payload) payload.practiceSiege.outcome = "defenderWin" end },
	{ "empty event list", function(payload) payload.practiceSiege.phaseEvents = {} end },
	{ "unrenderable event", function(payload) payload.practiceSiege.phaseEvents[1].position = { y = 34 } end },
	{ "incomplete echo", function(payload) payload.practiceSiege.validated = { version = 1 } end },
	{ "other plan", function(payload)
		local other = table.clone(payload.practiceSiege.validated)
		other.defensePlan = "holdKeep"
		payload.practiceSiege.validated = other
	end },
} do
	local probe = harness(function(body, index)
		local reply = accepted(body)
		if index == 1 then sample[2](reply.payload) end
		return reply
	end)
	local bad = probe.service.queue(probe.player, request())
	check(sample[1] .. " cannot become a practice result", not bad.ok and not bad.practiceSiege
		and bad.message:find("Try the plan again", 1, true) ~= nil and #probe.sent == 1 and probe.statistics.refetches == 0)
	assert(probe.service.queue(probe.player, request()).ok and #probe.sent == 2, "bad reply blocked a clean retry")
end

for _, sample in {
	{ status = 400, code = "WORLD_VERSION_CONFLICT" },
	{ status = 429, code = "INVALID_PRACTICE_SIEGE" },
	{ status = 400, code = "INVALID_PRACTICE_SIEGE", id = "previous" },
	{ status = 409, code = "INVALID_ORDER", id = "previous" },
} do
	local refused = harness({ type = "command.rejected", payload = {
		commandId = sample.id or "practice-guid-1", code = sample.code, message = "unrelated", currentWorldVersion = 42,
	} }, { statusCode = sample.status })
	local result = refused.service.queue(refused.player, request())
	check("a mismatched refusal stays unconfirmed", not result.ok and result.message ~= "unrelated"
		and #refused.sent == 1 and refused.statistics.refetches == 0)
end

local connection = { answered = false }
local unreachable = harness(accepted, connection)
local unreachableResult = unreachable.service.queue(unreachable.player, request())
check("transport failure cannot become a local practice outcome", not unreachableResult.ok and unreachableResult.practiceSiege == nil and unreachable.statistics.refetches == 0)
connection.answered = true
local retry = unreachable.service.queue(unreachable.player, request())
check("an immediate manual retry can recover a lost practice reply", retry.ok and retry.practiceSiege
	and #unreachable.sent == 2 and unreachable.statistics.refetches == 0)

-- While HTTP yielded, the same player reconnected. The abandoned reply
-- cannot teach a lesson or occupy the new session's retry window.
local sessionOptions: any = {}
local reconnect = harness(accepted, sessionOptions)
sessionOptions.onPost = function() reconnect.identity.connectionRevision = 1 end
local late = reconnect.service.queue(reconnect.player, request())
local recovered = reconnect.service.queue(reconnect.player, request())
check("a previous connection's late result is discarded and a fresh retry works",
	not late.ok and not late.practiceSiege and recovered.ok and #reconnect.sent == 2 and reconnect.statistics.refetches == 0)

local fault = harness(function(body, index)
	if index == 1 then error("simulated adapter exception") end
	return accepted(body)
end)
local failed = fault.service.queue(fault.player, request())
check("a practice exception releases the lock and gives safe retry advice", not failed.ok
	and failed.message == unreachableResult.message and fault.service.queue(fault.player, request()).ok and #fault.sent == 2)

for _, options in { { status = "offline" }, { noIdentity = true }, { noSnapshot = true }, { outdated = true } } do
	local gated = harness(accepted, options)
	local gatedResult = gated.service.queue(gated.player, request())
	check("practice retains the existing online/identity/version admission gates", not gatedResult.ok and #gated.sent == 0)
end

local nested: any = nil
local reentrant: any = nil
reentrant = harness(accepted, { onPost = function()
	nested = reentrant.service.queue(reentrant.player, request())
end })
local outer = reentrant.service.queue(reentrant.player, request())
check("concurrent practice taps share existing per-player in-flight protection", outer.ok and nested and not nested.ok and nested.message == "Still carrying out your last order." and #reentrant.sent == 1)

local clock = { now = 0 }
local production = harness(accepted, clock)
local denied = production.service.queue(production.player, { kind = "build", villageId = "foreign", building = "warehouse" })
check("adding practice does not weaken village ownership checks", not denied.ok and #production.sent == 0)
local built = production.service.queue(production.player, { kind = "build", villageId = "owned", building = "warehouse" })
check("ordinary village acceptance still refreshes live state", built.ok and built.practiceSiege == nil and production.statistics.refetches == 1 and production.sent[1].body.command.type == "village.build.queue")

local practice = production.service.queue(production.player, request())
local function build()
	return production.service.queue(production.player, { kind = "build", villageId = "owned", building = "warehouse" })
end
clock.now = 1.99
check("a practice result cannot evict live duplicate protection", practice.ok and build() == built
	and #production.sent == 2 and production.statistics.refetches == 1)
clock.now = 2
check("both receipt windows expire at two seconds", build() ~= built
	and production.service.queue(production.player, request()) ~= practice
	and #production.sent == 4 and production.statistics.refetches == 2)

local wrong = harness({ type = "command.rejected", payload = {
	commandId = "practice-guid-1", code = "INVALID_PRACTICE_SIEGE", message = "wrong domain", currentWorldVersion = 42,
} }, { statusCode = 400 })
local wrongBuild = wrong.service.queue(wrong.player, { kind = "build", villageId = "owned", building = "warehouse" })
check("practice-only HTTP 400 is never a live order receipt", not wrongBuild.ok
	and wrongBuild.message == require("../src/shared/OrderFeedback").UNCERTAIN and wrong.statistics.refetches == 0)

local crossed = harness({ type = "command.accepted", payload = {
	commandId = "practice-guid-1", worldVersion = 38, practiceSiege = result.practiceSiege,
} })
local crossedBuild = crossed.service.queue(crossed.player, { kind = "build", villageId = "owned", building = "warehouse" })
check("a practice acceptance cannot acknowledge a city order", not crossedBuild.ok
	and crossedBuild.message == require("../src/shared/OrderFeedback").UNCERTAIN and crossed.statistics.refetches == 0)

print(string.format("---- %d practice bridge checks, 0 failed ----", checks))
