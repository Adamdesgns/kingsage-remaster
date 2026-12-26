--!strict
-- The long backs of the downs, seen from the ferry. Each crest has a
-- walkable slope on both sides and rests on the wilderness floor.
local Hills = {}
local v, cf, turn = Vector3.new, CFrame.new, CFrame.Angles
local rgb = Color3.fromRGB
local heath, bracken, furze = rgb(107, 120, 76), rgb(132, 129, 85), rgb(95, 111, 71)
local slate, mist, fir = rgb(88, 102, 100), rgb(114, 128, 124), rgb(63, 86, 73)
local BUDGET = 50

-- These ridges occupy gaps between the published paths. Their clearances
-- are checked against both directions of every road and woodland route
-- offline, without asking a live server to compute a whole graph on join.
-- A new layout gets no hills until its paths have been checked too.
local function knownMap(villages: { any }): boolean
	if #villages ~= 2 and #villages ~= 10 then return false end
	local capitals = { ["19,33"] = "village-1-capital", ["18,44"] = "village-freehold-3" }
	local other = {
		["28,12"] = true, ["4,41"] = true, ["39,14"] = true, ["29,36"] = true,
		["16,22"] = true, ["45,35"] = true, ["11,11"] = true, ["45,26"] = true,
	}
	for _, village in villages do
		local key = tostring(village.x) .. "," .. tostring(village.y)
		if capitals[key] and village.id == capitals[key] then
			capitals[key] = nil
		elseif other[key] then
			other[key] = nil
		else
			return false
		end
	end
	return next(capitals) == nil
end

function Hills.build(crossing: CFrame, wilderness: Instance, villages: { any }): ((number, number) -> boolean)?
	if not knownMap(villages) then return nil end
	local origin = crossing.Position
	if (origin - v(4186.05, -1.05, 8151.49)).Magnitude > 0.1 then return nil end
	local ground: { BasePart } = {}
	for _, tile in wilderness:GetChildren() do
		if tile:IsA("BasePart") and tile.Name:match("^RegionGround%d+$") and tile.Anchored and tile.CanCollide
			and math.abs(tile.CFrame.Y + tile.Size.Y/2 - origin.Y) < 0.01 then
			table.insert(ground, tile)
		end
	end
	local function supported(x: number, z: number): boolean
		for _, tile in ground do
			if math.abs(tile.CFrame.X - x) <= tile.Size.X / 2 and math.abs(tile.CFrame.Z - z) <= tile.Size.Z / 2 then
				return true
			end
		end
		return false
	end
	local reserves: { { number } } = {}
	local function excludeTree(x: number, z: number): boolean
		for _, box in reserves do
			if x >= box[1] and x <= box[2] and z >= box[3] and z <= box[4] then return true end
		end
		return false
	end
	local group = Instance.new("Model")
	group.Name = "SaltmarshHills"
	local count, grounded = 0, true
	local function place(p: BasePart, solid: boolean)
		count += 1
		assert(count <= BUDGET, "Saltmarsh hills exceeded their part budget")
		p.Anchored = true
		p.CanCollide = solid
		p.CanQuery = solid
		p.CanTouch = false
		p.CastShadow = solid
		p.Parent = group
	end

	-- The two wedge backs meet exactly at their high (+Z) edges. Stagger
	-- neighbouring crests to give the slopes a shoulder and a lower saddle.
	local root = cf(origin)
	local function ridge(x: number, z: number, bearing: number, rise: number, fall: number,
		width: number, height: number, front: Color3, back: Color3, gorse: boolean?)
		local peak = root * cf(x, 0, z) * turn(0, math.rad(bearing), 0)
		local left, right, north, south = math.huge, -math.huge, math.huge, -math.huge
		for _, dx in { -width/2, width/2 } do
			for _, dz in { -rise, fall } do
				local p = peak:PointToWorldSpace(v(dx, 0, dz))
				left, right = math.min(left, p.X), math.max(right, p.X)
				north, south = math.min(north, p.Z), math.max(south, p.Z)
			end
		end
		-- Keep a walkable perimeter even at the edge of the small map.
		for _, px in { left - 18, right + 18 } do
			for _, pz in { north - 18, south + 18 } do
				if not supported(px, pz) then grounded = false end
			end
		end
		table.insert(reserves, { left - 16, right + 16, north - 16, south + 16 })
		for side, run in { rise, fall } do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "Downland"
			wedge.Size = v(width, height, run)
			wedge.CFrame = peak * turn(0, if side == 1 then 0 else math.pi, 0) * cf(0, height/2, -run/2)
			local tone = if side == 1 then front else back
			wedge.Color = tone
			wedge.Material = if tone == slate then Enum.Material.Slate else Enum.Material.Grass
			place(wedge, true)
		end
		if gorse then
			for i, color in { fir, furze, heath } do
				local shrub = Instance.new("Part")
				local along = 3 + (i-1) * 7
				local size = if i == 1 then 16 elseif i == 2 then 19 else 12
				shrub.Name, shrub.Shape = "Gorse", Enum.PartType.Ball
				shrub.Size = v(size, size * 0.75, size * 0.89)
				shrub.CFrame = peak * cf((i-2) * 6, height * (1 - along/fall), along)
				shrub.Color, shrub.Material = color, Enum.Material.Grass
				place(shrub, false)
			end
		end
	end

	-- From the boat, a cool high ridge behind the alders, then a notch
	-- for the oar. Leave a much wider break for the distant gate.
	ridge(-384, -512, 98, 76, 78, 36, 64, mist, slate)
	ridge(-338, -196, -5, 60, 98, 44, 46, bracken, heath)
	ridge(-352, -176, -6, 72, 74, 36, 60, slate, mist)
	ridge(-309, -231, 83, 62, 74, 39, 41, heath, furze, true)
	ridge(-58, -315, 8, 59, 87, 58, 53, slate, fir)
	ridge(-38, -336, 1, 55, 139, 35, 47, mist, heath)
	ridge(-49, -243, 12, 71, 54, 32, 37, furze, bracken)
	ridge(96, -427, 180, 76, 57, 54, 42, slate, mist)
	ridge(95, -441, 95, 38, 69, 48, 28, heath, furze, true)

	-- Facing the lookout, spaced ridges recede on both sides of the road.
	ridge(82, 359, 83, 52, 51, 81, 43, slate, heath)
	ridge(64, 395, 102, 43, 67, 28, 21, heath, furze)
	ridge(86, 509, 91, 64, 42, 62, 30, mist, slate)
	ridge(-106, 777, 100, 110, 81, 99, 58, mist, slate)
	ridge(-125, 576, 108, 155, 110, 42, 61, slate, fir)
	ridge(-57, 377, 91, 74, 39, 52, 30, heath, bracken)
	ridge(-101, 384, 89, 89, 77, 54, 41, furze, heath, true)
	if #villages == 10 then
		-- The full map carries an eastbound route through the saddle.
		ridge(366, 106, 98, 113, 79, 50, 67, slate, mist)
		ridge(305, 111, 101, 91, 62, 48, 46, heath, furze)
		ridge(335, 280, -4, 55, 65, 67, 47, slate, fir)
		ridge(325, 275, 87, 67, 50, 55, 42, heath, bracken)
	else
		ridge(209, 63, 6, 71, 91, 23, 49, slate, mist)
		ridge(208, 145, 7, 87, 61, 28, 43, furze, bracken)
		ridge(198, 103, 0, 71, 64, 45, 56, heath, furze)
	end
	if not grounded then group:Destroy(); return nil end
	if wilderness:FindFirstChild(group.Name) then group:Destroy(); return excludeTree end
	group:SetAttribute("VisualPartCount", count)
	group:SetAttribute("VisualPartBudget", BUDGET)
	group.Parent = wilderness
	return excludeTree
end

return Hills
