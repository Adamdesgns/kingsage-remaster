--!strict
-- Wind-shaped alders along the shoulders of the downs. The road, floor
-- and walkable wedges are unchanged. Only existing public slopes can
-- support this layer, and no part of it participates in physics or rays.
local Style = require(script.Parent:WaitForChild("WorldStyle"))
local Woodland = {}
local v, cf, turn = Vector3.new, CFrame.new, CFrame.Angles
local rgb = Color3.fromRGB
local pine, alder = rgb(45, 76, 65), rgb(77, 101, 65)
local olive, willow = rgb(72, 92, 59), rgb(115, 126, 72)
local BUDGET = 48

function Woodland.build(crossing: CFrame, wilderness: Instance): Model?
	local hills = wilderness:FindFirstChild("SaltmarshHills")
	if not hills or not hills:IsA("Model") then return nil end
	local old = wilderness:FindFirstChild("SaltmarshWoodland")
	if old then return if old:IsA("Model") then old else nil end
	local slopes: { WedgePart } = {}
	for _, face in hills:GetChildren() do
		if face:IsA("WedgePart") and face.Name == "Downland" and face.Anchored and face.CanCollide
			and face.CFrame.UpVector.Y > 0.9999 and face.Size.Z > face.Size.Y then
			table.insert(slopes, face)
		end
	end
	-- Bearings are relative to world north, just as in SaltmarshHills.
	-- Several faces overlap here. Use the highest, with a clear edge
	-- margin for the whole cylinder and one stud of buried root.
	local function surface(x: number, z: number): Vector3?
		local at = crossing.Position + v(x, 0, z)
		local top, margin = -math.huge, 0
		for _, face in slopes do
			local s = face.Size
			local p = face.CFrame:PointToObjectSpace(at)
			local border = math.min(s.X / 2 - math.abs(p.X), s.Z / 2 - math.abs(p.Z))
			if border < 0 then continue end
			local height = face.CFrame.Y + p.Z * s.Y / s.Z
			if height > top then top, margin = height, border end
		end
		if margin < 2 then return nil end
		return v(at.X, top, at.Z)
	end

	local grove = Instance.new("Model")
	grove.Name = "SaltmarshWoodland"
	local count = 0
	local function shape(part: Part, kind: Enum.PartType)
		count += 1
		assert(count <= BUDGET, "Saltmarsh woodland exceeded part budget")
		part.Shape = kind
		part.Anchored = true
		part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
	end

	-- A dark lower crown encloses the trunk tip. Offset the sunlit lobe
	-- downwind, letting a few slender trees rise above the broad caps.
	local function tree(x: number, z: number, tall: number, spread: number, lean: number)
		local point = surface(x, z)
		if not point then return end
		local slender = spread < 13
		local base = cf(point)
		local width = if slender then 1.5 else 1.9
		local trunk = Style.part("HillTrunk", v(tall + 1, width, width),
			base * cf(0, (tall - 1) / 2, 0) * turn(0, 0, math.pi/2), grove, Style.PALETTE.timberDark, Enum.Material.Wood)
		shape(trunk, Enum.PartType.Cylinder)
		local function crown(shift: number, rise: number, depth: number, diameter: number, tone: Color3)
			local leaves = Style.part("HillCrown", v(diameter, diameter, diameter),
				base * cf(shift, tall + rise, depth), trunk, tone, Enum.Material.Grass)
			shape(leaves, Enum.PartType.Ball)
		end
		-- Leave a single silhouette against the sky. A taller requested Y
		-- dimension alone cannot bridge a gap between round parts.
		if slender then
			crown(0, 0, 0, spread, olive)
			crown(lean * 2, 5.6, 0.85, spread * 0.85, willow)
		else
			crown(0, 0, 0, spread * 0.81, pine)
			crown(lean * 2, 4.6, -2, spread * 0.72, alder)
		end
	end

	-- Above the gate road. The stand thins on the exposed upper ridge,
	-- with a window left open for the sun pin on the ferryman's oar.
	tree(-49, -202, 9, 17, -2)
	tree(-57, -222, 11, 17, -3)
	tree(-52, -235, 12, 11, -1)
	tree(-37, -237, 9, 19, -3)
	tree(-29, -209, 9, 19, -2)
	tree(-23, -259, 12, 11, -1)
	tree(-51, -309, 12, 20, -3)
	tree(-23, -329, 11, 18, -2)
	tree(74, -404, 10, 18, -2)
	tree(86, -409, 13, 10, -1)

	-- Looking back towards the watchtower. The larger world has an
	-- eastbound route through the saddle and a different pair of ridges.
	tree(72, 339, 10, 19, -2)
	if surface(201, 45) then
		tree(201, 45, 9, 18, -2)
		tree(203, 67, 10, 12, -1)
		tree(185, 94, 10, 18, -2)
		tree(178, 108, 15, 11, -1)
		tree(178, 137, 10, 19, -3)
	else
		tree(360, 110, 12, 10, -1)
		tree(360, 124, 10, 19, -3)
		tree(295, 110, 11, 20, -2)
		tree(343, 270, 13, 10, -1)
		tree(320, 270, 9, 17, -3)
	end
	if count == 0 then grove:Destroy(); return nil end
	grove:SetAttribute("VisualPartBudget", BUDGET)
	grove:SetAttribute("VisualPartCount", count)
	grove.Parent = wilderness
	return grove
end

return Woodland
