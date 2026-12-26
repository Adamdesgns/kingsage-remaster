--!strict
-- An optional walking composition. Keep Roblox in charge of the camera,
-- collision, aim, locomotion and zoom. Only borrow an unused local offset.
local View = {}
local Input = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local VR = game:GetService("VRService")
local Prompts = game:GetService("ProximityPromptService")
local ZERO = Vector3.new(0, 0, 0)
local State = Enum.HumanoidStateType
local SOFT_FALL_SPEED = 18
local function smooth(t: number): number
	return t*t*(3 - 2*t)
end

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
	local press: { finger: InputObject, camera: Camera?, character: Model? }? = nil
	local held: Humanoid? = nil
	local owner: Camera? = nil
	local last, shift = ZERO, ZERO
	local elapsed, rest, progress = 0, 0, 0
	local previousSide, lead = ZERO, 0
	local air, descent, landing, weight = 0, 0, 0, 0
	local focused, stopped = true, false
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local function reset()
		press = nil
		local h = held
		held, owner, progress, rest = nil, nil, 0, 0
		button.Visible = false
		-- A new controller may already have written its own offset.
		if h and last ~= ZERO and h.CameraOffset == last then h.CameraOffset = ZERO end
		last, shift = ZERO, ZERO
		previousSide, lead = ZERO, 0
		air, descent, landing, weight = 0, 0, 0, 0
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
	-- Right shoulder already gives the rightward traveller extra room.
	-- Give some of it back on the left, only while feet and input agree.
	-- Never steer into a pan, or coast into the old direction on reversal.
	local function framing(h: Humanoid, root: BasePart, axis: Vector3, halfHeight: number, dt: number): (number, number)
		local state, velocity = h:GetState(), root.AssemblyLinearVelocity
		local ground = state == State.Running or state == State.Landed
		local sweep = (axis - previousSide).Magnitude / math.max(dt, 0.001)
		previousSide = axis
		local want = 0
		-- Carry an existing stride across a low lip. A short Freefall
		-- between steps must not whip the view right and back. Still
		-- yield to a turn or stop, and never add lead in the air.
		local stepping = state == State.Freefall and air + dt <= 0.1
			and velocity.Y <= 0 and velocity.Y > -SOFT_FALL_SPEED and descent < SOFT_FALL_SPEED
		if (ground or stepping) and sweep < 1.5 then
			local intent = math.clamp(-h.MoveDirection:Dot(axis), 0, 1)
			local pace = math.clamp((-velocity:Dot(axis) - 2)/12, 0, 1)
			want = math.min(intent, pace) * math.clamp(1.5 - sweep, 0, 1)
			if stepping then want = math.min(lead, want) end
		end
		local rate = if want < lead then 20 else 10
		lead += (want - lead) * (1 - math.exp(-rate * math.min(dt, 0.05)))
		if math.abs(want - lead) < 0.001 then lead = want end

		-- Only a sustained airborne descent can compress the frame. One
		-- short ease down and back, no step cycle, rebound or delayed hitch.
		if dt > 0.16 then
			air, descent, weight = 0, 0, 0
		elseif state == State.Jumping or state == State.Freefall then
			air, descent, weight = air + dt, math.max(descent, -velocity.Y), 0
		elseif ground then
			if air >= 0.15 then
				landing, weight = 0, math.clamp((descent - SOFT_FALL_SPEED)/24, 0, 1)
			end
			air, descent = 0, 0
		else
			air, descent, weight = 0, 0, 0
		end
		local dip = 0
		if weight > 0 then
			landing = math.min(0.26, landing + dt)
			local t = if landing < 0.075 then landing/0.075 else (0.26 - landing)/0.185
			dip = math.min(0.09, halfHeight * 0.014) * weight * smooth(t)
			if landing == 0.26 then weight = 0 end
		end
		return 1 - 0.55 * lead, dip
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
			or character:FindFirstChildOfClass("Tool")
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
		local halfHeight = range * math.tan(math.rad(camera.FieldOfView/2))
		local width = halfHeight * size.X / size.Y
		local scale, dip = framing(h, root, side.Unit, halfHeight, dt)
		local goal = side.Unit * (math.min(1.35, width * 0.22) * scale) - Vector3.new(0, dip, 0)
		local from = root.Position + Vector3.new(0, 1.35, 0)
		-- CameraOffset is local. A turn can carry the last setting to
		-- the other side before this tick, or the native camera may still
		-- be showing the previous frame. Probe from the nearer pose.
		local carried = root.CFrame:VectorToWorldSpace(last)
		local seen = camera.Focus.Position - from
		local applied = if (seen - carried).Magnitude < (seen - shift).Magnitude then carried else shift
		local move = goal - applied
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
		shift = goal * smooth(progress)
		local offset = root.CFrame:VectorToObjectSpace(shift)
		if offset ~= last then h.CameraOffset = offset; last = h.CameraOffset end
	end
	local function step(dt: number, tap: boolean)
		local ok, err = pcall(update, dt, tap)
		if not ok then stop(); warn("[World] shoulder view unavailable: " .. tostring(err)) end
	end
	table.insert(connections, run.Heartbeat:Connect(function(dt) step(dt, false) end))
	-- The same button can reappear before a held finger is lifted. A
	-- release belongs to this offer, including its camera and character.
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
