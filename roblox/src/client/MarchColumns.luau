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
	position: Vector3, dx: number, dz: number,
}
local legs: { Leg } = {}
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

local function draw(leg: Leg, now: number)
	local formation = leg.formation or build(leg)
	leg.formation = formation
	local dir = if leg.returning then -1 else 1
	local root = CFrame.lookAt(leg.position, leg.position + Vector3.new(leg.dx * dir, 0, leg.dz * dir))
	leg.root = root
	-- Let a single standard bearer lead, then ranks three abreast.
	for i, body in formation.bodies do
		local rank = math.ceil((i - 1) / 3)
		local file = if i == 1 then 0 else (i - 2) % 3 - 1
		local stride = math.sin(now * 13 + i * 0.45)
		local pose = root * CFrame.new(file * 3.6, math.abs(stride) * 0.12, rank * 3.6)
		for j, part in body.parts do
			local base = pose * body.offsets[j]
			if j >= 5 then
				base *= CFrame.Angles(stride * (if j == 5 then 0.41 else -0.41), 0, 0)
			end
			move(part, base)
		end
	end
	local mast = root * CFrame.new(-1.45, 6, 0)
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
		leg.position, leg.dx, leg.dz = position, dx, dz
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
		position = Vector3.zero, dx = 0, dz = 0,
		march = march, path = path, started = started, ends = ends,
		returning = returning, turn = march.returnFromFraction or 1,
		count = count, color = Color3.fromHex(snapshot.kingdom.color),
		distance = math.huge, root = CFrame.identity, formation = nil,
	}
end

function MarchColumns.update(snapshot: any, serverNow: () -> number)
	local prior: { [string]: Leg } = {}
	for _, leg in legs do prior[leg.march.id] = leg end
	table.clear(legs)
	if snapshot and snapshot.kingdom and snapshot.world and snapshot.world.villages then
		for _, march in (snapshot.marches or {}) do
			local leg = readLeg(march, snapshot, prior[march.id])
			if leg then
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
