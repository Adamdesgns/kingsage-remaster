--!strict
-- Owns every player's link to the world server: session on join, ONE batched
-- state heartbeat for the whole Roblox server (HTTP budget rule; chunked past
-- 50 ids), honest online/offline status, and display-only clock offset
-- anchored to Roblox's synced server clock. Holds NO authority.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local shared = ReplicatedStorage:WaitForChild("WorldShared")
local Config = require(shared:WaitForChild("Config"))
local BattleConfig = require(shared:WaitForChild("BattleConfig"))
local TimeUtil = require(shared:WaitForChild("TimeUtil"))
local ApiClient = require(script.Parent:WaitForChild("ApiClient"))

local STATE_CHUNK = 50
local STUDIO_WATCH_SECONDS = 3

local WorldSession = {}

-- Remotes: created here, found by everyone else.
local remotes = Instance.new("Folder")
remotes.Name = "WorldRemotes"
local stateSync = Instance.new("RemoteEvent")
stateSync.Name = "StateSync"
stateSync.Parent = remotes
local enterTable = Instance.new("RemoteEvent")
enterTable.Name = "EnterTable"
enterTable.Parent = remotes
local queueCommand = Instance.new("RemoteFunction")
queueCommand.Name = "QueueCommand"
queueCommand.Parent = remotes
local toast = Instance.new("RemoteEvent")
toast.Name = "Toast"
toast.Parent = remotes
remotes.Parent = ReplicatedStorage

WorldSession.StateChanged = Instance.new("BindableEvent") -- (player, snapshot)
WorldSession.StatusChanged = Instance.new("BindableEvent") -- (status)

type Identity = { robloxUserId: number, playerId: string, kingdomId: string, outdated: boolean, refreshes: number, connectionRevision: number }

local identities: { [Player]: Identity } = {}
local snapshots: { [Player]: any } = {}
local sessionErrors: { [Player]: string } = {}
-- A command refresh can finish before a heartbeat already in flight.
-- Compare per player: the same batch can still be new for another ruler.
type Observation = { version: number, at: number, pull: number }
local observed: { [Player]: Observation } = {}
local pullSerial = 0
local offlineThrough = 0
local lastClockSample = -math.huge
-- serverEpochSeconds - workspace:GetServerTimeNow(); display use only.
-- Anchored to Roblox's synced clock (NOT os.time) so clients with a wrong
-- device clock still render correct countdowns.
local clockOffset = 0
local status: string = "connecting"
local consecutiveHeartbeatFailures = 0

local function setStatus(next: string)
	if status ~= next then
		status = next
		WorldSession.StatusChanged:Fire(next)
	end
end

function WorldSession.getStatus(): string
	return status
end

-- ---- rally tracking (slice 2) ----
-- One active rally per player. The REGISTRATION lives here because this is
-- where the heartbeat runs; the ORDER it steers was issued through the
-- normal command path and counts against the cap like any other. The
-- position source is the player's replicated character - the server reads
-- it itself, so there is no extra client channel to spoof (the world
-- server's walk clamp still judges every step).
type Rally = { battleId: string, sequence: number, squad: string, character: Model? }
local rallies: { [Player]: Rally } = {}

local function openAttack(player: Player, battleId: string): any
	local snapshot, identity = snapshots[player], identities[player]
	if not snapshot or not identity then return nil end
	for _, battle in snapshot.battleSessions or {} do
		if battle.id == battleId and battle.status == "open" and battle.attackerKingdomId == identity.kingdomId then
			return battle
		end
	end
	return nil
end

function WorldSession.registerRally(player: Player, battleId: string, sequence: number, squad: string, character: Model?)
	if not openAttack(player, battleId) then return end
	rallies[player] = { battleId = battleId, sequence = sequence, squad = squad, character = character }
end

-- The already-registered sequence for this battle+squad, or nil. Lets a
-- respawned commander resume the SAME order in this session. Leaving
-- the session clears the registration.
function WorldSession.rallyFor(player: Player, battleId: string, squad: string): number?
	local entry = rallies[player]
	if entry and entry.battleId == battleId and entry.squad == squad then
		return entry.sequence
	end
	return nil
end

-- Where the commander stands on a battle's field, in order space - or nil
-- when they are not standing anywhere that battle can see (no character,
-- battle unknown/closed, defender village missing). Field geometry matches
-- BattleScene.start exactly; the mapping is the shared BattleConfig one.
function WorldSession.fieldPointFor(player: Player, battleId: string): (number?, number?)
	local snapshot = snapshots[player]
	local battle = openAttack(player, battleId)
	if not battle then
		return nil, nil
	end
	local village = nil
	for _, candidate in ((snapshot.world and snapshot.world.villages :: any) or {}) do
		if tostring(candidate.id) == tostring(battle.defenderVillageId) then
			village = candidate
			break
		end
	end
	if not village then
		return nil, nil
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not character.Parent or not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	local centerX = (tonumber(village.x) or 0) * Config.TILE_STUDS
	local centerZ = (tonumber(village.y) or 0) * Config.TILE_STUDS + Config.WALL_HALF + BattleConfig.FIELD_DEPTH / 2 + 12
	if not BattleConfig.onField(root.Position.X, root.Position.Z, centerX, centerZ) then return nil, nil end
	return BattleConfig.toOrderSpace(root.Position.X, root.Position.Z, centerX, centerZ)
end

-- The last accepted position stands while the commander is away.
-- A new body must explicitly resume the same order at the battlefield.
local function collectRallies(): { { [string]: any } }
	local payload = {}
	for player, entry in rallies do
		local identity = identities[player]
		if not identity then
			rallies[player] = nil
			continue
		end
		if player.Character ~= entry.character then continue end
		local x, y = WorldSession.fieldPointFor(player, entry.battleId)
		if x and y then
			table.insert(payload, {
				robloxUserId = identity.robloxUserId,
				battleId = entry.battleId,
				sequence = entry.sequence,
				x = x,
				y = y,
			})
		end
	end
	return payload
end

function WorldSession.getState(player: Player): any
	return snapshots[player]
end

function WorldSession.getIdentity(player: Player): Identity?
	return identities[player]
end

function WorldSession.getServerClockOffset(): number
	return clockOffset
end

local function pushToClient(player: Player)
	local identity = identities[player]
	stateSync:FireClient(player, {
		snapshot = snapshots[player],
		status = status,
		clockOffset = clockOffset,
		outdated = identity and identity.outdated or false,
		sessionError = sessionErrors[player],
	})
end

local function nextPull(): number
	pullSerial += 1
	return pullSerial
end

local function newer(current: Observation?, incoming: Observation): boolean
	if not current then return true end
	if incoming.version ~= current.version then return incoming.version > current.version end
	-- A watch starts when the sighting time passes, without a world write.
	if incoming.at ~= current.at then return incoming.at > current.at end
	return incoming.pull > current.pull
end

-- Compare only the existing private watch fields, including duplicate rows.
-- Time, passive production and a stranger's orders can all change between
-- polls without needing to rebuild an open table or practice panel.
local function sameWatch(previous: any, snapshot: any): boolean
	local a, b = previous.watchReports or {}, snapshot.watchReports or {}
	if #a ~= #b then return false end
	for i, report in a do
		local other = b[i]
		if not other or report.targetVillageId ~= other.targetVillageId or report.direction ~= other.direction
			or report.earliestArrival ~= other.earliestArrival or report.latestArrival ~= other.latestArrival
			or report.status ~= other.status then return false end
	end
	return true
end

local function applyStates(body: any, recipients: { [Player]: Identity }, pull: number,
	pendingSync: { [Player]: number }?, direct: boolean, watchOnly: boolean?): number
	local applied = 0
	local serverEpoch = TimeUtil.isoToEpoch(tostring(body.serverTime or ""))
	for player, identity in recipients do
		-- A player can leave and rejoin with the same UserId during HTTP.
		if identities[player] ~= identity then continue end
		local snapshot = body.states and body.states[tostring(identity.robloxUserId)]
		if typeof(snapshot) ~= "table" then continue end
		local stamp = {
			version = tonumber(snapshot.snapshotVersion or (snapshot.world and snapshot.world.version)) or 0,
			at = TimeUtil.isoToEpoch(tostring(snapshot.serverTime or "")) or serverEpoch or -math.huge,
			pull = pull,
		}
		if not newer(observed[player], stamp) then continue end
		observed[player] = stamp
		-- A newer poll can win a race with a command refresh. In that case
		-- publish its full state even when the watch itself hasn't changed.
		if watchOnly and identity.refreshes == 0 and snapshots[player] and sameWatch(snapshots[player], snapshot) then
			continue
		end
		if serverEpoch and serverEpoch > lastClockSample then
			lastClockSample = serverEpoch
			clockOffset = serverEpoch - workspace:GetServerTimeNow()
		end
		if direct then
			consecutiveHeartbeatFailures = 0
			setStatus("online")
		end
		applied += 1
		snapshots[player] = snapshot
		local rally = rallies[player]
		if rally and not openAttack(player, rally.battleId) then rallies[player] = nil end
		WorldSession.StateChanged:Fire(player, snapshot)
		if pendingSync then
			pendingSync[player] = pull
		else
			pushToClient(player)
		end
	end
	return applied
end

-- Immediate one-player pull; used right after a session opens and after any
-- accepted command. Returns true when fresh state was applied.
function WorldSession.refetch(player: Player): boolean
	local identity = identities[player]
	if not identity then
		return false
	end
	local pull = nextPull()
	identity.refreshes += 1
	local ok, body = ApiClient.post("/api/roblox/state", { robloxUserIds = { identity.robloxUserId } })
	identity.refreshes -= 1
	if ok and pull > offlineThrough then
		return applyStates(body, { [player] = identity }, pull, nil, true) > 0
	end
	return false
end

local function httpStatusOf(reason: any): number?
	if typeof(reason) == "string" then
		local digits = string.match(reason, "^HTTP_(%d+)")
		return digits and tonumber(digits) or nil
	end
	return nil
end

local function openSession(player: Player)
	local attempt = 0
	while player.Parent == Players do
		local ok, body = ApiClient.post("/api/roblox/session", {
			robloxUserId = player.UserId,
			displayName = player.DisplayName,
		})
		if player.Parent ~= Players then return end
		if ok then
			local outdated = tonumber(body.contractVersion) ~= Config.CONTRACT_VERSION
			identities[player] = {
				robloxUserId = player.UserId,
				playerId = tostring(body.playerId),
				kingdomId = tostring(body.kingdomId),
				outdated = outdated,
				refreshes = 0,
				connectionRevision = offlineThrough,
			}
			if outdated then
				player:SetAttribute("WorldOutdated", true)
			end
			print(string.format("[World] session open for %s (kingdom %s, created=%s)",
				player.Name, tostring(body.kingdomId), tostring(body.created)))
			if not WorldSession.refetch(player) and identities[player] and not snapshots[player] then
				pushToClient(player) -- keeps the holding scene honest until state lands
			end
			return
		end

		-- A 4xx is the server's FINAL answer (e.g. WORLD_FULL): honor it, do
		-- not hammer the API pretending we're still connecting.
		local httpStatus = httpStatusOf(body)
		if httpStatus and httpStatus >= 400 and httpStatus < 500 then
			sessionErrors[player] = if string.find(tostring(body), "WORLD_FULL", 1, true)
				then "This world has no open thrones right now."
				else "The realm turned us away. Try again later."
			warn(string.format("[World] session refused for %s (%s) — not retrying", player.Name, tostring(body)))
			pushToClient(player)
			return
		end

		attempt += 1
		local delays = Config.SESSION_RETRY_SECONDS
		local wait = delays[math.min(attempt, #delays)]
		warn(string.format("[World] session failed for %s (%s), retry in %ds", player.Name, tostring(body), wait))
		pushToClient(player)
		task.wait(wait)
	end
end

Players.PlayerAdded:Connect(function(player)
	task.spawn(openSession, player)
end)
-- Players who joined before this script connected (play-solo, script reload)
-- would otherwise never get a session.
for _, player in Players:GetPlayers() do
	task.spawn(openSession, player)
end

Players.PlayerRemoving:Connect(function(player)
	-- Nothing to save, by design (spec §7): the world server holds everything.
	-- The rally registration dies with the presence; the ORDER stands on the
	-- world server at its last accepted position (disconnect = freeze).
	identities[player] = nil
	snapshots[player] = nil
	observed[player] = nil
	sessionErrors[player] = nil
	rallies[player] = nil
end)

-- The ONE heartbeat for the whole server (chunked only past 50 players).
task.spawn(function()
	local nextFull = 0
	while true do
		-- Local Studio preview only. Fit extra watch samples between normal
		-- heartbeats, sharing one serial batch loop. No catch-up burst after
		-- slow HTTP, and never shorten the idle or outage retry interval.
		local preview = nextFull > 0 and status == "online" and consecutiveHeartbeatFailures == 0
			and next(identities) ~= nil and RunService and RunService:IsStudio()
			and script.Parent:GetAttribute("WorldEnvironment") == "development"
		local remaining = if preview then nextFull - workspace:GetServerTimeNow() else Config.HEARTBEAT_SECONDS
		local delay = if preview then math.clamp(remaining, 1, STUDIO_WATCH_SECONDS) else Config.HEARTBEAT_SECONDS
		task.wait(delay)
		local watchOnly = preview and delay < remaining and workspace:GetServerTimeNow() < nextFull
		local players = {}
		for player in identities do
			table.insert(players, player)
		end
		if #players == 0 then
			nextFull = 0
			continue
		end
		local failed = false
		-- On recovery or a possible second failure, only the last chunk
		-- settles the connection status. Hold recipients, not snapshots:
		-- a command refetch can update the cache between HTTP replies.
		local pendingSync: { [Player]: number }? = if status ~= "online" or consecutiveHeartbeatFailures > 0 then {} else nil
		-- Rally positions ride THIS pull (red team #6: zero new request
		-- budget). Sent with the first chunk only - the world server routes
		-- each entry by its own battleId, not by which chunk carried it.
		local rallyPayload = if watchOnly then {} else collectRallies()
		for start = 1, #players, STATE_CHUNK do
			local chunk, recipients = {}, {}
			for index = start, math.min(start + STATE_CHUNK - 1, #players) do
				local player = players[index]
				local identity = identities[player]
				if identity then
					table.insert(chunk, identity.robloxUserId)
					recipients[player] = identity
				end
			end
			if #chunk == 0 then continue end
			local body_payload: { [string]: any } = { robloxUserIds = chunk }
			if start == 1 and #rallyPayload > 0 then
				body_payload.rallies = rallyPayload
			end
			local pull = nextPull()
			local ok, body = ApiClient.post("/api/roblox/state", body_payload)
			if ok then
				applyStates(body, recipients, pull, pendingSync, false, watchOnly)
			else
				failed = true
				warn(string.format("[World] heartbeat chunk failed (%s)", tostring(body)))
				break
			end
		end
		if failed then
			nextFull = 0
			consecutiveHeartbeatFailures += 1
			if consecutiveHeartbeatFailures >= 2 then
				-- An older command refresh could still have a newer watch than
				-- the cache, but it cannot prove this outage has ended.
				offlineThrough = pullSerial
				setStatus("offline")
				for player, identity in identities do
					-- A rejected order must not receive a new command ID after
					-- recovery, even if the original player is still connected.
					identity.connectionRevision = offlineThrough
					pushToClient(player)
				end
				continue
			end
		else
			consecutiveHeartbeatFailures = 0
			setStatus("online")
			if not watchOnly then nextFull = workspace:GetServerTimeNow() + Config.HEARTBEAT_SECONDS end
		end
		if pendingSync then
			for player, pull in pendingSync do
				local latest = observed[player]
				if latest and latest.pull == pull then pushToClient(player) end
			end
		end
	end
end)

return WorldSession
