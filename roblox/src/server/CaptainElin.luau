--!strict
-- Elin still carries the bent ironwork from the first gate she lost.
-- Her figure is published with the owner's private War Table. The prompt
-- opens a practice lesson on that client and cannot issue a village order.
local Style = require(script.Parent:WaitForChild("WorldStyle"))
local P, M = Style.PALETTE, Style.MATERIAL
local v, at, turn = Vector3.new, CFrame.new, CFrame.Angles
local teal = Color3.fromRGB(40, 103, 99)
local leather = Color3.fromRGB(90, 52, 31)
local mail = Color3.fromRGB(83, 92, 108)
local steel = Color3.fromRGB(144, 151, 156)
local skin = Color3.fromRGB(163, 103, 73)
local weathered = Color3.fromRGB(121, 82, 57)
local MAX_PARTS = 26
local CaptainElin = {}

function CaptainElin.build(settlement: Model, origin: CFrame)
	if settlement:FindFirstChild("CaptainElin") then return end
	-- On the west side of the paved gate court, looking back toward arrivals.
	-- Keep the centre lane, spawn and market crossing clear.
	local feet = origin * at(-7.5, 0.6, 149) * turn(0, math.rad(31), 0)
	local model = Instance.new("Model")
	model.Name = "CaptainElin"
	local count = 0
	local function part(name: string, size: Vector3, pose: CFrame, color: Color3, material: Enum.Material?): Part
		count += 1
		assert(count <= MAX_PARTS, "Captain Elin exceeded her part budget")
		local item = Style.part(name, size, feet * pose, model, color, material or M.cloth)
		item.CanCollide, item.CanTouch, item.CanQuery = false, false, false
		item.CastShadow = false
		return item
	end
	local function sleeve(name: string, first: Vector3, last: Vector3, color: Color3)
		part(name, v(0.57, 0.57, (last - first).Magnitude), CFrame.lookAt((first + last) / 2, last), color)
	end
	local function disc(name: string, diameter: number, thickness: number, pose: CFrame, color: Color3, material: Enum.Material)
		part(name, v(thickness, diameter, diameter), pose, color, material).Shape = Enum.PartType.Cylinder
	end

	for _, side in { -1, 1 } do
		part("Boot", v(0.64, 0.46, 1.03), at(side * 0.47, 0.23, 0.16 - side * 0.12), P.timberDark)
		part("Greave", v(0.59, 1.72, 0.64), at(side * 0.45, 1.25, -side * 0.1), mail, M.iron)
	end
	part("Gambeson", v(1.82, 0.94, 1.12), at(0, 2.18, 0), teal)
	local chest = part("Breastplate", v(1.71, 1.55, 1.04), at(0, 3.34, 0), mail, M.iron)
	chest.CastShadow = true
	part("Belt", v(1.88, 0.29, 1.17), at(0, 2.63, 0), leather)
	part("Cloak", v(1.93, 2.85, 0.23), at(0, 2.72, -0.71) * turn(0.14, 0, 0), teal)
	disc("Pauldrons", 1.11, 2.58, at(0, 3.72, 0.14), steel, M.iron)

	local smooth = Enum.Material.SmoothPlastic
	part("Face", v(1.04, 1.2, 0.98), at(0, 4.73, 0.11), skin, smooth).Shape = Enum.PartType.Ball
	part("Helm", v(1.36, 1.1, 1.33), at(0, 5.19, 0), mail, M.iron).Shape = Enum.PartType.Ball
	disc("Brim", 1.67, 0.13, at(0, 5.06, 0) * turn(0, 0, math.pi / 2), steel, M.iron)
	part("Braid", v(0.27, 0.96, 0.32), at(0.52, 4.57, 0.38) * turn(-0.42, -0.06, 0.12), leather)
	for _, side in { -1, 1 } do
		part("Eye", v(0.1, 0.12, 0.08), at(side * 0.21, 4.79, 0.55), P.window, smooth)
	end
	part("Nose", v(0.14, 0.2, 0.15), at(0, 4.66, 0.61), skin, smooth)

	-- A low round shield leaves the hand holding the hinge in clear view.
	sleeve("ShieldArm", v(-1.02, 4, 0), v(-1.19, 2.75, 0.55), teal)
	local shield = at(-1.18, 2.75, 0.86) * turn(0, -0.22, 0.1)
	local faceOut = turn(0, math.pi / 2, 0)
	disc("ShieldRim", 2.04, 0.24, shield * faceOut, steel, M.iron)
	disc("ShieldFace", 1.81, 0.12, shield * at(0, 0, 0.14) * faceOut, teal, M.timber)
	disc("ShieldBoss", 0.52, 0.34, shield * at(0, 0, 0.27) * faceOut, P.bannerGold, M.iron)

	local elbow, palm = v(1.13, 3.03, 0.19), v(0.88, 3.29, 1.05)
	sleeve("Sleeve", v(1.01, 3.97, 0), elbow, teal)
	sleeve("Vambrace", elbow, palm, leather)
	part("Glove", v(0.46, 0.42, 0.45), at(palm), leather)
	local hinge = at(palm) * turn(0, 0, -0.22) * at(-0.58, 0.12, 0.15)
	part("HingeLeaf", v(0.86, 0.32, 0.16), hinge * at(0.43, 0, 0), weathered, M.iron)
	part("BentHinge", v(0.96, 0.32, 0.16), hinge * turn(0, 0.16, 0.89) * at(-0.48, 0, 0), weathered, M.iron)
	disc("HingePin", 0.25, 0.53, hinge * turn(0, 0, math.pi / 2), P.bannerGold, M.iron)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TrainDefense"
	prompt.ObjectText = "Captain Elin"
	prompt.ActionText = "Defend Ring Fort"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = chest
	model.PrimaryPart = chest
	model:SetAttribute("VisualPartCount", count)
	model:SetAttribute("VisualPartBudget", MAX_PARTS)
	model.Parent = settlement
end

return CaptainElin
