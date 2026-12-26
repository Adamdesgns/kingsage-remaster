--!strict
-- Drive the real batched heartbeat and command refresh out of order.
-- Synthetic players, HTTP replies and clock. No world, accounts or timers.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")

local checks = 0
local function check(name: string, ok: boolean)
	assert(ok, name)
	checks += 1
	print("PASS  " .. name)
end

local function resume(thread: thread, ...: any): any
	local ok, result = coroutine.resume(thread, ...)
	assert(ok, tostring(result))
	return result
end

local function event()
	return { Connect = function(self, listener) self.fire = listener end }
end
local players = { PlayerAdded = event(), PlayerRemoving = event(), GetPlayers = function() return {} end }
local clock = 100
local heartbeat: thread
local received, changes = {}, {}
local studio, environment = false, "production"
local lastRallies
local function child(_, key) return key end
local function post(path, body)
	if path == "/api/roblox/session" then
		return true, { contractVersion = 1, playerId = "p" .. body.robloxUserId, kingdomId = "k" .. body.robloxUserId }
	end
	assert(path == "/api/roblox/state")
	lastRallies = body.rallies
	return coroutine.yield(body.robloxUserIds)
end
local modules = {
	Config = { CONTRACT_VERSION = 1, HEARTBEAT_SECONDS = 10, TILE_STUDS = 220, WALL_HALF = 200 },
	ApiClient = { post = post }, BattleConfig = luau.load(fs.readFile("roblox/src/shared/BattleConfig.luau"),
		{ environment = { Color3 = rb.Color3 } })(),
	TimeUtil = { isoToEpoch = tonumber },
}
local services = { Players = players, RunService = { IsStudio = function() return studio end },
	ReplicatedStorage = { WaitForChild = function() return { WaitForChild = child } end } }
local function spawn(fn, ...)
	local worker = coroutine.create(fn)
	local waiting = resume(worker, ...)
	if waiting == 10 then
		heartbeat = worker
	else
		assert(type(waiting) == "table" and #waiting == 1)
		local player = ...
		player.open = worker
	end
end
local function instance()
	return {
		Fire = function(_, player, snapshot)
			if snapshot then changes[player] = (changes[player] or 0) + 1 end
		end,
		FireClient = function(_, player, message)
			assert(player.Parent == players, "delivery to a departed player")
			assert(message.snapshot.owner == player.UserId, "state delivered to a different player")
			table.insert(received[player], message)
		end,
	}
end
local session = luau.load(fs.readFile("roblox/src/server/WorldSession.luau"), { environment = {
	game = { GetService = function(_, name) return services[name] end },
	workspace = { GetServerTimeNow = function() return clock end },
	script = { Parent = { WaitForChild = child, GetAttribute = function(_, key)
		assert(key == "WorldEnvironment")
		return environment
	end } }, require = function(key) return assert(modules[key]) end,
	Instance = { new = instance }, task = { spawn = spawn, wait = coroutine.yield },
	print = function() end, warn = function() end,
} })()

local function state(id, version, observed, danger)
	return {
		owner = id, snapshotVersion = version, serverTime = tostring(observed),
		world = { version = version }, guard = if danger then 8 else 12,
		watchReports = if danger then { { targetVillageId = "mill", status = "approaching" } } else {},
	}
end
local function respond(worker, stamped, ...)
	local states = {}
	for _, snapshot in { ... } do states[tostring(snapshot.owner)] = snapshot end
	return resume(worker, true, { serverTime = tostring(stamped), states = states })
end
local function arrive(id)
	local player: any = { Parent = players, UserId = id, Name = "P" .. id, DisplayName = "Knight" }
	received[player] = {}
	players.PlayerAdded.fire(player)
	return player
end
local function pull(player)
	local worker = coroutine.create(session.refetch)
	local ids = resume(worker, player)
	assert(#ids == 1 and ids[1] == player.UserId)
	return worker
end
local function batch()
	local ids = resume(heartbeat)
	assert(#ids == 2 and table.find(ids, 1) and table.find(ids, 2))
	return heartbeat
end

local a, b = arrive(1), arrive(2)
respond(a.open, 101, state(1, 7, 101, false))
respond(b.open, 101, state(2, 7, 101, false))
local delayed = batch()
clock = 111
local sighting = state(1, 7, 112, true)
assert(respond(pull(a), 112, sighting))
local neighbor = state(2, 7, 111, false)
clock = 114
respond(delayed, 111, state(1, 7, 111, false), neighbor)
check("same-version sighting survives delayed batch", session.getState(a) == sighting and #sighting.watchReports == 1)
check("the other player still receives that batch", session.getState(b) == neighbor and #received[b] == 2)
check("old reply cannot rewind the shared display clock", session.getServerClockOffset() == 1 and received[b][2].clockOffset == 1)
check("discarded reply never repaints the guard or sends another alert", changes[a] == 2 and #received[a] == 2)

local oldRefresh = pull(a)
clock = 120
local recalled = state(1, 8, 121, false)
respond(batch(), 121, recalled, state(2, 8, 121, false))
local applied = respond(oldRefresh, 120, state(1, 7, 120, true))
check("a late command refresh cannot revive a recalled column",
	not applied and session.getState(a) == recalled and changes[a] == 3 and #received[a] == 3)
check("stale version loses even with a later timestamp", not respond(pull(a), 122, state(1, 7, 122, true)))
check("the player's sighting time matters more than when the batch finished",
	not respond(pull(a), 123, state(1, 8, 120, true)) and session.getState(a) == recalled)

local earlier, later = pull(a), pull(a)
local fresh = state(1, 8, 124, true)
assert(respond(later, 124, fresh))
check("request order breaks a same-millisecond tie", not respond(earlier, 124, state(1, 8, 124, false))
	and session.getState(a) == fresh)
local slowOutbound, fastOutbound = pull(a), pull(a)
assert(respond(fastOutbound, 125, state(1, 8, 125, true)))
local advanced = state(1, 9, 126, false)
check("an earlier request processed later can still carry a newer world",
	respond(slowOutbound, 126, advanced) and session.getState(a) == advanced)

local beforeLeave = batch()
local privatePull = pull(a)
players.PlayerRemoving.fire(a)
a.Parent = nil
local replacement = arrive(1)
respond(beforeLeave, 127, state(1, 9, 127, true), state(2, 9, 127, false))
check("a previous session's batch cannot fill the new session", not session.getState(replacement) and #received[replacement] == 0)
check("the old direct refresh is discarded too", not respond(privatePull, 128, state(1, 9, 128, true))
	and not session.getState(a) and not session.getState(replacement))
respond(replacement.open, 129, state(1, 9, 129, false))
local nextWatch = state(1, 9, 130, true)
respond(batch(), 130, nextWatch, state(2, 9, 130, false))
check("rejoined player receives the next legitimate warning", session.getState(replacement) == nextWatch
	and #received[replacement] == 2 and session.getStatus() == "online")

local stalled = pull(b)
local beforeOutage = session.getIdentity(b).connectionRevision
for _ = 1, 2 do
	clock += 10
	resume(batch(), false, "UNREACHABLE")
end
check("a pre-outage reply cannot indicate recovery even if newer than the last cached watch",
	session.getStatus() == "offline" and not respond(stalled, 131, state(2, 9, 131, true))
	and session.getStatus() == "offline" and #session.getState(b).watchReports == 0)
respond(batch(), 151, state(1, 9, 151, false), state(2, 9, 151, true))
check("newer batch restores the watch on recovery", session.getStatus() == "online"
	and #session.getState(b).watchReports == 1 and received[b][#received[b]].status == "online")
check("recovery invalidates pre-outage order retries", session.getIdentity(b).connectionRevision ~= beforeOutage)

local joining = arrive(3)
players.PlayerRemoving.fire(joining)
joining.Parent = nil
respond(joining.open, 153, state(3, 9, 153, true))
check("leaving during the initial state pull prevents even a fallback delivery",
	not session.getState(joining) and #received[joining] == 0)

-- A normal batch just before the 22-second sighting in the Saltmarsh HTTP
-- scenario. Drive the actual wait requested by the heartbeat coroutine.
local function previewTick(at, watch, version)
	clock = at
	local defender = state(1, version or 9, at, watch ~= nil)
	if watch then defender.watchReports[1].status = watch end
	local commander = state(2, version or 9, at, false)
	commander.battleSessions = { { id = "field", status = "open", defenderVillageId = "mill", attackerKingdomId = "k2" } }
	commander.world.villages = { { id = "mill", x = 0, y = 0 } }
	return respond(batch(), at, defender, commander)
end
check("production waits ten seconds", previewTick(161) == 10)
studio = true
check("Studio alone cannot opt in", previewTick(171) == 10)
environment = ""
check("unspecified environment cannot opt in", previewTick(181) == 10)
environment, studio = "development", false
check("development outside Studio cannot opt in", previewTick(191) == 10)
studio = true
local start = 180
local waitFor = previewTick(start + 21.999)
check("healthy development Studio schedules one batch in three seconds", waitFor == 3)
local body = { Health = 100 }
local centerZ = modules.Config.WALL_HALF + modules.BattleConfig.FIELD_DEPTH / 2 + 12
local root = { IsA = function() return true end, Position = { X = 54, Z = centerZ + 45 } }
b.Character = {
	Parent = {},
	FindFirstChild = function() return root end,
	FindFirstChildOfClass = function() return body end,
}
session.registerRally(b, "field", 4, "archers", b.Character)
local defenderCount, neighborCount = #received[replacement], #received[b]
local defenderEvents, neighborEvents = changes[replacement], changes[b]
waitFor = previewTick(clock + waitFor, "approaching")
check("sighting delivers with 9.001 seconds left to the defender only",
	math.abs(start + 34 - clock - 9.001) < 0.0001 and #received[replacement] == defenderCount + 1
	and #session.getState(replacement).watchReports == 1 and #received[b] == neighborCount and waitFor == 3)
check("early batch never sends a rally position", lastRallies == nil)
waitFor = previewTick(clock + waitFor, "approaching", 10)
check("an unrelated version change does not rebuild either player's UI",
	changes[replacement] == defenderEvents + 1 and changes[b] == neighborEvents
	and #received[replacement] == defenderCount + 1 and #received[b] == neighborCount and waitFor == 3)
waitFor = previewTick(clock + waitFor, "approaching", 10)
check("quiet ninth second leaves the regular heartbeat in place",
	math.abs(waitFor - 1) < 0.0001 and not lastRallies and #received[b] == neighborCount)
waitFor = previewTick(clock + waitFor, "approaching", 10)
check("full sync and rally still ride the tenth second together",
	math.abs(clock - start - 31.999) < 0.0001 and waitFor == 3 and #received[b] == neighborCount + 1
	and #received[replacement] == defenderCount + 2 and #lastRallies == 1 and lastRallies[1].sequence == 4)
waitFor = previewTick(clock + waitFor, "at_walls", 11)
check("same village changing to contact still delivers", #received[replacement] == defenderCount + 3
	and session.getState(replacement).watchReports[1].status == "at_walls")
waitFor = previewTick(clock + waitFor, nil, 12)
check("clearing a report immediately clears the watch", #received[replacement] == defenderCount + 4
	and #session.getState(replacement).watchReports == 0)
clock += waitFor
check("the first failure restores normal retry spacing", resume(batch(), false, "UNREACHABLE") == 10
	and session.getStatus() == "online")
clock += 10
check("offline retry remains ten seconds", resume(batch(), false, "UNREACHABLE") == 10 and session.getStatus() == "offline")
check("a healthy full batch resumes preview", previewTick(clock + 10, nil, 12) == 3 and session.getStatus() == "online")
local racing = pull(replacement)
local beforeRace = #received[replacement]
waitFor = previewTick(clock + 3, nil, 13)
check("a newer quiet poll does not swallow a pending command's refresh",
	not respond(racing, clock - 1, state(1, 13, clock - 1, false))
	and session.getState(replacement).snapshotVersion == 13 and #received[replacement] == beforeRace + 1)
waitFor = previewTick(clock + waitFor, nil, 13)
check("quiet batches fall silent after that refresh", #received[replacement] == beforeRace + 1)
clock += waitFor
local slow = batch()
clock += 4
waitFor = respond(slow, clock, state(1, 13, clock, false), state(2, 13, clock, false))
check("slow reply does not trigger a burst of overdue polls", waitFor >= 1)
check("the next pull after a late reply is a full sync", previewTick(clock + waitFor, nil, 13) == 3
	and #received[replacement] == beforeRace + 2)

-- Full pulls sample a real position. A point back at the player's town
-- would clamp to the corner, within walking pace of the commander's flank.
local function full()
	previewTick(clock + 10, nil, 13)
	return lastRallies and lastRallies[1]
end
local flank = full()
check("a live rally samples its actual flank", flank and flank.x == 4000 and flank.y == 4000)
root.Position = { X = 1760, Z = 1760 }
check("going home cannot steer the squad to a clamped corner", not full() and not session.fieldPointFor(b, "field"))
root.Position = { X = 0, Z = centerZ + 55 }
body.Health = 0
check("a dead commander cannot steer", not full() and not session.fieldPointFor(b, "field"))
body.Health = 100
b.Character.Parent = nil
check("a despawned body cannot steer before Player.Character clears", not full() and not session.fieldPointFor(b, "field"))
b.Character.Parent = {}
b.Character = table.clone(b.Character)
check("a respawn cannot inherit a moving rally", not full())
local existing = session.rallyFor(b, "field", "archers")
assert(existing == 4)
session.registerRally(b, "field", existing, "archers", b.Character)
local resumed = full()
check("the new body can resume the original sequence at the attacker line",
	resumed and resumed.sequence == 4 and resumed.x == 2500 and resumed.y == 4333)
local config = modules.BattleConfig
local edgeX, edgeY = config.toOrderSpace(-90, centerZ + 75, 0, centerZ)
check("field edges stay reachable, outside positions never count as attendance",
	edgeX == 0 and edgeY == 5000 and config.onField(-90, centerZ + 75, 0, centerZ)
	and not config.onField(-90.01, centerZ + 75, 0, centerZ) and not config.onField(0, centerZ - 75.01, 0, centerZ))
local complete = state(2, 14, clock + 1, false)
complete.battleSessions = { { id = "field", status = "resolved", attackerKingdomId = "k2" } }
respond(pull(b), clock + 1, complete)
session.registerRally(b, "field", 4, "archers", b.Character)
check("settlement retires the rally before any subsequent sample", not session.rallyFor(b, "field", "archers") and not full())
local function fieldView(at, attacker)
	local view = state(2, 15, at, false)
	view.world.villages = { { id = "mill", x = 0, y = 0 } }
	view.battleSessions = { { id = "next", status = "open", defenderVillageId = "mill", attackerKingdomId = attacker } }
	return view
end
respond(pull(b), clock + 1, fieldView(clock + 1, "k1"))
check("a defender at the same gate cannot issue attacker rallies", not session.fieldPointFor(b, "next"))
respond(pull(b), clock + 2, fieldView(clock + 2, "k2"))
session.registerRally(b, "next", 1, "riders", b.Character)
assert(session.rallyFor(b, "next", "riders") == 1)
players.PlayerRemoving.fire(b)
b.Parent = nil
local joined = arrive(2)
joined.Character = table.clone(b.Character)
respond(joined.open, clock + 3, fieldView(clock + 3, "k2"))
session.registerRally(b, "next", 1, "riders", b.Character) -- late receipt
check("a departed commander's registration never follows a new session with the same user ID",
	not session.rallyFor(b, "next", "riders") and not session.rallyFor(joined, "next", "riders") and not full())
players.PlayerRemoving.fire(replacement)
players.PlayerRemoving.fire(joined)
check("empty server returns to idle without requesting state", resume(heartbeat) == 10)
print(string.format("---- %d watch ordering checks, 0 failed ----", checks))
