--!strict
-- The herd, as countable data (slice 3, design 2026-08-23 red-team table:
-- "paddock + grazing horses, display = clamp(herd/12, 0, 8) - zero shows
-- zero. Gate: part audit <=80").
--
-- Pure Lua on purpose, the BattlefieldDressing discipline: Lune runs THIS
-- file to prove the budget analytically, and the client renderer places
-- exactly these specs - so the herd Lune counts is the herd Studio draws.
-- No Roblox APIs, no randomness: every number below is a decision.
--
-- Four weight-bearing legs share one continuous barrel. The remaining
-- five pieces are neck, mane, head, muzzle and tail. Ten parts in total.

local PaddockSpec = {}

PaddockSpec.HORSE_PARTS = 10
PaddockSpec.MAX_DISPLAY = 8
PaddockSpec.BUDGET = 80

-- [Adam-facing truth] Twelve real horses earn one on the grass, capped at
-- eight. Fractions round UP so eleven real horses never read as an empty
-- paddock - but ZERO is ZERO: an empty stable showing horses was exactly
-- the lie the red team struck (their fix of the old clamp(...,2,8)).
function PaddockSpec.displayCount(horses: number?): number
	local herd = tonumber(horses)
	if herd == nil or herd ~= herd or herd <= 0 then
		return 0
	end
	return math.clamp(math.ceil(herd / 12), 0, PaddockSpec.MAX_DISPLAY)
end

export type PartSpec = {
	name: string,
	sx: number, sy: number, sz: number,
	ox: number, oy: number, oz: number,
	rx: number, ry: number, rz: number,
	r: number, g: number, b: number,
	material: string,
	shape: string,
}

-- Coat palette: bay, chestnut, dark bay, black - repeated by index so the
-- herd reads varied without a random roll. Values are plain RGB triples so
-- Lune can read them (the WorldStyle lock pattern from the battlefield).
local COATS: { { number } } = {
	-- Bright enough to stay a horse in the stable's shade: the first pass
	-- sat 40 points darker and the herd read as one black mass at dusk.
	{ 129, 94, 62 },  -- bay
	{ 152, 102, 56 }, -- chestnut
	{ 104, 78, 55 },  -- dark bay
	{ 76, 67, 60 },   -- smoky black
}
local MANE = { 43, 37, 32 }
local MUZZLE = { 62, 55, 50 }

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

-- At the standing pose the withers are just under four studs. The
-- forward rake puts the poll in front of the shoulder, facing local +Z.
local rake, length = 0.68, 2.37
local dy, dz = math.cos(rake) * length, math.sin(rake) * length
local y, z = 3.4, 1.08
function PaddockSpec.horseSpecs(index: number): { PartSpec }
	local coat = COATS[((math.floor(index) - 1) % #COATS) + 1]
	return {
		part("Barrel", 1.58, 1.78, 3.56, 0, 2.98, 0, coat),
		part("Neck", 0.92, length, 1.02, 0, y + dy/2, z + dz/2, coat, { rx = rake }),
		part("Head", 0.83, 1.38, 0.87, 0, y + dy - 0.2, z + dz + 0.26, coat, { rx = -0.66 }),
		part("Muzzle", 0.63, 0.52, 0.61, 0, y + dy - 0.745, z + dz + 0.73, MUZZLE, { rx = -0.66 }),
		part("LeftHindLeg", 0.38, 2.34, 0.44, -0.52, 1.17, -1.21, coat),
		part("LeftForeLeg", 0.34, 2.34, 0.39, -0.52, 1.17, 1.21, coat),
		part("RightHindLeg", 0.38, 2.34, 0.44, 0.52, 1.17, -1.21, coat),
		part("RightForeLeg", 0.34, 2.34, 0.39, 0.52, 1.17, 1.21, coat),
		part("Tail", 0.35, 1.85, 0.34, 0, 2.65, -1.74, MANE, { rx = 0.175 }),
		part("Mane", 0.39, 2.13, 0.43, 0, y + dy*0.60 + 0.28, z + dz*0.60 - 0.36, MANE, { rx = rake }),
	}
end

-- The old triangles doubled back through each other and the wall. Give
-- each animal a strip between the deepest stable trim and the rails.
-- Leave the central steps and water trough clear, even at level one.
local stations = {-9.15, 11.34, -13.51, 6.98, -6.98, 13.51, -11.34, 9.15}
function PaddockSpec.waypoints(index: number): { { x: number, z: number } }
	local slot = ((math.floor(index) - 1) % #stations) + 1
	local x = stations[slot]
	local slope = math.sign(x) * (if math.abs(x) > 10 then -0.055 else 0.045)
	local function at(depth: number)
		return { x = x + slope*(depth - 20), z = depth }
	end
	return { at(19.55), at(20.48), at(19.96) }
end

return PaddockSpec
