--!strict
-- The war table projects the same private routes, turn points and world
-- timestamps as the formations outside. Camera culling only affects 3D.
local RunService = game:GetService("RunService")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("WorldShared")
local Config = require(shared:WaitForChild("Config"))
local MarchPath = require(shared:WaitForChild("MarchPath"))
local MarchColumns = require(script.Parent:WaitForChild("MarchColumns"))

local MarchMap = {}
local MAX_ROUTES = 6
local OUTBOUND = Color3.fromRGB(255, 245, 219)
local RETURNING = Color3.fromRGB(108, 229, 246)
local CENTER = Vector2.new(0.5, 0.5)

local function trace(holder: Frame, leg: MarchColumns.Leg, scale: Vector2, color: Color3): Frame
	local trail = Instance.new("Frame")
	trail.Name = "MarchTrail"
	trail.BackgroundTransparency = 1
	trail.Size = UDim2.fromScale(1, 1)
	trail.ZIndex = 2
	trail.Parent = holder

	-- A recalled army never reached its destination. Stop the trace at
	-- the actual turn, even when that happened between two waypoints.
	local path = leg.path
	local limit = path.length * (if leg.returning then leg.turn else 1)
	for i = 2, #path.points do
		local remaining = limit - path.distances[i - 1]
		if remaining <= 0 then break end
		local length = path.distances[i] - path.distances[i - 1]
		if length <= 0 then continue end
		local a, b = path.points[i - 1], path.points[i]
		local start = Vector2.new(a.x, a.z) * scale
		local delta = Vector2.new(b.x - a.x, b.z - a.z) * scale * math.min(1, remaining / length)
		if delta.Magnitude < 1 then continue end
		local mid = start + delta / 2
		local line = Instance.new("Frame")
		line.AnchorPoint = CENTER
		line.Position = UDim2.fromOffset(mid.X, mid.Y)
		line.Size = UDim2.fromOffset(delta.Magnitude + 1, 2)
		line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
		line.BorderSizePixel = 0
		line.BackgroundColor3 = color
		line.BackgroundTransparency = 0.42
		line.ZIndex = 2
		line.Parent = trail
	end
	return trail
end

function MarchMap.draw(holder: Frame, snapshot: any, serverNow: () -> number)
	if not (snapshot and snapshot.kingdom and snapshot.world) then return end
	local scale = Vector2.new(
		holder.Size.X.Offset / ((snapshot.world.width or 50) * Config.TILE_STUDS),
		holder.Size.Y.Offset / ((snapshot.world.height or 50) * Config.TILE_STUDS)
	)
	local now = serverNow()
	-- Take a private, deadline-ordered view once per map build. Camera
	-- culling only affects formations. A new snapshot rebuilds the panel.
	local ordered: { MarchColumns.Leg } = {}
	for _, leg in MarchColumns.activeLegs() do
		if leg.march.kingdomId == snapshot.kingdom.id and now >= leg.started and now < leg.ends then
			table.insert(ordered, leg)
		end
	end
	if #ordered == 0 then return end
	table.sort(ordered, function(a, b)
		return a.ends < b.ends or (a.ends == b.ends and a.march.id < b.march.id)
	end)

	local routes: { { leg: MarchColumns.Leg, marker: TextLabel, trail: Frame } } = {}
	local nextLeg = 1
	local function addRoute(leg: MarchColumns.Leg)
		local color = if leg.returning then RETURNING else OUTBOUND
		local marker = Instance.new("TextLabel")
		marker.Name = "MarchArrow"
		marker.BackgroundTransparency = 1
		marker.AnchorPoint = CENTER
		marker.Size = UDim2.fromOffset(24, 24)
		marker.Font = Enum.Font.GothamBlack
		marker.Text = if leg.returning then "»" else "›"
		marker.TextSize = 22
		marker.TextColor3 = color
		marker.TextStrokeTransparency = 0
		marker.ZIndex = 4
		marker.Parent = holder
		table.insert(routes, { leg = leg, marker = marker, trail = trace(holder, leg, scale, color) })
	end

	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then connection:Disconnect() end
		connection = nil
	end
	local function update(at: number)
		-- Retire first so the marker and trail budgets never overlap.
		for i = #routes, 1, -1 do
			local route = routes[i]
			if at >= route.leg.ends or at < route.leg.started then
				route.marker:Destroy()
				route.trail:Destroy()
				table.remove(routes, i)
			end
		end
		-- Skip old deadlines after a long pause without building their trails.
		while #routes < MAX_ROUTES and nextLeg <= #ordered do
			local leg = ordered[nextLeg]
			nextLeg += 1
			if leg.started <= at and at < leg.ends then addRoute(leg) end
		end
		for _, route in routes do
			local leg = route.leg
			local t = MarchPath.fraction(at, leg.started, leg.ends, leg.returning, leg.turn)
			if not t then continue end
			local x, _, z, dx, dz = MarchPath.sample(leg.path, t)
			route.marker.Position = UDim2.fromOffset(x * scale.X, z * scale.Y)
			route.marker.Rotation = math.deg(math.atan2(dz * scale.Y, dx * scale.X)) + (if leg.returning then 180 else 0)
		end
		if #routes == 0 then stop() end
	end
	update(now)
	local elapsed = 0
	connection = RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.1 then return end
		elapsed = 0
		update(serverNow())
	end)
	holder.Destroying:Connect(stop)
end

return MarchMap
