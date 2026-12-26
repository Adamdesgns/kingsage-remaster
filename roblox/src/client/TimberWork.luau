--!strict
-- No interaction of its own. The existing door still issues every order.
local TimberWork = {}
local gui = game:GetService("GuiService")

function TimberWork.feet(base: BasePart): CFrame
	return base.CFrame * CFrame.new(-17.8, -base.Size.Y/2, 21.28)
end

local function site(detail: Model, folder: Instance, village: any, userId: number): BasePart?
	local id = village.id
	if detail.Parent ~= folder or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail"
		or detail:GetAttribute("Foreign") ~= false or detail:GetAttribute("OwnerUserId") ~= userId
		or detail:GetAttribute("PrivatePlayerGuiSource") or detail:GetAttribute("VillageId") ~= id then return nil end
	local camp = detail:FindFirstChild("B_timber")
	local level = village.buildings and village.buildings.timber
	if not camp or camp:GetAttribute("VillageId") ~= id or camp:GetAttribute("Building") ~= "timber"
		or type(level) ~= "number" or camp:GetAttribute("Level") ~= level then return nil end
	local base = camp:FindFirstChild(if level > 0 then "Floor" else "BuildPlot")
	return if base and base:IsA("BasePart") then base else nil
end

function TimberWork.start(run: RunService, world: Workspace, details: {[string]:Model}, player: Player,
	current: () -> (any,boolean), warning: (any,string) -> boolean, now: () -> number, parse: (string?) -> number?)
	local craft = require(script.Parent:WaitForChild("TimberCraft",8))
	local model: Model? = nil
	local rig: any, anchor: BasePart?, last: CFrame?
	local seen: any, owned: {[string]:any} = nil, {}
	local started, finish, danger = 0, 0, false
	local elapsed, clock, effort, alarm = 0, 0, 0, 0
	local flashAge, attention = 0, 0
	local function clear()
		if model then model:Destroy() end
		model, rig, anchor, last = nil, nil, nil, nil
		clock, effort, alarm = 0, 0, 0
		flashAge, attention = 0, 0
	end
	local function perform(dt: number)
		local snapshot, paused = current()
		local kingdom = snapshot and snapshot.kingdom and snapshot.kingdom.id
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local folder = world:FindFirstChild("Settlements")
		local camera = world.CurrentCamera
		if not folder or not root or not root:IsA("BasePart") or not camera or type(kingdom) ~= "string"
			or kingdom == "" or not snapshot.world then
			clear()
			seen = nil
			table.clear(owned)
			return
		end
		-- StateSync supplies a fresh snapshot. Index it only on receipt, so
		-- the cost of an animation step is independent of the public map.
		local fresh = snapshot ~= seen
		if fresh then
			seen = snapshot
			table.clear(owned)
			for _, village in snapshot.world.villages or {} do
				if village.kingdomId == kingdom then owned[village.id] = village end
			end
		end
		for id, detail in details do
			local village = owned[id]
			if not village or village.kingdomId ~= kingdom or village.id ~= id then continue end
			local base = site(detail,folder,village,player.UserId)
			if not base then continue end
			local feet = TimberWork.feet(base)
			local distance = (root.CFrame.Position-feet.Position).Magnitude
			if distance > (if model and model.Parent == detail then 54 else 46) then continue end
			if model and (model.Parent ~= detail or anchor ~= base or last ~= feet) then clear() end
			if fresh or not model then
				danger = warning(snapshot,id)
				started, finish = 0, 0
				-- Unpaid orders have no clock. Even a paid job does not
				-- authorize predicting that a new level is standing.
				for _, job in snapshot.constructionJobs or {} do
					if job.villageId == id and job.building == "timber" and job.targetLevel == village.buildings.timber+1 then
						started, finish = parse(job.startedAt) or 0, parse(job.completesAt) or 0
						break
					end
				end
			end
			if paused or camera.CameraType ~= Enum.CameraType.Custom then return end
			if not model then
				local body = Instance.new("Model")
				body.Name = "CampCarpenter"
				model, anchor, last = body, base, feet
				rig = craft.build(body, feet)
				rig.progress = craft.rack(body, feet)
				body.Parent = detail
			end
			local time = now()
			local paid = started > 0 and started <= time and time < finish
			rig.progress(if paid then (time-started)/(finish-started) else 0)
			-- The flare is a local child of this very rack. Acknowledge it
			-- once, then look back at the plane even if the reader lingers.
			local still = gui.ReducedMotionEnabled
			local lit = model:FindFirstChild("TrueSight") ~= nil
			if not lit then flashAge = 0
			elseif still or danger then flashAge = math.huge
			else flashAge += dt end
			if still then
				attention = 0
				clock, effort, alarm = 0, 0, if danger then 1 else 0
				rig.pose(clock,effort,alarm)
				return
			end
			attention = math.clamp(attention+dt*(if lit and flashAge<=1.25 then 1.8 else -1.5),0,1)
			effort = if paid then math.min(1,effort+dt*2.2) else 0
			alarm = math.clamp(alarm+dt*(if danger then 2.4 else -1.5),0,1)
			clock += dt
			rig.pose(clock,effort,alarm,attention)
			return
		end
		clear()
	end
	local connection: RBXScriptConnection?
	connection = run.Heartbeat:Connect(function(delta)
		elapsed += delta
		if elapsed < 1/15 then return end
		local ok = pcall(perform,math.min(elapsed,0.12))
		elapsed = 0
		if not ok then
			clear()
			if connection then connection:Disconnect() end
			warn("[World] Carpenter unavailable. Orders remain at the Timber Camp.")
		end
	end)
	return function()
		if connection then connection:Disconnect() end
		clear()
	end
end
return TimberWork
