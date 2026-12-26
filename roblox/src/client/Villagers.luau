--!strict
-- The square, breathing (slice 4). CLIENT-DRAWN like Paddock and the
-- battle scene: the owner's client walks its own villagers from its own
-- snapshot, so nothing replicates and foreign settlements stay fog shells
-- by construction. One BulkMoveTo per frame moves everyone; the routes,
-- the costumes and the mourning rule all live in shared VillagerSpec,
-- where Lune audits them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")

local worldShared = ReplicatedStorage:WaitForChild("WorldShared")
local Config = require(worldShared:WaitForChild("Config"))
local SoldierBuild = require(worldShared:WaitForChild("SoldierBuild"))
local VillagerSpec = require(worldShared:WaitForChild("VillagerSpec"))

local Villagers = {}

local makePart = SoldierBuild.makePart

local MATERIALS: { [string]: Enum.Material } = {
	Fabric = Enum.Material.Fabric,
	WoodPlanks = Enum.Material.WoodPlanks,
	SmoothPlastic = Enum.Material.SmoothPlastic,
}
local SHAPES: { [string]: Enum.PartType } = {
	Block = Enum.PartType.Block,
	Ball = Enum.PartType.Ball,
	Cylinder = Enum.PartType.Cylinder,
}

type Point = { x: number, z: number }
type Route = { Point }

-- One distance along all four evacuation paths. Reversing it on the all
-- clear lets everyone return to their exact errand, even after a recall
-- halfway to shelter or a second warning halfway back.
local SHELTER_SPEED = 9
local alarm, travel, longest = false, 0, 0
local parts: { BasePart } = {}
local poses: { CFrame } = {}
local stopGallery: (() -> ())? = nil

type Carry = { shoulder: Vector3, wrist: Vector3, sleeve: string?, offering: number, glance: number, quiet: boolean }
type Face = { surface: SurfaceGui, slot: number, shown: boolean }
type Villager = {
	face: Face?,
	carry: Carry?,
	parts: { BasePart },
	offsets: { CFrame },
	archetype: string,
	route: Route,
	shelter: Route,
	step: number,
	leg: number,
	progress: number,
	pausing: number,
	errandPosition: Vector3,
	facing: number,
	arrivedHeading: number?,
	entryLeft: CFrame?,
	entryRight: CFrame?,
	entryTravel: number?,
}

local state: {
	folder: Folder?,
	origin: CFrame,
	villagers: { Villager },
	connection: RBXScriptConnection?,
	observedCapital: { worldId: string?, kingdomId: string, id: string }?,
	mourning: VillagerSpec.MourningState?,
} = { folder = nil, origin = CFrame.identity, villagers = {}, connection = nil, observedCapital = nil, mourning = nil }

local function clearFolk()
	if state.connection then
		state.connection:Disconnect()
		state.connection = nil
	end
	if stopGallery then
		local stop = stopGallery
		stopGallery = nil
		pcall(stop)
	end
	if state.folder then
		state.folder:Destroy()
		state.folder = nil
	end
	table.clear(parts)
	table.clear(poses)
	alarm, travel, longest = false, 0, 0
	state.villagers = {}
	state.origin = CFrame.identity
end

local function villagerWorldCFrame(position: Vector3, facing: number): CFrame
	return state.origin * CFrame.new(position) * CFrame.Angles(0, facing, 0)
end

local function length(a: Point, b: Point): number
	return math.sqrt((a.x - b.x)^2 + (a.z - b.z)^2)
end

local function takeCover()
	-- An all-clear can finish while rendering sleeps. A second alarm
	-- starts at the paused errand, never the last rendered shelter pose.
	longest = 0
	for _, villager in state.villagers do
		local at = villager.errandPosition
		local rank = 0
		for _, other in state.villagers do
			local p = other.errandPosition
			if (p.X < 0) == (at.X < 0) and (p.Z < at.Z or (p.Z == at.Z and math.abs(p.X) > math.abs(at.X))) then
				rank += 1
			end
		end
		local path = VillagerSpec.toShelter(at.X, at.Z, rank)
		villager.shelter = path
		local total = 0
		for i = 2, #path do total += length(path[i - 1], path[i]) end
		longest = math.max(longest, total)
	end
end

-- Return the current segment, distance along it and its length. Carry
-- leftover frame time across stops so crowded frames cannot bunch people.
local function errand(v: Villager, dt: number): (Point, Point, number, number)
	local speed = VillagerSpec.WALK_STUDS_PER_SECOND
	while true do
		local nextLeg = v.leg % #v.route + 1
		local a, b = v.route[v.leg], v.route[nextLeg]
		local span = length(a, b)
		local waited = math.min(dt, v.pausing)
		v.pausing -= waited
		dt -= waited
		if v.arrivedHeading and dt > 0 then
			-- Even a frame that skips this entire leg must finish the
			-- turn and put the goods down before starting the next stop.
			v.facing = math.atan2(b.x - a.x, b.z - a.z)
			v.arrivedHeading = nil
			if v.carry then v.carry.offering, v.carry.glance = 0, 0 end
		end
		local seconds = (span - v.progress) / speed
		if dt < seconds then
			v.progress += dt * speed
			return a, b, v.progress, span
		end
		dt -= seconds
		v.leg, v.progress = nextLeg, 0
		v.pausing = VillagerSpec.pause(v.archetype, b.z)
		-- A return can end one frame short of a stop. Turn from the
		-- shoulders' current bearing even when still facing the shelter.
		v.arrivedHeading = v.facing
		if v.carry then v.carry.quiet = false end
	end
end

local function shelter(path: Route): (Point, Point, number, number)
	local remaining = travel
	for i = 2, #path do
		local a, b = path[i - 1], path[i]
		local span = length(a, b)
		if remaining < span then
			if alarm then return a, b, remaining, span end
			return b, a, span - remaining, span
		end
		remaining -= span
	end
	local at = path[#path]
	-- Face the gate from the shelter of the keep.
	return at, { x = at.x, z = at.z + 1 }, 0, 1
end

-- Place one foot on a stone and swing the other past it. Half steps
-- start and end each leg with both soles together. A step is measured
-- along the path, so a planted foot stays put across frame rates.
local function stepPose(d: number, span: number, step: number): (number, number, number, number)
	local count = math.max(1, math.round(span / step))
	local stride = span / count
	local support = math.round(d / stride)
	local start = math.max(0, support - 0.5)
	local finish = math.min(count, support + 0.5)
	local u = (d / stride - start) / (finish - start)
	local from, to = math.max(0, support - 1), math.min(count, support + 1)
	local swing = (from + (to - from) * u * u * (3 - 2 * u)) * stride - d
	local lift = 0.30 * math.sin(math.pi * u)^2
	local planted = support * stride - d
	if support % 2 == 0 then return planted, 0, swing, lift end
	return swing, lift, planted, 0
end

local function smooth(u: number): number
	u = math.clamp(u, 0, 1)
	return u*u*(3 - 2*u)
end

-- Turn in short, alternating steps. The weight-bearing sole keeps both
-- its position and angle until the leading shoe has taken the weight.
local function pivot(v: Villager, at: Vector3, from: number, angle: number, phase: number, steps: number): (CFrame, CFrame)
	local p = math.clamp(phase, 0, 1) * steps
	local pair = math.min(math.floor(p), steps - 1)
	local t = (p - pair) * 2
	local firstStep = (pair + smooth(t)) / steps
	local lastStep = (pair + smooth(t - 1)) / steps
	local first, last = from + angle * firstStep, from + angle * lastStep
	v.facing = (first + last) * 0.5
	local lift = 0.20 * math.sin(math.pi * t)^2
	local lead = villagerWorldCFrame(at + Vector3.new(0, if t < 1 then lift else 0, 0), first)
	local rear = villagerWorldCFrame(at + Vector3.new(0, if t >= 1 then lift else 0, 0), last)
	-- Give the trailing heel room. Each foot widens its stance only
	-- while airborne, then comes back under its hip on the last step.
	local side = if angle < 0 then -0.17 else 0.17
	lead *= CFrame.new(side * math.sin(math.pi * firstStep), 0, 0)
	rear *= CFrame.new(-side * math.sin(math.pi * lastStep), 0, 0)
	if angle < 0 then return lead, rear end
	return rear, lead
end

local function lower(carry: Carry, dt: number)
	carry.offering = math.max(0, carry.offering - dt * 4)
	carry.glance = math.max(0, carry.glance - dt * 4)
end

-- Use the existing pauses, including for people carrying no tray. They
-- keep their loads. No extra route time or transactions in the world.
local function stopPose(v: Villager, a: Point, position: Vector3, heading: number, dt: number): (CFrame?, CFrame?)
	local from, carry = v.arrivedHeading, v.carry
	if not from then
		if carry then lower(carry, dt) end
		return nil, nil
	end
	local pause = VillagerSpec.pause(v.archetype, a.z)
	local time = pause - v.pausing
	local angle = math.atan2(math.sin(heading - from), math.cos(heading - from))
	if math.abs(angle) < 0.01 then return nil, nil end
	if carry and v.archetype == "baker" and a.x < 0 and a.z == 63 then
		-- Offer bread at the keep door before crossing the lane.
		local doorway = math.atan2(-a.x, 40 - a.z)
		carry.offering = smooth((time - 0.40) / 0.55) * smooth((1.82 - time) / 0.44)
		if time < 1.78 then
			local arc = math.atan2(math.sin(doorway - from), math.cos(doorway - from))
			return pivot(v, position, from, arc, time / 0.40, 1)
		end
		return pivot(v, position, doorway, heading - doorway, (time - 1.78) / (pause - 1.78), 2)
	end
	if carry and carry.sleeve and a.z == 128 then
		-- Face the western stalls. On the way in, turn first and check
		-- the basket. At the far end show the catch, then turn north.
		local fish = v.archetype == "fishmonger"
		if (a.x < 0) == fish then
			local turn = if fish then time - (pause - 1) else time
			-- Keep walking and evacuation responsive. Suppress the
			-- optional gesture for this whole visit if motion is reduced.
			if GuiService.ReducedMotionEnabled then carry.quiet = true end
			if carry.quiet then
				lower(carry, dt)
			else
				local t = if fish then time else time - 1
				carry.offering = smooth(t / 0.5) * smooth((pause - 1 - t) / 0.5)
				carry.glance = smooth((t - 0.1) / 0.4) * smooth((pause - 1.15 - t) / 0.5)
			end
			return pivot(v, position, from, angle, turn, 2)
		end
	end
	return pivot(v, position, from, angle, time / math.min(1.05, pause), 2)
end

-- Turn the loaded sleeve about its shoulder. Both box and contents
-- follow the wrist's translation but never its rotation.
local function market(upper: CFrame, carry: Carry): (CFrame, CFrame, CFrame)
	local fish = carry.sleeve == "RightSleeve"
	local arm = CFrame.new(carry.shoulder) * CFrame.Angles(-(if fish then 0.95 else 0.54) * carry.offering, 0, 0)
		* CFrame.new(-carry.shoulder)
	local load = upper * CFrame.new(arm:PointToWorldSpace(carry.wrist) - carry.wrist)
	local look = if fish then CFrame.Angles(-0.08 * carry.glance, 0.27 * carry.glance, 0)
		else CFrame.Angles(0, -0.78 * carry.glance, 0) * CFrame.Angles(0.57 * carry.glance, 0, 0)
	local head = upper * CFrame.new(0, 4.4, 0) * look * CFrame.new(0, -4.4, 0)
	return upper * arm, load, head
end

local function carrying(root: CFrame, carry: Carry, swing: number): (CFrame, CFrame, CFrame, CFrame)
	local amount = carry.offering
	local lean = 0.13 * amount
	local coat = CFrame.new(0, 3.1 - 0.15 * swing^2, 0)
		* CFrame.Angles(lean, 0, 0) * CFrame.new(0, -3.1, 0)
	-- Both sleeves turn around their shoulder line. Counter the dip of
	-- each stride with the arms, then move the level tray by the exact
	-- displacement of the wrists, including during an interrupted offer.
	local arms = coat * CFrame.new(carry.shoulder) * CFrame.Angles(-lean - 0.093 * swing^2 - 0.24 * amount, 0, 0)
		* CFrame.new(-carry.shoulder)
	local tray = root * CFrame.new(arms:PointToWorldSpace(carry.wrist) - carry.wrist)
	local body = root * coat
	local head = body * CFrame.new(0, 4.4, 0) * CFrame.Angles(0.13 * amount, 0, 0) * CFrame.new(0, -4.4, 0)
	return body, root * arms, tray, head
end

local function animate(v: Villager, dt: number)
	local a, b, d, span
	local onErrand = not alarm and travel == 0
	if onErrand then
		a, b, d, span = errand(v, dt)
	else
		a, b, d, span = shelter(v.shelter)
	end
	local dx, dz = b.x - a.x, b.z - a.z
	local position = Vector3.new(a.x + dx * d / span, 0, a.z + dz * d / span)
	if onErrand then v.errandPosition = position end
	local heading = math.atan2(dx, dz)
	local carry = v.carry
	if not onErrand then v.arrivedHeading = nil end
	local turnLeft, turnRight = stopPose(v, a, position, heading, dt)
	if not turnLeft then
		local turn = heading - v.facing
		local delta = math.atan2(math.sin(turn), math.cos(turn)) * (1 - math.exp(-14 * dt))
		-- Start the retreat immediately, but give the shoulders and load
		-- half a second to come around on a complete reversal.
		v.facing += math.clamp(delta, -5.5 * dt, 5.5 * dt)
	end

	local root = villagerWorldCFrame(position, v.facing)
	-- Remember the feet in the turn, relative to the two hips. The
	-- next alarm may arrive between the lead and trailing steps.
	if onErrand and (turnLeft or not v.entryTravel) then
		v.entryTravel = nil
		v.entryLeft = if turnLeft then root:ToObjectSpace(turnLeft) else nil
		v.entryRight = if turnRight then root:ToObjectSpace(turnRight) else nil
	end
	local entryLeft, entryRight
	-- Keep the same stride phase measured from the errand, even when
	-- shelter() swaps the segment ends. Shorten steps while turning
	-- across the path, then walk back on the same stones.
	local returning = not onErrand and not alarm
	local left, ly, right, ry = stepPose(if returning then span-d else d, span, v.step)
	if not onErrand then
		local along = math.cos(heading-v.facing) * (if returning then -1 else 1)
		left, right = left*along, right*along
	end
	if not turnLeft and (v.entryLeft or (not onErrand and travel < v.step and v.progress > 0)) then
		local weight = 1
		local oldLeft, oldLy, oldRight, oldRy = 0, 0, 0, 0
		if v.entryLeft and v.entryRight then
			-- Let a cancelled turn settle once. Tying this to distance
			-- from the errand would replay it backwards on an all-clear.
			local distance = (v.entryTravel or 0) + dt * SHELTER_SPEED
			if distance >= v.step then
				v.entryLeft, v.entryRight, v.entryTravel = nil, nil, nil
			else
				v.entryTravel = distance
				weight = smooth(distance / v.step)
				oldLy, oldRy = v.entryLeft.Y, v.entryRight.Y
				entryLeft = (v.entryLeft - Vector3.new(0, oldLy, 0)):Lerp(CFrame.identity, weight)
				entryRight = (v.entryRight - Vector3.new(0, oldRy, 0)):Lerp(CFrame.identity, weight)
			end
		else
			-- Walking is reversible. Recover the very same paused stride
			-- as the villager approaches the point of interruption.
			weight = smooth(travel / v.step)
			local leg = length(v.route[v.leg], v.route[v.leg % #v.route + 1])
			oldLeft, oldLy, oldRight, oldRy = stepPose(v.progress, leg, v.step)
		end
		if weight < 1 then
			left = oldLeft + (left - oldLeft) * weight
			right = oldRight + (right - oldRight) * weight
			-- Signed height keeps one sole grounded as support swaps.
			local lift = (oldLy - oldRy) * (1 - weight) + (ly - ry) * weight
			ly, ry = math.max(lift, 0), math.max(-lift, 0)
		end
	end
	local swing = (left - right) * 0.5
	local upper, arms, tray, head
	if carry and not carry.sleeve then
		upper, arms, tray, head = carrying(root, carry, swing)
	else
		upper = root * CFrame.new(0, -0.15 * swing^2, 0)
		if carry and (carry.offering > 0 or carry.glance > 0) then
			arms, tray, head = market(upper, carry)
		end
	end
	for i, bodyPart in v.parts do
		local name = bodyPart.Name
		local pose = upper
		if turnLeft and (name == "LeftShoe" or name == "LeftLeg") then pose = turnLeft
		elseif turnRight and (name == "RightShoe" or name == "RightLeg") then pose = turnRight
		elseif arms and carry and (name == "LeftSleeve" or name == "RightSleeve")
			and (not carry.sleeve or name == carry.sleeve) then pose = arms
		elseif tray and (name == "BreadBoard" or name == "LoafOne" or name == "LoafTwo"
			or name == "FishCrate" or name == "Fish" or name == "Basket" or name == "BasketLoad") then pose = tray
		elseif head and (name == "Head" or name == "Headwear") then pose = head
		elseif name == "LeftShoe" or name == "RightShoe" then
			local shift, lift = if name == "LeftShoe" then left else right, if name == "LeftShoe" then ly else ry
			pose = root * CFrame.new(0, lift, shift)
		elseif name == "LeftLeg" or name == "RightLeg" then
			local shift, lift = if name == "LeftLeg" then left else right, if name == "LeftLeg" then ly else ry
			pose = root * CFrame.new(0, 0.25 + lift, shift) * CFrame.Angles(-math.atan2(shift, 2), 0, 0) * CFrame.new(0, -0.25, 0)
		elseif (name == "LeftSleeve" and (v.archetype == "laborer" or v.archetype == "fishmonger"))
			or (name == "RightSleeve" and v.archetype == "goodwife") then
			-- Swing only the unloaded arm. Both of the baker's hands stay
			-- on the bread board and the fish crate rides against the hip.
			local angle = (if name == "LeftSleeve" then 0.38 else -0.38) * swing
			pose = upper * CFrame.new(0, 4.1, 0) * CFrame.Angles(angle, 0, 0) * CFrame.new(0, -4.1, 0)
		end
		if entryLeft and (name == "LeftLeg" or name == "LeftShoe") then pose *= entryLeft end
		if entryRight and (name == "RightLeg" or name == "RightShoe") then pose *= entryRight end
		poses[#poses + 1] = pose * v.offsets[i]
	end
end

-- Seven flat brush marks under the cap. No text, content IDs, input
-- targets or new parts. The villager faces local +Z, including in turns.
local function portrait(head: BasePart, archetype: string, slot: number): Face
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Features"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(96, 106)
	gui.LightInfluence = 1
	gui.MaxDistance = 24
	gui.AlwaysOnTop = false
	gui.Enabled = false
	gui.Active = false
	local function stroke(name: string, x: number, y: number, w: number, h: number, tilt: number, ink: Color3)
		local line = Instance.new("Frame")
		line.Name = name
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Position = UDim2.fromOffset(x, y)
		line.Size = UDim2.fromOffset(w, h)
		line.Rotation = tilt
		line.BackgroundColor3 = ink
		line.BorderSizePixel = 0
		line.Active, line.Selectable, line.Interactable = false, false, false
		line.Parent = gui
	end
	local baker, fisher = archetype == "baker", archetype == "fishmonger"
	local porter = archetype == "laborer"
	local brow = if fisher then Color3.fromRGB(108, 73, 54) else Color3.fromRGB(85, 50, 33)
	local eye, lip = Color3.fromRGB(46, 32, 27), Color3.fromRGB(109, 54, 40)
	for _, side in {-1, 1} do
		local offset = if fisher and side > 0 then -1.5 else 0
		local slope = if porter then -10 elseif baker then 9 else 4
		local smile = if baker then 17 elseif porter then 0 elseif fisher then 7 else 12
		stroke("Brow", 48 + 13*side, 46 + offset, 10, if porter then 4 else 3, side*slope, brow)
		stroke("Eye", 48 + 12*side, 53, 6, if fisher then 6 else 8, 0, eye)
		stroke("Lip", 48 + 4*side, 69 + offset, 9, 3.5, -side*smile, lip)
	end
	stroke("Nose", 49, 61, 4, 6, -9, Color3.fromRGB(157, 97, 66))
	gui.Parent = head
	return { surface = gui, slot = slot, shown = false }
end

-- SurfaceGui sits on the tangent plane of the round head. Retire the
-- marks before their outer edge can leave its silhouette in profile.
-- The outermost corner is within 0.21 studs of the central axis.
local function visibility(face: Face, eye: Vector3?)
	local visible = false
	if eye then
		local p = poses[face.slot]:PointToObjectSpace(eye)
		local room = (p.Z - 0.475) * (if face.shown then 0.85 else 0.78) - 0.21
		visible = p.Magnitude <= (if face.shown then 24 else 22) and p.Z > 1 and p.X^2 + p.Y^2 < room^2
	end
	if visible ~= face.shown then
		face.surface.Enabled = visible
		face.shown = visible
	end
end

local function tick(dt: number)
	if not state.folder or #parts == 0 then return end
	if state.folder.Parent ~= workspace then clearFolk(); return end
	local returning = travel > 0
	travel = math.clamp(travel + (if alarm then SHELTER_SPEED else -7) * dt, 0, longest)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	if eye and (eye - state.origin.Position).Magnitude > VillagerSpec.SLEEP_DISTANCE + 140 then
		for _, villager in state.villagers do
			if villager.face then visibility(villager.face, nil) end
		end
		return
	end
	table.clear(poses)
	for _, villager in state.villagers do
		animate(villager, if returning and travel == 0 then 0 else dt)
		if villager.face then visibility(villager.face, eye) end
	end
	workspace:BulkMoveTo(parts, poses, Enum.BulkMoveMode.FireCFrameChanged)
end

local function buildFolk(origin: CFrame)
	clearFolk()
	state.origin = origin

	local folder = Instance.new("Folder")
	folder.Name = "VillageFolk"
	folder:SetAttribute("VisualPartBudget", VillagerSpec.BUDGET)
	local placed = 0
	for index, archetype in VillagerSpec.ARCHETYPES do
		local route = VillagerSpec.route(index)
		local villager: Villager = {
			parts = {},
			offsets = {},
			archetype = archetype,
			route = route,
			shelter = {},
			step = if archetype == "laborer" then 2.2 elseif archetype == "baker" then 1.8 else 2,
			leg = 1,
			progress = 0,
			pausing = (index - 1) * 0.4,
			errandPosition = Vector3.new(route[1].x, 0, route[1].z),
			facing = math.atan2(route[2].x - route[1].x, route[2].z - route[1].z),
		}
		local specs = VillagerSpec.frameSpecs(archetype)
		for _, propSpec in VillagerSpec.propSpecs(archetype) do
			table.insert(specs, propSpec)
		end
		for _, spec in specs do
			placed += 1
			assert(placed <= VillagerSpec.BUDGET, "the square exceeded its visual part budget")
			local bodyPart = makePart(
				Vector3.new(spec.sx, spec.sy, spec.sz),
				Color3.fromRGB(spec.r, spec.g, spec.b),
				folder,
				MATERIALS[spec.material] or Enum.Material.Fabric,
				SHAPES[spec.shape] or Enum.PartType.Block
			)
			bodyPart.Name = spec.name
			if spec.name == "Head" then
				-- Optional paint must never stop the route or a watch.
				local ok, face = pcall(portrait, bodyPart, archetype, placed)
				if ok then villager.face = face end
			end
			local offset = CFrame.new(spec.ox, spec.oy, spec.oz) * CFrame.Angles(spec.rx, spec.ry, spec.rz)
			if ((archetype == "baker" or archetype == "goodwife") and spec.name == "LeftSleeve")
				or (archetype == "fishmonger" and spec.name == "RightSleeve") then
				local tip = offset.YVector * (spec.sy / 2)
				villager.carry = { shoulder = offset.Position + tip, wrist = offset.Position - tip,
					sleeve = if archetype == "baker" then nil else spec.name, offering = 0, glance = 0, quiet = false }
			end
			table.insert(villager.parts, bodyPart)
			table.insert(parts, bodyPart)
			table.insert(villager.offsets, offset)
			bodyPart.CFrame = villagerWorldCFrame(villager.errandPosition, villager.facing) * offset
		end
		table.insert(state.villagers, villager)
	end
	folder:SetAttribute("VisualPartCount", placed)
	folder.Parent = workspace
	state.folder = folder
	state.connection = RunService.Heartbeat:Connect(tick)
	-- Never wait for the costume in a state listener. The old batch can
	-- be emptied and refilled for a different capital while require yields.
	if RunService.IsStudio and RunService:IsStudio() then
		task.defer(function()
			local ok, err = pcall(function()
				local module = script.Parent:FindFirstChild("BakerGallery")
				if not module or state.folder ~= folder then return end
				local gallery = require(module)
				if state.folder ~= folder or folder.Parent ~= workspace then return end
				for _, actor in state.villagers do
					if actor.archetype == "baker" then
						stopGallery = gallery.start(folder, parts, actor)
						return
					end
				end
			end)
			if not ok then warn("[World] keeping original baker: " .. tostring(err)) end
		end)
	end
end

-- Called on every applied snapshot with the client's server-time seconds.
function Villagers.update(snapshot: any, nowSeconds: number)
	if not snapshot then
		clearFolk()
		-- A connection gap clears every pose and warning. Keep only the
		-- owner's active timers. A stale power sample cannot start a loss.
		local mourning = state.mourning
		if mourning and nowSeconds < mourning.cooldownUntil then
			mourning.lastPower = 0
		else
			state.mourning, state.observedCapital = nil, nil
		end
		return
	end
	local myKingdomId = snapshot.kingdom and snapshot.kingdom.id
	local mine: any = nil
	for _, village in ((snapshot.world and snapshot.world.villages) or {}) do
		if type(myKingdomId) == "string" and myKingdomId ~= "" and village.kingdomId == myKingdomId and village.isCapital then
			mine = village
			break
		end
	end
	local x, y = mine and tonumber(mine.x), mine and tonumber(mine.y)
	if not mine or type(mine.id) ~= "string" or mine.id == "" or not x or not y
		or not (math.abs(x) < math.huge and math.abs(y) < math.huge) then
		clearFolk()
		state.mourning, state.observedCapital = nil, nil
		return
	end

	-- Mourning is tracked from live power deltas (direction needs two
	-- observations); the decision itself is VillagerSpec's pure rule.
	local power = tonumber(mine.realmOfPower)
	local seen = state.observedCapital
	if state.mourning == nil or not seen or seen.id ~= mine.id
		or seen.kingdomId ~= myKingdomId or seen.worldId ~= snapshot.world.id then
		if state.folder then clearFolk() end
		state.observedCapital = { worldId = snapshot.world.id, kingdomId = myKingdomId, id = mine.id }
		state.mourning = VillagerSpec.newMourningState(power or 0)
	else
		state.mourning = VillagerSpec.updateMourning(state.mourning, power, nowSeconds)
	end

	-- A battle at MY gate empties my square: I am the defender there.
	local battleOpenAtHome = false
	for _, battle in (snapshot.battleSessions or {}) do
		if tostring(battle.status) == "open" and tostring(battle.defenderVillageId) == tostring(mine.id) then
			battleOpenAtHome = true
			break
		end
	end

	-- Use the owner's actual warning, never a guess from visible columns.
	-- The latest watch holds until the server withdraws or replaces it.
	local approaching = false
	for _, report in snapshot.watchReports or {} do
		if report.targetVillageId ~= mine.id then continue end
		if report.status == "at_walls" then battleOpenAtHome = true end
		if report.status == "approaching" then approaching = true end
	end
	local hide = VillagerSpec.shouldHide(state.mourning :: VillagerSpec.MourningState, battleOpenAtHome, nowSeconds)
	if hide then
		if state.folder then clearFolk() end
		return
	end
	local origin = CFrame.new(x * Config.TILE_STUDS, VillagerSpec.PAVING, y * Config.TILE_STUDS)
	if not state.folder or state.folder.Parent ~= workspace or state.origin ~= origin then buildFolk(origin) end
	if approaching and not alarm and travel == 0 then takeCover() end
	alarm = approaching
end

return Villagers
