--!strict
-- An optional walking composition. Keep Roblox in charge of the camera,
-- collision, aim, locomotion and zoom. Only borrow an unused local offset.
local View = {}
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local VR = game:GetService("VRService")
local Prompts = game:GetService("ProximityPromptService")
local ZERO = Vector3.new(0, 0, 0)

function View.start(player: Player, world: Workspace, run: RunService, location: TextLabel, allowed: () -> boolean)
	if VR.VREnabled then return function() end end
	local button = Instance.new("TextButton")
	button.Name = "ShoulderView"
	button.Visible = false
	button.Size = UDim2.fromOffset(124, 44)
	button.AnchorPoint = Vector2.new(0.5, 1)
	button.Position = UDim2.new(0.5, 0, 0, -4)
	button.Text, button.Font, button.TextSize = "Shoulder view", Enum.Font.GothamBold, 12
	button.BorderSizePixel = 0
	button.BackgroundColor3 = Color3.fromRGB(29, 38, 48)
	button.BackgroundTransparency = 0.17
	button.TextColor3 = Color3.fromRGB(239, 215, 159)
	button.ZIndex = location.ZIndex + 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button
	button.Parent = location

	local connections: { RBXScriptConnection } = {}
	local showing: { [ProximityPrompt]: boolean } = {}
	local held: Humanoid? = nil
	local owner: Camera? = nil
	local last, shift = ZERO, ZERO
	local elapsed, rest, progress = 0, 0, 0
	local focused, stopped = true, false
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local function reset()
		local h = held
		held, owner, progress, rest = nil, nil, 0, 0
		button.Visible = false
		-- A new controller may already have written its own offset.
		if h and last ~= ZERO and h.CameraOffset == last then h.CameraOffset = ZERO end
		last, shift = ZERO, ZERO
		if h then params.FilterDescendantsInstances = {} end
	end
	local function stop()
		if stopped then return end
		stopped = true
		for _, connection in connections do connection:Disconnect() end
		table.clear(connections)
		table.clear(showing)
		pcall(reset)
		button:Destroy()
	end
	local function update(dt: number, tap: boolean)
		if stopped then return end
		if tap and held then reset(); return end
		elapsed += dt
		if not held and not button.Visible and not tap and elapsed < 0.2 then return end
		local delta = elapsed
		elapsed = 0
		local camera, character = world.CurrentCamera, player.Character
		local h = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local lens = location:FindFirstChild("SaltmarshLens")
		-- A streamed-out prompt may disappear before its hidden event.
		for prompt in showing do
			if not prompt.Parent then showing[prompt] = nil end
		end
		if next(showing) or not focused or not allowed() or not location.Visible or not location.Parent
			or Gui.ReducedMotionEnabled or Gui.MenuIsOpen or VR.VREnabled or Input:GetFocusedTextBox()
			or (lens and lens:IsA("GuiObject") and lens.Visible)
			or not camera or camera.CameraType ~= Enum.CameraType.Custom
			or camera.FieldOfViewMode ~= Enum.FieldOfViewMode.Vertical
			or not character or not h or h.Health <= 0 or h.SeatPart or camera.CameraSubject ~= h
			or not root or not root:IsA("BasePart") or not root:IsDescendantOf(world)
			or (held and (owner ~= camera or held ~= h)) or h.CameraOffset ~= last then
			reset()
			return
		end
		local eye, size = camera.CFrame.Position, camera.ViewportSize
		local range = (eye - camera.Focus.Position).Magnitude
		local right = camera.CFrame.RightVector
		local side = Vector3.new(right.X, 0, right.Z)
		if range < 4 or range > 30 or size.X < 300 or size.Y < 300 or side.Magnitude < 0.8
			or math.abs(camera.CFrame.LookVector.Y) > 0.93 then reset(); return end
		if not held then
			if h.MoveDirection.Magnitude > 0.01 or root.AssemblyLinearVelocity.Magnitude > 1 then reset(); return end
			rest += delta
			if rest < 0.6 then return end
			button.Text, button.Visible = "Shoulder view", true
			if not tap then return end
			held, owner = h, camera
			params.FilterDescendantsInstances = { character }
			button.Text = "Center view"
		end

		-- Frame in screen space even as the avatar turns. Limit displacement
		-- to 22% of the half-width on narrow screens. Probe the full endpoint
		-- before easing in, so a gate post cannot be crossed in small steps.
		local width = range * math.tan(math.rad(camera.FieldOfView/2)) * size.X / size.Y
		local goal = side.Unit * math.min(1.35, width * 0.22)
		local move = goal - shift
		local from = root.Position + Vector3.new(0, 1.35, 0)
		local target = eye + move
		local ray = target - from
		-- At a tower corner the diagonal back to the avatar can clear
		-- stone while the shifted focus enters it. Start at the checked
		-- eye so the sweep cannot start embedded at the far end.
		if ray.Magnitude < 1 or ray.Magnitude > 38
			or world:Spherecast(from, 0.4, ray, params)
			or (move.Magnitude > 0.01 and world:Spherecast(eye, 0.4, move, params))
			or world:Spherecast(target, 0.4, camera.Focus.Position - eye, params) then
			reset()
			return
		end
		progress = math.min(1, progress + dt / 0.26)
		shift = goal * (progress * progress * (3 - 2 * progress))
		local offset = root.CFrame:VectorToObjectSpace(shift)
		if offset ~= last then h.CameraOffset = offset; last = h.CameraOffset end
	end
	local function step(dt: number, tap: boolean)
		local ok, err = pcall(update, dt, tap)
		if not ok then stop(); warn("[World] shoulder view unavailable: " .. tostring(err)) end
	end
	table.insert(connections, run.Heartbeat:Connect(function(dt) step(dt, false) end))
	table.insert(connections, button.Activated:Connect(function() if button.Visible then step(0, true) end end))
	-- Native prompt placement follows its world anchor. The shoulder
	-- button can cross it in either phone orientation. Keep both the
	-- opt-in and the return control out of its way, including paired prompts.
	table.insert(connections, Prompts.PromptShown:Connect(function(prompt)
		showing[prompt] = true
		reset()
	end))
	table.insert(connections, Prompts.PromptHidden:Connect(function(prompt)
		showing[prompt] = nil
	end))
	table.insert(connections, player.CharacterRemoving:Connect(reset))
	table.insert(connections, world:GetPropertyChangedSignal("CurrentCamera"):Connect(reset))
	table.insert(connections, Input.WindowFocusReleased:Connect(function() focused = false; reset() end))
	table.insert(connections, Input.WindowFocused:Connect(function() focused = true end))
	table.insert(connections, location.Destroying:Connect(stop))
	return stop
end

return View
