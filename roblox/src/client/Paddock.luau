--!strict
-- The herd on the grass (slice 3). CLIENT-DRAWN, like the battle scene:
-- the owner's client renders its own paddock from its own snapshot, so
-- nothing replicates, foreign settlements stay fog shells by construction,
-- and a phone pays only for the horses its player actually owns.
--
-- Every part placed here comes from shared PaddockSpec - the same data
-- Lune audits - and the whole herd moves in ONE BulkMoveTo per frame, the
-- discipline the spike proved. No Humanoids, no physics, no TweenService
-- objects. Grazing and short steps are local stage business only.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local worldShared = ReplicatedStorage:WaitForChild("WorldShared")
local Config = require(worldShared:WaitForChild("Config"))
local PaddockSpec = require(worldShared:WaitForChild("PaddockSpec"))
local SoldierBuild = require(worldShared:WaitForChild("SoldierBuild"))

local Paddock = {}

local makePart = SoldierBuild.makePart

local MATERIALS: { [string]: Enum.Material } = {
	Fabric = Enum.Material.Fabric,
	SmoothPlastic = Enum.Material.SmoothPlastic,
}
local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}

-- The stable lot, exactly as SettlementBuilder places it. If the lot ever
-- moves there, the herd grazes on the road - which a 30-second Studio look
-- catches, and which is still better than a second copy of the layout
-- maths deciding where "the stable" is on its own.
local STABLE_AT = Vector3.new(115, 0, -60)
local STABLE_YAW = math.rad(-90)
local SLEEP_DISTANCE = 120
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local parts: { BasePart } = {}
local frames: { CFrame } = {}
local centers: { CFrame } = {}
local stopGallery: (() -> ())? = nil

type Piece = { slot: number, rest: CFrame, size: Vector3 }
type Horse = {
	pieces: { [string]: Piece },
	base: CFrame, stops: { number }, clock: number, interval: number,
	shoulder: Vector3, poll: Vector3, dock: CFrame,
}

local state: {
	folder: Folder?,
	villageId: string?,
	kingdomId: string?,
	worldId: string?,
	count: number,
	stableCFrame: CFrame,
	horses: { Horse },
	connection: RBXScriptConnection?,
} = { folder = nil, villageId = nil, count = 0, stableCFrame = CFrame.identity, horses = {}, connection = nil }

local function clearHerd()
	if state.connection then
		state.connection:Disconnect()
		state.connection = nil
	end
	if stopGallery then
		local stop = stopGallery
		stopGallery = nil
		pcall(stop)
	end
	table.clear(centers)
	if state.folder then
		state.folder:Destroy()
		state.folder = nil
	end
	table.clear(parts)
	table.clear(frames)
	table.clear(state.horses)
	state.count = 0
	state.villageId, state.kingdomId, state.worldId = nil, nil, nil
	state.stableCFrame = CFrame.identity
end

local function ease(t: number): number
	t = math.clamp(t, 0, 1)
	return t*t*(3 - 2*t)
end

-- A forefoot follows the hindfoot on its side. The hoof stays planted
-- while the body moves past it. Keep the lowest edge of a pitched hoof
-- on the grass, with the top still inside the barrel.
local function step(piece: Piece, root: CFrame, distance: number, progress: number, t: number)
	local u = math.clamp(t/0.34, 0, 1)
	local shift = distance * (ease(u) - progress)
	local lift = 0.23 * math.sin(math.pi*u)^2
	local length = piece.size.Y
	local y = 0.5 * (math.sqrt(length^2 - shift^2) + piece.size.Z * math.abs(shift)/length)
	frames[piece.slot] = root * cf(piece.rest.X, y + lift, piece.rest.Z + shift/2)
		* turn(-math.asin(shift/length), 0, 0)
end

local function draw(horse: Horse, index: number)
	local t = horse.clock
	local duration = horse.interval
	local stop = math.floor(t / duration) + 1
	local here = horse.stops[stop]
	local distance = horse.stops[stop % #horse.stops + 1] - here
	local localTime = t % duration
	local rest = duration - 1.28
	local walk = math.max(0, (localTime - rest) / 1.28)
	local progress = ease(walk)
	-- A horse taking half a step back keeps looking out at the paddock.
	local root = horse.base * cf(0, 0, here + distance * progress)
	local p = horse.pieces
	step(p.LeftHindLeg, root, distance, progress, walk)
	step(p.LeftForeLeg, root, distance, progress, walk - 0.22)
	step(p.RightHindLeg, root, distance, progress, walk - 0.44)
	step(p.RightForeLeg, root, distance, progress, walk - 0.66)

	local phase = 2 * math.pi * t / (duration * #horse.stops)
	local graze = ease(math.min(localTime,rest - localTime) / 1.34)
	local bob = 0.028 * math.sin(phase*4 + index) - 0.048 * math.sin(walk * math.pi * 2)^2
	local body = root * cf(0, bob, 0)
	frames[p.Barrel.slot] = body * p.Barrel.rest
	local flick = 0.18 * math.sin(phase*5 + index) + 0.08 * math.sin(phase*13 + index)
	frames[p.Tail.slot] = body * horse.dock * turn(0,0,flick) * cf(0, -p.Tail.size.Y/2, 0)

	-- Pivot the neck and mane from the shoulder. Flex independently at
	-- the poll so the muzzle reaches the sward instead of facing backward.
	local bend = graze * (1.88 + 0.02 * math.sin(phase*16 + index))
	local nod = graze * 0.66 + 0.04 * math.sin(walk * math.pi * 4)
	local glance = 0.095 * math.sin(phase*3 + index*1.7)
	local neck = body * cf(horse.shoulder) * turn(0,glance,0) * turn(bend,0,0) * cf(-horse.shoulder)
	local head = neck * cf(horse.poll) * turn(nod - bend, 0, 0) * cf(-horse.poll)
	frames[p.Neck.slot], frames[p.Mane.slot] = neck * p.Neck.rest, neck * p.Mane.rest
	frames[p.Head.slot], frames[p.Muzzle.slot] = head * p.Head.rest, head * p.Muzzle.rest
end

local function tick(dt: number)
	if state.folder and state.folder.Parent ~= workspace then clearHerd(); return end
	if not state.folder or #parts == 0 or GuiService.ReducedMotionEnabled == true then return end
	local camera = workspace.CurrentCamera
	if camera and (camera.CFrame.Position - state.stableCFrame.Position).Magnitude > SLEEP_DISTANCE then return end
	for index, horse in state.horses do
		-- One periodic clock preserves fractions across long or dropped frames.
		horse.clock = (horse.clock + dt) % (horse.interval * #horse.stops)
		draw(horse, index)
	end
	-- Every canonical pose has just been rebuilt. Apply a mesh's bounds
	-- center once, in the moving joint's own frame.
	for slot, center in centers do frames[slot] = frames[slot] * center end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

local function buildHerd(stable: CFrame, village: any, worldId: string?, count: number, clocks: { number }?)
	clearHerd()
	if count <= 0 then
		return
	end
	state.stableCFrame = stable
	state.villageId, state.kingdomId, state.worldId = village.id, village.kingdomId, worldId
	state.count = count

	local folder = Instance.new("Folder")
	folder.Name = "PaddockHerd"
	folder:SetAttribute("VisualPartBudget", PaddockSpec.BUDGET)
	local placed = 0
	for index = 1, count do
		local waypoints = PaddockSpec.waypoints(index)
		local first, last = waypoints[1], waypoints[2]
		local axis = v(last.x - first.x, 0, last.z - first.z).Unit
		local stops = {}
		for _, point in waypoints do
			table.insert(stops, axis:Dot(v(point.x - first.x, 0, point.z - first.z)))
		end
		local base = stable * cf(first.x, 0, first.z) * turn(0, math.atan2(axis.X, axis.Z), 0)
		local pieces: { [string]: Piece } = {}
		for _, spec in PaddockSpec.horseSpecs(index) do
			placed += 1
			assert(placed <= PaddockSpec.BUDGET, "the paddock exceeded its visual part budget")
			local part = makePart(
				Vector3.new(spec.sx, spec.sy, spec.sz),
				Color3.fromRGB(spec.r, spec.g, spec.b),
				folder,
				MATERIALS[spec.material] or Enum.Material.SmoothPlastic,
				SHAPES[spec.shape] or Enum.PartType.Block
			)
			part.Name = spec.name
			local offset = CFrame.new(spec.ox, spec.oy, spec.oz) * CFrame.Angles(spec.rx, spec.ry, spec.rz)
			parts[placed] = part
			pieces[spec.name] = { slot = placed, rest = offset, size = part.Size }
		end
		local neck, tail = pieces.Neck, pieces.Tail
		local horse: Horse = {
			base = base, pieces = pieces, stops = stops,
			interval = 5.38 + (index % 3) * 0.47, clock = (clocks and clocks[index]) or (index-1) * 1.83,
			shoulder = neck.rest:PointToWorldSpace(v(0, -neck.size.Y/2, 0)),
			poll = neck.rest:PointToWorldSpace(v(0, neck.size.Y/2, 0)),
			dock = tail.rest * cf(0, tail.size.Y/2, 0),
		}
		draw(horse, index)
		table.insert(state.horses, horse)
	end
	for i, part in parts do part.CFrame = frames[i] end
	folder:SetAttribute("VisualPartCount", placed)
	folder.Parent = workspace
	state.folder = folder
	state.connection = RunService.Heartbeat:Connect(tick)
	-- Never wait for local art in the private state listener. Ownership can
	-- change while require yields. Only the same live folder may install it.
	if RunService.IsStudio and RunService:IsStudio() then
		task.defer(function()
			local ok, err = pcall(function()
				local module = script.Parent:FindFirstChild("PaddockGallery")
				if not module or state.folder ~= folder then return end
				local gallery = require(module)
				if state.folder ~= folder or folder.Parent ~= workspace then return end
				stopGallery = gallery.start(folder, parts, frames, centers)
			end)
			if not ok then warn("[World] retaining simple paddock: " .. tostring(err)) end
		end)
	end
end

-- Called on every applied snapshot. Rebuilds only when the DISPLAYED count
-- or the capital's identity or location changes. An identical refresh
-- leaves grazing horses undisturbed.
function Paddock.update(snapshot: any)
	local myKingdomId = snapshot and snapshot.kingdom and snapshot.kingdom.id
	if type(myKingdomId) ~= "string" or myKingdomId == "" then
		clearHerd()
		return
	end
	local mine: any = nil
	for _, village in ((snapshot.world and snapshot.world.villages) or {}) do
		if village.kingdomId == myKingdomId and village.isCapital then
			mine = village
			break
		end
	end
	local x, y = mine and tonumber(mine.x), mine and tonumber(mine.y)
	if not mine or type(mine.id) ~= "string" or mine.id == "" or not x or not y
		or not (math.abs(x) < math.huge and math.abs(y) < math.huge) then
		clearHerd()
		return
	end
	local count = PaddockSpec.displayCount(tonumber(mine.horses))
	local origin = CFrame.new(x * Config.TILE_STUDS, 0, y * Config.TILE_STUDS)
	local stable = origin * CFrame.new(STABLE_AT) * CFrame.Angles(0, STABLE_YAW, 0)
	local clocks: { number }? = nil
	if state.folder and state.folder.Parent == workspace and mine.id == state.villageId and myKingdomId == state.kingdomId
		and snapshot.world.id == state.worldId and stable == state.stableCFrame then
		if count == state.count then return end
		-- Only the last stalls change. Carry the other horses' step and
		-- grazing phases through the rebuild, never old parts or mesh offsets.
		clocks = {}
		for i = 1, math.min(count, state.count) do clocks[i] = state.horses[i].clock end
	end
	buildHerd(stable, mine, snapshot.world.id, count, clocks)
end

return Paddock
