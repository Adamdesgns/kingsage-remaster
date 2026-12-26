--!strict
-- A private scene at the edge of the command map. The bird stays with
-- its handler. Nothing here reads scout intelligence or sends a request.
local Watch = {}
local gui = game:GetService("GuiService")
local range = 5

function Watch.feet(center: Vector3): CFrame
	return CFrame.new(center + Vector3.new(-12.5,1,25.65)) * CFrame.Angles(0, math.rad(31), 0)
end

local function stand(home: Model, id: string, player: Player, village: any, kingdom: string, folder: Instance): CFrame?
	if home.Parent ~= folder or home:GetAttribute("VillageId") ~= id
		or home:GetAttribute("VisibilityLayer") ~= "OwnerDetail" or home:GetAttribute("Foreign") ~= false
		or home:GetAttribute("PrivatePlayerGuiSource") or home:GetAttribute("OwnerUserId") ~= player.UserId
		or village.kingdomId ~= kingdom then return nil end
	local map, hall = home:FindFirstChild("WarTable"), home:FindFirstChild("B_hq")
	local x, z = home:GetAttribute("CenterX"), home:GetAttribute("CenterZ")
	if type(x) ~= "number" or type(z) ~= "number" or not map or not map:FindFirstChild("TablePrompt")
		or not hall or not (hall:FindFirstChild("Floor") or hall:FindFirstChild("BuildPlot")) then return nil end
	return Watch.feet(Vector3.new(x,0,z))
end

-- The table and the hall keep their entire normal reach. The smaller
-- invitation is visible only in the pocket where neither can be used.
local function free(home: Model, here: Vector3): boolean
	local map = home:FindFirstChild("WarTable")
	local hall = home:FindFirstChild("B_hq")
	local top = map and map:FindFirstChild("TableTop")
	local desk = map and map:FindFirstChild("TablePrompt")
	local structure = hall and hall:FindFirstChild("Structure")
	local anchor = structure and structure:IsA("Model") and structure.PrimaryPart
	local door = structure and structure:FindFirstChild("InteractPrompt")
	if not top or not top:IsA("BasePart") or not anchor or not anchor:IsA("BasePart")
		or not desk or not desk:IsA("ProximityPrompt") or not door or not door:IsA("ProximityPrompt") then return false end
	return (here-top.CFrame.Position).Magnitude > desk.MaxActivationDistance + 0.15
		and (here-anchor.CFrame.Position).Magnitude > door.MaxActivationDistance + 0.15
end

function Watch.start(run: RunService, world: Workspace, details: {[string]:Model}, player: Player,
	current: () -> (any,boolean,boolean), warning: (any,string) -> boolean)
	local sculpt = require(script.Parent:WaitForChild("TomaSculpt",8))
	local cloth = script.Parent:FindFirstChild("TomaHanging")
	local trace: any = nil
	local model: Model? = nil
	local flight: ProximityPrompt? = nil
	local rig: any, last: CFrame?
	local attention, elapsed, age, alarmWeight = 0, 0, 0, 0
	local still, quiet = false, false
	local function clear()
		if model then model:Destroy() end
		model, flight, rig, last = nil, nil, nil, nil
		age, attention, still, quiet, alarmWeight = 0, 0, false, false, 0
		trace = nil
	end
	local function perform(dt: number)
		local snapshot, available, paused = current()
		local kingdom = snapshot and snapshot.kingdom and snapshot.kingdom.id
		local folder = world:FindFirstChild("Settlements")
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		local camera = world.CurrentCamera
		if not folder or not root or not root:IsA("BasePart") or not camera or type(kingdom)~="string"
			or kingdom == "" or not snapshot.world then clear(); return end
		local here = root.CFrame.Position
		for _, village in snapshot.world.villages or {} do
			local id = village.id
			local home = details[id]
			if not home then continue end
			local feet = stand(home,id,player,village,kingdom,folder)
			if not feet then continue end
			local near = (here-feet.Position).Magnitude
			if near > (if model and model.Parent == home then 54 else 46) then continue end
			if model and (model.Parent ~= home or feet ~= last or not rig or not rig.torso
				or rig.torso.Parent ~= model or not flight or flight.Parent ~= rig.torso) then clear() end
			if paused or camera.CameraType ~= Enum.CameraType.Custom then
				if flight then flight.Enabled = false end
				return
			end
			if not model then
				local body = Instance.new("Model")
				body.Name, model, last = "ScoutToma", body, feet
				rig = sculpt.build(body,feet)
				local action = Instance.new("ProximityPrompt")
				action.Name, action.ActionText, action.ObjectText = "FlyKestrel", "Fly with Toma", "Practice • Kestrel Run"
				action.MaxActivationDistance, action.HoldDuration = range, 0.2
				action.ClickablePrompt, action.Enabled, action.RequiresLineOfSight = true, false, false
				action.Parent, flight = rig.torso, action
				if cloth then
					local ok, mark = pcall(function() return require(cloth).mount(home,body) end)
					if ok then trace=mark end
				end
				body.Parent = home
			end
			local prompt = assert(flight)
			local alarm = warning(snapshot,id)
			local open = available and not alarm and near < range+2 and free(home,here)
			if prompt.Enabled ~= open then prompt.Enabled = open end
			if gui.ReducedMotionEnabled then
				alarmWeight = if alarm then 1 else 0
				if not still or alarm ~= quiet then rig.pose(0,0,alarm) end
				still, quiet = true, alarm
				return
			end
			still = false
			local target = if near < 13 and feet:PointToObjectSpace(here).Z > 0 and not alarm then 1 else 0
			attention += math.clamp(target-attention,-dt*1.6,dt*1.6)
			age += dt
			-- The prompt yields immediately. Shift the wrist under the bird's
			-- weight over half a second, even if the warning clears mid-turn.
			alarmWeight = math.clamp(alarmWeight + dt*(if alarm then 2 else -1.4),0,1)
			rig.pose(age, attention, alarm, alarmWeight)
			return
		end
		clear()
	end
	local connection: RBXScriptConnection?
	connection = run.Heartbeat:Connect(function(delta)
		elapsed += delta
		if elapsed < 1/15 then return end
		local dt = math.min(elapsed,0.12)
		elapsed = 0
		if not pcall(perform,dt) then
			clear()
			if connection then connection:Disconnect() end
			warn("[World] Toma unavailable. Practice remains at the War Table.")
		end
	end)
	local function stitch(home: Model, route: any?): boolean
		if not model or not trace or model.Parent ~= home or not flight or not flight.Parent then return false end
		if not route then return true end
		return trace(route)
	end
	return function()
		if connection then connection:Disconnect() end
		clear()
	end, stitch
end
return Watch
