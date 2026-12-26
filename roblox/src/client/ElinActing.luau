--!strict
-- Captain Elin holds the hinge by its straight leaf. Only the local copy
-- acts. Its breastplate and the prompt on it never join the moving batch.
local Acting = {}
local gui = game:GetService("GuiService")
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local count: {[string]: number} = {
	Boot=2, Greave=2, Gambeson=1, Breastplate=1, Belt=1, Cloak=1, Pauldrons=1,
	Face=1, Helm=1, Brim=1, Braid=1, Eye=2, Nose=1,
	ShieldArm=1, ShieldRim=1, ShieldFace=1, ShieldBoss=1,
	Sleeve=1, Vambrace=1, Glove=1, HingeLeaf=1, BentHinge=1, HingePin=1,
}
local fixed: {[string]: boolean} = {
	Boot=true, Greave=true, Gambeson=true, Breastplate=true, Belt=true, Cloak=true, Pauldrons=true,
}
local shield: {[string]: boolean} = {ShieldRim=true, ShieldFace=true, ShieldBoss=true}
local held: {[string]: boolean} = {Glove=true, HingeLeaf=true, BentHinge=true, HingePin=true}

type Rig = {
	model: Model, detail: Model, anchor: CFrame, prompt: ProximityPrompt,
	still: {BasePart}, parts: {BasePart}, rest: {CFrame}, localPose: {CFrame}, poses: {CFrame},
	shoulder: Vector3, elbow: Vector3, hand: Vector3, joint: Vector3, wrist: Vector3,
	offer: number, alert: number, yaw: number, pitch: number, near: boolean,
	asked: boolean?, returnedAt: number?, lean: number?,
	gallery: any?, display: {BasePart}?, offsets: {[number]: CFrame}?,
}

local function inert(part: BasePart): boolean
	return part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery
end

local function bind(detail: Model, model: Model, chest: BasePart): Rig?
	local prompt = chest:FindFirstChild("TrainDefense")
	if not prompt or not prompt:IsA("ProximityPrompt") or chest ~= model.PrimaryPart then return nil end
	local names = table.clone(count)
	local parts, rest, poses, still = {}, {}, {}, {}
	local anchor = chest.CFrame
	local shoulder, elbow, palm, reach, socket, wrist
	for _, part in model:GetChildren() do
		local key = part.Name
		if not names[key] or names[key] <= 0 or not part:IsA("BasePart") or not inert(part) then return nil end
		names[key] -= 1
		if fixed[key] then table.insert(still, part); continue end
		local at = anchor:ToObjectSpace(part.CFrame)
		if key == "Sleeve" then
			shoulder = at:PointToWorldSpace(v(0,0,part.Size.Z/2))
			elbow = at:PointToWorldSpace(v(0,0,-part.Size.Z/2))
		elseif key == "Glove" then palm = at.Position
		elseif key == "ShieldArm" then
			socket = at:PointToWorldSpace(v(0,0,part.Size.Z/2))
			reach = part.Size.Z
		elseif key == "ShieldRim" then
			-- Seat the sleeve tip inside the back of the boss. The old
			-- endpoint stopped short of the centre of the round shield.
			wrist = at:PointToWorldSpace(v(part.Size.X/3,0,0))
		end
		table.insert(parts, part)
		table.insert(rest, part.CFrame)
		table.insert(poses, at)
	end
	for _, amount in names do if amount ~= 0 then return nil end end
	if not shoulder or not elbow or not palm or not wrist or not reach or not socket then return nil end
	local joint = wrist + (socket-wrist).Unit * reach
	if (joint-socket).Magnitude > 0.16 then return nil end
	return {
		model=model, detail=detail, anchor=anchor, prompt=prompt, still=still,
		parts=parts, rest=rest, localPose=poses, poses={},
		shoulder=shoulder, elbow=elbow, hand=palm, joint=joint, wrist=wrist,
		offer=0, alert=0, yaw=0, pitch=0, near=false,
	}
end

local function ease(x: number): number
	local t = math.clamp(x,0,1)
	return t*t*(3-2*t)
end

local function pivot(center: Vector3, rotation: CFrame): CFrame
	return cf(center) * rotation * cf(-center)
end

-- One prompt-bound answer per return. Check only after the owner, costume
-- and camera gates. A closed table may re-enable this same installed prompt.
type Welcome = (ProximityPrompt) -> boolean
local function acknowledge(rig: Rig, root: BasePart, look: boolean, t: number, welcome: Welcome): number?
	if not look or (root.CFrame.Position-rig.anchor.Position).Magnitude > rig.prompt.MaxActivationDistance then
		rig.returnedAt = nil
		return nil
	end
	if not rig.asked then
		rig.asked = true
		local ok, accepted = pcall(welcome, rig.prompt)
		if ok and accepted == true then rig.returnedAt = t end
	end
	local start = rig.returnedAt
	if not start then return nil end
	local age = t - start
	if age >= 0 and age < 1.9 then return age end
	rig.returnedAt = nil
	return nil
end

local function perform(rig: Rig, world: Workspace, eye: Vector3, danger: boolean, dt: number,
	root: BasePart, welcome: Welcome?)
	local t = world:GetServerTimeNow()
	local point = rig.anchor:PointToObjectSpace(eye)
	local range = math.sqrt(point.X^2 + point.Z^2)
	rig.near = point.Z > (if rig.near then 0.4 else 1.0) and range < (if rig.near then 13.5 else 12)
	local look = rig.near and rig.prompt.Enabled and not danger
	local step = math.min(dt,0.10)
	local age: number? = nil
	if welcome then
		if rig.asked and not rig.prompt.Enabled then rig.asked = nil end
		if rig.returnedAt or (look and not rig.asked) then age = acknowledge(rig, root, look, t, welcome) end
	end
	-- The eyes lead the original arm movement. No extra reach or new grip.
	local target = if look and (not age or age >= 0.18) then 1 else 0
	rig.offer += math.clamp(target-rig.offer, -step*1.7, step*1.45)
	rig.alert += math.clamp((if danger then 1 else 0)-rig.alert, -step*1.1, step*1.84)
	-- Clear the bent ironwork to her right before the shield rises.
	-- Reverse in the same order when an alert is withdrawn halfway.
	local tuck = ease(rig.alert/0.85)
	local brace = ease((rig.alert-0.28)/0.72)
	local lift = math.min(ease(rig.offer),1-tuck)
	local idle = 1 - lift - tuck
	local yaw, pitch = 0.13*math.sin(t*0.48), 0.14 + 0.03*math.sin(t*0.85)
	if danger then
		-- Face the gate, never a march or another player's position.
		local south = rig.anchor:VectorToObjectSpace(v(0,0,1))
		yaw, pitch = math.atan2(south.X,south.Z), -0.055
	elseif look then
		yaw = math.clamp(math.atan2(point.X,point.Z),-0.64,0.64)
		pitch = math.clamp(math.atan2(1.39-point.Y,range),-0.12,0.18)
		if age then
			-- Study the brass pin as it comes up, meet the visitor's
			-- gaze again, then give one small nod with the iron still held.
			local study = 1 - ease((age - 0.73)/0.27)
			yaw += (0.17 - yaw) * study
			pitch += (0.26 - pitch) * study
			local nod = ease((age - 1.25)/0.20) * (1 - ease((age - 1.54)/0.24))
			pitch += (0.22 - pitch) * nod
		end
	end
	local blend = 1-math.exp(-6*step)
	rig.yaw += math.clamp((yaw-rig.yaw)*blend,-2.35*step,2.35*step)
	rig.pitch += (pitch-rig.pitch)*blend
	-- Lift the plait off the shoulder when she turns toward her free
	-- hand. A small forward lean keeps it clear during the deeper dip.
	local tilt = if rig.yaw > 0.13 then math.min((rig.yaw-0.13)*0.8, 0.21) else 0
	local head = pivot(v(0,0.83,0.03), turn(0,rig.yaw,0)*turn(rig.pitch,0,tilt))
	if age or rig.lean then
		local before = rig.lean or 0
		local lean = math.clamp(if age then math.max(0,rig.pitch)*0.80 else 0,
			before - step*0.90, before + step*1.35)
		rig.lean = if lean > 0 then lean else nil
		head = cf(0,0,lean) * head
	end

	-- The elbow moves with the shoulder. Give the forearm and wrist their
	-- own rotations about the two new joint positions, never a sliding hand.
	local upper = pivot(rig.shoulder, turn(-0.82*lift + 0.04*tuck, 0, 0.25*tuck))
	local elbow = upper:PointToWorldSpace(rig.elbow)
	local fore = cf(elbow) * turn(-0.18*lift + 0.48*tuck + 0.025*idle*math.sin(t*1.5),
		0.14*tuck, 0) * cf(-rig.elbow)
	local grip = fore * pivot(rig.hand, turn(0.09*lift, 0.22*rig.yaw*lift + 0.20*idle, 0.08*idle + 0.54*tuck - 0.08*lift))
	local wrist = rig.joint + turn(-0.64*brace, -0.08*brace, 0):VectorToWorldSpace(rig.wrist-rig.joint)
	local arm = CFrame.lookAt((rig.joint+wrist)/2, wrist)
	local guard = cf(wrist) * turn(-0.05*brace,-0.18*brace,0) * cf(-rig.wrist)
	for i, part in rig.parts do
		local name, at = part.Name, rig.localPose[i]
		local frame
		if name == "ShieldArm" then frame = arm
		elseif shield[name] then frame = guard * at
		elseif name == "Sleeve" then frame = upper * at
		elseif name == "Vambrace" then frame = fore * at
		elseif held[name] then frame = grip * at
		else frame = head * at end
		local offset = rig.offsets and rig.offsets[i]
		rig.poses[i] = rig.anchor * (if offset then frame * offset else frame)
	end
	world:BulkMoveTo(rig.display or rig.parts, rig.poses, Enum.BulkMoveMode.FireCFrameChanged)
end

local function restore(model: Model, detail: Model, part: BasePart, at: CFrame)
	if model.Parent and model.Parent ~= detail then return end
	if part.Parent == model or not part.Parent then part.CFrame = at end
end

local function intact(rig: Rig): boolean
	for _, part in rig.still do
		local shown = if rig.display and part.Name == "Pauldrons" and rig.gallery and rig.gallery.pauldrons
			then rig.gallery.pauldrons else part
		if shown.Parent ~= rig.model or not inert(shown) then return false end
	end
	for _, part in rig.display or rig.parts do
		if part.Parent ~= rig.model or not inert(part) then return false end
	end
	return true
end

function Acting.start(run: RunService, world: Workspace, details: {[string]: Model}, player: Player,
	current: () -> any, warning: (any, string) -> boolean, welcome: Welcome?)
	local gallery: any = nil
	if run.IsStudio and run:IsStudio() then
		local module = script.Parent:FindFirstChild("ElinGallery")
		if module then
			local ok, loader = pcall(require, module)
			if ok and type(loader) == "table" and type(loader.start) == "function" then gallery = loader end
		end
	end
	local rig: Rig? = nil
	local seen, village, danger = nil :: any, nil :: any, false
	local function clear()
		local old = rig
		rig, seen, village, danger = nil, nil, nil, false
		if not old then return end
		if old.gallery then pcall(old.gallery.stop) end
		for i, part in old.parts do pcall(restore, old.model, old.detail, part, old.rest[i]) end
	end

	local function update(dt: number)
		local snapshot, camera, character = current(), world.CurrentCamera, player.Character
		local folder = world:FindFirstChild("Settlements")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local kingdom = snapshot and snapshot.kingdom and snapshot.kingdom.id
		if not camera or camera.CameraType ~= Enum.CameraType.Custom or gui.ReducedMotionEnabled
			or not folder or not character or not character.Parent or not root or not root:IsA("BasePart")
			or type(kingdom) ~= "string" or kingdom == "" or not snapshot.world then clear(); return end
		for id, detail in details do
			if id == "" or detail.Parent ~= folder or detail:GetAttribute("VillageId") ~= id
				or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail" or detail:GetAttribute("Foreign") ~= false
				or detail:GetAttribute("OwnerUserId") ~= player.UserId or detail:GetAttribute("PrivatePlayerGuiSource") then continue end
			local model = detail:FindFirstChild("CaptainElin")
			local chest = model and model:FindFirstChild("Breastplate")
			if not model or not model:IsA("Model") or not chest or not chest:IsA("BasePart")
				or model.PrimaryPart ~= chest or (root.CFrame.Position-chest.CFrame.Position).Magnitude > 48
				or (camera.CFrame.Position-chest.CFrame.Position).Magnitude > 72
				or camera.CFrame:PointToObjectSpace(chest.CFrame.Position).Z > 4 then continue end

			local active = rig
			if active and (active.detail ~= detail or active.model ~= model or active.anchor ~= chest.CFrame
				or active.prompt ~= chest:FindFirstChild("TrainDefense")) then
				clear()
				active = nil
			end
			-- The exact same warning as Merlin's, for this village only.
			if snapshot ~= seen or not village or village.id ~= id then
				seen, village = snapshot, nil
				for _, home in snapshot.world.villages or {} do
					if home.id == id then village = home; break end
				end
				if village and village.kingdomId == kingdom then danger = warning(snapshot,id) end
			end
			if not village or village.kingdomId ~= kingdom then clear(); return end
			if not active then
				active = bind(detail,model,chest)
				if not active then return end
				rig = active
				if gallery then
					local ok, session = pcall(gallery.start, model)
					if ok then active.gallery = session end
				end
			end
			local valid, complete = pcall(intact, active)
			if not valid or not complete then clear(); return end
			local costume = active.gallery
			if costume and costume.ready and not active.display then
				local ok, draw, offsets = pcall(costume.install, active.parts)
				if ok and draw and #draw == #active.parts then
					active.display, active.offsets = draw, offsets
				else
					pcall(costume.stop)
					active.gallery = nil
				end
				if not intact(active) then clear(); return end
			end
			local head = character:FindFirstChild("Head")
			local eye = if head and head:IsA("BasePart") then head.CFrame.Position else root.CFrame.Position + v(0,1.5,0)
			perform(active, world, eye, danger, dt, root, welcome)
			return
		end
		if rig or seen then clear() end
	end

	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then connection:Disconnect(); connection = nil end
		clear()
	end
	connection = run.Heartbeat:Connect(function(dt)
		elapsed += dt
		local interval = if rig then 1/15 else 0.4
		if elapsed < interval then return end
		local step = elapsed
		elapsed = if rig then elapsed % interval else 0
		local ok, reason = pcall(update, step)
		if not ok then
			stop()
			warn("[World] Elin at rest: " .. tostring(reason))
		end
	end)
	return stop
end

return Acting
