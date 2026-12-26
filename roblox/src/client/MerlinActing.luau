--!strict
-- The scholar on the high street. Only the installed local copy moves.
-- The prompt, mantle, coat and boots stay where MerlinWayfarer put them.
local Acting = {}
local gui = game:GetService("GuiService")
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local count: {[string]: number} = {
	Boot=2, Robe=1, Hem=1, Coat=1, Belt=1, Cloak=1, Mantle=1, SunPin=1,
	Hood=1, Face=1, HoodFold=1, Eye=2, Brow=2, BeardLock=2, Nose=1, Whiskers=1,
	Sleeve=2, Pages=1, LeatherCover=1, BookHand=1, Forearm=1, Grip=1,
	RowanStaff=1, BrassBand=1, Fork=2, Amber=1,
}
local still: {[string]: boolean} = {Boot=true, Robe=true, Hem=true, Coat=true, Belt=true, Cloak=true, Mantle=true, SunPin=true}
local book: {[string]: boolean} = {Pages=true, LeatherCover=true, BookHand=true}
local staff: {[string]: boolean} = {RowanStaff=true, BrassBand=true, Fork=true, Amber=true}

type PoseSet = {
	whole: {BasePart}, parts: {BasePart}, localPose: {CFrame}, frames: {CFrame},
	originals: {BasePart}, offsets: {CFrame},
}
type Rig = {
	gallery: any?, display: PoseSet?,
	model: Model, detail: Model, anchor: CFrame, prompt: ProximityPrompt,
	whole: {BasePart}, parts: {BasePart}, rest: {CFrame}, localPose: {CFrame}, frames: {CFrame},
	sleeve: BasePart, shoulder: Vector3, elbow: Vector3, reach: number, radius: number,
	wrist: CFrame, cuff: CFrame, paper: BasePart, leaves: {BasePart},
	foot: CFrame, grip: CFrame, yaw: number, pitch: number, page: number, alarm: number,
}

local function rigFor(detail: Model, model: Model, mantle: BasePart): Rig?
	local prompt = mantle:FindFirstChild("MeetMerlin")
	if not prompt or not prompt:IsA("ProximityPrompt") or model.PrimaryPart ~= mantle then return nil end
	-- A partially copied hood, second arm of the wrong side or missing
	-- prop is left static. Try again after the next delivery.
	local remaining: {[string]: number} = table.clone(count)
	local whole, parts, rest, localPose = {}, {}, {}, {}
	local anchor = mantle.CFrame
	local sleeve, forearm, foot, grip, cuff, paper
	for _, part in model:GetChildren() do
		local name = part.Name
		if not remaining[name] or remaining[name] <= 0 or not part:IsA("BasePart")
			or not part.Anchored or part.CanCollide or part.CanQuery or part.CanTouch then return nil end
		remaining[name] -= 1
		table.insert(whole, part)
		if still[name] then continue end
		local pose = anchor:ToObjectSpace(part.CFrame)
		if name == "Sleeve" and pose.X < 0 then
			if sleeve then return nil end
			sleeve = part
		elseif name == "Sleeve" then cuff = pose * cf(0,0,-part.Size.Z/2)
		elseif name == "Pages" then paper = part
		elseif name == "Forearm" then forearm = part
		elseif name == "RowanStaff" then foot = pose * cf(0, -part.Size.Y / 2, 0)
		elseif name == "Grip" then grip = pose end
		table.insert(parts, part)
		table.insert(rest, part.CFrame)
		table.insert(localPose, pose)
	end
	for _, n in remaining do if n ~= 0 then return nil end end
	if not sleeve or not forearm or not foot or not grip or not cuff or not paper then return nil end
	local upper = anchor:ToObjectSpace(sleeve.CFrame)
	local reach = sleeve.Size.Z
	return {
		model=model, detail=detail, anchor=anchor, prompt=prompt,
		whole=whole, parts=parts, rest=rest, localPose=localPose, frames={},
		sleeve=sleeve, shoulder=upper:PointToWorldSpace(v(0,0,reach/2)),
		elbow=upper:PointToWorldSpace(v(0,0,-reach/2)), reach=reach, radius=forearm.Size.Z,
		wrist=cf(cuff.Position), cuff=cuff, paper=paper, leaves={},
		foot=foot, grip=grip, yaw=0, pitch=0, page=0, alarm=0,
	}
end

-- Fold from the inside edge of the existing page block. The small marks
-- are raised strokes on the paper, with no surface GUI or external image.
local rgb = Color3.fromRGB
local ink, red, gilt = rgb(60,44,46), rgb(148,43,35), rgb(227,161,62)
local spine = cf(-0.385,0,-0.16)
local function ease(x: number): number
	local t = math.clamp(x, 0, 1)
	return t * t * (3 - 2*t)
end
local function trimBook(rig: Rig, keep: number)
	for i = #rig.leaves, keep+1, -1 do
		rig.leaves[i]:Destroy()
		table.remove(rig.leaves, i)
	end
end
local function openBook(rig: Rig, arm: CFrame, lift: number)
	if lift <= 0 then trimBook(rig, 0); return end
	local paper = rig.paper
	local i = 0
	local function piece(name: string, size: Vector3, at: CFrame, colour: Color3)
		i += 1
		local part = rig.leaves[i]
		if not part then
			part = Instance.new("Part")
			table.insert(rig.leaves, part)
			part.Name, part.Anchored, part.Archivable = name, true, false
			part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
			part.Size, part.Color, part.Material = size, colour, Enum.Material.SmoothPlastic
			part.CFrame, part.Parent = at, paper
		else
			part.CFrame = at
		end
		-- The sculpted sleeve includes its own folded cuff. This also
		-- handles a swap that completed while the book was already open.
		if name == "Cuff" and rig.display then part.Transparency = 1 end
	end
	-- Extend the lining as the wrist rolls over the square sleeve end.
	local cuff = rig.anchor * arm * rig.cuff * cf(0,0,0.13 - 0.20 * ease(lift/0.24))
	piece("Cuff", v(0.54,0.54,0.25), cuff, rgb(85,97,139))
	local fold = ease((rig.page - 0.43) / 0.57)
	if fold <= 0 then trimBook(rig, 1); return end
	local bound = paper.CFrame * spine
	local leaf = bound * turn(0, 2.72 * fold, 0)
	piece("Binding", v(0.087,1.03,0.14), bound, red)
	piece("FacingPage", v(0.77,0.93,0.12), leaf * cf(0.385,0,-0.078), paper.Color)
	piece("FacingBoard", v(0.85,1.03,0.065), leaf * cf(0.385,0,-0.165), red)
	piece("SunSeal", v(0.18,0.18,0.026), leaf * cf(0.39,0.20,-0.012) * turn(0,0,0.785), red)
	piece("Verse", v(0.54,0.047,0.026), leaf * cf(0.39,-0.05,-0.012), ink)
	piece("Verse", v(0.36,0.047,0.026), leaf * cf(0.48,-0.205,-0.012), ink)
	piece("Rubric", v(0.38,0.06,0.025), bound * cf(0.31,0.225,0.028), red)
	piece("Verse", v(0.53,0.047,0.025), bound * cf(0.385,0.04,0.028), ink)
	piece("Verse", v(0.45,0.047,0.025), bound * cf(0.345,-0.12,0.028), ink)
	piece("Clasp", v(0.095,0.17,0.22), leaf * cf(0.785,-0.04,-0.11), gilt)
	piece("Clasp", v(0.095,0.17,0.32), bound * cf(0.785,-0.04,0.192), gilt)
end

local neck, shoulder = cf(0, 0.59, 0), cf(1, 0, 0)
local function pose(rig: Rig, world: Workspace, eye: Vector3, watch: boolean, dt: number)
	local time = world:GetServerTimeNow()
	local localEye = rig.anchor:PointToObjectSpace(eye)
	local distance = math.sqrt(localEye.X^2 + localEye.Z^2)
	-- His face points along local +Z. A passer behind his shoulder doesn't
	-- pull his head round. A watch always takes precedence over the visitor.
	local glance = distance < 14 and localEye.Z > 0.5
	local read = if watch or glance then 0 else math.clamp(0.55 + math.sin(time * 0.59), 0, 1)
	local yaw = read * 0.48
	local pitch = read * 0.59
	if watch then
		-- The road runs south through the gate. Never aim at an army.
		local road = rig.anchor:VectorToObjectSpace(v(0,0,1))
		yaw, pitch = math.atan2(road.X, road.Z), -0.055
	elseif glance then
		yaw = math.clamp(math.atan2(localEye.X, localEye.Z), -0.72, 0.72)
		pitch = math.clamp(math.atan2(1 - localEye.Y, distance), -0.14, 0.21)
	end
	local blend = 1 - math.exp(-math.min(dt, 0.12) * 5)
	rig.yaw += (yaw - rig.yaw) * blend
	rig.pitch += (pitch + 0.012 * math.sin(time * 1.9) - rig.pitch) * blend
	local step = math.min(dt, 0.12)
	rig.page += math.clamp(read - rig.page, -1.8 * step, 1.4 * step)
	rig.alarm += ((if watch then 1 else 0) - rig.alarm) * blend * (if watch then 0.60 else 0.35)
	local alarm = rig.alarm
	-- Lean over the open pages as the chin dips, keeping the beard
	-- clear of the collar. A level or upward glance stays at the pivot.
	local bend = math.max(0, rig.pitch)
	local head = neck * turn(0, rig.yaw, 0) * turn(rig.pitch, 0, 0) * neck:Inverse()
		* cf(-0.23*bend, 0, 0.86*bend)
	-- Raise the closed book clear of the mantle before unfolding. Reverse
	-- the same motion from any point when a visitor or the watch interrupts.
	local lift = ease(rig.page / 0.74)
	local arm = shoulder * turn(-1.28 * lift + 0.05 * alarm, -0.09 * lift, 0) * shoulder:Inverse()
	local pages = arm * rig.wrist * turn(3.21 * lift,0,0) * rig.wrist:Inverse()
	-- Tip the sun forward from the planted staff. As the hand slides
	-- down the shaft, intersect the two fixed arm lengths at the elbow.
	local shaft = rig.foot * turn(0.17 * alarm, 0, -0.08 * alarm) * rig.foot:Inverse()
	local hand = shaft * rig.grip * cf(0, -0.19 * alarm, 0)
	local a, b = rig.shoulder, hand.Position
	local axis, span = (b-a).Unit, (b-a).Magnitude
	local along = (rig.reach^2 - rig.radius^2 + span^2) / (2 * span)
	local elbowBend = rig.elbow - a
	local normal = (elbowBend - axis * elbowBend:Dot(axis)).Unit
	local joint = a + axis * along + normal * math.sqrt(math.max(0, rig.reach^2 - along^2))
	local costume = rig.display
	local display = costume or rig
	for i, visible in display.parts do
		-- Preserve each joint identity, especially the two sleeves. A
		-- bounds offset belongs to the final pose, never the arm solver.
		local part = if costume then costume.originals[i] else visible
		local name, rest = part.Name, display.localPose[i]
		local relative
		if part == rig.sleeve then relative = CFrame.lookAt((a + joint)/2, joint)
		elseif name == "Forearm" then relative = CFrame.lookAt((joint + b)/2, b)
		elseif name == "Grip" then relative = hand
		elseif staff[name] then relative = shaft * rest
		elseif name == "Sleeve" then relative = arm * rest
		elseif book[name] then relative = pages * rest
		else relative = head * rest end
		local offset = costume and costume.offsets[i]
		local frame = rig.anchor * relative
		display.frames[i] = if offset then frame * offset else frame
	end
	world:BulkMoveTo(display.parts, display.frames, Enum.BulkMoveMode.FireCFrameChanged)
	openBook(rig, arm, lift)
end

-- Use the same village-specific, already delivered warnings as the residents.
function Acting.warning(snapshot: any, id: string): boolean
	for _, report in snapshot.watchReports or {} do
		if report.targetVillageId == id and (report.status == "approaching" or report.status == "at_walls") then return true end
	end
	for _, battle in snapshot.battleSessions or {} do
		if battle.status == "open" and battle.defenderVillageId == id then return true end
	end
	return false
end

-- installPrivateDetail may already have destroyed the old publication.
-- A lost limb must not prevent restoring the rest or binding a new copy.
local function restore(part: BasePart, model: Model, detail: Model, rest: CFrame)
	if model.Parent and model.Parent ~= detail then return end
	if part.Parent == model or not part.Parent then part.CFrame = rest end
end

function Acting.start(run: RunService, world: Workspace, details: {[string]: Model}, player: Player, current: () -> any)
	-- Optional Studio artwork never waits for a module on the live path.
	local gallery: any = nil
	if run.IsStudio and run:IsStudio() then
		local module = script.Parent:FindFirstChild("MerlinGallery")
		if module then
			local ok, loader = pcall(require, module)
			if ok and type(loader) == "table" and type(loader.start) == "function" then gallery = loader end
		end
	end
	local active: Rig? = nil
	local seen, mine, watch = nil :: any, nil :: any, false
	local function clear()
		local old = active
		active, seen, mine, watch = nil, nil, nil, false
		if old then
			trimBook(old, 0)
			if old.gallery then pcall(old.gallery.stop) end
			for i, part in old.parts do pcall(restore, part, old.model, old.detail, old.rest[i]) end
		end
	end
	local function update(dt: number)
		local snapshot, camera, character = current(), world.CurrentCamera, player.Character
		local folder = world:FindFirstChild("Settlements")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local kingdom = snapshot and snapshot.kingdom and snapshot.kingdom.id
		if not camera or not folder or not character or not character.Parent or not root or not root:IsA("BasePart") or gui.ReducedMotionEnabled
			or type(kingdom) ~= "string" or kingdom == "" or not snapshot.world then clear(); return end
		for id, detail in details do
			if id == "" or detail.Parent ~= folder or detail:GetAttribute("VillageId") ~= id
				or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail" or detail:GetAttribute("Foreign") ~= false
				or detail:GetAttribute("OwnerUserId") ~= player.UserId or detail:GetAttribute("PrivatePlayerGuiSource") then continue end
			local model = detail:FindFirstChild("Merlin")
			local mantle = model and model:FindFirstChild("Mantle")
			if not model or not model:IsA("Model") or not mantle or not mantle:IsA("BasePart")
				or (mantle.CFrame.Position - root.CFrame.Position).Magnitude > 55
				or (mantle.CFrame.Position - camera.CFrame.Position).Magnitude > 80 then continue end
			local rig = active
			if rig and (rig.detail ~= detail or rig.model ~= model or rig.prompt.Parent ~= mantle or model.PrimaryPart ~= mantle or rig.anchor ~= mantle.CFrame) then
				clear()
				rig = nil
			end
			if snapshot ~= seen or not mine or mine.id ~= id then
				seen, mine = snapshot, nil
				for _, village in snapshot.world.villages or {} do
					if village.id == id then mine = village; break end
				end
				watch = Acting.warning(snapshot, id)
			end
			if not mine or mine.kingdomId ~= kingdom then clear(); return end
			if not rig then
				rig = rigFor(detail, model, mantle)
				if not rig then return end
				active = rig
				if gallery then
					local ok, session = pcall(gallery.start, rig)
					if ok then rig.gallery = session end
				end
			end
			local display = rig.display or rig
			for _, part in display.whole do
				if part.Parent ~= model or not part.Anchored then clear(); return end
			end
			for _, part in rig.leaves do
				if part.Parent ~= rig.paper or not part.Anchored then clear(); return end
			end
			-- Only this validated heartbeat may exchange art. The async
			-- worker never parents anything, even on a delayed completion.
			if rig.gallery and not rig.display and rig.gallery.ready then
				local success, visible = pcall(rig.gallery.install)
				if success and visible then
					rig.display = visible
				else
					pcall(rig.gallery.stop)
					rig.gallery = nil
				end
			end
			local head = character and character:FindFirstChild("Head")
			local eye = if head and head:IsA("BasePart") then head.CFrame.Position else root.CFrame.Position + v(0,1.5,0)
			pose(rig, world, eye, watch, dt)
			return
		end
		if active or seen then clear() end
	end
	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then connection:Disconnect(); connection = nil end
		clear()
	end
	connection = run.Heartbeat:Connect(function(dt)
		elapsed += dt
		local interval = if active then 1/15 else 0.4
		if elapsed < interval then return end
		local step = elapsed
		elapsed = if active then elapsed % interval else 0
		local ok, reason = pcall(update, step)
		if not ok then
			stop()
			warn("[World] Merlin at rest: " .. tostring(reason))
		end
	end)
	return stop
end

return Acting
