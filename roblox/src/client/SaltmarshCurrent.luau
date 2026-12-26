--!strict
-- Light on the water. All three frames come from the public crossing:
-- the tilted river axis, the bridge piers and the hull of Rhys's punt.
local Current = {}
local gui = game:GetService("GuiService")
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local tau, budget = math.pi * 2, 20
local glass = Color3.fromRGB(125, 172, 166)
local pearl = Color3.fromRGB(199, 214, 197)
local blue = Color3.fromRGB(99, 148, 155)

type Run = {
	base: CFrame, dx: number, dz: number, period: number, offset: number,
	opacity: number, curl: boolean,
}

-- The innermost pool lies above the others. Wait for that actual sheet,
-- not the first cylinder replicated from either end of the river.
local function mainPool(road: Instance, bridge: BasePart): Part?
	for _, child in road:GetChildren() do
		if child.Name == "Shallows" and child:IsA("Part") and child.Shape == Enum.PartType.Cylinder
			and (child.CFrame.Position - bridge.CFrame.Position).Magnitude < 0.2
			and child.CFrame.XVector.Y > 0.999 and child.Size.Y >= 181 and child.Size.Z >= 46 then
			return child
		end
	end
	return nil
end

local function build(group: Model, parts: { BasePart }, runs: { Run }, pool: Part, bridge: BasePart, boards: BasePart)
	-- The slender ellipsoids dip just beneath the top of the water:
	-- no floating shadow, coplanar face or second reflective water plane.
	local level = pool.CFrame.Y + pool.Size.X/2 + 0.024
	local function atWater(frame: CFrame): CFrame
		return frame + v(0, level - frame.Y, 0)
	end
	local stream = atWater(pool.CFrame * turn(0, 0, -math.pi/2))
	-- Reconstruct the rest position using SaltmarshRoad's fixed pier.
	-- The client may already have rolled the movable hull when we mount.
	local hull, stone = atWater(boards.CFrame * cf(5,0,14.88)), atWater(bridge.CFrame)
	local function add(name: string, base: CFrame, dx: number, dz: number, seconds: number, offset: number,
		length: number, width: number, color: Color3, opacity: number, curl: boolean)
		assert(#parts < budget, "Saltmarsh current exceeded its visual budget")
		local crest = Instance.new("Part")
		crest.Name = name
		crest.Shape = Enum.PartType.Ball
		crest.Size = v(length, 0.08, width)
		crest.Color, crest.Material = color, Enum.Material.SmoothPlastic
		crest.Anchored = true
		crest.CanCollide = false
		crest.CanTouch = false
		crest.CanQuery = false
		crest.CastShadow = false
		crest.Parent = group
		table.insert(parts, crest)
		table.insert(runs, { base = base, dx = dx, dz = dz, period = seconds, offset = offset, opacity = opacity, curl = curl })
	end
	-- The near hull turns the current. Keep the two thin reflections just
	-- outside the gunwale and bend them back into the stream at the stern.
	add("GunwaleRipple", hull * cf(-6,0,4.3), 12,0.18, 8.6,0.13, 3.3,0.26, pearl,0.57,false)
	add("GunwaleRipple", hull * cf(-7,0,5.3), 15,0.25, 9.1,0.61, 2.1,0.34, glass,0.72,false)
	local function glide(x: number, z: number, span: number, period: number, phase: number, length: number, tone: Color3)
		add("Current", stream * cf(x,0,z), span,0.48, period,phase, length,0.19+length*0.045, tone,0.57,false)
	end
	glide(-65,-7, 23,13.5,0.16,4.9,glass)
	glide(-54, 5, 31,15.6,0.42,5.4,blue)
	glide(-43,-13,19,11.8,0.65,3.5,pearl)
	glide(-36,-2, 20,11.3,0.85,4.3,glass)
	glide(-31,10, 15,10.4,0.32,3.6,pearl)
	glide( 15,-11, 4, 5.1,0.49,1.7,glass)
	glide( 19,-3, 23,12.2,0.74,3.9,pearl)
	glide( 16, 6, 24,14.3,0.29,4.1,glass)
	glide( 24, 1, 24,12.9,0.23,3.2,glass)
	glide( 39, 8, 24,12.1,0.59,5.1,pearl)
	glide( 47,-12,17,14.4,0.84,4.3,glass)
	glide( 48,-2, 20,13.4,0.35,4.8,blue)
	local function eddy(base: CFrame, rx: number, rz: number, seconds: number, offset: number)
		add("Eddy", base, rx,rz, seconds,offset, 1.58,0.33, pearl,0.51,true)
		add("Eddy", base, rx,rz, seconds,offset+0.14, 1.04,0.27, glass,0.68,true)
	end
	eddy(stone * cf(15,0,0), 2.35,2.9, 11.7,0.04)
	eddy(stone * cf(-16,0,-7.8), 2.7,-2.4, 12.8,0.39)
	eddy(hull * cf(11.8,0,1.2), 2.14,1.86, 9.7,0.28)
	group:SetAttribute("VisualPartCount", #parts)
	group:SetAttribute("VisualPartBudget", budget)
end

local function pose(run: Run, time: number): (CFrame, number)
	local u = (time % run.period / run.period + run.offset) % 1
	local s, c = math.sin(u*tau), math.cos(u*tau)
	local x, z, yaw, light
	if run.curl then
		x, z = run.dx * s, run.dz * c
		yaw = math.atan2(run.dz * s, run.dx * c)
		light = 0.68 + 0.32 * s
	else
		x, z = run.dx * u, run.dz * s
		yaw = -math.atan2(run.dz * tau * c, run.dx)
		-- Lose the light before returning upstream, even on a slow frame.
		light = math.sin(math.pi * math.clamp((u-0.065)/0.87, 0, 1))^2
	end
	return run.base * cf(x,0,z) * turn(0,yaw,0), 1 - light * run.opacity
end

function Current.start(run: RunService, world: Workspace, viewing: () -> boolean)
	local group: Model? = nil
	local pool: BasePart?, crossing: BasePart?, hull: BasePart?, pier: BasePart?
	local parts: { BasePart } = {}
	local runs: { Run } = {}
	local poses: { CFrame } = {}
	local quiet = false
	local function clear()
		if group then group:Destroy() end
		group, pool, crossing, hull, pier = nil, nil, nil, nil, nil
		table.clear(parts)
		table.clear(runs)
		table.clear(poses)
	end
	local function frame()
		local camera = world.CurrentCamera
		local wild = world:FindFirstChild("Wilderness")
		local road = wild and wild:FindFirstChild("SaltmarshCauseway")
		local bridge = road and road:FindFirstChild("StoneCrossing")
		local landing = road and road:FindFirstChild("SaltmarshLanding")
		local boat = landing and landing:FindFirstChild("PuntFloor")
		local boards = landing and landing:FindFirstChild("LandingBoards")
		if not camera or not wild or not road or not bridge or not bridge:IsA("BasePart")
			or not boat or not boat:IsA("BasePart") or not boards or not boards:IsA("BasePart") or not viewing()
			or (camera.CFrame.Position - bridge.CFrame.Position).Magnitude > (if group then 155 else 130) then
			if group then clear() end
			return
		end
		if group and (group.Parent ~= wild or crossing ~= bridge or hull ~= boat or pier ~= boards or not pool or pool.Parent ~= road) then
			clear()
		end
		quiet = gui.ReducedMotionEnabled
		if group and quiet then return end
		local model = group
		if not model then
			local water = mainPool(road, bridge)
			if not water then return end
			model = Instance.new("Model")
			model.Name = "SaltmarshCurrent"
			group, pool, crossing, hull, pier = model, water, bridge, boat, boards
			build(model, parts, runs, water, bridge, boards)
		end
		local time = if quiet then 0 else world:GetServerTimeNow()
		for i, channel in runs do
			local frameAt, alpha = pose(channel, time)
			poses[i] = frameAt
			parts[i].Transparency = alpha
		end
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
		local period = if group and not quiet then 1/15 else 0.5
		if elapsed < period then return end
		elapsed %= period
		local ok, reason = pcall(frame)
		if not ok then
			stop()
			warn("[World] Saltmarsh current unavailable: " .. tostring(reason))
		end
	end)
	return stop
end

return Current
