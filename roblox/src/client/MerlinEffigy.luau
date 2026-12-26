--!strict
-- A private, shoulder-up view of the Merlin the player met at the keep.
-- The portrait borrows only his geometry. Casting is a finite visual cue.
local TweenService = game:GetService("TweenService")
local Effigy = {}
local NAME = "MerlinPortrait"

-- A story can open one frame before the street animation relinquishes
-- its Studio meshes. Clone the original parts so this portrait never
-- shares an editable mesh whose lifetime belongs to another view.
local function originals(source: Model): any
	local face = source:FindFirstChild("Face")
	if not face or not face:IsA("MeshPart") then return nil end
	local ok, record = pcall(function()
		if not game:GetService("RunService"):IsStudio() then return nil end
		local module = script.Parent:FindFirstChild("MerlinGallery")
		return if module then require(module).originals(source) else nil
	end)
	return if ok then record else nil
end

function Effigy.mount(parent: Frame, source: Model?, casting: boolean)
	local previous = parent:FindFirstChild(NAME)
	if previous and previous:IsA("ViewportFrame") then previous:Destroy() end
	if not source or not source.PrimaryPart then return end

	-- The mantle is the model's primary part. Working in that frame makes
	-- the portrait independent of the settlement position and facing.
	local origin = source.PrimaryPart.CFrame
	local view = Instance.new("ViewportFrame")
	view.Name = NAME
	view.Size = UDim2.fromScale(1, 1)
	view.BackgroundTransparency = 1
	view.ZIndex = parent.ZIndex
	view.Ambient = Color3.fromRGB(159, 168, 203)
	view.LightColor = Color3.fromRGB(255, 226, 177)
	view.LightDirection = Vector3.new(0.55, -0.6, -1).Unit

	local amber: BasePart? = nil
	local record = originals(source)
	for _, item in (if record then record.whole else source:GetChildren()) do
		if not item:IsA("BasePart") or not item.Archivable or item.Transparency >= 1 then continue end
		local fade = if record and item == source.PrimaryPart then record.fade else item.LocalTransparencyModifier
		if fade >= 1 then continue end
		local copy = item:Clone()
		-- Clear the detached part before parenting it anywhere. The mantle's
		-- prompt and the staff's light must stay in the settlement.
		copy:ClearAllChildren()
		copy.LocalTransparencyModifier = fade
		copy.CFrame = origin:ToObjectSpace(if record then record.rest[item] else item.CFrame)
		copy.Anchored = true
		copy.CanCollide, copy.CanTouch, copy.CanQuery = false, false, false
		copy.Parent = view
		if copy.Name == "Amber" then amber = copy end
	end
	if not view:FindFirstChild("Face") then
		view:Destroy()
		return
	end

	-- Merlin faces +Z. The small horizontal offset leaves room for the staff
	-- on the left of the 78 by 86 portrait without losing the book.
	local camera = Instance.new("Camera")
	camera.FieldOfView = 25
	camera.CFrame = CFrame.new(-0.14, 0.46, 10.5)
	camera.Parent = view
	view.CurrentCamera = camera
	view.Parent = parent

	if casting and amber then
		-- Check each cast, after the still portrait is ready.
		local ok, reduced = pcall(function() return game:GetService("GuiService").ReducedMotionEnabled end)
		if ok and reduced then return end
		local halo = amber:Clone()
		halo.Name = "AmberPulse"
		halo.Transparency = 0.32
		halo.Parent = view
		local fade = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(halo, fade, { Size = amber.Size * 2.3, Transparency = 1 }):Play()
		local rest = view.Ambient
		view.Ambient = Color3.fromRGB(255, 211, 127)
		TweenService:Create(view, fade, { Ambient = rest }):Play()
	end
end

return Effigy
