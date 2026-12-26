--!strict
-- The dressed market street (slice 4): three stalls with awnings, tables,
-- crates and produce, a bar of hanging goods, and a bread rack - static
-- parts, counted here so Lune audits the same row SettlementBuilder
-- builds. Budget from the design: <=120; this spec spends well under it
-- because a street reads dressed at street scale and every extra part
-- bills a phone.
--
-- Coordinates are market-building-local (the same root decorateBuilding
-- uses): +z runs toward the street, front of the building sits at
-- z = d/2 + 7 = 25 for the 36-deep market hall.

local MarketRowSpec = {}

MarketRowSpec.BUDGET = 120

local TIMBER = { 92, 66, 44 }
local TIMBER_LIGHT = { 122, 92, 62 }
local AWNING_RED = { 133, 63, 52 }
local AWNING_STRIPE = { 172, 160, 138 }
local AWNING_WOAD = { 71, 84, 105 }
local PRODUCE_GREEN = { 96, 118, 58 }
local PRODUCE_ROOT = { 158, 116, 62 }
local PRODUCE_PLUM = { 96, 62, 84 }
local BREAD = { 168, 121, 62 }
local LINEN = { 205, 193, 164 }
local FLOUR = { 239, 194, 121 }
local BRASS = { 210, 148, 55 }
local BRONZE = { 137, 85, 35 }
local FISH = { 132, 141, 138 }
local CLOTH = { 143, 121, 62 }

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
		material = extra.material or "WoodPlanks",
		shape = extra.shape or "Block",
	}
end

local function stall(index: number, centerX: number, awning: { number }, produceA: { number }, produceB: { number }): { PartSpec }
	local prefix = "Stall" .. tostring(index)
	-- The fishmonger's counter ends a hand's breadth before the rack.
	local width = if index == 3 then 9.35 else 10
	local tableX = centerX - (10 - width) / 2
	return {
		part(prefix .. "PostLeft", 0.8, 7.5, 0.8, centerX - 5, 3.75, 30, TIMBER),
		part(prefix .. "PostRight", 0.8, 7.5, 0.8, centerX + 5, 3.75, 30, TIMBER),
		part(prefix .. "Awning", 11.5, 0.5, 7, centerX, 7.6, 27.4, awning, { material = "Fabric", rx = math.rad(-12) }),
		part(prefix .. "Table", width, 0.8, 4.5, tableX, 3.1, 28.5, TIMBER_LIGHT),
		part(prefix .. "TableSkirt", width, 2.4, 0.4, tableX, 1.7, 30.6, CLOTH, { material = "Fabric" }),
		part(prefix .. "CrateA", 2.6, 2.6, 2.6, centerX - 3.4, 1.3, 25.4, TIMBER_LIGHT),
		part(prefix .. "CrateB", 2.2, 2.2, 2.2, centerX + (if index == 3 then 3.25 else 3.6), 1.1, 25.6, TIMBER_LIGHT),
		part(prefix .. "ProduceHeap", 3.4, 1.1, 2.2, centerX - 2.2, 3.9, 28.4, produceA),
		part(prefix .. "ProduceBasket", 2.6, 1.0, 2.0, centerX + 2.4, 3.9, 28.6, produceB),
	}
end

function MarketRowSpec.parts(): { PartSpec }
	local row: { PartSpec } = {}
	-- Greengrocer, root-seller, fishmonger's stand: same bones, different
	-- awning dye and different goods, so the row reads as three trades.
	for _, spec in stall(1, -14, AWNING_RED, PRODUCE_GREEN, PRODUCE_ROOT) do
		table.insert(row, spec)
	end
	for _, spec in stall(2, 0, AWNING_STRIPE, PRODUCE_ROOT, PRODUCE_PLUM) do
		table.insert(row, spec)
	end
	for _, spec in stall(3, 14, AWNING_WOAD, FISH, PRODUCE_GREEN) do
		table.insert(row, spec)
	end
	-- Hanging goods on a bar between the first two stalls.
	table.insert(row, part("HangingBar", 8, 0.4, 0.4, -7, 6.9, 30.2, TIMBER))
	table.insert(row, part("HangingSausages", 0.7, 1.8, 0.7, -9.5, 5.9, 30.2, AWNING_RED, { material = "Fabric" }))
	table.insert(row, part("HangingCloth", 1.6, 2.2, 0.3, -7, 5.7, 30.2, AWNING_WOAD, { material = "Fabric" }))
	table.insert(row, part("HangingFish", 0.6, 1.6, 0.4, -4.5, 6.0, 30.2, FISH, { material = "SmoothPlastic" }))
	-- The baker's rack anchors the east end of the row.
	table.insert(row, part("BreadRackFrame", 5, 6, 0.4, 21, 3, 26.4, TIMBER))
	for i, x in { 18.7, 23.3 } do
		table.insert(row, part("BreadRackUpright" .. i, 0.38, 6.4, 0.5, x, 3.2, 26.8, TIMBER_LIGHT))
	end
	table.insert(row, part("BreadRackShelfLow", 4.6, 0.4, 2, 21, 2.2, 27.4, TIMBER_LIGHT))
	table.insert(row, part("BreadRackShelfHigh", 4.6, 0.4, 2, 21, 4.2, 27.4, TIMBER_LIGHT))
	-- Two round loaves for this watch. The wrapped loaf above belongs
	-- to the next. A scored crust and an empty board must read muted.
	for i, name in { "RackLoafOne", "RackLoafTwo", "RackLoafThree" } do
		local x = if i == 2 then 22 else 20
		local y = if i == 3 then 4.75 else 2.75
		local wrapped = i == 3
		table.insert(row, part(name, 1.54, 0.76, 1.5, x, y, 27.53,
			if wrapped then LINEN else BREAD, { material = "Fabric", shape = "Ball" }))
		for cut = 1, 2 do
			local at = x + (cut - 1.5) * 0.44
			if wrapped then
				table.insert(row, part(name .. "Band" .. cut, 0.16, 0.79, 1.52, at, y, 27.53, AWNING_WOAD,
					{ material = "Fabric", shape = "Ball" }))
			else
				table.insert(row, part(name .. "Cut" .. cut, 0.14, 0.14, 0.8, at, y + 0.30, 27.65, FLOUR,
					{ material = "Fabric", shape = "Ball", ry = -0.35, rx = 0.14 }))
			end
		end
	end
	-- A cast bell hung over the second place. Cylinder lengths run
	-- along X before rotation. The lip is the private interaction point.
	table.insert(row, part("BellYoke", 5.1, 0.32, 2.1, 21, 6.17, 27.27, TIMBER))
	table.insert(row, part("BellHook", 0.14, 0.37, 0.14, 22, 5.91, 27.68, BRONZE, { material = "Metal" }))
	table.insert(row, part("BellCrown", 0.93, 0.62, 0.93, 22, 5.53, 27.68, BRASS, { shape = "Ball", material = "Metal" }))
	table.insert(row, part("BellWaist", 0.42, 0.92, 0.92, 22, 5.29, 27.68, BRONZE,
		{ shape = "Cylinder", rz = math.pi / 2, material = "Metal" }))
	table.insert(row, part("BellLip", 0.18, 1.22, 1.22, 22, 5.08, 27.68, BRASS,
		{ shape = "Cylinder", rz = math.pi / 2, material = "Metal" }))
	table.insert(row, part("BellClapper", 0.28, 0.38, 0.28, 22, 4.86, 27.68, BRONZE, { shape = "Ball", material = "Metal" }))
	return row
end

return MarketRowSpec
