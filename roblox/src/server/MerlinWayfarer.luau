--!strict
-- A travelling scholar at the foot of the keep. This model goes through the
-- same owner-only detail transport as the War Table. No character controller,
-- per-frame work, gameplay state, or server interaction lives on the figure.
local Style = require(script.Parent:WaitForChild("WorldStyle"))
local P, M = Style.PALETTE, Style.MATERIAL
local MerlinWayfarer = {}
local MAX_PARTS = 32

local INDIGO = Color3.fromRGB(60, 68, 107)
local FADED = Color3.fromRGB(85, 97, 139)
local LINING = Color3.fromRGB(37, 40, 63)
local SILVER = Color3.fromRGB(206, 202, 187)
local SKIN = Color3.fromRGB(187, 133, 95)
local ROWAN = Color3.fromRGB(114, 62, 36)
local AMBER = Color3.fromRGB(255, 178, 52)

function MerlinWayfarer.build(settlement: Model, origin: CFrame)
	-- Face the gate and the centre lane. Boots rest on the main street.
	-- The player can meet him walking straight from spawn, before entering
	-- the HQ upgrade prompt. Leave the two outer lanes for passing villagers.
	local feet = origin * CFrame.new(7, 0.6, 70) * CFrame.Angles(0, math.rad(-34), 0)
	local model = Instance.new("Model")
	model.Name = "Merlin"
	local count = 0
	local function piece(name: string, size: Vector3, at: CFrame, colour: Color3, material: Enum.Material?): Part
		count += 1
		assert(count <= MAX_PARTS, "Merlin exceeded his visual part budget")
		local part = Style.part(name, size, feet * at, model, colour, material or M.cloth)
		part.CanCollide, part.CanTouch, part.CanQuery = false, false, false
		part.CastShadow = false
		return part
	end
	local function span(name: string, a: Vector3, b: Vector3, width: number, colour: Color3, material: Enum.Material?)
		piece(name, Vector3.new(width, width, (a - b).Magnitude), CFrame.lookAt((a + b) / 2, b), colour, material)
	end
	local v, cf, turn = Vector3.new, CFrame.new, CFrame.Angles
	local skin = Enum.Material.SmoothPlastic

	-- A stepped travelling coat with a faded shoulder cape and a brass pin.
	for _, side in { -1, 1 } do
		piece("Boot", v(0.62, 0.4, 1.08), cf(side * 0.46, 0.2, 0.18 + side * 0.11), P.timberDark, M.timber)
	end
	piece("Robe", v(1.8, 2.25, 1.14), cf(0, 1.4, 0), INDIGO).CastShadow = true
	piece("Hem", v(1.84, 0.19, 1.17), cf(0, 0.5, 0), FADED)
	piece("Coat", v(1.59, 1.69, 1), cf(0, 3.26, 0), LINING)
	piece("Belt", v(1.82, 0.26, 1.16), cf(0, 2.55, 0), P.timberDark)
	piece("Cloak", v(2.02, 3.68, 0.28), cf(0, 2.29, -0.74) * turn(0.13, 0, 0), INDIGO)
	local mantle = piece("Mantle", v(2.62, 0.64, 1.29), cf(0, 3.98, 0), FADED)
	mantle.CastShadow = true
	piece("SunPin", v(0.31, 0.31, 0.1), cf(0.56, 4.01, 0.66) * turn(0, 0, 0.79), P.bannerGold, M.iron)

	-- A low hood frames the face. Two unequal locks split over the collar.
	piece("Hood", v(1.63, 1.83, 1.51), cf(0, 4.93, -0.14), INDIGO).Shape = Enum.PartType.Ball
	piece("Face", v(1.05, 1.12, 0.92), cf(0, 4.88, 0.22), SKIN, skin).Shape = Enum.PartType.Ball
	piece("HoodFold", v(1.45, 0.65, 1.13), cf(0, 5.41, 0.11) * turn(-0.18, 0, -0.08), FADED).Shape = Enum.PartType.Ball
	for _, side in { -1, 1 } do
		piece("Eye", v(0.09, 0.12, 0.08), cf(side * 0.2, 4.99, 0.643), P.window, skin)
		piece("Brow", v(0.24, 0.075, 0.09), cf(side * 0.2, 5.11, 0.62) * turn(0, 0, -side * 0.21), SILVER).Shape = Enum.PartType.Ball
		piece("BeardLock", v(0.45, 1.19 + side * 0.08, 0.41),
			cf(side * 0.14, 4.13, 0.68) * turn(-0.19, 0, -side * 0.20), SILVER).Shape = Enum.PartType.Ball
	end
	piece("Nose", v(0.15, 0.22, 0.18), cf(0, 4.86, 0.69), SKIN, skin)
	piece("Whiskers", v(0.92, 0.40, 0.57), cf(0, 4.57, 0.56), SILVER).Shape = Enum.PartType.Ball

	-- One arm tucks a weathered book against the chest, the other grips the
	-- staff. The carved fork holds the only light, a small amber sun.
	span("Sleeve", v(1, 3.98, 0), v(1.14, 2.51, 0.43), 0.62, INDIGO)
	local book = cf(0.98, 3.12, 0.72) * turn(-0.1, -0.26, -0.15)
	piece("Pages", v(0.77, 0.93, 0.25), book, P.plaster, M.plaster)
	piece("LeatherCover", v(0.85, 1.03, 0.09), book * cf(0, 0, 0.15), P.banner)
	piece("BookHand", v(0.48, 0.37, 0.48), book * cf(0.16, -0.57, 0.07), SKIN, skin)
	local elbow, grip = v(-1.14, 3.04, 0.1), v(-1.41, 3.43, 0.91)
	span("Sleeve", v(-1, 4, 0), elbow, 0.64, INDIGO)
	span("Forearm", elbow, grip, 0.54, INDIGO)
	piece("Grip", v(0.42, 0.47, 0.45), cf(grip), SKIN, skin)
	local shaft = cf(grip.X, 0, grip.Z)
	piece("RowanStaff", v(0.17, 5.5, 0.17), shaft * cf(0, 2.75, 0), ROWAN, Enum.Material.Wood)
	piece("BrassBand", v(0.24, 0.3, 0.24), shaft * cf(0, 5.28, 0), P.bannerGold, M.iron)
	for _, side in { -1, 1 } do
		piece("Fork", v(0.13, 0.7, 0.13), shaft * cf(side * 0.19, 5.69, 0) * turn(0, 0, -side * 0.48), ROWAN, Enum.Material.Wood)
	end
	local sun = piece("Amber", v(0.49, 0.49, 0.49), shaft * cf(0, 5.78, 0), AMBER, Enum.Material.Neon)
	sun.Shape = Enum.PartType.Ball
	Style.pointLight(sun, P.warmLight, 0.85, 8)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MeetMerlin"
	prompt.ActionText = "Hear Arthur’s story"
	prompt.ObjectText = "Merlin"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.ClickablePrompt = true
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.Parent = mantle

	model.PrimaryPart = mantle
	model:SetAttribute("VisualPartBudget", MAX_PARTS)
	model:SetAttribute("VisualPartCount", count)
	model.Parent = settlement
end

return MerlinWayfarer
