--!strict
-- Three birds riding the same updraft over Rhys's boat. Purely local scenery.
-- Their flight depends only on the public crossing and the shared sun clock.
local Gulls = {}
local v, cf, turn = Vector3.new, CFrame.new, CFrame.Angles
local tau = math.pi * 2
local interval = 1 / 24
local white = Color3.fromRGB(236, 231, 216)
local pearl = Color3.fromRGB(188, 198, 203)
local tips = Color3.fromRGB(45, 53, 68)
local ochre = Color3.fromRGB(226, 152, 52)
local breastAxis = turn(0, math.pi / 2, 0)

local function create(parts: { BasePart }): Model
	local flock = Instance.new("Model")
	flock.Name = "SaltmarshGulls"
	local function add(name: string, size: Vector3, color: Color3, shape: Enum.PartType?)
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color = name, size, color
		if shape then p.Shape = shape end
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false, false
		p.Parent = flock
		table.insert(parts, p)
	end
	for _ = 1, 3 do
		-- A ball would shrink to the shortest side. Run a circular body
		-- from inside the head to the tail root, leaving the bill clear.
		add("Breast", v(1.08, 0.58, 0.58), white, Enum.PartType.Cylinder)
		add("Head", v(0.47, 0.47, 0.47), white, Enum.PartType.Ball)
		add("Bill", v(0.16, 0.12, 0.37), ochre)
		add("Tail", v(0.69, 0.09, 0.75), pearl)
		for _ = 1, 2 do
			add("Wing", v(1.18, 0.12, 0.64), pearl)
			add("Tip", v(1.04, 0.08, 0.38), tips)
		end
	end
	return flock
end

local function pose(frames: { CFrame }, origin: CFrame, t: number, bird: number)
	-- Parameterize a closed orbit with a low fishing pass over the water.
	-- Follow the actual tangent in pitch and yaw. The bank leans inward.
	local a = tau * (t % 16) / 16 - 0.39 * bird
	local u, w = math.cos(a), math.sin(a)
	local rx, rz = 29 + bird * 1.7, 32 - bird
	local at = v(53 + rx * u, 15 + 2 * bird + 6 * u, -10 + rz * w)
	local tangent = v(-rx * w, -6 * w, rz * u)
	local roll = 0.29 + 0.075 * u
	local root = origin * CFrame.lookAt(at, at + tangent) * turn(0, 0, -roll)
	local i = bird * 8
	frames[i + 1] = root * breastAxis
	frames[i + 2] = root * cf(0, 0.145, -0.62)
	frames[i + 3] = root * cf(0, 0.13, -1.01)
	frames[i + 4] = root * cf(0, 0.035, 0.85) * turn(0.11, 0, 0)
	-- Active climbing strokes blend into long glides. The outer feathers
	-- trail the elbow. Both wing pieces always meet at the same joint.
	local effort = math.clamp((-w + 0.28) * 1.15, 0, 1)
	local beat = (t % 16) * tau * 2.25 + bird * 1.8
	local lift = 0.21 + effort * 0.62 * math.sin(beat)
	local lag = -0.40 + effort * 0.30 * math.sin(beat - math.pi / 2)
	for side = -1, 1, 2 do
		local joint = root * cf(side * 0.17, 0.12, -0.04) * turn(0, 0, lift * side)
		local n = if side < 0 then i + 5 else i + 7
		frames[n] = joint * cf(0.59 * side, 0, 0)
		frames[n + 1] = joint * cf(1.18 * side, 0, 0) * turn(0, -0.29 * side, lag * side) * cf(0.52 * side, 0, 0)
	end
end

function Gulls.start(run: RunService, world: Workspace, viewing: () -> boolean)
	local flock: Model? = nil
	local parts: { BasePart } = {}
	local poses: { CFrame } = {}
	local function clear()
		if flock then flock:Destroy(); flock = nil end
		table.clear(parts)
		table.clear(poses)
	end
	local function frame()
		local camera = world.CurrentCamera
		local wild = world:FindFirstChild("Wilderness")
		local road = wild and wild:FindFirstChild("SaltmarshCauseway")
		local bridge = road and road:FindFirstChild("StoneCrossing")
		if not camera or not bridge or not bridge:IsA("BasePart")
			or (camera.CFrame.Position - bridge.CFrame.Position).Magnitude > (if flock then 218 else 190)
			or not viewing() then
			if flock then clear() end
			return
		end
		local model = flock
		if not model or model.Parent ~= wild then
			clear()
			model = create(parts)
			flock = model
		end
		local t = world:GetServerTimeNow()
		for i = 0, 2 do pose(poses, bridge.CFrame, t, i) end
		if not model.Parent then
			for i, part in parts do part.CFrame = poses[i] end
			model.Parent = wild
		else
			world:BulkMoveTo(parts, poses, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then connection:Disconnect(); connection = nil end
		clear()
	end
	connection = run.Heartbeat:Connect(function(dt)
		elapsed += dt
		local rate = if flock then interval else 0.5
		if elapsed < rate then return end
		elapsed %= rate
		local ok, why = pcall(frame)
		if not ok then
			stop()
			warn("[World] Saltmarsh gulls unavailable: " .. tostring(why))
		end
	end)
	return stop
end
return Gulls
