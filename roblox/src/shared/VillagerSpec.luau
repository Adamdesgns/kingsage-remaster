--!strict
-- The people of the square, as countable data (slice 4, red-team table:
-- "market row + 4 villagers (commander costume pipeline), one route set
-- hugging street edges, despawn during battle and mourning, mourning
-- floor + cooldown").
--
-- Pure Lua, the PaddockSpec/BattlefieldDressing discipline: Lune audits
-- exactly the parts Studio draws. "Commander costume pipeline" is honoured
-- the honest way a Humanoid-less figure can: the SAME layered-costume
-- language and the SAME wool-and-leather palette CharacterStyle dresses
-- the commander in (its RGB values are copied here as literals, the
-- WorldStyle lock pattern) - on a fixed TWELVE-part frame with a carried
-- prop that explains the walk. THIS is the answer to the stick-villager
-- failure: layered pieces, not peg dolls.
--
-- The mourning rule lives here as a PURE function so the gate can prove
-- it without a screen: a REAL loss (floor), one hour of empty streets, and
-- no re-trigger inside the cooldown - the red team's anti-griefing shape.

local VillagerSpec = {}

VillagerSpec.ARCHETYPES = { "goodwife", "laborer", "baker", "fishmonger" }
VillagerSpec.FRAME_PARTS = 12
VillagerSpec.BUDGET = 150 -- design cap for ten villagers; four spend 56
VillagerSpec.WALK_STUDS_PER_SECOND = 6
VillagerSpec.SLEEP_DISTANCE = 120
VillagerSpec.PAVING = 0.6 -- top of StreetMain in SettlementBuilder

VillagerSpec.MOURNING_FLOOR = 5 -- realm-of-power points lost in one step
VillagerSpec.MOURNING_SECONDS = 3600
VillagerSpec.MOURNING_COOLDOWN = 1800

-- CharacterStyle's own cloth (kept in lockstep by eye and by comment - the
-- values are copied so Lune can read them):
local WOOL_HOOD = { 103, 81, 58 }
local WOOL_HOSE = { 76, 69, 57 }
local LEATHER = { 82, 52, 30 }
local LEATHER_LIGHT = { 121, 79, 42 }
-- Village dyes: madder, woad, weld - the cheap colours real wool took.
local MADDER = { 133, 63, 52 }
local WOAD = { 71, 84, 105 }
local WELD = { 143, 121, 62 }
local UNDYED = { 148, 137, 117 }
local LINEN = { 172, 160, 138 }
local SKIN = { 198, 160, 126 }
local BREAD = { 168, 121, 62 }
local FISH = { 132, 141, 138 }

export type PartSpec = {
	name: string,
	sx: number, sy: number, sz: number,
	ox: number, oy: number, oz: number,
	rx: number, ry: number, rz: number,
	r: number, g: number, b: number,
	material: string,
	shape: string,
}

local function part(name: string, sx: number, sy: number, sz: number, ox: number, oy: number, oz: number, colour: { number }, options: { rx: number?, ry: number?, rz: number?, material: string?, shape: string? }?): PartSpec
	local extra = options or {}
	return {
		name = name,
		sx = sx, sy = sy, sz = sz,
		ox = ox, oy = oy, oz = oz,
		rx = extra.rx or 0, ry = extra.ry or 0, rz = extra.rz or 0,
		r = colour[1], g = colour[2], b = colour[3],
		material = extra.material or "Fabric",
		shape = extra.shape or "Block",
	}
end

-- Give each foot a sole within the same twelve pieces. The raised bib now
-- fills the former collar slot between shoulders and head. Both of the
-- baker's sleeves support the platter, leaving his face clear.
function VillagerSpec.frameSpecs(archetype: string): { PartSpec }
	local dress = if archetype == "goodwife" then MADDER
		elseif archetype == "laborer" then UNDYED
		elseif archetype == "baker" then LINEN
		else WOAD
	local over = if archetype == "goodwife" then WELD
		elseif archetype == "laborer" then LEATHER
		elseif archetype == "baker" then UNDYED
		else LEATHER_LIGHT
	-- The coif trails behind the head, the porter's flat cap shades one
	-- side and the fishmonger's knit cap sits high over the raised crate.
	-- Keep the baker's hand, board and gallery replacement pivots intact.
	local shopper, porter, baker = archetype == "goodwife", archetype == "laborer", archetype == "baker"
	-- Ball uses the shortest dimension. Keep every sphere uniform and
	-- stand equal-radius cylinders on their local X axis for long pieces.
	local round = { shape = "Ball" }
	local upright = { shape = "Cylinder", rz = math.pi / 2 }
	local hat, coat, apron
	if shopper then
		hat = part("Headwear", 1.16, 1.16, 1.16, -0.04, 5.15, -0.26, LINEN, round)
		coat = part("Overlayer", 1.54, 1.68, 1.68, 0, 3.77, 0.02, over, upright)
		apron = part("Apron", 1.28, 1.58, 1.58, 0, 2.32, 0, MADDER, { shape = "Cylinder", rz = math.pi / 2 })
	elseif porter then
		hat = part("Headwear", 0.34, 1.43, 1.43, -0.03, 5.32, -0.04, MADDER,
			{ shape = "Cylinder", rz = math.pi / 2 - 0.12, rx = 0.08 })
		coat = part("Overlayer", 1.46, 1.89, 1.89, 0, 3.77, 0.02, over, upright)
		apron = part("Apron", 0.28, 1.82, 0.27, 0.13, 3.60, 0.87, LEATHER_LIGHT, { rz = -0.66 })
	elseif baker then
		hat = part("Headwear", 1.05, 1.05, 1.05, 0, 5.30, -0.05, WOOL_HOOD, round)
		coat = part("Overlayer", 1.65, 1.79, 1.79, 0, 3.77, 0.02, over, upright)
		apron = part("Apron", 1.2, 1.5, 0.50, 0, 2.4, 0.5, LINEN)
	else
		hat = part("Headwear", 0.43, 1.24, 1.24, 0.07, 5.30, -0.07, WELD, { shape = "Cylinder", rz = math.pi / 2 + 0.16 })
		coat = part("Overlayer", 1.50, 1.78, 1.78, 0, 3.77, 0.02, over, upright)
		apron = part("Apron", 1.28, 1.32, 0.18, 0, 2.31, 0.70, LEATHER, { rx = -0.06 })
	end
	local lower = if shopper then dress else WOOL_HOSE
	local arm = if baker then { rx = -0.78 } else nil
	return {
		part("Kirtle", 2.42, 1.44, 1.44, 0, 3.1, 0, if porter then WOOL_HOOD else dress, upright),
		coat,
		apron,
		part("Head", 0.95, 0.95, 0.95, 0, 4.91, 0, SKIN, round),
		hat,
		part("LeftSleeve", 0.55, 1.7, 0.56, -1, if baker then 3.61 else 3.35, if baker then 0.60 else 0, dress, arm),
		if porter then part("RightSleeve", 0.60, 1.7, 0.60, 1, 3.96, 0.32, dress, { rx = -1.68 })
			else part("RightSleeve", 0.55, 1.7, 0.56, 1, if baker then 3.61 else 3.35, if baker then 0.60 else 0, dress, arm),
		part("LeftLeg", 2.1, 0.55, 0.55, -0.4, 1.30, 0, lower, upright),
		part("RightLeg", 2.1, 0.55, 0.55, 0.4, 1.30, 0, lower, upright),
		part("LeftShoe", 0.6, 0.36, 0.95, -0.4, 0.18, 0.1, LEATHER),
		part("RightShoe", 0.6, 0.36, 0.95, 0.4, 0.18, 0.1, LEATHER),
		if shopper then part("Belt", 0.22, 1.69, 1.69, 0, 2.94, 0, LEATHER, { shape = "Cylinder", rz = math.pi / 2 })
			else part("Belt", 0.21, 1.86, 1.86, 0, 2.94, 0, LEATHER, upright),
	}
end

-- The prop is the REASON for the walk (red-team answer to "mannequins"):
-- a basket explains a goodwife, a timber bundle a laborer, a bread board
-- a baker, a fish crate a fishmonger. Three parts at most, by design.
function VillagerSpec.propSpecs(archetype: string): { PartSpec }
	if archetype == "goodwife" then
		return {
			part("Basket", 0.95, 0.95, 0.95, -1.35, 2.6, 0, LEATHER_LIGHT, { shape = "Ball", material = "WoodPlanks" }),
			part("BasketLoad", 0.62, 0.62, 0.62, -1.35, 3.10, 0, WELD, { shape = "Ball" }),
		}
	elseif archetype == "laborer" then
		return {
			part("TimberBundle", 0.5, 0.5, 2.6, 0.97, 4.38, 0, LEATHER_LIGHT, { material = "WoodPlanks", rz = math.rad(12) }),
		}
	elseif archetype == "baker" then
		return {
			part("BreadBoard", 1.9, 0.15, 0.85, 0, 3.12, 1.17, LEATHER_LIGHT, { material = "WoodPlanks" }),
			part("LoafOne", 0.45, 0.45, 0.45, -0.36, 3.345, 1.17, BREAD, { shape = "Ball" }),
			part("LoafTwo", 0.45, 0.45, 0.45, 0.36, 3.345, 1.17, BREAD, { shape = "Ball" }),
		}
	end
	return {
		part("FishCrate", 1.1, 0.6, 0.8, 1.3, 2.6, 0, LEATHER_LIGHT, { material = "WoodPlanks" }),
		part("Fish", 0.97, 0.28, 0.28, 1.3, 3.0, 0, FISH, { shape = "Cylinder", material = "SmoothPlastic" }),
	}
end

-- Keep both shoes on the 24-stud main street. Cross only at the two
-- paved courts. The old northern stretch crossed both walls of the keep.
local lane, hall, market = 11, 63, 128
local LOOP: { { x: number, z: number } } = {
	{ x = lane, z = hall }, { x = lane, z = 83 },
	{ x = lane, z = 106 }, { x = lane, z = market },
	{ x = -lane, z = market }, { x = -lane, z = 106 },
	{ x = -lane, z = 83 }, { x = -lane, z = hall },
}

-- Each villager starts a quarter-loop apart, so four people never bunch
-- into a parade. Same loop, different phase - deterministic, no dice.
function VillagerSpec.route(index: number): { { x: number, z: number } }
	local offset = ((math.floor(index) - 1) * 2) % #LOOP
	local route = {}
	for step = 1, #LOOP do
		local slot = ((step - 1 + offset) % #LOOP) + 1
		table.insert(route, { x = LOOP[slot].x, z = LOOP[slot].z })
	end
	return route
end

-- Longer stops at a worker's preferred end of the street are offset at
-- the other end. Equal round trips keep faster feet from overtaking.
function VillagerSpec.pause(archetype: string, z: number): number
	local delivering = archetype == "laborer" or archetype == "baker"
	if z == market then return if delivering then 1 else 2.5 end
	if z == hall then return if delivering then 2.5 else 1 end
	return 0.35
end

-- A warning sends each walker to the near side of the hall, leaving the
-- door clear. A walker crossing GateCourt finishes on the nearer shoulder
-- before heading north. Cutting straight across would run through Merlin.
function VillagerSpec.toShelter(x: number, z: number, rank: number): { { x: number, z: number } }
	local side = if x < 0 then -1 else 1
	local path = { { x = x, z = z } }
	if z > hall then
		if math.abs(x) < lane then table.insert(path, { x = side * lane, z = z }) end
		table.insert(path, { x = side * lane, z = hall })
	end
	table.insert(path, { x = side * 6, z = 45 + 5 * rank })
	return path
end

export type MourningState = {
	lastPower: number,
	mourningUntil: number,
	cooldownUntil: number,
}

function VillagerSpec.newMourningState(power: number): MourningState
	return { lastPower = tonumber(power) or 0, mourningUntil = 0, cooldownUntil = 0 }
end

-- A REAL loss (>= MOURNING_FLOOR in one observed step) empties the square
-- for an hour - and cannot re-trigger inside the cooldown, so a griefer
-- poking a wall every five minutes cannot keep a village indoors forever
-- (red team #5). Direction needs two observations, so a fresh join mid-
-- mourning shows villagers; recorded honestly in the handback.
function VillagerSpec.updateMourning(state: MourningState, powerNow: number?, nowSeconds: number): MourningState
	local power = tonumber(powerNow)
	if power == nil then
		return state
	end
	local next: MourningState = {
		lastPower = power,
		mourningUntil = state.mourningUntil,
		cooldownUntil = state.cooldownUntil,
	}
	local drop = state.lastPower - power
	if drop >= VillagerSpec.MOURNING_FLOOR and nowSeconds >= state.cooldownUntil then
		next.mourningUntil = nowSeconds + VillagerSpec.MOURNING_SECONDS
		next.cooldownUntil = nowSeconds + VillagerSpec.MOURNING_SECONDS + VillagerSpec.MOURNING_COOLDOWN
	end
	return next
end

function VillagerSpec.shouldHide(state: MourningState, battleOpenAtHome: boolean, nowSeconds: number): boolean
	if battleOpenAtHome then
		return true -- the baker's boy does not stroll through a siege
	end
	return nowSeconds < state.mourningUntil
end

return VillagerSpec
