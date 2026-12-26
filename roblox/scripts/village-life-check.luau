--!strict
-- Drive actual owner-side town renderers with an isolated scene and heartbeat.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local callbacks: { [any]: boolean } = {}
local heartbeat = {}
function heartbeat:Connect(fn)
	callbacks[fn] = true
	return { Disconnect = function() callbacks[fn] = nil end }
end
local scene: any = { children = {} }
function scene:GetChildren() return self.children end
function scene:FindFirstChild(name)
	for _, child in self.children do if child.Name == name then return child end end
	return nil
end
local moves: { [string]: number } = {}
local lead: any = nil
local horse: any = nil
local streetParts: any = {}
local world: any = {
	BulkMoveTo = function(_, parts, poses)
		assert(#parts == #poses and #parts > 0)
		local folder = parts[1].Parent
		assert(folder.Parent ~= nil and folder:GetAttribute("VisualPartCount") == #parts)
		moves[folder.Name] = (moves[folder.Name] or 0) + 1
		if folder.Name == "VillageFolk" then
			lead = poses[1].Position
			streetParts = parts
		elseif folder.Name == "PaddockHerd" then
			horse = poses[1].Position
		end
		for i, part in parts do
			assert(part.Parent == folder and part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch)
			part.CFrame = poses[i]
		end
	end,
}
local modules: any = { Config = { TILE_STUDS = 400 } }
local guiService = { ReducedMotionEnabled = false }
local env = {
	game = { GetService = function(_, name)
		if name == "RunService" then return { Heartbeat = heartbeat } end
		if name == "GuiService" then return guiService end
		return { WaitForChild = function(self, key) return if key == "WorldShared" then self else key end }
	end },
	require = function(key) return assert(modules[key], key) end,
	workspace = world, Vector2 = rb.Vector2, UDim2 = rb.UDim2, Enum = rb.Enum, Vector3 = rb.Vector3, CFrame = rb.CFrame, Color3 = rb.Color3,
	Instance = { new = function(kind)
		local item: any = {}
		if kind == "Folder" then
			table.insert(scene.children, item)
			function item:SetAttribute(name, value) self[name] = value end
			function item:GetAttribute(name) return self[name] end
			function item:Destroy()
				table.remove(scene.children, assert(table.find(scene.children, self)))
				self.Parent = nil
			end
		end
		return item
	end },
}
local function load(path: string)
	return luau.load(fs.readFile("roblox/src/" .. path .. ".luau"), { environment = env })()
end
for _, key in { "SoldierBuild", "VillagerSpec", "PaddockSpec" } do
	modules[key] = load("shared/" .. key)
end
local villagers, herd = load("client/Villagers"), load("client/Paddock")
local home: any = { id = "one", kingdomId = "ours", isCapital = true, x = 1, y = 2, horses = 12, realmOfPower = 1000 }
local other: any = { id = "two", kingdomId = "them", isCapital = true, x = 6, y = 2, horses = 96, realmOfPower = 100 }
local snapshot: any = { world = { id = "first", villages = { other, home } }, kingdom = { id = "ours" }, battleSessions = {} }

-- Inspect the actual local SurfaceGui. Walk its seven rectangles in head
-- space, including their rotations. Reject any input target or free text.
local function inspectFace(head)
	local gui = assert(head:FindFirstChild("Features"))
	assert(gui:IsA("SurfaceGui") and gui.Face == rb.Enum.NormalId.Back and gui.Adornee == nil)
	assert(not gui.Active and not gui.AlwaysOnTop and gui.LightInfluence == 1 and gui.MaxDistance == 24)
	assert(gui.SizingMode == rb.Enum.SurfaceGuiSizingMode.FixedSize and #gui:GetDescendants() == 7)
	local corners, eyes, smile = {}, 0, 0
	for _, mark in gui:GetChildren() do
		assert(mark:IsA("Frame") and not mark.Active and not mark.Interactable and not mark.Selectable)
		assert(mark.AnchorPoint == rb.Vector2.new(0.5, 0.5) and mark.BorderSizePixel == 0)
		if mark.Name == "Eye" then eyes += 1 end
		if mark.Name == "Lip" then smile = math.abs(mark.Rotation) end
		local angle = math.rad(mark.Rotation)
		local c, s = math.cos(angle), math.sin(angle)
		for _, dx in {-0.5, 0.5} do
			for _, dy in {-0.5, 0.5} do
				local u, w = mark.Size.X.Offset * dx, mark.Size.Y.Offset * dy
				local x = ((mark.Position.X.Offset + u*c - w*s)/gui.CanvasSize.X - 0.5) * head.Size.X
				local y = (0.5 - (mark.Position.Y.Offset + u*s + w*c)/gui.CanvasSize.Y) * head.Size.Y
				assert(x*x + y*y < 0.21^2 and y < 0.115, "face reaches outside the cheek or under the brim")
				table.insert(corners, rb.Vector3.new(x, y, head.Size.Z/2))
			end
		end
	end
	assert(eyes == 2 and #corners == 28)
	return { gui=gui, corners=corners, smile=smile }
end

local function checkFaces(scene3D, town, parts, frames, step)
	local faces, styles, headings = {}, {}, {}
	local camera = scene3D.CurrentCamera
	assert(#town:GetChildren() == 56 and #town:GetDescendants() == 88)
	for i, part in parts do
		if part.Name ~= "Head" then continue end
		local face = inspectFace(part)
		assert(not styles[face.smile], "identical faces")
		styles[face.smile], faces[i] = true, face
	end
	local rays, taps = 0, 0
	local function view(index, face, x, y, z, expected)
		camera.CFrame = frames[index] * rb.CFrame.new(x, y, z)
		step(0)
		assert(face.gui.Enabled == expected, "wrong face in view")
		if not expected then return end
		-- From each visible camera, a ray through every ink corner must
		-- meet even the smaller sphere inscribed in the ellipsoid.
		local p = frames[index]:PointToObjectSpace(camera.CFrame.Position)
		for _, corner in face.corners do
			local ray = corner - p
			local t = -p:Dot(ray)/ray:Dot(ray)
			assert(t >= 1 and (p + ray*t).Magnitude < 0.475, "floating mark in profile")
			rays += 1
		end
		-- A synthetic tap on a visible eye must fall through to the scene.
		local eye = face.gui.Eye
		local captured = face.gui.Active or (eye.Interactable and (eye.Active or eye:IsA("GuiButton")))
		assert(not captured)
		taps += 1
	end
	for index, face in faces do
		view(index, face, 0,0,8, true)
		view(index, face, -5.9,0,8, true)
		view(index, face, 4,4,8, true)
		view(index, face, 8,0,1, false)
		view(index, face, 0,0,-8, false)
		view(index, face, 0,0,0.6, false)
		view(index, face, 0,0,2, true)
		view(index, face, 1,0,2, true)
		view(index, face, 0,0,23, true)
		view(index, face, 0,0,25, false)
		view(index, face, 0,0,23, false)
	end
	assert(taps == 24 and rays == 672)
	for _ = 1, 60 do
		step(0.55)
		for index, face in faces do
			local d = frames[index].ZVector
			if math.max(math.abs(d.X),math.abs(d.Z)) > 0.9999 then
				local axis = tostring(math.round(d.X) + 2*math.round(d.Z))
				if not headings[axis] then
					view(index, face, 0,0,7, true)
					view(index, face, 0,0,-7, false)
					headings[axis] = true
				end
			end
		end
	end
	assert(headings["1"] and headings["2"] and headings["-1"] and headings["-2"])
	local index, face = next(faces)
	view(index, face, 0,0,7, true)
	camera.CFrame = rb.CFrame.new(0,0,4000)
	step(0.1)
	for _, f in faces do assert(not f.gui.Enabled) end
	camera.CFrame = frames[index] * rb.CFrame.new(0,0,7)
	assert(#town:GetDescendants() == 88)
	return faces
end

-- Real soldier-factory Parts in a Lune Workspace. Sample only the named
-- baker poses at the BulkMoveTo boundary. No GPU or device measurements.
local function workAtTheKeep()
	local scene3D = rb.Instance.new("Workspace")
	local base = rb.CFrame.new(400,0.6,800)
	scene3D.CurrentCamera.CFrame = base * rb.CFrame.new(0,5,80)
	local busy = table.clone(env)
	busy.workspace, busy.Instance = scene3D, rb.Instance
	local builders = table.clone(modules)
	busy.require = function(key) return assert(builders[key]) end
	local function loadReal(name)
		return luau.load(fs.readFile("roblox/src/"..name..".luau"), {environment=busy})()
	end
	builders.SoldierBuild = loadReal("shared/SoldierBuild")
	local people = loadReal("client/Villagers")
	local calls, index, pose = 0, {}, {}
	local allParts, allFrames
	rb.implementMethod("Workspace", "BulkMoveTo", function(_, parts, frames, mode)
		assert(#parts == 56 and #frames == 56 and mode == rb.Enum.BulkMoveMode.FireCFrameChanged)
		calls += 1
		allParts, allFrames = parts, frames
		if not next(index) then
			local n = 0
			for i, part in parts do
				assert(part:IsA("Part") and part.Anchored and not part.CanCollide and not part.CanQuery)
				if part.Name == "Kirtle" then n += 1 end
				if n == 3 then index[part.Name] = i end
			end
		end
		for name, i in index do pose[name] = base:ToObjectSpace(frames[i]) end
	end)
	people.update(snapshot,0)
	local step = assert(next(callbacks))
	local town = assert(scene3D:FindFirstChild("VillageFolk"))
	local function sample(dt)
		local before = calls
		step(dt)
		assert(calls == before + 1 and town.Parent == scene3D)
		local board = pose.BreadBoard
		for _, name in {"LoafOne","LoafTwo"} do
			local loaf = board:ToObjectSpace(pose[name])
			assert(math.abs(loaf.Y - 0.225)<0.001 and math.abs(loaf.Z)<0.002 and math.abs(math.abs(loaf.X)-0.36)<0.002)
		end
		for _, name in {"LeftSleeve","RightSleeve"} do
			local wrist = board:PointToObjectSpace(pose[name]:PointToWorldSpace(rb.Vector3.new(0,-0.85,0)))
			assert(math.abs(wrist.Y+0.114)<0.004 and math.abs(wrist.Z-0.028)<0.004 and math.abs(math.abs(wrist.X)-1)<0.003,
				"bread slipped through a sleeve")
		end
		assert(board.UpVector.Y > 0.99999, "loaves tipped")
		local left, right = pose.LeftShoe, pose.RightShoe
		local delta = left.Position - right.Position
		local function separated(side)
			local r = math.abs(side:Dot(left.XVector)) + math.abs(side:Dot(right.XVector))
			local f = math.abs(side:Dot(left.ZVector)) + math.abs(side:Dot(right.ZVector))
			return math.abs(side:Dot(delta)) > r*0.3 + f*0.475
		end
		assert(separated(left.XVector) or separated(right.XVector) or separated(left.ZVector) or separated(right.ZVector),
			"baker stepped through his other shoe")
	end
	local lo, hi = math.huge, -math.huge
	sample(1)
	for _ = 1, 48 do
		sample(1/24)
		lo, hi = math.min(lo,pose.BreadBoard.Y), math.max(hi,pose.BreadBoard.Y)
	end
	-- First arrival. Three straight legs and two short waits after spawn.
	local arrival = 0.8 + 65/6 + 2*0.35
	sample(arrival-3-1/48)
	local old, slide, planted, lifted, presented = {}, 0, 0, 0, 0
	for frame = 1, 60 do
		sample(1/24)
		local standing = 0
		for _, name in {"LeftShoe","RightShoe"} do
			local foot = pose[name]
			if foot.Y < 0.181 then
				standing += 1
				if old[name] then slide = math.max(slide,(foot.Position-old[name]).Magnitude) end
				old[name] = foot.Position
			else
				old[name] = nil
			end
		end
		assert(standing >= 1, "no weight on the paving")
		if standing == 2 then planted += 1 else lifted += 1 end
		local direction = rb.Vector3.new(11,0,-23).Unit
		if pose.BreadBoard.Y > 3.36 and pose.BreadBoard.ZVector:Dot(direction) > 0.985 and pose.Head.ZVector.Y < -0.1 then
			assert(standing == 2)
			presented += 1
		end
	end
	print(string.format("Baker  tray variation %.3f, planted slip %.3f, lifting %d, offering %d frames",hi-lo,slide,lifted,presented))
	assert(hi-lo < 0.05 and slide < 0.01 and lifted > 12 and planted > 20 and presented >= 12)
	-- Cross the court and negotiate the other right-angle turn.
	sample(22/6)
	for _ = 1, 72 do sample(1/60) end
	people.update(nil,21)
	assert(not next(callbacks))
	-- A warning on the held presentation immediately takes priority.
	people.update(snapshot,22)
	town, step = scene3D.VillageFolk, assert(next(callbacks))
	sample(arrival + 1.12)
	local before = pose.Kirtle.Position
	assert(pose.BreadBoard.Y > 3.36)
	snapshot.watchReports = {{targetVillageId=home.id, status="approaching"}}
	people.update(snapshot,36)
	sample(1/30)
	assert((before-pose.Kirtle.Position).Magnitude > 0.29, "offer delayed shelter")
	for _ = 1, 10 do sample(1/30) end
	assert(pose.BreadBoard.Y < 3.13, "carried the raised offering to shelter")
	snapshot.watchReports = nil
	people.update(snapshot,37)
	sample(0.75)
	sample(0.25)
	assert((before-pose.Kirtle.Position).Magnitude < 0.002 and pose.BreadBoard.Y < 3.13)
	people.update(nil,38)
	assert(not next(callbacks))
	print("PASS  actual parts, planted turn, level bread on two sleeves, immediate mid-offer warning and withdrawal")
	assert(not scene3D:FindFirstChild("Features", true))
	people.update(snapshot,40)
	town, step = scene3D.VillageFolk, assert(next(callbacks))
	step(0)
	local faces = checkFaces(scene3D, town, allParts, allFrames, step)
	snapshot.watchReports = {{targetVillageId=home.id, status="approaching"}}
	people.update(snapshot,75)
	step(15)
	for i, face in faces do
		assert(face.gui.Parent == allParts[i])
		scene3D.CurrentCamera.CFrame = allFrames[i] * rb.CFrame.new(0,0,6)
		step(0)
		assert(face.gui.Enabled)
	end
	snapshot.watchReports[1].status = "at_walls"
	people.update(snapshot,90)
	assert(not next(callbacks) and not scene3D:FindFirstChild("Features", true))
	snapshot.watchReports = nil
	people.update(snapshot,91)
	assert(#scene3D.VillageFolk:GetDescendants() == 88)
	people.update({kingdom={id="unassigned"}, world=snapshot.world},92)
	assert(not next(callbacks) and not scene3D:FindFirstChild("Features", true))
	print("PASS  four private faces, four walking headings, projected mark corners, inert taps, sleep, alarm and teardown")
end
workAtTheKeep()

local function carriers()
	local actors: any = {}
	for _, item in streetParts do
		if item.Name == "Kirtle" then table.insert(actors, {}) end
		actors[#actors][item.Name] = item
	end
	assert(#actors == 4)
	return actors
end

-- Inspect the parts the mobile fallback actually moves. With the cargo
-- and dyes hidden, each cap and coat must still have a different outline.
-- Measure each primitive in its own frame using its real shape. A tilted
-- sleeve can miss a shoulder even when their bounding boxes overlap.
local function extentRatio(part,point)
	local r = part.CFrame:PointToObjectSpace(point) / (part.Size / 2)
	if part.Shape == rb.Enum.PartType.Cylinder then return math.max(math.abs(r.X), math.sqrt(r.Y^2+r.Z^2)) end
	if part.Shape == rb.Enum.PartType.Ball then return r.Magnitude end
	return math.max(math.abs(r.X), math.abs(r.Y), math.abs(r.Z))
end

local function joined(a,b)
	local coverage = 1 / extentRatio(a, b.CFrame.Position) + 1 / extentRatio(b, a.CFrame.Position)
	assert(coverage>1, a.Name.." detached from "..b.Name)
end

local function fitted(person)
	joined(person.Headwear,person.Head)
	joined(person.Head,person.Overlayer)
	joined(person.Overlayer,person.Kirtle)
	joined(person.Kirtle,person.Belt)
	if person.TimberBundle then
		local beam=person.TimberBundle
		for _,z in {-0.12,0.76} do
			local rest=beam.CFrame:PointToWorldSpace(rb.Vector3.new(0,-beam.Size.Y/2,z))
			assert(extentRatio(person.RightSleeve,rest)<1,"timber unsupported")
		end
	end
	for _, side in {"Left","Right"} do
		local leg, shoe = person[side.."Leg"], person[side.."Shoe"]
		local hip = leg.CFrame.XVector * (leg.Size.X / 2)
		assert(extentRatio(shoe,leg.CFrame.Position-hip)<1,"boot detached from leg")
		assert(extentRatio(person.Kirtle,leg.CFrame.Position+hip)<1,"leg detached from tunic")
		local sleeve = person[side.."Sleeve"]
		local inward = if side=="Left" then 0.78 else -0.78
		local seam = sleeve.CFrame:PointToWorldSpace(rb.Vector3.new(inward,0.59,0) * sleeve.Size / 2)
		assert(extentRatio(person.Overlayer,seam)<1,side.." sleeve detached")
	end
end

local function silhouettes(actors)
	for i,person in actors do
		for _,part in person do
			local size = part.Size
			if part.Shape == rb.Enum.PartType.Ball then
				assert(size.X==size.Y and size.Y==size.Z, "nonuniform sphere at "..part.Name)
			elseif part.Shape == rb.Enum.PartType.Cylinder then
				assert(size.Y==size.Z, "unequal radii at "..part.Name)
			end
		end
		for _,name in {"Overlayer","Kirtle","LeftLeg","RightLeg","Belt"} do
			local leg = name == "LeftLeg" or name == "RightLeg"
			assert(person[name].Shape==rb.Enum.PartType.Cylinder and person[name].CFrame.XVector.Y > (if leg then 0.85 else 0.999), name)
		end
		for j=1,i-1 do
			local other=actors[j]
			assert((other.Headwear.Size-person.Headwear.Size).Magnitude>.09)
			assert((other.Overlayer.Size-person.Overlayer.Size).Magnitude>.07)
		end
	end
	local shopper,porter,baker,fisher=table.unpack(actors)
	assert(shopper.Basket.Shape==rb.Enum.PartType.Ball and shopper.BasketLoad.Shape==rb.Enum.PartType.Ball)
	assert(porter.Headwear.Shape==rb.Enum.PartType.Cylinder)
	assert(baker.LoafOne.Shape==rb.Enum.PartType.Ball and baker.LoafTwo.Shape==rb.Enum.PartType.Ball)
	assert(fisher.Fish.Shape==rb.Enum.PartType.Cylinder and fisher.Fish.Size.X>3*fisher.Fish.Size.Y)
	print("PASS  four market silhouettes, fitted hats and clothing, round loaves, hamper and catch")
end

-- The wrist can rise but both containers must stay level with their
-- contents inside. Measure relative to the coat, including on the run.
local function parcel(actor, fish)
	local box = (if fish then actor.FishCrate else actor.Basket).CFrame
	local goods = (if fish then actor.Fish else actor.BasketLoad).CFrame
	local arm = (if fish then actor.RightSleeve else actor.LeftSleeve).CFrame
	local grip = box:PointToObjectSpace(arm:PointToWorldSpace(rb.Vector3.new(0,-0.85,0)))
	local reach = actor.Kirtle.CFrame:ToObjectSpace(box)
	assert((grip - rb.Vector3.new(if fish then -0.30 else 0.35,-0.1,0)).Magnitude < 0.002, "lost the handle")
	assert((box:PointToObjectSpace(goods.Position) - rb.Vector3.new(0,if fish then 0.4 else 0.5,0)).Magnitude < 0.002)
	assert(box.UpVector.Y > 0.9999 and goods.UpVector.Y > 0.9999 and reach.ZVector.Z > 0.9999)
	return reach.Position
end

-- Sweep the renderer itself, including the stretch between each pair of
-- waypoints. Checking just the endpoints missed walks through the hall.
local function walkTheStreet()
	local occupants: any = {}
	local origin = rb.Vector3.new(400, 0, 800)
	local previous: any = {}
	local planted, stride, leftHigh, rightHigh = 0, 0, 0, 0
	local slip, steps, checks, offers = 0, 0, 0, 0
	local function frame(dt: number, routine: boolean)
		table.clear(moves)
		for fn in callbacks do fn(dt) end
		assert(moves.VillageFolk == 1 and #streetParts == 56)
		if #occupants == 0 then
			occupants = carriers()
			silhouettes(occupants)
		end
		for i, person in occupants do
			fitted(person)
			local at = person.Kirtle.CFrame.Position - origin
			-- The largest keep ends at 40.4, with entry trim to 42.28.
			-- The loaded figures fit inside a two-stud radius. The east
			-- guide is at (7, 70), the captain at (-7.5, 149).
			assert(at.Z >= 44.3 and at.Z <= 128.1 and math.abs(at.X) <= 11.01, "walker off the paved courts")
			assert((at.X - 7)^2 + (at.Z - 70)^2 >= 15.9, "load crossed Merlin")
			assert((at.X + 7.5)^2 + (at.Z - 149)^2 >= 36, "load crossed Elin")
			if routine then
				assert(at.Z >= 62.99, "unwarned villager took shelter")
				assert(math.abs(at.X) > 10.9 or at.Z < 63.01 or at.Z > 127.99, "crossed outside a court")
			end
			for j = 1, i - 1 do
				local otherAt = occupants[j].Kirtle.CFrame.Position - origin
				assert((at - otherAt).Magnitude > 4, "two carriers collided")
			end
			local l, r = person.LeftShoe, person.RightShoe
			local ly, ry = l.CFrame.Y - l.Size.Y / 2, r.CFrame.Y - r.Size.Y / 2
			assert(math.abs(math.min(ly, ry) - 0.6) < 0.002, "soles sank into or floated above StreetMain")
			leftHigh, rightHigh = math.max(leftHigh, ly), math.max(rightHigh, ry)
			local old = previous[i]
			local reach = if i == 1 or i == 4 then parcel(person, i == 4) else nil
			if old then
				local distance = (old.at - at).Magnitude
				assert(distance < dt * 10 + 0.25, "walker teleported")
				if routine and reach then
					assert((reach-old.reach).Magnitude < 0.23, "load snapped on departure")
					if reach.Z > 0.7 then
						assert(at.Z == 128 and person.Kirtle.CFrame.ZVector.X < -0.999, "goods raised away from market")
						local head = person.Head.CFrame
						if i == 1 and at.X == 11 and head.ZVector:Dot((person.BasketLoad.CFrame.Position-head.Position).Unit) > 0.94 then checks += 1 end
						if i == 4 and at.X == -11 and reach.Z > 1.25 and head.ZVector.X < -0.95 and head.ZVector.Z > 0.15 then offers += 1 end
					end
				end
				if routine and i ~= 3 and distance < 0.0001 and (at.Z == 63 or at.Z == 128) then
					if ly < 0.6001 and old.ly < 0.6001 then slip = math.max(slip,(l.CFrame.Position-old.left).Magnitude) end
					if ry < 0.6001 and old.ry < 0.6001 then slip = math.max(slip,(r.CFrame.Position-old.right).Magnitude) end
					if math.max(ly,ry) > 0.7 then steps += 1 end
				end
				-- Compare planted soles only during straight, uninterrupted strides.
				if routine and distance > dt * 5.9 and at.X == old.at.X and at.Z > 72 and at.Z < 117 then
					if ly < 0.601 and old.ly < 0.601 and ry > 0.61 and old.ry > 0.61 then
						assert((l.CFrame.Position - old.left).Magnitude < 0.005, "planted shoe skated")
						planted += 1
					end
					stride = math.max(stride, (l.CFrame.Position - r.CFrame.Position).Magnitude)
				end
			end
			previous[i] = { at = at, left = l.CFrame.Position, right = r.CFrame.Position, ly = ly, ry = ry, reach = reach }
		end
		local baker = occupants[3]
		assert(math.abs(baker.LoafOne.CFrame.Y - baker.BreadBoard.CFrame.Y - 0.225) < 0.001, "loaf left the tray")
		assert(baker.BreadBoard.CFrame.Y < baker.Head.CFrame.Y - 1, "platter covers the baker's face")
	end
	local away = { targetVillageId = other.id, status = "at_walls" }
	local watch = { targetVillageId = home.id, status = "approaching" }
	snapshot.watchReports = { away }
	villagers.update(snapshot, 10)
	local town = scene:FindFirstChild("VillageFolk")
	for _ = 1, 41 * 24 do frame(1 / 24, true) end
	print(("Market  corner slip %.4f studs, %d lifting frames, %d basket gaze frames, %d catch display frames"):format(slip,steps,checks,offers))
	assert(slip < 0.005 and steps > 90, "turn on a planted foot instead of sliding both boots")
	assert(checks >= 6 and offers >= 6, "missing market business")
	assert(planted > 50 and leftHigh > 0.85 and rightHigh > 0.85 and stride > 1.8, "no alternating strides")
	-- One warning among several, a partial withdrawal, a recall, then
	-- another warning before the square is repopulated.
	snapshot.watchReports = { away, watch }
	villagers.update(snapshot, 51)
	for _ = 1, 48 do frame(1 / 24, false) end
	snapshot.watchReports = {}
	villagers.update(snapshot, 53)
	for _ = 1, 24 do frame(1 / 24, false) end
	snapshot.watchReports = { watch }
	for i = 1, 14 * 24 do
		if i % 24 == 1 then villagers.update(snapshot, 54 + i / 24) end
		frame(1 / 24, false)
	end
	for _, person in occupants do
		local at = person.Kirtle.CFrame.Position - origin
		assert(at.Z < 61 and math.abs(math.abs(at.X) - 6) < 0.01, "failed to gather beside the keep")
	end
	snapshot.watchReports = {}
	villagers.update(snapshot, 69)
	for _ = 1, 18 * 24 do frame(1 / 24, false) end
	for _ = 1, 48 do frame(1 / 24, true) end
	assert(scene:FindFirstChild("VillageFolk") == town, "watch rebuilt the crowd")
	snapshot.watchReports = { watch, { targetVillageId = home.id, status = "at_walls" } }
	villagers.update(snapshot, 90)
	assert(not scene:FindFirstChild("VillageFolk") and not next(callbacks), "walkers at a besieged gate")
	snapshot.watchReports = nil
	villagers.update(nil, 91)
	print("PASS  paved courts, planted feet, loaded clearance, private watch, interrupted shelter and return")
end
walkTheStreet()

-- Check each market stop at full reach and with motion turned down.
-- A long frame can eat the whole next leg and end during a second stop.
local function marketInterruptions()
	for _, fish in {false,true} do
		local arrival = if fish then 1.2 + 129/6 + 2*1 + 2*0.35 + 2.5 else 65/6 + 2*0.35
		local hold = if fish then 0.75 else 1.75
		for _, interruption in {"missed","warning","quiet","toggle"} do
			guiService.ReducedMotionEnabled = interruption == "quiet"
			villagers.update(snapshot,0)
			local step = assert(next(callbacks))
			step(arrival + hold)
			local carrier = carriers()[if fish then 4 else 1]
			local start = carrier.Kirtle.CFrame.Position
			if interruption ~= "quiet" then assert(parcel(carrier,fish).Z > 0.8) end
			if interruption == "warning" then
				snapshot.watchReports = {{targetVillageId=home.id, status="approaching"}}
				villagers.update(snapshot,30)
				for n = 1, 9 do
					step(1/30)
					parcel(carrier,fish)
					if n == 1 then assert((carrier.Kirtle.CFrame.Position-start).Magnitude > 0.29, "load delayed escape") end
				end
				assert(math.abs(parcel(carrier,fish).Z) < 0.002, "raised goods during evacuation")
				snapshot.watchReports = nil
				villagers.update(snapshot,31)
				step(0.5)
				assert((carrier.Kirtle.CFrame.Position-start).Magnitude < 0.002)
			elseif interruption == "missed" then
				step(2.5-hold + 22/6 + 0.1)
				assert(math.abs((carrier.Kirtle.CFrame.Position-start).Magnitude - 22) < 0.002)
			else
				if interruption == "quiet" then assert(math.abs(parcel(carrier,fish).Z) < 0.002) end
				guiService.ReducedMotionEnabled = true
				for _ = 1, 9 do step(1/30) end
				assert(math.abs(parcel(carrier,fish).Z) < 0.002)
				guiService.ReducedMotionEnabled = false
				step(0.01) -- enabling motion mid-pause must not replay a missed offer
			end
			assert(math.abs(parcel(carrier,fish).Z) < 0.002, "stale gesture after interruption")
			if interruption == "toggle" then
				-- One lap later, motion is back and the next visit works.
				step(174/6 + 4*0.35 + 2*3.5 - 0.31)
				assert(parcel(carrier,fish).Z > 0.8, "motion never resumed")
			end
			villagers.update(nil,32)
			assert(not next(callbacks))
		end
	end
	print("PASS  basket and catch follow each wrist through warnings, skipped legs and reduced motion toggles")
end
marketInterruptions()

-- An all-clear reverses the route, not which leg is in the air.
-- Drop and reissue the warning without advancing time, then take a
-- single real step. Compare all four people, including carried loads.
local function turnBack()
	local watch = {targetVillageId=home.id,status="approaching"}
	local worst, peak = 0,0
	for _,hz in {30,60,120} do
		for _,seconds in {.80,.90,1.20} do
			villagers.update(snapshot,10)
			local step = assert(next(callbacks))
			step(3)
			snapshot.watchReports = {watch}
			villagers.update(snapshot,13)
			for _=1,math.round(seconds*hz) do step(1/hz) end
			local saved = {}
			for _,part in streetParts do saved[part] = part.CFrame end
			for _,active in {false,true,false} do
				snapshot.watchReports = if active then {watch} else nil
				villagers.update(snapshot,13+seconds)
				step(0)
				for part,before in saved do
					worst = math.max(worst,(part.CFrame.Position-before.Position).Magnitude)
					assert(part.CFrame.UpVector:Dot(before.UpVector)>.9999,"instant tilt on recall")
				end
			end
			step(1/hz)
			for part,before in saved do
				if part.Name=="LeftShoe" or part.Name=="RightShoe" then
					peak=math.max(peak,(part.CFrame.Position-before.Position).Magnitude*hz)
				end
			end
			villagers.update(nil,20)
			assert(not next(callbacks))
		end
	end
	print(("Watch reversal: %.5f studs at rest, %.2f studs/s peak first shoe step"):format(worst,peak))
	assert(worst<.002 and peak<24,"a withdrawn warning swapped the planted leg")
end
turnBack()

-- Interrupt a stride, either foot of a turn and each of the three
-- offers. Even a short warning may reverse before the first step lands.
local function firstWarning()
	local watch = { targetVillageId = home.id, status = "approaching" }
	local rise, first, last, resumed, cargo, started = 0, 0, 0, 0, 0, 0
	local samples = { 0.489, 3.912, 8.802, 9.291, 12.225, 13.55, 14.670, 17.604,
		21.027, 22.005, 28.851, 31.785, 35.697 }
	for _, hz in { 30, 60, 120 } do
		for _, at in samples do
			villagers.update(snapshot, 1)
			local step = assert(next(callbacks))
			step(at)
			local folk = carriers()
			local function sample(dt)
				local before = {}
				for i, part in streetParts do before[i] = part.CFrame end
				step(dt)
				local boot, load, all = 0, 0, 0
				for i, part in streetParts do
					local d = (part.CFrame.Position - before[i].Position).Magnitude
					all = math.max(all, d)
					if part.Name == "LeftShoe" or part.Name == "RightShoe" then
						boot = math.max(boot, d)
					elseif part.Name == "BreadBoard" or part.Name == "Basket" or part.Name == "FishCrate"
						or part.Name == "TimberBundle" then
						load = math.max(load, d)
					end
				end
				for _, person in folk do
					fitted(person)
					local l, r = person.LeftShoe, person.RightShoe
					local low = math.min(l.CFrame.Y - l.Size.Y/2, r.CFrame.Y - r.Size.Y/2)
					assert(math.abs(low - 0.6) < 0.002, "lost the paving during a warning")
				end
				parcel(folk[1], false)
				parcel(folk[4], true)
				return boot, load, all
			end

			snapshot.watchReports = { watch }
			villagers.update(snapshot, 1 + at)
			local _, _, instant = sample(0)
			rise = math.max(rise, instant)
			local root = folk[2].Kirtle.CFrame.Position
			local foot = sample(1/hz)
			first = math.max(first, foot * hz)
			if (root - folk[2].Kirtle.CFrame.Position).Magnitude > 8/hz then started += 1 end
			sample(0.18)
			snapshot.watchReports = nil
			villagers.update(snapshot, 1 + at + 1/hz + 0.18)
			-- Straddle the last ten microseconds of the return. Rewinding
			-- the interrupted turn here used to pop one boot off the paving.
			sample((1/hz + 0.18) * 9/7 - 0.00001)
			local _, _, change = sample(0.00002)
			last = math.max(last, change)
			local shoe, load = sample(1/hz)
			resumed = math.max(resumed, shoe * hz)
			cargo = math.max(cargo, load * hz)
			villagers.update(nil, 60)
			assert(not next(callbacks))
		end
	end
	print(("First warning  %d starts, %.6f arrival, %.6f return, %.3f first step, %.3f resume, %.3f cargo")
		:format(started, rise, last, first, resumed, cargo))
	assert(rise < 0.002 and last < 0.002, "a warning reset an interrupted pose")
	assert(started == #samples * 3 and first < 20, "a warning delayed or snapped the first step")
	assert(resumed < 24 and cargo < 17, "snapped back to the route after a brief warning")
end
firstWarning()
-- Two warnings interrupt the last step before the workman reaches
-- the stall. Start the pivot from his actual facing after the return.
local function interruptedCorner()
	local watch = { targetVillageId = home.id, status = "approaching" }
	for _, hz in { 30, 60, 120 } do
		local dt, now = 1 / hz, 1
		villagers.update(snapshot, now)
		local step = assert(next(callbacks))
		local function advance(seconds, warned)
			snapshot.watchReports = if warned then { watch } else nil
			villagers.update(snapshot, now)
			local whole = math.floor(seconds * hz)
			for _ = 1, whole do step(dt) end
			if seconds > whole * dt then step(seconds - whole * dt) end
			now += seconds
		end
		advance(8.708362, false)
		advance(1.33, true)
		advance(1.33 * 9/7 * 0.4, false)
		advance(0.015, true)
		advance((1.33 * 0.6 + 0.015) * 9/7 + 0.000001, false)
		local worst, load = 0, 0
		for _ = 1, hz do
			local before = {}
			for i, part in streetParts do before[i] = part.CFrame.Position end
			step(dt)
			for i, part in streetParts do
				local speed = (part.CFrame.Position - before[i]).Magnitude * hz
				worst = math.max(worst, speed)
				if part.Name == "TimberBundle" then load = math.max(load, speed) end
			end
		end
		print(("Interrupted corner  %d Hz, %.3f peak, %.3f timber"):format(hz, worst, load))
		assert(worst < 24 and load > 0 and load < 17, "resumed a turn from the wrong heading")
		villagers.update(nil, now + 2)
		assert(not next(callbacks))
	end
end
interruptedCorner()


-- A whole return journey can finish outside the camera radius. A fresh
-- alarm there must start at each errand, even while the last pose is stale.
local function repeatAlarm()
	local function advance(dt: number)
		for fn in callbacks do fn(dt) end
	end
	local watch = { targetVillageId = home.id, status = "approaching" }
	local first = {}
	villagers.update(snapshot, 3897)
	advance(3) -- start from mid-stride, away from the spawn points
	snapshot.watchReports = { watch }
	villagers.update(snapshot, 3900)
	advance(1)
	for i, part in streetParts do
		if part.Name == "Kirtle" then first[i] = part.CFrame.Position end
	end
	advance(15)
	world.CurrentCamera = { CFrame = rb.CFrame.new(400, 5, 5000) }
	snapshot.watchReports = {}
	villagers.update(snapshot, 3916)
	local before = moves.VillageFolk
	advance(20)
	assert(moves.VillageFolk == before, "off-camera withdrawal moved parts")
	snapshot.watchReports = { watch }
	villagers.update(snapshot, 3936)
	world.CurrentCamera = nil
	advance(1)
	local seen = 0
	for i, at in first do
		seen += 1
		assert((streetParts[i].CFrame.Position - at).Magnitude < 0.01, "second alarm did not start from the errand")
	end
	assert(seen == 4)
	advance(15)
	for i in first do
		local at = streetParts[i].CFrame.Position - rb.Vector3.new(400, 0, 800)
		assert(at.Z < 61 and math.abs(math.abs(at.X) - 6) < 0.01, "second alarm left a walker in the market")
	end
	snapshot.watchReports = nil
	villagers.update(nil, 3952)
	assert(not next(callbacks) and #scene:GetChildren() == 0)
	print("PASS  repeat alarm after off-camera withdrawal, all four return to cover")
end

local function show(at: number, folk: boolean, horses: boolean)
	villagers.update(snapshot, at)
	herd.update(snapshot)
	local n = (if folk then 1 else 0) + (if horses then 1 else 0)
	assert(#scene:GetChildren() == n, "duplicate or orphaned town detail")
	assert((scene:FindFirstChild("VillageFolk") ~= nil) == folk, "wrong square")
	assert((scene:FindFirstChild("PaddockHerd") ~= nil) == horses, "wrong paddock")
	table.clear(moves)
	local count = 0
	for tick in callbacks do
		count += 1
		tick(0.5)
	end
	assert(count == n and (moves.VillageFolk or 0) == (if folk then 1 else 0), "villagers never walked")
	assert((moves.PaddockHerd or 0) == (if horses then 1 else 0), "paddock failed to move")
end
show(100, true, true)
local street = scene:FindFirstChild("VillageFolk")
local stable = scene:FindFirstChild("PaddockHerd")
local start = lead
show(101, true, true)
assert((lead - start).Magnitude > 0.1, "a heartbeat must advance the walker")
for i = 2, 60 do show(100 + i, true, true) end
assert(street == scene:FindFirstChild("VillageFolk") and stable == scene:FindFirstChild("PaddockHerd"))
snapshot.battleSessions = { { status = "open", defenderVillageId = other.id } }
show(170, true, true)
snapshot.battleSessions[1].defenderVillageId = home.id
show(171, false, true)
show(172, false, true)
snapshot.battleSessions = {}
show(173, true, true)
home.realmOfPower = 990
show(174, false, true)
local online = snapshot
snapshot = nil
show(175, false, false)
snapshot = online
show(176, false, true)
show(3773, false, true)
show(3774, true, true)
home.realmOfPower = 980
show(3774.5, true, true) -- reconnect must also preserve the cooldown
home.horses = 0
show(3775, true, false)
home.kingdomId, other.kingdomId = "them", "ours"
show(3776, true, true)
assert(math.abs(lead.X - 2400) < 200, "the old capital's street survived a transfer")
other.realmOfPower = 90
show(3777, false, true)
other.kingdomId, home.kingdomId = "them", "ours"
show(3778, true, false)
home.kingdomId = "them"
show(3779, false, false)
home.kingdomId, home.horses = "ours", 12
show(3780, true, true)
snapshot = nil
show(3781, false, false)
print("PASS  owner streets, paddock, 60 refreshes, siege, mourning, new capital and cleanup")

snapshot = online
show(3800, true, true)
for i, axis in { "x", "y" } do
	local oldStreet, oldStable = scene:FindFirstChild("VillageFolk"), scene:FindFirstChild("PaddockHerd")
	local before, grazing = lead, horse
	home[axis] += 1
	show(3800 + i, true, true)
	local delta = if axis == "x" then rb.Vector3.new(400, 0, 0) else rb.Vector3.new(0, 0, 400)
	assert((lead - before - delta).Magnitude < 0.01, "walkers stayed behind after capital moved")
	assert((horse - grazing - delta).Magnitude < 0.01, "herd stayed behind after capital moved")
	assert(oldStreet.Parent == nil and oldStable.Parent == nil, "old town still rendered")
end
home.x, home.y = 1, 2
show(3803, true, true)
home.realmOfPower = 970
show(3804, false, true)
snapshot = nil
show(3805, false, false)
snapshot = online
snapshot.world.id = "second"
show(3806, true, true) -- same capital ID in a new world
home.realmOfPower = 960
show(3807, false, true)
snapshot.kingdom.id, home.kingdomId = "new", "new"
show(3808, true, true) -- same capital ID under a new owner
snapshot.kingdom.id, home.kingdomId = nil, nil
show(3809, false, false)
snapshot.kingdom.id, home.kingdomId = "ours", "ours"
show(3810, true, true)
snapshot = nil
show(3811, false, false)
snapshot = online
home.realmOfPower = 950
show(3812, true, true) -- a loss across a gap is not one observed step
home.y = nil
show(3813, false, false)
home.y = 2
print("PASS  same-ID capital moved on both axes, mourning scoped to world and owner")
repeatAlarm()
