--!strict
-- Turns player intent (walk-up prompts, war-table buttons) into idempotent
-- world-server commands. Never charges locally, never pretends: the world
-- only changes after the server confirms (spec §2, §8).
--
-- Double-tap protection is layered (spec §7 done-criterion c):
--   1. per-player in-flight lock — a second request while one is running is
--      refused, never queued;
--   2. same-intent window — an identical request within REPEAT_SECONDS of a
--      completed one returns the first result instead of re-charging;
--   3. commandId reuse inside ApiClient covers transport retries;
--   4. a version-conflict correction gets a new commandId. A late tap
--      or a second seat may have missed a launch in the private view.
local HttpService = game:GetService("HttpService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("WorldShared")
local Buildings = require(shared:WaitForChild("Buildings"))
local MarchBriefing = require(shared:WaitForChild("MarchBriefing"))
local BattleConfig = require(shared:WaitForChild("BattleConfig"))
local OrderFeedback = require(shared:WaitForChild("OrderFeedback"))
local PracticeSiegeConfig = require(shared:WaitForChild("PracticeSiegeConfig"))
local ApiClient = require(script.Parent:WaitForChild("ApiClient"))
local WorldSession = require(script.Parent:WaitForChild("WorldSession"))

local remotes = ReplicatedStorage:WaitForChild("WorldRemotes")
local queueCommandRemote = remotes:WaitForChild("QueueCommand") :: RemoteFunction
local toastRemote = remotes:WaitForChild("Toast") :: RemoteEvent

local COPY_RECONNECTING = "Reconnecting to the realm…"
local COPY_REPORT_CHANGED = "Scout report changed. Review it in War, then try Take field."
local COPY_FIELD_CHANGED = "Field order refused. Review the order count before trying again."
local COPY_CONNECTION_CHANGED = "Connection changed. Review the order again."
local COPY_RALLY_FIELD = "Stand on the field to rally a squad."
local COPY_OUTDATED = "The kingdom has been updated — rejoin to get the new version."
local COPY_KEPT_CHANGING = "The world kept changing — try again."
local COPY_PRACTICE_RETRY = "Practice result missing. Your city troops are safe. Try the plan again."
local REPEAT_SECONDS = 2

-- Commands that act on a battle rather than on a village.
local BATTLE_KINDS: { [string]: boolean } = {
	battleOpen = true,
	battleOrder = true,
	battleRally = true,
	battleResolve = true,
	battleRetreat = true,
}

-- Kinds that act on something other than a village, so the villageId
-- ownership gate does not apply. marchCancel proves ownership from OUR
-- snapshot's march list (buildCommand), and the world server re-checks
-- with FORBIDDEN - the same two-layer shape battles use. Practice has no
-- persistent target; it still requires the player's linked online identity.
local NON_VILLAGE_KINDS: { [string]: boolean } = {
	marchCancel = true,
	practiceSiege = true,
}

local CommandService = {}

type QueueRequest = {
	kind: string,
	-- Battles, march cancellation, and practice do not require a village.
	villageId: string?,
	building: string?,
	expectedLevel: number?,
	troop: string?,
	quantity: number?,
	targetVillageId: string?,
	plan: { [string]: string }?,
	withNobles: boolean?,
	route: string?,
	musterDivisor: number?,
	expectedArmy: { [string]: number }?,
	expectedOwner: string?,
	expectedScouts: number?,
	expectedDepartures: { [string]: boolean }?,
	expectedReport: string?,
	expectedGuard: number?,
	expectedTravelSeconds: number?,
	expectedRecallKey: string?,
	expectedOrders: number?,
	battleId: string?,
	marchId: string?,
	squad: string?,
	x: number?,
	y: number?,
	atMs: number?,
	version: number?,
	routes: { [string]: { PracticeSiegeConfig.Point } }?,
	objectives: { [string]: string }?,
	defensePlan: string?,
}
type QueueResult = { ok: boolean, message: string, practiceSiege: { [string]: any }? }

local inFlight: { [Player]: boolean } = {}
type ReceiptCache = { [Player]: { fingerprint: string, buildKey: string?, at: number, result: QueueResult, refusedVersion: number?, refusedReport: string? } }
-- Practicing between two taps of a live command must not evict its receipt.
-- Bound both caches to the repeat window, even on long-lived servers.
local lastCompleted: ReceiptCache = {}
local lastPractice: ReceiptCache = {}
local nextSweep = 0

local function recentReceipts(practice: boolean): ReceiptCache
	local now = os.clock()
	if now >= nextSweep then
		nextSweep = now + REPEAT_SECONDS
		for _, cache in { lastCompleted, lastPractice } do
			for player, entry in cache do
				if now - entry.at >= REPEAT_SECONDS then
					cache[player] = nil
				end
			end
		end
	end
	return if practice then lastPractice else lastCompleted
end

local function findVillage(snapshot: any, villageId: string): any
	local villages = snapshot and snapshot.world and snapshot.world.villages
	if typeof(villages) ~= "table" then
		return nil
	end
	for _, village in villages do
		if village.id == villageId then
			return village
		end
	end
	return nil
end

local function ownsVillage(snapshot: any, kingdomId: string, villageId: string): boolean
	local village = findVillage(snapshot, villageId)
	return village ~= nil and village.kingdomId == kingdomId
end

local function isKnownTroop(troop: string?): boolean
	return typeof(troop) == "string" and Buildings.TROOP_NAMES[troop] ~= nil
end

-- Rebuilds the plan from the shared axes rather than trusting the client's
-- table: an unknown value can never reach the world server, and a missing one
-- falls back to that axis's first option instead of failing the whole order.
local function sanitizePlan(plan: { [string]: string }?): { [string]: string }
	local safe = Buildings.defaultAttackPlan()
	if typeof(plan) ~= "table" then
		return safe
	end
	for _, axis in Buildings.ATTACK_PLAN_AXES do
		local chosen = plan[axis.key]
		for _, option in axis.options do
			if chosen == option then
				safe[axis.key] = option
				break
			end
		end
	end
	return safe
end

-- The client's preview is a precondition, never the source of troop counts.
-- The demo predates force and route selection and sends none of these fields.
local function matchesPreview(request: QueueRequest, army: { [string]: number }): boolean
	local preview = request.expectedArmy
	if preview == nil then
		return request.musterDivisor == nil and request.route == nil
	end
	if typeof(preview) ~= "table" then
		return false
	end
	for _, troop in Buildings.TROOP_ORDER do
		if preview[troop] ~= army[troop] then
			return false
		end
	end
	return true
end

-- Battle-order sequence per battle. The world server refuses anything but the
-- next number, and the snapshot it comes from can be up to a heartbeat stale,
-- so remember accepted orders between syncs. A different server can also
-- carry an order. Never advance the sequence from a refusal or client hint.
local orderSequence: { [string]: number } = {}

local function findBattle(snapshot: any, battleId: string): any
	local battles = snapshot and snapshot.battleSessions
	if typeof(battles) ~= "table" then
		return nil
	end
	for _, battle in battles do
		if tostring(battle.id) == battleId then
			return battle
		end
	end
	return nil
end

local function findMarch(snapshot: any, marchId: string): any
	for _, march in ((snapshot and snapshot.marches) or {}) do
		if tostring(march.id) == marchId then
			return march
		end
	end
	return nil
end

-- A lost reply may arrive after a turn, diversion, battle or settlement.
-- Report only this owner's observed phase. Even completion can mean loss.
local function recallUnavailable(march: any, kingdomId: string): string?
	if march and march.kingdomId == kingdomId then
		if tostring(march.status) == "outbound" then return nil end
		if march.status == "returning" then return "Last report showed the column returning. Check On the March." end
		if march.status == "complete" then return "This march ended. Check your garrison and reports." end
		if march.status == "awaiting_battle" then return "The column reached the walls. Recall is closed." end
	end
	return "That march is unavailable. Check your latest orders."
end

-- The optional panel view can only veto an order. It never replaces the
-- Roblox server's own before/after comparison or reaches the world service.
local function roadFor(request: QueueRequest, kingdomId: string, marches: any)
	local roads = MarchBriefing.departures(marches, kingdomId, request.villageId :: string, request.kind)
	return roads[request.targetVillageId :: string]
end

local COPY_SENT = "Your marches changed. Review your orders before sending again."

-- The scout report this player holds on a village, if any.
local function reportFor(snapshot: any, villageId: string): any
	for _, report in ((snapshot and snapshot.scoutReports) or {}) do
		if tostring(report.targetVillageId) == villageId then
			return report
		end
	end
	return nil
end

-- A second scout can arrive while Take field waits for a reply. The
-- claim belongs to the original tap. Never promote it to a different report.
local function fieldReview(snapshot: any, kingdomId: string, claim: any, seal: string?, stale: boolean): string?
	local march = findMarch(snapshot, claim.marchId)
	if not march or march.kingdomId ~= kingdomId or march.status ~= "awaiting_battle" or march.battleId then
		return "Check On the March before taking the field again."
	end
	local report = reportFor(snapshot, march.targetVillageId)
	if not report or report.kingdomId ~= kingdomId then
		return "No report on those walls. Check War before trying again."
	end
	if report.targetVillageVersion ~= claim.targetVillageVersion or report.id ~= seal then return COPY_REPORT_CHANGED end
	if stale then
		for _, trip in snapshot.marches do
			if trip.kingdomId == kingdomId and trip.targetVillageId == march.targetVillageId
				and trip.kind == "scout" and trip.status == "outbound" then
				return "Scout already sent. Check War for the report, then try Take field."
			end
		end
		return OrderFeedback.STALE_SCOUT_REPORT
	end
	return nil
end

local function nextSequence(battleId: string, battle: any): number
	local known = math.max(math.floor(tonumber(battle and battle.acceptedOrders) or 0), 0)
	local mine = orderSequence[battleId] or 0
	local base = math.max(known, mine)
	orderSequence[battleId] = base
	return base + 1
end

-- Returns (command, fingerprint, refusal). A refusal is a LOCAL, honest "no"
-- that saves a round trip; anything the client cannot know for certain is left
-- to the world server, whose message is what the player then reads.
local function buildCommand(request: QueueRequest, snapshot: any, kingdomId: string): ({ [string]: any }?, string?, string?)
	-- runQueue guarantees a real villageId for village commands. The
	-- non-village kinds below validate their own request vocabulary.
	local villageId = request.villageId or ""

	if request.kind == "practiceSiege" then
		-- Only the versioned practice vocabulary crosses the bridge. There is
		-- no village, live battle, reward, or client-provided outcome here.
		local payload = {
			version = request.version,
			routes = request.routes,
			objectives = request.objectives,
			defensePlan = request.defensePlan,
		}
		local valid, reason = PracticeSiegeConfig.validateRequest(payload)
		if not valid then
			return nil, nil, reason or "That practice plan made no sense."
		end
		return { type = "practice.siege.resolve", payload = payload }, PracticeSiegeConfig.fingerprint(payload), nil
	end

	if request.kind == "build" and typeof(request.building) == "string" then
		local level = Buildings.buildOffer(snapshot, findVillage(snapshot, villageId), request.building)
		if not level or (request.expectedLevel ~= nil and request.expectedLevel ~= level) then
			return nil, nil, "Construction changed. Check the level and orders again."
		end
		-- The level is a veto only. Never send it as an instruction to the realm.
		return { type = "village.build.queue", payload = { villageId = villageId, building = request.building } },
			"build:" .. villageId .. ":" .. request.building .. ":" .. level, nil
	end

	if request.kind == "recruit" then
		if not isKnownTroop(request.troop) then
			return nil, nil, "No such troop."
		end
		local troop = request.troop :: string
		-- 100 mirrors the world server's own order bound (store: 1..100). A
		-- clamp above it would silently shrink orders server-side instead of
		-- honestly here.
		local quantity = math.clamp(math.floor(tonumber(request.quantity) or 0), 1, 100)
		return { type = "village.recruit.queue", payload = { villageId = villageId, troop = troop, quantity = quantity } },
			"recruit:" .. villageId .. ":" .. troop .. ":" .. quantity,
			nil
	end

	if request.kind == "research" then
		-- kingdom.research.queue was fully implemented server-side and had NO
		-- path from the game (audit: DISCONNECTED). The target level is the
		-- kingdom's current level plus one, read from OUR snapshot - the
		-- client cannot skip rungs.
		if not isKnownTroop(request.troop) then
			return nil, nil, "No such troop."
		end
		local troop = request.troop :: string
		local currentLevel = 1
		for _, entry in ipairs(snapshot.troopCatalog or {}) do
			if tostring(entry.troop) == troop then
				currentLevel = math.floor(tonumber(entry.researchLevel) or 1)
				break
			end
		end
		if currentLevel >= 10 then
			return nil, nil, "That art is already mastered."
		end
		return {
			type = "kingdom.research.queue",
			payload = { villageId = villageId, troop = troop, targetLevel = currentLevel + 1 },
		}, string.format("research:%s:%s:%d", villageId, troop, currentLevel + 1), nil
	end

	if request.kind == "marchCancel" then
		if typeof(request.marchId) ~= "string" then
			return nil, nil, "No march to recall."
		end
		local marchId = request.marchId :: string
		local march = findMarch(snapshot, marchId)
		local unavailable = recallUnavailable(march, kingdomId)
		if unavailable then return nil, nil, unavailable end
		if request.expectedRecallKey ~= nil and request.expectedRecallKey ~= MarchBriefing.recallKey(march) then
			return nil, nil, "The column changed. Review the recall again."
		end
		return { type = "march.cancel", payload = { marchId = marchId } },
			"marchCancel:" .. marchId, nil
	end

	if request.kind == "scout" then
		if typeof(request.targetVillageId) ~= "string" then
			return nil, nil, "Pick a village to scout."
		end
		local targetId = request.targetVillageId :: string
		local target = findVillage(snapshot, targetId)
		if not target then
			return nil, nil, "That village is not on the map."
		end
		if target.kingdomId == kingdomId then
			return nil, nil, "That is your own village."
		end
		if request.expectedOwner ~= nil and request.expectedOwner ~= target.kingdomId then
			return nil, nil, "The map changed. Review the target before scouting."
		end
		local from = findVillage(snapshot, villageId)
		local quantity = math.clamp(math.floor(tonumber(request.quantity) or Buildings.SCOUT_PARTY), 1, 50)
		local onHand = math.floor(tonumber(from and from.army and from.army.scout) or 0)
		-- The owner's server view can advance before the replacement
		-- War panel reaches the player. Only the displayed count was reviewed.
		if request.expectedScouts ~= nil and request.expectedScouts ~= onHand then
			return nil, nil, "Spy count changed. Review the road before sending another party."
		end
		if onHand < quantity then
			return nil, nil, if onHand == 0
				then "No scouts in this village — recruit some first."
				else string.format("Only %d scout%s here.", onHand, if onHand == 1 then "" else "s")
		end
		-- A scout march may carry scouts ONLY (world-server rule); send exactly
		-- that shape and nothing else, so it can never be refused for form.
		local army: { [string]: number } = {}
		for _, troop in Buildings.TROOP_ORDER do
			army[troop] = 0
		end
		army.scout = quantity
		return {
			type = "march.launch",
			payload = {
				fromVillageId = villageId,
				targetVillageId = targetId,
				kind = "scout",
				army = army,
			},
		}, string.format("scout:%s:%s:%d", villageId, targetId, quantity), nil
	end

	if request.kind == "attack" then
		if typeof(request.targetVillageId) ~= "string" then
			return nil, nil, "Pick a village to attack."
		end
		local targetId = request.targetVillageId :: string
		local target = findVillage(snapshot, targetId)
		if not target then
			return nil, nil, "That village is not on the map."
		end
		if target.kingdomId == kingdomId then
			return nil, nil, "That is your own village."
		end
		-- The world server enforces this too (SCOUT_REQUIRED); saying it here
		-- turns a round trip into an instant, honest answer.
		local reviewed = reportFor(snapshot, targetId)
		if not reviewed then
			return nil, nil, "Scout them first — nobody attacks blind."
		end
		-- Check again on the version-conflict path before a real launch.
		-- Older tools without a review screen do not send these fields.
		if (request.expectedOwner ~= nil and request.expectedOwner ~= target.kingdomId)
			or (request.expectedReport ~= nil and request.expectedReport ~= reviewed.id) then
			return nil, nil, "The target or scout report changed. Review the march again."
		end
		if request.route ~= nil and request.route ~= "road" and request.route ~= "woods" then
			return nil, nil, "Choose the road or the woods."
		end
		if request.musterDivisor ~= nil and not table.find(Buildings.MUSTER_DIVISORS, request.musterDivisor) then
			return nil, nil, "Choose all, half or a quarter of your fighters."
		end
		local route = request.route or "road"
		local divisor = request.musterDivisor or 1
		local from = findVillage(snapshot, villageId)
		-- A conquest is an explicit declaration by the player. Anything the
		-- client did not say plainly is an ordinary raid, and noblemen stay
		-- home — never inferred from what happens to be in the barracks.
		local withNobles = request.withNobles == true
		local army, fighting, nobles = Buildings.musterFrom(from and from.army, withNobles, divisor)
		if request.expectedGuard ~= nil then
			local _, total = Buildings.musterFrom(from and from.army, false)
			if request.expectedGuard ~= total - fighting then
				return nil, nil, "The home guard changed. Review the march again."
			end
		end
		if not matchesPreview(request, army) then
			return nil, nil, "The muster changed. Review your troops and confirm again."
		end
		if fighting < 1 then
			return nil, nil, if divisor == 1 then "No fighting troops in this village."
				else "No fighters in this group. Choose a larger force."
		end
		if withNobles and nobles < 1 then
			return nil, nil, "No noblemen here — they are trained at an Academy."
		end
		-- A local review precondition only. The service still computes
		-- departure, arrival and detection from its own world clock.
		if request.expectedTravelSeconds ~= nil then
			local distance = MarchBriefing.tileDistance(from, target)
			local forecast = MarchBriefing.estimate(snapshot.attackTravel, army, distance)
			if not forecast or request.expectedTravelSeconds ~= forecast[route] then
				return nil, nil, "Travel time changed. Review the march again."
			end
		end
		local plan = sanitizePlan(request.plan)
		return {
			type = "march.launch",
			payload = {
				fromVillageId = villageId,
				targetVillageId = targetId,
				kind = "attack",
				route = route,
				army = army,
				plan = plan,
			},
		}, string.format("attack:%s:%s:%s:%d:%s:%s:%s:%s:%s",
			villageId, targetId, route, divisor, Buildings.armyKey(army),
			plan.entry, plan.troops, plan.time, plan.style), nil
	end

	-- ---- attending a battle (slice B) ----

	if request.kind == "battleOpen" then
		if typeof(request.marchId) ~= "string" then
			return nil, nil, "No army is waiting at those walls."
		end
		local marchId = request.marchId :: string
		local march = findMarch(snapshot, marchId)
		if not march or tostring(march.status) ~= "awaiting_battle" then
			return nil, nil, "That army has not reached the walls yet."
		end
		local targetId = tostring(march.targetVillageId)
		local report = reportFor(snapshot, targetId)
		if not report then
			return nil, nil, "You hold no report on that village."
		end
		-- A delayed tap can trail a newer poll on this Roblox server.
		-- This hint can only veto the order, never supply the report.
		if request.expectedReport ~= nil and request.expectedReport ~= report.id then
			return nil, nil, COPY_REPORT_CHANGED
		end
		-- The report's version IS the claim the world server verifies intel
		-- against. Commit 9467e02 deleted this local while the payload below
		-- still referenced it; the nil made every battleOpen read as stale.
		-- rules-check now pins this line to the payload's use of it.
		local reportVersion = math.floor(tonumber(report.targetVillageVersion) or 0)
		-- Staleness is the WORLD SERVER'S call, not ours. Its intelIsCurrent()
		-- compares the report's observed garrison and wall against the
		-- defender's real ones - resources ticking over there change nothing
		-- an attacker planned around. This mirror used to demand an exact
		-- stateVersion match instead, and stateVersion bumps every time the
		-- defender's wood ticks (~17s at level 14), so attending a battle was
		-- refused after almost any march. The client cannot compare substance
		-- itself - foreign garrisons are fogged - so it must not pre-judge.
		return {
			type = "battle.open",
			payload = {
				marchId = marchId,
				targetVillageVersion = reportVersion,
				plan = sanitizePlan(request.plan),
			},
		}, "battleOpen:" .. marchId, nil
	end

	if request.kind == "battleOrder" then
		if typeof(request.battleId) ~= "string" then
			return nil, nil, "No battle to command."
		end
		local battleId = request.battleId :: string
		local battle = findBattle(snapshot, battleId)
		if not battle or tostring(battle.status) ~= "open" then
			return nil, nil, "That battle is already decided."
		end
		local squad = tostring(request.squad)
		local known = false
		for _, definition in BattleConfig.SQUADS do
			if definition.id == squad then
				known = true
				break
			end
		end
		if not known then
			return nil, nil, "No such squad."
		end
		local sequence = nextSequence(battleId, battle)
		if request.expectedOrders ~= nil and request.expectedOrders ~= sequence - 1 then
			return nil, nil, COPY_FIELD_CHANGED
		end
		if sequence > BattleConfig.ORDER_CAP then
			-- Mirror of the world server's ORDER_CAP_REACHED refusal: same
			-- number (parity-tested), friendlier failure - no round trip.
			return nil, nil, string.format("A battle accepts at most %d field orders.", BattleConfig.ORDER_CAP)
		end
		local x = math.clamp(math.floor(tonumber(request.x) or 0), 0, BattleConfig.ORDER_SPACE)
		local y = math.clamp(math.floor(tonumber(request.y) or 0), 0, BattleConfig.ORDER_SPACE)
		local atMs = math.clamp(math.floor(tonumber(request.atMs) or 0), 0, 600000)
		return {
			type = "battle.order",
			payload = { battleId = battleId, sequence = sequence, squad = squad, x = x, y = y, atMs = atMs },
		}, string.format("battleOrder:%s:%d", battleId, sequence), nil
	end

	if request.kind == "battleResolve" then
		if typeof(request.battleId) ~= "string" then
			return nil, nil, "No battle to settle."
		end
		local battleId = request.battleId :: string
		local battle = findBattle(snapshot, battleId)
		if not battle or tostring(battle.status) ~= "open" then
			return nil, nil, "That battle is already decided."
		end
		return { type = "battle.resolve", payload = { battleId = battleId } }, "battleResolve:" .. battleId, nil
	end

	if request.kind == "battleRetreat" then
		if typeof(request.battleId) ~= "string" then
			return nil, nil, "No battle to leave."
		end
		local battleId = request.battleId :: string
		local battle = findBattle(snapshot, battleId)
		if not battle or tostring(battle.status) ~= "open" then
			return nil, nil, "That battle is already decided."
		end
		local sequence = nextSequence(battleId, battle)
		if request.expectedOrders ~= nil and request.expectedOrders ~= sequence - 1 then
			return nil, nil, COPY_FIELD_CHANGED
		end
		-- No atMs: the world server derives exposure from the battle's own
		-- opened_at. A client-supplied clock bought survivors (audit 8.4).
		return {
			type = "battle.retreat",
			payload = {
				battleId = battleId,
				sequence = sequence,
			},
		}, string.format("battleRetreat:%s:%d", battleId, sequence), nil
	end

	return nil, nil, nil
end

-- Validate the fields the replay consumes, without resolving any combat here.
-- An accepted envelope for the wrong plan must never repaint the player's draft.
local function matchesPractice(result: any, fingerprint: string): boolean
	if typeof(result) ~= "table" or result.mode ~= "practice"
		or not PracticeSiegeConfig.validateRequest(result.validated)
		or PracticeSiegeConfig.fingerprint(result.validated) ~= fingerprint
		or (result.outcome ~= "attackerWin" and result.outcome ~= "defenderWin")
		or typeof(result.phaseEvents) ~= "table" or #result.phaseEvents == 0
		or typeof(result.attackerCasualties) ~= "table" then
		return false
	end
	local total = 0
	for _, squad in PracticeSiegeConfig.SQUADS do
		local losses = result.attackerCasualties[squad.id]
		if typeof(losses) ~= "number" or losses < 0 or losses > PracticeSiegeConfig.FORCES[squad.id]
			or losses ~= math.floor(losses) then
			return false
		end
		total += losses
	end
	if total ~= result.attackerCasualties.total then return false end
	-- Echo and the prediction read the first wall verdict per squad.
	-- A second, zero-loss entry can contradict it without changing totals.
	local objectives: { [string]: string } = {}
	local wall: { [string]: string } = {}
	local attributed: { [string]: number } = {}
	local entered = false
	local replayLosses = 0
	for index = 1, #result.phaseEvents do
		local event = result.phaseEvents[index]
		if typeof(event) ~= "table" or typeof(event.phase) ~= "string"
			or typeof(event.text) ~= "string" or event.text == "" or typeof(event.code) ~= "string" then
			return false
		end
		local losses = event.casualties
		if typeof(losses) ~= "number" or losses < 0 or losses > total or losses ~= math.floor(losses) then
			return false
		end
		replayLosses += losses
		local squad, code = event.squad, event.code
		if squad ~= nil then
			if typeof(squad) ~= "string" or not PracticeSiegeConfig.FORCES[squad] then return false end
			attributed[squad] = (attributed[squad] or 0) + losses
			if attributed[squad] > result.attackerCasualties[squad] then return false end
			if event.phase == "courtyard" and wall[squad] ~= "enteredFort" then return false end
		end
		if code == "objectiveWon" or code == "objectiveHeld" or code == "objectiveSkipped" then
			local feature = event.feature
			if typeof(feature) ~= "string" or objectives[feature] or losses ~= 0 then return false end
			if event.phase ~= (if feature == "barricade" then "courtyard" else "wall") then return false end
			objectives[feature] = code
		elseif code == "enteredFort" or code == "blockedAtWall" then
			if event.phase ~= "wall" or not objectives.gate or not squad or wall[squad] or not event.position then return false end
			if code == "enteredFort" then
				if objectives.gate ~= "objectiveWon" or losses ~= 0 then return false end
				entered = true
			elseif losses == 0 then return false end
			wall[squad] = code
		elseif code == "siegeWon" or code == "siegeLost" then
			if event.phase ~= "keep" or index ~= #result.phaseEvents then return false end
		end
		local point = event.position
		if point ~= nil then
			if typeof(point) ~= "table" or typeof(point.x) ~= "number" or typeof(point.y) ~= "number" then
				return false
			end
			local size = PracticeSiegeConfig.GRID_SIZE
			if not (point.x >= 0 and point.x <= size and point.y >= 0 and point.y <= size) then return false end
		end
	end
	if replayLosses ~= total or not objectives.gate or (result.outcome == "attackerWin" and not entered) then return false end
	for _, squad in PracticeSiegeConfig.SQUADS do
		-- Only squads that entered can share the combined keep losses.
		local id = squad.id
		if not wall[id] and (attributed[id] or 0) ~= PracticeSiegeConfig.FORCES[id] then return false end
		if wall[id] == "blockedAtWall" and attributed[id] ~= result.attackerCasualties[id] then return false end
	end
	local last = result.phaseEvents[#result.phaseEvents]
	return last.code == (if result.outcome == "attackerWin" then "siegeWon" else "siegeLost")
end

local function postOnce(robloxUserId: number, expectedWorldVersion: number, command: { [string]: any }): (boolean, any)
	local commandId = HttpService:GenerateGUID(false)
	local answered, status, body = ApiClient.postFull("/api/roblox/commands", {
		robloxUserId = robloxUserId,
		commandId = commandId,
		expectedWorldVersion = expectedWorldVersion,
		command = command,
	})
	-- Only a receipt for this exact order can confirm its outcome or trigger
	-- a corrective retry. HTTP errors without a receipt reveal no details.
	-- The limiter uses 429 and the store uses 409. Only the stateless
	-- practice validator returns a command refusal with HTTP 400.
	if not answered or typeof(body) ~= "table" or typeof(body.payload) ~= "table"
		or body.payload.commandId ~= commandId then
		return false, nil
	end
	local payload = body.payload
	local practice = command.type == "practice.siege.resolve"
	local accepted = status == 200 and body.type == "command.accepted" and typeof(payload.worldVersion) == "number"
		and (practice or payload.practiceSiege == nil)
	local refused = body.type == "command.rejected" and typeof(payload.code) == "string"
		and typeof(payload.message) == "string" and typeof(payload.currentWorldVersion) == "number"
		and (status == 409 or (status == 429 and payload.code == "RATE_LIMITED")
			or (practice and status == 400 and payload.code == "INVALID_PRACTICE_SIEGE"))
	return accepted or refused, body
end

local function runQueue(player: Player, request: QueueRequest): QueueResult
	if WorldSession.getStatus() ~= "online" then
		return { ok = false, message = COPY_RECONNECTING }
	end
	local identity = WorldSession.getIdentity(player)
	local snapshot = WorldSession.getState(player)
	if not identity or not snapshot then
		return { ok = false, message = COPY_RECONNECTING }
	end
	if identity.outdated then
		return { ok = false, message = COPY_OUTDATED }
	end
	if typeof(request) ~= "table" or typeof(request.kind) ~= "string" then
		return { ok = false, message = "That order made no sense." }
	end
	-- Anything that leaves a village departs from one this player owns —
	-- scouting and attacking included: the target may be foreign, the muster
	-- ground never is. Battle commands act on a battle instead, and the world
	-- server checks that the battle belongs to this kingdom.
	if not BATTLE_KINDS[request.kind] and not NON_VILLAGE_KINDS[request.kind] then
		if typeof(request.villageId) ~= "string" then
			return { ok = false, message = "That order made no sense." }
		end
		if not ownsVillage(snapshot, identity.kingdomId, request.villageId) then
			warn("[World] ownership check failed")
			return { ok = false, message = "That is not your village." }
		end
	end
	-- RALLY (slice 2): a carried order whose engagement point follows the
	-- commander. Re-tapping resumes the EXISTING order (rejoin path, no cap
	-- spend); a first tap becomes a normal battleOrder at the commander's
	-- current field position, then registers for heartbeat tracking below.
	local rallySquad: string? = nil
	local rallyCharacter: Model? = nil
	if request.kind == "battleRally" then
		if typeof(request.battleId) ~= "string" or typeof(request.squad) ~= "string" then
			return { ok = false, message = "That order made no sense." }
		end
		local battleId = request.battleId :: string
		local squad = request.squad :: string
		local fieldX, fieldY = WorldSession.fieldPointFor(player, battleId)
		if not fieldX or not fieldY then
			return { ok = false, message = COPY_RALLY_FIELD }
		end
		rallyCharacter = player.Character
		local sequence = WorldSession.rallyFor(player, battleId, squad)
		if sequence then
			WorldSession.registerRally(player, battleId, sequence, squad, rallyCharacter)
			return { ok = true, message = string.format("Rallying %s to your position.", squad) }
		end
		rallySquad = squad
		request = {
			kind = "battleOrder",
			battleId = battleId,
			squad = squad,
			x = fieldX,
			y = fieldY,
			atMs = request.atMs,
			expectedOrders = request.expectedOrders,
		} :: QueueRequest
	end

	local command, fingerprint, refusal = buildCommand(request, snapshot, identity.kingdomId)
	if refusal then
		return { ok = false, message = refusal }
	end
	if not command or not fingerprint then
		return { ok = false, message = "That order made no sense." }
	end
	if (request.kind == "attack" or request.kind == "scout") and request.expectedDepartures ~= nil
		and MarchBriefing.unseen(request.expectedDepartures, roadFor(request, identity.kingdomId, snapshot.marches)) then
		return { ok = false, message = COPY_SENT }
	end
	-- Older callers do not supply an observed ruler. Pin the validated
	-- target before posting, without changing the duplicate receipt key.
	if request.kind == "scout" and request.expectedOwner == nil then
		request = table.clone(request)
		request.expectedOwner = findVillage(snapshot, request.targetVillageId :: string).kingdomId
	end

	-- Layer 2: identical intent within the repeat window replays the first
	-- outcome instead of charging again.
	local practice = request.kind == "practiceSiege"
	local receipts = recentReceipts(practice)
	local recent = receipts[player]
	-- Only a confirmed refusal of a particular claim may be retired by
	-- fresh intel. Accepted or uncertain calls keep their full protection.
	local refusedVersion: number? = nil
	local seal: string? = nil
	if request.kind == "battleOpen" then
		local march = findMarch(snapshot, command.payload.marchId)
		local report = march and reportFor(snapshot, march.targetVillageId)
		seal = report and report.id
	end
	-- Legacy prompts have no explicit next-level consent. Keep their
	-- broad repeat protection even if the first order is already visible.
	local buildKey = if request.kind == "build" then command.payload.villageId .. ":" .. command.payload.building else nil
	local legacyRepeat = buildKey and request.expectedLevel == nil and recent and recent.buildKey == buildKey
	if recent and (recent.fingerprint == fingerprint or legacyRepeat) and (os.clock() - recent.at) < REPEAT_SECONDS
		and (recent.refusedVersion == nil or (recent.refusedVersion == command.payload.targetVillageVersion
			and recent.refusedReport == seal)) then
		return recent.result
	end

	local result: QueueResult
	local failure = "refused"
	local revision = identity.connectionRevision
	local function stillConnected(): boolean
		local current = WorldSession.getIdentity(player)
		return current ~= nil and current == identity and current.connectionRevision == revision and WorldSession.getStatus() == "online"
	end
	for attempt = 1, 2 do
		-- A corrective retry creates a new order after HTTP may have yielded.
		if attempt > 1 and rallySquad and (player.Character ~= rallyCharacter
			or not WorldSession.fieldPointFor(player, request.battleId :: string)) then
			result = { ok = false, message = COPY_RALLY_FIELD }
			break
		end
		local confirmed, body = postOnce(identity.robloxUserId, snapshot.world.version, command)
		if confirmed and request.kind == "marchCancel" and body.type == "command.accepted" then
			-- Only the exact owner's returned movement proves that this
			-- command turned the column. Never promise a successful arrival.
			local turned = body.payload.march
			confirmed = stillConnected() and body.payload.worldVersion > snapshot.world.version
				and typeof(turned) == "table" and turned.id == request.marchId
				and turned.kingdomId == identity.kingdomId and turned.status == "returning"
		end
		if not confirmed or (practice and not stillConnected()) then
			failure = "unconfirmed"
			result = { ok = false, message = if practice then COPY_PRACTICE_RETRY else OrderFeedback.UNCERTAIN }
			break
		end
		if practice then
			-- Practice is stateless. Never refresh live state or repair a live
			-- order sequence, even if the caller attached a battleId.
			local payload = body.payload
			if body.type == "command.rejected" then
				result = { ok = false, message = payload.message }
			elseif matchesPractice(payload.practiceSiege, fingerprint) then
				result = { ok = true, message = "Practice siege resolved.", practiceSiege = payload.practiceSiege }
			else
				failure = "unconfirmed"
				result = { ok = false, message = COPY_PRACTICE_RETRY }
			end
			break
		end
		if body.type == "command.accepted" then
			WorldSession.refetch(player)
			local success = "By your order."
			if request.kind == "marchCancel" then
				-- The state pull can itself outlive the issuing connection.
				if not stillConnected() then
					failure = "unconfirmed"
					result = { ok = false, message = OrderFeedback.UNCERTAIN }
					break
				end
				success = "Recall accepted. The column turned back."
			elseif request.kind == "scout" then
				success = "Scouts are away."
			elseif request.kind == "attack" then
				success = "The army marches."
			elseif request.kind == "battleOpen" then
				success = "The lines are drawn."
			elseif request.kind == "battleOrder" then
				success = "Order carried."
			elseif request.kind == "battleResolve" then
				success = "The charge is called."
			elseif request.kind == "battleRetreat" then
				success = "Falling back."
			end
			if command.payload and command.payload.sequence and typeof(request.battleId) == "string" then
				orderSequence[request.battleId] = command.payload.sequence
				if rallySquad then
					-- The order landed; from here the heartbeat steers it.
					WorldSession.registerRally(player, request.battleId :: string, command.payload.sequence, rallySquad, rallyCharacter)
					success = string.format("Rallying %s to your position.", rallySquad)
				end
			end
			result = { ok = true, message = success }
			break
		end
		if body.type == "command.rejected" then
			local code = body.payload.code
			if code == "WORLD_VERSION_CONFLICT" and attempt == 1 then
				-- The version bump could be our own earlier order. Keep the
				-- private list from the snapshot used for the first post.
				local previousMarches = snapshot.marches or {}
				WorldSession.refetch(player)
				if not stillConnected() then
					result = { ok = false, message = COPY_CONNECTION_CHANGED }
					break
				end
				-- A watch may have beaten the direct pull. Never resubmit the
				-- stale version when neither path has caught up to the refusal.
				snapshot = WorldSession.getState(player)
				if not snapshot or snapshot.world.version < body.payload.currentWorldVersion then
					result = { ok = false, message = "The world changed. Review the order again." }
					break
				end
				-- An unrelated version bump is safe to retry. A changed muster
				-- requires fresh consent, even when the old force still fits.
				if request.kind == "marchCancel" then
					local march = findMarch(snapshot, request.marchId :: string)
					result = { ok = false, message = recallUnavailable(march, identity.kingdomId)
						or "The world changed. Review the recall again." }
					break
				end
				if request.kind == "battleOpen" then
					local review = fieldReview(snapshot, identity.kingdomId, command.payload, seal, false)
					if review then
						refusedVersion = command.payload.targetVillageVersion
						result = { ok = false, message = review }
						break
					end
				end
				if request.kind == "build" then
					if not ownsVillage(snapshot, identity.kingdomId, request.villageId :: string) then
						result = { ok = false, message = "That is not your village." }
						break
					end
					local _, nextOffer = buildCommand(request, snapshot, identity.kingdomId)
					if nextOffer ~= fingerprint then
						result = { ok = false, message = "Construction changed. Check the level and orders again." }
						break
					end
				end
				if request.kind == "attack" or request.kind == "scout" then
					-- A corrective post is a new command. Recheck both ends.
					if not ownsVillage(snapshot, identity.kingdomId, request.villageId :: string) then
						result = { ok = false, message = "That is not your village." }
						break
					end
					local _, refreshed, reason = buildCommand(request, snapshot, identity.kingdomId)
					if refreshed ~= fingerprint then
						result = { ok = false, message = reason or COPY_KEPT_CHANGING }
						break
					end
					local before = roadFor(request, identity.kingdomId, previousMarches)
					local refreshedRoad = roadFor(request, identity.kingdomId, snapshot.marches)
					if MarchBriefing.unseen(if before then before.seen else {}, refreshedRoad) then
						result = { ok = false, message = COPY_SENT }
						break
					end
				end
			elseif code == "WORLD_VERSION_CONFLICT" then
				result = { ok = false, message = COPY_KEPT_CHANGING }
				break
			elseif request.kind == "battleOpen" and code == "STALE_SCOUT_REPORT" then
				refusedVersion = command.payload.targetVillageVersion
				local review = stillConnected() and fieldReview(WorldSession.getState(player), identity.kingdomId, command.payload, seal, true)
				result = { ok = false, message = review or COPY_CONNECTION_CHANGED }
				break
			elseif code == "INVALID_ORDER" and (request.kind == "battleOrder" or request.kind == "battleRetreat") then
				-- A lost reply can leave a paid order off this screen. A new
				-- sequence spends a new slot and needs a new decision, even
				-- when the stale order was a rally or a retreat.
				if stillConnected() then WorldSession.refetch(player) end
				result = { ok = false, message = if stillConnected() then COPY_FIELD_CHANGED else COPY_CONNECTION_CHANGED }
				break
			else
				result = { ok = false, message = body.payload.message }
				break
			end
		end
	end
	result = result or { ok = false, message = COPY_KEPT_CHANGING }
	-- Keep the diagnostic useful without echoing identities, targets or
	-- private receipt text. The player still gets the full feedback.
	if not result.ok then
		warn(string.format("[World] %s %s", failure, command.type))
	else
		print(string.format("[World] accepted %s", command.type))
	end
	-- A missing practice response is safe to recompute on an immediate
	-- manual retry. A live order may already have charged the player.
	if not practice or failure ~= "unconfirmed" then
		receipts[player] = { fingerprint = fingerprint, buildKey = buildKey, at = os.clock(), result = result,
			refusedVersion = refusedVersion, refusedReport = if refusedVersion then seal else nil }
	end
	return result
end

function CommandService.queue(player: Player, request: QueueRequest): QueueResult
	-- Layer 1: one command in flight per player, others refuse instantly.
	if inFlight[player] then
		return { ok = false, message = "Still carrying out your last order." }
	end
	inFlight[player] = true
	local ok, result = pcall(runQueue, player, request)
	inFlight[player] = nil
	if ok then
		return result
	end
	warn("[World] queue error")
	local practice = typeof(request) == "table" and request.kind == "practiceSiege"
	return { ok = false, message = if practice then COPY_PRACTICE_RETRY else OrderFeedback.UNCERTAIN }
end

-- War-table buttons (client-initiated)
queueCommandRemote.OnServerInvoke = function(player: Player, request: any)
	return CommandService.queue(player, request :: QueueRequest)
end

-- Walk-up prompts (server-observed). ProximityPromptService sees every
-- prompt, including ones rebuilt after each state change.
ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
	local structure = prompt.Parent
	local model = structure and (structure :: Instance).Parent
	if not model or not (model :: Instance):IsA("Model") then
		return
	end
	local villageId = (model :: Model):GetAttribute("VillageId")
	local building = (model :: Model):GetAttribute("Building")
	if typeof(villageId) ~= "string" or typeof(building) ~= "string" then
		return
	end
	local result: QueueResult
	if prompt.Name == "InteractPrompt" then
		result = CommandService.queue(player, { kind = "build", villageId = villageId, building = building })
	elseif prompt.Name == "RecruitPrompt" then
		result = CommandService.queue(player, {
			kind = "recruit",
			villageId = villageId,
			troop = Buildings.RECRUIT_PRESET.troop,
			quantity = Buildings.RECRUIT_PRESET.quantity,
		})
	else
		return
	end
	toastRemote:FireClient(player, result)
end)

return CommandService
