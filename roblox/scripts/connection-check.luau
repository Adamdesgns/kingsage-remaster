--!strict
-- Executes the real transport against fake Roblox services; no network.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local Policy = luau.load(fs.readFile("roblox/src/server/ConnectionPolicy.luau"))()
local checks = 0
local function check(name: string, condition: boolean)
	assert(condition, name)
	checks += 1
	print("PASS  " .. name)
end

local liveSecrets = { KEY = "test-only-hosted-key", BASE_URL = "https://world.example.com" }
local modes = { "development", "production", "unknown" }
for _, mode in modes do
	for _, isStudio in { true, false } do
		local target, reason = Policy.resolve(mode, isStudio, "http://127.0.0.1:4178", liveSecrets)
		local allowed = (mode == "development" and isStudio) or (mode == "production" and not isStudio)
		check(mode .. " / Studio=" .. tostring(isStudio) .. " has the right admission", (target ~= nil) == allowed)
		if target and mode == "development" then
			check("development ignores hosted key and URL", target.baseUrl == "http://127.0.0.1:4178" and target.key == "dev-secret-local-0001")
		end
	end
end
check("a stale hosted Config cannot redirect a development build", Policy.resolve("development", true, liveSecrets.BASE_URL, liveSecrets) == nil)
for _, secrets in { {}, {KEY = "dev-secret-local-0001", BASE_URL = liveSecrets.BASE_URL}, {KEY = "x", BASE_URL = "http://world.example.com"}, {KEY = "x", BASE_URL = "https://127.0.0.1"}, {KEY = "x", BASE_URL = "https://world.example.com/path"} } do
	check("invalid production credentials/origin refuse", Policy.resolve("production", false, "", secrets) == nil)
end

local function exercise(mode: string, isStudio: boolean, dropReply: boolean?)
	local secretReads = 0
	local requests = {}
	local configToken, policyToken, secretsToken = {}, {}, {}
	local config = { API_BASE = "http://127.0.0.1:4178" }
	local parent = {
		GetAttribute = function(_self, name) assert(name == "WorldEnvironment"); return mode end,
		WaitForChild = function(_self, name) assert(name == "ConnectionPolicy"); return policyToken end,
		FindFirstChild = function(_self, name) assert(name == "SecretConfig"); secretReads += 1; return secretsToken end,
	}
	local http = {
		JSONEncode = function(_self, value) return serde.encode("json", value) end,
		JSONDecode = function(_self, value) return serde.decode("json", value) end,
		RequestAsync = function(_self, options)
			table.insert(requests, options)
			if dropReply and #requests == 1 then error("lost launch reply") end
			return { StatusCode = 200, Body = '{"ok":true}' }
		end,
	}
	local shared = { WaitForChild = function() return configToken end }
	local services = {
		HttpService = http,
		RunService = { IsStudio = function() return isStudio end },
		ReplicatedStorage = { WaitForChild = function() return shared end },
	}
	local api = luau.load(fs.readFile("roblox/src/server/ApiClient.luau"), {
		environment = {
			game = { GetService = function(_self, name) return services[name] end },
			script = { Parent = parent },
			warn = function() end,
			task = { wait = function(delay) assert(dropReply and delay == 1, "unexpected retry") end },
			require = function(token)
				if token == configToken then return config end
				if token == policyToken then return Policy end
				if token == secretsToken then return liveSecrets end
				error("unexpected module")
			end,
		},
	})()
	if dropReply then
		local answered = api.postFull("/api/roblox/commands", {
			robloxUserId = -1, commandId = "scout-first", expectedWorldVersion = 2,
			command = { type = "march.launch", payload = {
				kind = "scout", fromVillageId = "home", targetVillageId = "salt", army = { scout = 1 },
			} },
		})
		return answered, requests, secretReads
	end
	local answered = api.postFull("/api/roblox/session", { robloxUserId = 1 })
	return answered, requests, secretReads
end

local retried, attempts = exercise("development", true, true)
check("transport retries a dropped launch with the identical command ID and body",
	retried and #attempts == 2 and attempts[1].Body == attempts[2].Body
		and serde.decode("json", attempts[1].Body).commandId == "scout-first")
local answered, sent, reads = exercise("development", true)
check("real ApiClient development request is local", answered and #sent == 1 and sent[1].Url == "http://127.0.0.1:4178/api/roblox/session")
check("real ApiClient never reads/sees the production credential in development", reads == 0 and sent[1].Headers["x-kingsage-key"] == "dev-secret-local-0001")
for _, context in { {"development", false}, {"production", true}, {"unknown", true} } do
	local ok, requests, secretReads = exercise(context[1], context[2])
	check("forbidden context sends zero HTTP: " .. context[1] .. "/" .. tostring(context[2]), not ok and #requests == 0 and secretReads == 0)
end
local liveAnswered, liveSent, liveReads = exercise("production", false)
check("real published production transport uses only configured origin/key", liveAnswered and #liveSent == 1 and liveReads == 1 and liveSent[1].Url == liveSecrets.BASE_URL .. "/api/roblox/session" and liveSent[1].Headers["x-kingsage-key"] == liveSecrets.KEY)

for _, name in { "default", "demo", "live" } do
	local project = serde.decode("json", fs.readFile("roblox/" .. name .. ".project.json"))
	local environment = project.tree.ServerScriptService.WorldServer["$properties"].Attributes.WorldEnvironment.String
	check(name .. " project declares its environment", environment == (if name == "live" then "production" else "development"))
	if name ~= "live" then
		check(name .. " build excludes the credential file", table.find(project.globIgnorePaths, "**/SecretConfig.luau") ~= nil)
	else
		check("live build contains no self-driving demo", project.tree.StarterPlayer.StarterPlayerScripts.WorldDemo == nil)
	end
end

-- Exercise the real heartbeat coroutine and StateSync handler. The watch on
-- reconnection is gone by the next heartbeat, so a delayed "online" loses it.
local client = fs.readFile("roblox/src/client/init.client.luau")
local function bannerClient(now: () -> number)
	local latest, battleCall, banner = {}, {}, {}
	local listener
	local function ignore() end
	local function isPrompt(_, kind) return kind == "ProximityPrompt" end
	local prompts = { { Name = "MeetMerlin", IsA = isPrompt }, { Name = "TrainDefense", IsA = isPrompt },
		{ Name = "ReadBell", IsA = isPrompt } }
	local visible: any = {}
	local function capture(key: string)
		return function(snapshot: any) visible[key] = snapshot or false end
	end
	local environment = {
		stateSync = { OnClientEvent = { Connect = function(_, callback) listener = callback end } },
		latest = latest, banner = banner, battleCall = battleCall,
		outdatedModal = {}, holding = {}, holdingLabel = {},
		connectionRevision = 0, interruptStory = ignore, disarmAttack = ignore, announceNewReports = ignore, MerlinCouncil = { holds = ignore },
		localDetails = { { GetDescendants = function() return prompts end } },
		refreshSmithy = ignore, MarchColumns = { update = capture("marches") },
		Paddock = { update = capture("herd") }, Villagers = { update = capture("town") },
		nowServerSeconds = now, villageLabel = tostring,
		TimeUtil = { isoToEpoch = tonumber }, watchText = function() return "approaching" end,
		MarchBriefing = luau.load(fs.readFile("roblox/src/shared/MarchBriefing.luau"))(),
	}
	-- Parse the full declaration even when a new local story needs a
	-- second line. A truncated table makes this fixture invalid Luau.
	local initial = assert(string.match(client, "local invitation = %b{}"))
		.. "\n" .. assert(string.match(client, "local doorRevision = %d+"))
	local ready = assert(string.match(client, "invitation%.ready = function%(%).-\nend"))
	local availability = assert(string.match(client, "local function refreshLocalPromptAvailability%(%).-\nend"))
	local refresh = assert(string.match(client, "local watchRecallId:.-local presses:.-= %b{}"))
		.. "\n" .. assert(string.match(client, "local function refreshBattleCall%(%).-\nend"))
	local sync = assert(string.match(client, "stateSync%.OnClientEvent:Connect%(function.-\nend%)"))
	local arming = assert(string.match(client, "local armedRecallId:.-local function recallArmed.-\nend"))
	-- Use the real danger predicate and pending battle lookups. A reconnect
	-- can carry both the first warning and a request to restore scenery.
	local battle = assert(string.match(client, "local function openBattle%(%)..-\nend"))
	local waiting = assert(string.match(client, "local function waitingMarch%(%)..-\nend"))
	local danger = assert(string.match(client, "local function dangerPending%(%)..-\nend"))
	local reports = assert(string.match(client, "local function reportFor%(.-local function gateReport%(.-\nend"))
	local observeLens = luau.load(table.concat({ initial, availability, arming, battle, waiting, danger, ready, reports, refresh,
		-- Model the actual Visible signal once the new banner has painted.
		"local function refreshHud() local old = battleCall.Visible refreshBattleCall() if old ~= battleCall.Visible then refreshLocalPromptAvailability() end end", "local clearForLens = false", sync,
		"return function() return clearForLens end" }, "\n"),
		{ environment = environment })()
	return listener, battleCall, banner, prompts, visible, observeLens
end

local function heartbeatCheck(count: number)
	local players, users = { PlayerAdded = { Connect = function() end }, PlayerRemoving = {} }, {}
	local removing
	function players.PlayerRemoving:Connect(handler) removing = handler end
	function players:GetPlayers() return users end
	for id = 1, count do
		users[id] = { Parent = players, UserId = id, Name = "P" .. id, DisplayName = "Lord" }
	end
	local clock, requests = 0, 0
	local sync, watch, offline, prompts, visible = bannerClient(function() return clock + 2 end)
	local deliveries = {}
	local heartbeat, server, firstId, departed
	local function post(path, payload)
		if path == "/api/roblox/session" then
			return true, { contractVersion = 1, playerId = "p", kingdomId = "a" }
		end
		assert(path == "/api/roblox/state")
		local ids = payload.robloxUserIds
		assert(#ids <= 50)
		requests += 1
		if requests == 1 then firstId = ids[1] end
		if clock == 10 or clock == 20 or (count > 50 and clock == 30) then
			if count == 1 or requests == 2 then return false, "UNREACHABLE" end
		end
		if clock == 40 and requests == 2 then
			departed = users[firstId]
			removing(departed) -- someone in the first batch leaves before the last reply
		end
		local states = {}
		for _, id in ids do
			states[tostring(id)] = {
				owner = id, tick = clock, kingdom = { id = "a" },
				marches = { {
					id = "column", kingdomId = "a", fromVillageId = "home", kind = "attack", status = "outbound",
					departedAt = "30", arrivesAt = "60", army = { axe = 5 },
				} },
				watchReports = if clock == 30 then { {
					targetVillageId = "home", earliestArrival = "36", latestArrival = "40", status = "approaching",
				} } else {},
			}
		end
		return true, { serverTime = tostring(clock + 2), states = states }
	end
	local function fireClient(remote, player, message)
		assert(remote.Name == "StateSync" and message.snapshot.owner == player.UserId)
		assert(player ~= departed, "pending sync sent to disconnected player")
		if server then
			assert(message.status == server.getStatus() and message.snapshot == server.getState(player))
			assert(message.clockOffset == 2)
		end
		assert(not deliveries[player], "duplicate StateSync in one heartbeat")
		deliveries[player] = message
		if count == 1 then sync(message) end
	end
	local function child(_, key) return key end
	local modules = {
		Config = { CONTRACT_VERSION = 1, HEARTBEAT_SECONDS = 10 }, TimeUtil = { isoToEpoch = tonumber },
		ApiClient = { post = post }, BattleConfig = {},
	}
	local services = { Players = players, ReplicatedStorage = { WaitForChild = function() return { WaitForChild = child } end } }
	server = luau.load(fs.readFile("roblox/src/server/WorldSession.luau"), { environment = {
		game = { GetService = function(_, key) return services[key] end },
		workspace = { GetServerTimeNow = function() return clock end },
		script = { Parent = { WaitForChild = child } }, require = function(key) return assert(modules[key]) end,
		Instance = { new = function() return { Fire = function() end, FireClient = fireClient } end },
		task = { wait = coroutine.yield, spawn = function(fn, ...)
			local co = coroutine.create(fn)
			assert(coroutine.resume(co, ...))
			if coroutine.status(co) == "suspended" then heartbeat = co end
		end },
		print = function() end, warn = function() end,
	} })()
	local function tick()
		clock += 10
		requests = 0
		table.clear(deliveries)
		assert(coroutine.resume(heartbeat))
		assert(requests == math.ceil(count / 50), "unexpected heartbeat request count")
	end
	local group = if count == 1 then " (solo)" else " (two chunks)"
	tick()
	check("one failed heartbeat keeps the connection open" .. group, server.getStatus() == "online")
	tick()
	for _, player in users do assert(deliveries[player].status == "offline") end
	check("second failure sends one offline sync per player" .. group, server.getStatus() == "offline")
	if count == 1 then
		check("offline clears owner animations even with a cached snapshot",
			visible.herd == false and visible.town == false and visible.marches == false)
		check("offline hides the watch and disables private prompts", offline.Visible and not watch.Visible
			and prompts[1].Enabled == false and prompts[2].Enabled == false and prompts[3].Enabled == false)
	end
	tick()
	if count == 1 then
		local fresh = deliveries[users[1]].snapshot
		check("the first fresh snapshot restores the three owner animations",
			visible.herd == fresh and visible.town == fresh and visible.marches == fresh)
		check("first recovery sync immediately exposes the short watch", deliveries[users[1]].status == "online"
			and deliveries[users[1]].snapshot.tick == 30 and not offline.Visible and watch.Visible)
		check("the recovering watch takes precedence over all invitations",
			not prompts[1].Enabled and not prompts[2].Enabled and not prompts[3].Enabled)
		check("the short watch offers a recall while the column can still return", string.find(watch.Text, "Recall 5", 1, true) ~= nil)
		tick()
		check("the next snapshot clears the expired watch and restores all three invitations",
			not watch.Visible and not offline.Visible and prompts[1].Enabled and prompts[2].Enabled and prompts[3].Enabled)
	else
		for _, player in users do assert(deliveries[player].status == "offline") end
		check("a partial recovery never advertises online", server.getStatus() == "offline")
		tick()
		for _, player in users do
			if player ~= departed then
				assert(deliveries[player].snapshot.tick == 40 and deliveries[player].status == "online")
			end
		end
		check("both recovered batches sync together, excluding the player who left", departed ~= nil
			and not deliveries[departed] and server.getStatus() == "online")
	end
end
do
	local sync, _, _, prompts, visible, available = bannerClient(function() return 0 end)
	local current = { kingdom = { id = "ours" }, marches = {}, watchReports = {} }
	sync({ status = "online", snapshot = current })
	assert(visible.town == current)
	check("an online quiet town allows a closer look", available())
	for _, snapshot in { { watchReports = { {} } }, { battleSessions = { {status="open"} } },
		{ marches = { {status="awaiting_battle"} } } } do
		sync({ status = "online", snapshot = snapshot })
		assert(not available())
		assert(not prompts[1].Enabled and not prompts[2].Enabled and not prompts[3].Enabled,
			"An emergency offered a dead story prompt")
	end
	check("watch, active battle and waiting army each preempt the lens", not available())
	sync({ status = "online", outdated = true, snapshot = current })
	check("an incompatible snapshot clears private animation", visible.herd == false and visible.town == false and visible.marches == false)
	check("an incompatible snapshot disables owner prompts", not prompts[1].Enabled and not prompts[2].Enabled and not prompts[3].Enabled)
end
heartbeatCheck(1)
heartbeatCheck(51)
print(string.format("---- %d connection checks, 0 failed ----", checks))
