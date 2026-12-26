--!strict
-- The dressed market street (slice 4): three stalls with awnings, tables,
-- baskets and produce, a bar of hanging goods, and a bread rack - static
-- parts, counted here so Lune audits the same row SettlementBuilder
-- builds. Budget from the design: <=120; this spec spends well under it
-- because a street reads dressed at street scale and every extra part
-- bills a phone.
--
-- Coordinates are market-building-local (the same root decorateBuilding
-- uses): +z runs toward the street, the fixed counter line sits at
-- z = 30 while the hall grows behind it as the market levels up.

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
local WICKER = { 157, 111, 65 }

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

type Trade = {
	x: number, width: number, awning: { number }, trim: { number }, pitch: number, post: number, hem: number,
	heap: { number }, length: number, height: number, angle: number,
	goods: { number }, basket: number, diameter: number,
}

-- High greens, a low spread of roots beside a tall plum hamper, then
-- the long silver catch. The last counter stops short of the baker.
local trades: { Trade } = {
	{
		x = -14, width = 10, awning = AWNING_RED, trim = LINEN, pitch = 11, post = 8.06, hem = 0.8,
		heap = PRODUCE_GREEN, length = 3.1, height = 1.84, angle = 0,
		goods = PRODUCE_ROOT, basket = 0.82, diameter = 2.65,
	},
	{
		x = 0, width = 10, awning = AWNING_STRIPE, trim = AWNING_RED, pitch = 8, post = 8.46, hem = 1.12,
		heap = PRODUCE_ROOT, length = 3.8, height = 1.06, angle = -12,
		goods = PRODUCE_PLUM, basket = 1.47, diameter = 2.2,
	},
	{
		x = 14, width = 9.35, awning = AWNING_WOAD, trim = FLOUR, pitch = 13, post = 8.18, hem = 0.8,
		heap = FISH, length = 4.18, height = 0.7, angle = 18,
		goods = PRODUCE_GREEN, basket = 1.02, diameter = 2.45,
	},
}

-- Nine pieces per stall: spend the old back-of-counter crate pair
-- on a raised basket load and a contrasting street-facing hem.
local function stall(index: number, trade: Trade): { PartSpec }
	local prefix = "Stall" .. tostring(index)
	local width, post = trade.width, trade.post
	local tableX = trade.x - (10 - width) / 2
	local basketX = tableX + 2.28
	-- Balls need a single diameter. Keep the crown inside its rim
	-- and its bottom above the counter even on the shallow tray.
	local load = math.min(trade.diameter * 0.94, (trade.basket - 0.14) * 2)
	local surface = 3.1 + 0.8 / 2 - 0.03 -- slight seat in the countertop
	-- Rise away from the street. Seat both posts and the top of the
	-- valance on that plane, above the hall shade even at level 20.
	local pitch = math.rad(trade.pitch)
	local function clothY(z: number): number
		return post + (30 - z) * math.tan(pitch)
	end
	return {
		part(prefix .. "PostLeft", 0.8, post, 0.8, tableX - width / 2, post / 2, 30, TIMBER),
		part(prefix .. "PostRight", 0.8, post, 0.8, tableX + width / 2, post / 2, 30, TIMBER),
		part(prefix .. "Awning", 11.5, 0.28, 7.5, trade.x, clothY(27.4), 27.4, trade.awning,
			{ material = "Fabric", rx = pitch }),
		part(prefix .. "Valance", 11.5, trade.hem, 0.22, trade.x, clothY(30.95) - trade.hem / 2, 30.95,
			trade.trim, { material = "Fabric" }),
		part(prefix .. "Table", width, 0.8, 4.5, tableX, 3.1, 28.5, TIMBER_LIGHT),
		part(prefix .. "TableSkirt", width, 2.25, 0.32, tableX, 1.85, 30.6, trade.awning, { material = "Fabric" }),
		part(prefix .. "ProduceHeap", trade.length, trade.height, trade.height,
			tableX - 2, surface + trade.height / 2, 28.6, trade.heap,
			{ shape = "Cylinder", material = "SmoothPlastic", ry = math.rad(trade.angle) }),
		part(prefix .. "ProduceBasket", trade.basket, trade.diameter, trade.diameter,
			basketX, surface + trade.basket / 2, 28.65, WICKER, { shape = "Cylinder", rz = math.pi / 2 }),
		part(prefix .. "BasketGoods", load, load, load, basketX, surface + trade.basket - 0.09, 28.65,
			trade.goods, { shape = "Ball", material = "SmoothPlastic" }),
	}
end

function MarketRowSpec.parts(): { PartSpec }
	local row: { PartSpec } = {}
	for index, trade in trades do
		for _, spec in stall(index, trade) do
			table.insert(row, spec)
		end
	end
	-- The hanging display fits inside the clear span between posts
	-- and below the hall's advancing shade, even at the largest level.
	table.insert(row, part("HangingBar", 4.8, 0.36, 0.4, -7, 6.2, 30.2, TIMBER))
	table.insert(row, part("HangingSausages", 1.72, 0.58, 0.58, -8.15, 5.27, 30.2, AWNING_RED,
		{ shape = "Cylinder", rz = math.pi / 2, material = "Fabric" }))
	table.insert(row, part("HangingCloth", 1.28, 2.2, 0.3, -7, 5.04, 30.2, AWNING_WOAD, { material = "Fabric" }))
	table.insert(row, part("HangingFish", 1.48, 0.65, 0.65, -5.85, 5.4, 30.2, FISH,
		{ shape = "Cylinder", rz = math.pi / 2, material = "SmoothPlastic" }))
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
		local wrapped = i == 3
		local diameter = if wrapped then 1.22 else 1.28
		local shelf = if wrapped then 4.4 else 2.4
		local y = shelf + diameter / 2 - 0.03
		-- Use a true sphere. Two slim cylinders around the crust leave
		-- visible scores at the front and crown from the street.
		table.insert(row, part(name, diameter, diameter, diameter, x, y, 27.53,
			if wrapped then LINEN else BREAD, { material = "Fabric", shape = "Ball" }))
		for cut = 1, 2 do
			local spread = (cut - 1.5) * 0.42
			if wrapped then
				table.insert(row, part(name .. "Band" .. cut, 0.15, 1.2, 1.2, x + spread, y, 27.53, AWNING_WOAD,
					{ material = "Fabric", shape = "Cylinder" }))
			else
				local tilt = 0.20
				table.insert(row, part(name .. "Cut" .. cut, 0.10, 1, 1,
					x + spread * math.cos(tilt), y + 0.14, 27.64 + spread * math.sin(tilt), FLOUR,
					{ material = "Fabric", shape = "Cylinder", ry = -tilt }))
			end
		end
	end
	-- A cast bell hung over the second place. Cylinder lengths run
	-- along X before rotation. The lip is the private interaction point.
	table.insert(row, part("BellYoke", 5.1, 0.32, 2.1, 21, 6.17, 27.27, TIMBER))
	table.insert(row, part("BellHook", 0.14, 0.37, 0.14, 22, 5.91, 27.68, BRONZE, { material = "Metal" }))
	table.insert(row, part("BellCrown", 0.62, 0.62, 0.62, 22, 5.53, 27.68, BRASS, { shape = "Ball", material = "Metal" }))
	table.insert(row, part("BellWaist", 0.42, 0.92, 0.92, 22, 5.29, 27.68, BRONZE,
		{ shape = "Cylinder", rz = math.pi / 2, material = "Metal" }))
	table.insert(row, part("BellLip", 0.18, 1.22, 1.22, 22, 5.08, 27.68, BRASS,
		{ shape = "Cylinder", rz = math.pi / 2, material = "Metal" }))
	table.insert(row, part("BellClapper", 0.28, 0.28, 0.28, 22, 4.86, 27.68, BRONZE, { shape = "Ball", material = "Metal" }))
	return row
end

return MarketRowSpec
