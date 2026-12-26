--!strict
-- Single Roblox-side source for building/troop identity and display.
-- ORDER and NAMES mirror packages/game-core/src/economy.ts (BUILDING_ORDER,
-- BUILDINGS[..].name) — if game-core changes, change HERE, nowhere else.
-- Consumed by SettlementBuilder (server), the war-table panel + HUD (client),
-- and CommandService (recruit preset).
local Buildings = {}

Buildings.ORDER = {
	"hq", "timber", "quarry", "iron", "farm", "warehouse", "barracks",
	"wall", "smithy", "stable", "workshop", "academy", "market",
}

Buildings.NAMES = {
	hq = "Headquarters",
	timber = "Timber Camp",
	quarry = "Stone Quarry",
	iron = "Iron Mine",
	farm = "Farm",
	warehouse = "Warehouse",
	barracks = "Barracks",
	wall = "Rampart",
	smithy = "Smithy",
	stable = "Stable",
	workshop = "Workshop",
	academy = "Academy",
	market = "Market",
} :: { [string]: string }

-- The realm prices the standing level plus the number of unfinished
-- orders for this building. A damaged rampart can have a higher target
-- outstanding. Never offer to pay twice for a level already covered.
function Buildings.buildOffer(snapshot: any, village: any, building: string): (number?, number, number, any)
	local standing = village and village.buildings and village.buildings[building]
	if not snapshot or not Buildings.NAMES[building] or type(standing) ~= "number" then return nil, 0, 0, nil end
	local count, highest = 0, standing
	for _, list in { snapshot.constructionJobs or {}, snapshot.waitingConstructionJobs or {} } do
		for _, job in list do
			if job.villageId == village.id and job.building == building then
				count += 1
				highest = math.max(highest, job.targetLevel)
			end
		end
	end
	local nextLevel = standing + count + 1
	-- Older snapshots have no prices. Never guess a price or use a
	-- different village's quote, even if it happens to match the level.
	for _, economy in snapshot.villageEconomy or {} do
		if economy.villageId == village.id and economy.buildQuotes then
			local quote = economy.buildQuotes[building]
			if quote and quote.problem then return nil, count, highest, quote end
			if not quote or quote.targetLevel ~= nextLevel or not quote.cost or nextLevel <= highest then
				return nil, count, highest, nil
			end
			return nextLevel, count, highest, quote
		end
	end
	return if nextLevel > highest then nextLevel else nil, count, highest, nil
end

-- Passive income stops at the warehouse limit. A delivery can legally
-- leave more than that in stock, so compare both before giving advice.
function Buildings.storageGap(snapshot: any, village: any, cost: any): string?
	if not cost or not village.resources then return nil end
	for _, economy in snapshot.villageEconomy or {} do
		if economy.villageId ~= village.id or type(economy.storageCapacity) ~= "number" then continue end
		local cap = economy.storageCapacity
		for _, kind in { "wood", "stone", "iron" } do
			local stock, bill = village.resources[kind], cost[kind]
			if type(stock) == "number" and type(bill) == "number" and bill > cap and bill > stock then
				return string.format("Storage stops at %d %s. This needs %d.",cap,kind,bill)
			end
		end
		break
	end
	return nil
end

-- Mirrors game-core's TROOP_ORDER (economy.ts). Scout reports and any other
-- army display walk this, so every list of troops reads the same way.
Buildings.TROOP_ORDER = {
	"militia", "spear", "sword", "axe", "archer", "scout",
	"lightCavalry", "heavyCavalry", "ram", "trebuchet", "noble",
}

-- KingsAge's own unit names. Only the name "KingsAge" is off limits; "Templar",
-- "Berserker", "Crusader" and the rest are common medieval terms.
Buildings.TROOP_NAMES = {
	militia = "Farmer's Militia",
	spear = "Squires",
	sword = "Templars",
	axe = "Berserkers",
	archer = "Long-bows",
	scout = "Spies",
	lightCavalry = "Crusaders",
	heavyCavalry = "Black Knights",
	ram = "Battering Rams",
	trebuchet = "Trebuchets",
	noble = "Counts",
} :: { [string]: string }

-- The one recruit action slice one exposes. Display label and dispatched
-- command MUST come from this table together, so the button can never lie
-- about what it charges.
Buildings.RECRUIT_PRESET = {
	troop = "spear",
	quantity = 5,
	label = "Recruit 5 Squires",
}

-- Same discipline for the scouting slice: one preset, label bound to payload.
-- Spies train at the Barracks like everything else (Adam's ruling) but need a
-- Stable STANDING (game-core: TROOPS.scout.requires.stable = 1); the world
-- server refuses and says so if it is missing.
Buildings.SCOUT_PRESET = {
	troop = "scout",
	quantity = 2,
	label = "Recruit 2 Spies",
}

-- How many scouts one dispatch sends. A scout march may contain scouts ONLY
-- (server rule), so this is the whole army for that command.
Buildings.SCOUT_PARTY = 1

-- Third preset, same discipline: the label and the payload come from one
-- table, so the button can never lie about what it charges. Noblemen need an
-- Academy (game-core: TROOPS.noble.recruiter = "academy", recruiterLevel 1)
-- and cost 2800/3000/3500 — one at a time is the only honest button.
Buildings.NOBLE_PRESET = {
	troop = "noble",
	quantity = 1,
	label = "Recruit 1 Nobleman",
}

-- The four axes of an attack plan. Values MUST match game-core's BattlePlan
-- exactly (contracts.ts) — the world server refuses anything else, and the
-- client should never be able to compose an order the realm cannot read.
-- Order of options is the order the tap-to-cycle button walks them.
Buildings.ATTACK_PLAN_AXES = {
	{ key = "entry", label = "Approach", options = { "West Ridge", "Main Breach", "East Woods" } },
	{ key = "troops", label = "Formation", options = { "Vanguard Heavy", "Balanced Army", "Cavalry Wing" } },
	{ key = "time", label = "Timing", options = { "Dawn", "Midday", "Night" } },
	{ key = "style", label = "Style", options = { "Siege Push", "Flanking Strike", "Full Assault" } },
}

-- Troops an attack muster ALWAYS leaves at home. Scouts cannot fight
-- (attack 0) and belong to reconnaissance, so no attack ever takes them.
Buildings.ATTACK_MUSTER_EXCLUDES = {
	scout = true,
}

-- Counts are the conquest piece and nothing else. They cost a fortune; only a
-- SURVIVOR can shake a settlement's Realm of Power; exactly ONE acts per attack
-- however many ride; and one is consumed outright when the settlement falls
-- (world server: applyConquest). So they never ride on an ordinary raid — only
-- on an attack the player has explicitly declared a conquest.
Buildings.CONQUEST_ONLY = {
	noble = true,
}

-- The ONE rule for what marches on an attack. CommandService builds the army
-- from it and the war table counts with it, so the number on the button can
-- never disagree with the army that actually leaves.
function Buildings.mustersOnAttack(troop: string, withNobles: boolean?): boolean
	if Buildings.ATTACK_MUSTER_EXCLUDES[troop] then
		return false
	end
	if Buildings.CONQUEST_ONLY[troop] then
		return withNobles == true
	end
	return true
end

-- Round each fighting type down separately. A lone ram, for example, stays
-- home on a half muster. The conquest switch still controls ALL Counts.
Buildings.MUSTER_DIVISORS = { 1, 2, 4 }

-- Builds the army an attack actually sends, from a village's army table.
-- This lives in SHARED on purpose: the Roblox server dispatches this exact
-- table to the world server, and the war table shows a count derived from the
-- same call. Mirrored copies of this rule are how a button ends up promising
-- one army while another one marches.
--
-- Returns (army, fighting, nobles). `fighting` deliberately excludes noblemen,
-- so "no fighting troops here" keeps meaning what it says even on a conquest.
function Buildings.musterFrom(army: { [string]: any }?, withNobles: boolean?, musterDivisor: number?): ({ [string]: number }, number, number)
	local divisor = musterDivisor or 1
	local muster: { [string]: number } = {}
	local fighting = 0
	local nobles = 0
	for _, troop in Buildings.TROOP_ORDER do
		local count = 0
		if Buildings.mustersOnAttack(troop, withNobles) then
			count = math.max(math.floor(tonumber(army and army[troop]) or 0), 0)
		end
		if Buildings.CONQUEST_ONLY[troop] then
			nobles += count
		else
			count = math.floor(count / divisor)
			fighting += count
		end
		muster[troop] = count
	end
	return muster, fighting, nobles
end

-- Stable across table iteration orders. Equal totals can hide different
-- troops (including a different slowest unit), so retain every class.
function Buildings.armyKey(army: { [string]: number }): string
	local counts = {}
	for _, troop in Buildings.TROOP_ORDER do
		table.insert(counts, tostring(army[troop]))
	end
	return table.concat(counts, ",")
end

function Buildings.defaultAttackPlan(): { [string]: string }
	local plan = {}
	for _, axis in Buildings.ATTACK_PLAN_AXES do
		plan[axis.key] = axis.options[1]
	end
	return plan
end

function Buildings.displayName(building: string): string
	return Buildings.NAMES[building] or building
end

function Buildings.troopName(troop: string, count: number?): string
	local plural = Buildings.TROOP_NAMES[troop]
	if not plural then return troop end
	if count == 1 then
		if troop == "scout" then return "Spy" end
		return (plural:gsub("s$", ""))
	end
	return plural
end

return Buildings
