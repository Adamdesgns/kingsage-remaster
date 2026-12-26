--!strict
-- A closer look from the near bank. The player still aims, pans and
-- walks with Roblox's own controller. Only a deliberate tap changes FOV.
local Lens = {}
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local VR = game:GetService("VRService")
local INTERVAL = 0.2

local function frames(camera: Camera, point: Vector3, fov: number): boolean
	local p, view = camera.CFrame:PointToObjectSpace(point), camera.ViewportSize
	if p.Z >= -1 or view.X < 280 or view.Y < 260 then return false end
	local scale = (view.Y/2) / (-p.Z * math.tan(math.rad(fov/2)))
	local y = view.Y/2 - p.Y * scale
	return math.abs(p.X * scale) < view.X * 0.39 and y > 52 and y < view.Y - 56
end

-- Only inspect the public landmark. Wait for the complete stream and
-- give the chair's story prompt a little extra space around its radius.
local function sightline(world: Workspace, camera: Camera, root: BasePart, fov: number): BasePart?
	local wild = world:FindFirstChild("Wilderness")
	local road = wild and wild:FindFirstChild("SaltmarshCauseway")
	local bridge = road and road:FindFirstChild("StoneCrossing")
	if not road or not bridge or not bridge:IsA("BasePart") then return nil end
	local here = bridge.CFrame:PointToObjectSpace(root.Position)
	if math.abs(here.X) > 46 or math.abs(here.Y) > 9 or here.Z < -118 or here.Z > -39 then return nil end
	local chair = road:FindFirstChild("FerrymansChair")
	local blade = chair and chair:FindFirstChild("OarBlade")
	local prompt = blade and blade:FindFirstChild("ReadOar")
	if not blade or not blade:IsA("BasePart") or not prompt or not prompt:IsA("ProximityPrompt")
		or (root.Position - blade.Position).Magnitude <= prompt.MaxActivationDistance + 3 then return nil end
	local tower, pennant = road:FindFirstChild("Watchtower"), road:FindFirstChild("Pennant")
	if not tower or not tower:IsA("BasePart") or not pennant or not pennant:IsA("BasePart")
		or not frames(camera, tower.Position, fov) or not frames(camera, pennant.Position, fov) then return nil end
	local eye = camera.CFrame.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { root.Parent :: Instance }
	local hit = world:Raycast(eye, tower.Position - eye, params)
	return if hit and hit.Instance == tower then tower else nil
end

function Lens.start(player: Player, world: Workspace, run: RunService, location: TextLabel, allowed: () -> boolean)
	if VR.VREnabled then return function() end end
	local button = Instance.new("TextButton")
	button.Name = "SaltmarshLens"
	button.Visible = false
	button.Size = UDim2.new(1, 0, 0, 44)
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.fromScale(0.5, 1)
	button.BackgroundColor3 = Color3.fromRGB(29, 38, 48)
	button.TextColor3 = Color3.fromRGB(239, 215, 159)
	button.BorderSizePixel = 0
	button.Font, button.TextSize = Enum.Font.GothamBold, 12
	button.ZIndex = location.ZIndex + 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	button.Parent = location

	local connections: { RBXScriptConnection } = {}
	local press: { finger: InputObject, camera: Camera?, character: Model? }? = nil
	local held: Camera? = nil
	local subject: Humanoid? = nil
	local target: BasePart? = nil
	local original, last, progress = 0, 0, 0
	local focused, closing, stopped = true, false, false
	local elapsed = INTERVAL
	local function label()
		button.Text = if held and not closing then "Saltmarsh · Wide view" else "Saltmarsh · Look closer"
	end
	local function reset()
		press = nil
		local camera = held
		held, subject, target, closing, progress = nil, nil, nil, false, 0
		-- Never undo a different controller's field of view. On camera
		-- replacement the only object we may restore is the old one.
		if camera and camera.FieldOfView == last and last ~= original then camera.FieldOfView = original end
		button.Visible = false
	end
	local function stop()
		if stopped then return end
		stopped = true
		for _, connection in connections do connection:Disconnect() end
		table.clear(connections)
		pcall(reset)
		button:Destroy()
	end
	local function update(dt: number, tap: boolean)
		if stopped then return end
		elapsed += dt
		-- Revoke a visible offer on the first frame of movement or danger.
		-- Keep the more expensive sightline check at the existing interval.
		if not held and not button.Visible and not tap and elapsed < INTERVAL then return end
		local camera = world.CurrentCamera
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not focused or not allowed() or not location.Visible or not location.Parent
			or Gui.MenuIsOpen or Input:GetFocusedTextBox() or VR.VREnabled
			or not camera or camera.CameraType ~= Enum.CameraType.Custom
			or camera.FieldOfViewMode ~= Enum.FieldOfViewMode.Vertical
			or (held and (camera ~= held or humanoid ~= subject or camera.FieldOfView ~= last))
			or not humanoid or humanoid.Health <= 0 or humanoid.MoveDirection.Magnitude > 0.01
			or humanoid.SeatPart or humanoid.CameraOffset.Magnitude > 0.001 or camera.CameraSubject ~= humanoid
			or not root or not root:IsA("BasePart") or root.AssemblyLinearVelocity.Magnitude > 1
			or not root:IsDescendantOf(world) then
			elapsed = 0
			reset()
			return
		end
		local base = if held then original else camera.FieldOfView
		local narrow = math.max(50, base - 14)
		if base <= narrow then reset(); elapsed = 0; return end
		if tap or elapsed >= INTERVAL then
			elapsed = 0
			local tower = sightline(world, camera, root, narrow)
			if not tower or (held and tower ~= target) then reset(); return end
			if tap then
				if held then
					closing = not closing
				else
					held, subject, target, original, last = camera, humanoid, tower, base, base
				end
			end
			label()
			button.Visible = true
		end
		if not held then return end
		progress = if Gui.ReducedMotionEnabled then (if closing then 0 else 1)
			else math.clamp(progress + (if closing then -dt else dt) / 0.32, 0, 1)
		local eased = progress * progress * (3 - 2 * progress)
		local value = base + (narrow - base) * eased
		if math.abs(value - last) > 0.00001 then
			camera.FieldOfView = value
			last = camera.FieldOfView
		end
		if closing and progress == 0 then reset(); label(); button.Visible = true end
	end
	local function step(dt: number, tap: boolean)
		local ok, err = pcall(update, dt, tap)
		if not ok then
			stop()
			warn("[World] lens unavailable: " .. tostring(err))
		end
	end
	table.insert(connections, run.Heartbeat:Connect(function(dt) step(dt, false) end))
	-- A release from a previous look must not zoom a replacement camera.
	table.insert(connections, button.InputBegan:Connect(function(input)
		if button.Visible and input.UserInputType == Enum.UserInputType.Touch then
			press = { finger = input, camera = world.CurrentCamera, character = player.Character }
		end
	end))
	table.insert(connections, button.Activated:Connect(function(input)
		if input and input.UserInputType == Enum.UserInputType.Touch then
			local down = press
			if not down or down.finger ~= input then return end
			press = nil
			if down.camera ~= world.CurrentCamera or down.character ~= player.Character then return end
		end
		if button.Visible then step(0, true) end
	end))
	table.insert(connections, player.CharacterRemoving:Connect(reset))
	table.insert(connections, world:GetPropertyChangedSignal("CurrentCamera"):Connect(reset))
	table.insert(connections, Input.WindowFocusReleased:Connect(function() focused = false; reset() end))
	table.insert(connections, Input.WindowFocused:Connect(function() focused = true end))
	table.insert(connections, location.Destroying:Connect(stop))
	return stop
end

return Lens
