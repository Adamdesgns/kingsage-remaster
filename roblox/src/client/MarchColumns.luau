--!strict
-- Only the owner's client stages its columns. These are a view of the march
-- record; sighting, arrival, recall and actual strength remain server rules.
local RunService = game:GetService("RunService")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("WorldShared")
local Config = require(shared:WaitForChild("Config"))
local MarchPath = require(shared:WaitForChild("MarchPath"))
local SoldierBuild = require(shared:WaitForChild("SoldierBuild"))
local BattleConfig = require(shared:WaitForChild("BattleConfig"))
local TimeUtil = require(shared:WaitForChild("TimeUtil"))

local MarchColumns = {}
type Formation = { folder: Folder, bodies: { SoldierBuild.Body }, pole: BasePart, flag: BasePart, trim: BasePart }
export type Leg = {
	march: any, path: MarchPath.Path, started: number, ends: number, turn: number, returning: boolean,
	count: number, color: Color3, distance: number, root: CFrame, formation: Formation?,
	minX: number, maxX: number, minZ: number, maxZ: number,
	position: Vector3, dx: number, dz: number, along: number,
}
local legs: { Leg } = {}
local ownerId: string?, realmId: string?, rulerId: string?, livery: string?
-- Reuse these short lists. Camera selection never reorders the map's legs.
local shown: { Leg } = {}
local nearest: { Leg } = {}
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local connection: RBXScriptConnection? = nil

local function build(leg: Leg): Formation
	local folder = Instance.new("Folder")
	folder.Name = "MarchColumn"
	local bodies = {}
	local size = math.min(leg.count, MarchPath.MAX_BODIES)
	local total = 0
	-- Sample the real class mix even for armies larger than the body cap.
	for _, squad in BattleConfig.SQUADS do
		for _, troop in squad.troops do
			total += leg.march.army[troop] or 0
		end
		while #bodies < size and (#bodies + 0.5) * leg.count <= total * size do
			table.insert(bodies, SoldierBuild.build(leg.color, squad.id, folder))
		end
	end
	local pole = SoldierBuild.makePart(Vector3.new(0.18, 10, 0.18), Color3.fromRGB(105, 77, 48), folder, Enum.Material.Wood)
	local flag = SoldierBuild.makePart(Vector3.new(0.1, 2.6, 4), leg.color, folder, Enum.Material.Fabric)
	local trim = SoldierBuild.makePart(Vector3.new(0.13, 0.32, 4), Color3.fromRGB(239, 191, 93), folder, Enum.Material.Fabric)
	folder.Parent = workspace
	return { folder = folder, bodies = bodies, pole = pole, flag = flag, trim = trim }
end

local function clear(leg: Leg)
	if leg.formation then
		leg.formation.folder:Destroy()
		leg.formation = nil
	end
end

local function move(part: BasePart, pose: CFrame)
	parts[#parts + 1] = part
	frames[#frames + 1] = pose
end

-- One rigid part from hip to sole. Keep the low edge on the ground
-- through heel-to-toe roll, with the upper end directly under the hip.
local function hose(body: SoldierBuild.Body, index: number, pose: CFrame, reach: number, lift: number)
	local part = body.parts[index]
	local length = part.Size.Y
	local sine = reach / length
	local height = math.sqrt(length * length - reach * reach)
	local y = lift + height * 0.5 + part.Size.Z * 0.5 * math.abs(sine)
	move(part, pose * CFrame.new(body.offsets[index].X, y, -reach * 0.5) * CFrame.Angles(math.asin(sine), 0, 0))
end

-- Wheel the standard smoothly into a corner. Only the two displayed
-- columns need this adjustment. The leader still follows the exact map
-- sample, and reversal at recall uses the same heading in reverse.
local function heading(leg: Leg): (number, number)
	local points, distance = leg.path.points, leg.path.distances
	for i = 2, #points - 1 do
		local offset = leg.along - distance[i]
		if offset > 16 then continue end
		if offset < -16 then break end
		local half = math.min(16, (distance[i] - distance[i-1])/2, (distance[i+1] - distance[i])/2)
		if half < 0.001 or math.abs(offset) >= half then continue end
		local a, b, c = points[i-1], points[i], points[i+1]
		local from = math.atan2(b.x-a.x, b.z-a.z)
		local delta = math.atan2(c.x-b.x, c.z-b.z) - from
		local u = 0.5 + offset / (2*half)
		local angle = from + math.atan2(math.sin(delta), math.cos(delta)) * u*u*(3 - 2*u)
		return math.sin(angle), math.cos(angle)
	end
	return leg.dx, leg.dz
end

local function draw(leg: Leg, now: number)
	local formation = leg.formation or build(leg)
	leg.formation = formation
	local dir = if leg.returning then -1 else 1
	local dx, dz = heading(leg)
	local root = CFrame.lookAt(leg.position, leg.position + Vector3.new(dx * dir, 0, dz * dir))
	leg.root = root
	-- At walking pace the planted sole cancels travel on the road. Fast
	-- orders compress miles into seconds. Cap cadence, never the route.
	local length = leg.path.length * (if leg.returning then math.clamp(leg.turn, 0, 1) else 1)
	local speed = math.min(length / (leg.ends - leg.started), 6.1)
	local span = 1.22 + speed * 0.086
	local steps = (now - leg.started) * speed / span
	local mast = root
	-- Let a single standard bearer lead, then ranks three abreast.
	for i, body in formation.bodies do
		local rank = math.ceil((i - 1) / 3)
		local file = if i == 1 then 0 else (i - 2) % 3 - 1
		local pose = root * CFrame.new(file * 3.6, 0, rank * 3.6)
		local phase = steps + file * 0.055 + rank * 0.08
		local support = math.round(phase)
		local u = phase - support + 0.5
		local planted = (0.5 - u) * span
		local swing = planted + (2 * u * u * (3 - 2 * u) - 1) * span
		local lift = 0.175 * math.sin(math.pi * u)^2
		local onLeft = support % 2 == 0
		local left = if onLeft then planted else swing
		local right = if onLeft then swing else planted
		local drive = (left - right) * 0.5
		local drop = -0.03 - 0.18 * drive^2
		local offsets, pieces = body.offsets, body.parts
		local upper = pose * CFrame.new(0, drop, 0) * CFrame.Angles(0, 0.09 * drive, 0)
		move(pieces[1], upper * offsets[1] * CFrame.Angles(-0.055, 0, 0))
		move(pieces[2], upper * CFrame.new(0, 0, -0.075) * offsets[2])
		-- The leading arm pivots at the shoulder, opposite its own foot.
		-- Keep the bearer's hand on the staff and carry the weapon upright.
		local shoulder = pieces[3].Size.Y * 0.42
		local arm = upper * offsets[3] * CFrame.new(0, shoulder, 0)
			* CFrame.Angles(if i == 1 then 0.24 else -0.29 * drive, 0, 0) * CFrame.new(0, -shoulder, 0)
		if i == 1 then
			local grip = arm * CFrame.new(-pieces[3].Size.X * 0.5, -shoulder, 0)
			mast = root + (grip.Position - root.Position) + Vector3.new(0, 3.65, 0)
		end
		move(pieces[3], arm)
		move(pieces[4], upper * CFrame.new(0, 0, -0.16 * drive) * offsets[4])
		hose(body, 5, pose, left, if onLeft then 0 else lift)
		hose(body, 6, pose, right, if onLeft then lift else 0)
	end
	local cloth = mast * CFrame.Angles(0, 0.17 * math.sin(now * 7), 0) * CFrame.new(0, 3.5, 2)
	move(formation.pole, mast)
	move(formation.flag, cloth)
	move(formation.trim, cloth * CFrame.new(0, -0.82, 0))
end

local function nearer(a: Leg, b: Leg): boolean
	return a.distance < b.distance or (a.distance == b.distance and a.march.id < b.march.id)
end

local function stop()
	if connection then connection:Disconnect() end
	connection = nil
	table.clear(shown)
	table.clear(nearest)
	table.clear(parts)
	table.clear(frames)
end

local function tick(now: number)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	local pending = false
	table.clear(nearest)
	for _, leg in legs do
		if now >= leg.ends then continue end
		pending = true
		if not eye or eye.X < leg.minX or eye.X > leg.maxX or eye.Z < leg.minZ or eye.Z > leg.maxZ then continue end
		local t = MarchPath.fraction(now, leg.started, leg.ends, leg.returning, leg.turn)
		if not t then continue end
		local x, y, z, dx, dz = MarchPath.sample(leg.path, t)
		local position = Vector3.new(x, y, z)
		leg.distance = (eye - position).Magnitude
		if leg.distance > MarchPath.VISIBLE_RANGE then continue end

		-- Only the closest MAX_COLUMNS need a pose. Compare with the
		-- worst candidate first, retaining the old distance / ID ordering.
		local slot = #nearest + 1
		while slot > 1 and nearer(leg, nearest[slot - 1]) do slot -= 1 end
		if slot > MarchPath.MAX_COLUMNS then continue end
		if #nearest == MarchPath.MAX_COLUMNS then table.remove(nearest) end
		table.insert(nearest, slot, leg)
		leg.position, leg.dx, leg.dz, leg.along = position, dx, dz, t * leg.path.length
	end

	-- Retire displaced formations before spending their part budget.
	for _, leg in shown do
		if not table.find(nearest, leg) then clear(leg) end
	end
	shown, nearest = nearest, shown
	table.clear(parts)
	table.clear(frames)
	for _, leg in shown do draw(leg, now) end
	if #parts > 0 then workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged) end
	if not pending then stop() end
end

local function sameArmy(a: any, b: any): boolean
	if not a or not b then return false end
	for _, squad in BattleConfig.SQUADS do
		for _, troop in squad.troops do
			if (a[troop] or 0) ~= (b[troop] or 0) then return false end
		end
	end
	return true
end

local function readLeg(march: any, snapshot: any, prior: Leg?): Leg?
	if type(march.id) ~= "string" or march.kingdomId ~= snapshot.kingdom.id then return nil end
	if march.route ~= "road" and march.route ~= "woods" then return nil end
	local returning = march.status == "returning"
	if march.kind ~= "attack" and not (returning and march.kind == "return") then return nil end
	if not returning and march.status ~= "outbound" then return nil end
	if returning and march.kind == "attack" and march.returnFromFraction == nil then return nil end
	-- The march keeps its ID and status if its old home fell and it
	-- must move to another holding. A recall can still reuse the path.
	local previous = if prior then prior.march else nil
	local samePath = previous and previous.fromVillageId == march.fromVillageId
		and previous.targetVillageId == march.targetVillageId and previous.route == march.route
	if prior and samePath and previous.status == march.status and previous.kind == march.kind
		and previous.departedAt == march.departedAt and previous.arrivesAt == march.arrivesAt
		and previous.returnFromFraction == march.returnFromFraction
		and sameArmy(previous.army, march.army) then
		return prior
	end
	local started, ends = TimeUtil.isoToEpoch(march.departedAt), TimeUtil.isoToEpoch(march.arrivesAt)
	if not started or not ends or ends <= started then return nil end
	local count = 0
	for _, amount in (march.army or {}) do count += amount end
	if count <= 0 then return nil end
	local path = if prior and samePath then prior.path else MarchPath.build(snapshot.world.villages, march, Config)
	if not path then return nil end
	-- Every sample lies between waypoints. Include the entire detour,
	-- plus a small rounding margin for Roblox Vector3 coordinates.
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, point in path.points do
		minX, maxX = math.min(minX, point.x), math.max(maxX, point.x)
		minZ, maxZ = math.min(minZ, point.z), math.max(maxZ, point.z)
	end
	local reach = MarchPath.VISIBLE_RANGE + 1
	return {
		minX = minX - reach, maxX = maxX + reach, minZ = minZ - reach, maxZ = maxZ + reach,
		position = Vector3.zero, dx = 0, dz = 0, along = 0,
		march = march, path = path, started = started, ends = ends,
		returning = returning, turn = march.returnFromFraction or 1,
		count = count, color = Color3.fromHex(snapshot.kingdom.color),
		distance = math.huge, root = CFrame.identity, formation = nil,
	}
end

function MarchColumns.update(snapshot: any, serverNow: () -> number)
	-- March IDs are local to a realm. A new owner or restored world may
	-- have the same route names, timestamps and army but different geometry.
	local playerId = snapshot and snapshot.player and snapshot.player.id
	local worldId = snapshot and snapshot.world and snapshot.world.id
	local kingdom = snapshot and snapshot.kingdom
	local id = kingdom and kingdom.id
	local color = kingdom and kingdom.color
	if ownerId ~= playerId or realmId ~= worldId or rulerId ~= id or livery ~= color then
		for _, leg in legs do clear(leg) end
		table.clear(legs)
		stop()
		ownerId, realmId, rulerId, livery = playerId, worldId, id, color
	end
	local prior: { [string]: Leg } = {}
	for _, leg in legs do prior[leg.march.id] = leg end
	table.clear(legs)
	if type(id) == "string" and type(color) == "string" and snapshot.world and snapshot.world.villages then
		local accepted: { [string]: boolean } = {}
		for _, march in (snapshot.marches or {}) do
			if type(march) ~= "table" or type(march.id) ~= "string" or accepted[march.id] then continue end
			local leg = readLeg(march, snapshot, prior[march.id])
			if leg then
				accepted[march.id] = true
				table.insert(legs, leg)
				if leg == prior[march.id] then prior[march.id] = nil end
			end
		end
	end
	for _, leg in prior do clear(leg) end
	if #legs == 0 then
		stop()
	elseif not connection then
		connection = RunService.Heartbeat:Connect(function() tick(serverNow()) end)
		tick(serverNow())
	end
end

-- All private legs remain available to the war table, including culled
-- formations. This array is rebuilt in place when a snapshot arrives.
function MarchColumns.activeLegs(): { Leg }
	return legs
end

return MarchColumns
