--!strict
-- One local, interruptible walk. The player keeps both movement and camera.
-- The steward has no command interface. Only a fresh, deliberate tap beside
-- the actual wizard can open the normal lesson at the end.
local Watch = {}
local guiService = game:GetService("GuiService")
Watch.range = 5

function Watch.feet(center: Vector3): CFrame
	return CFrame.new(center + Vector3.new(19.65,.595,130))*CFrame.Angles(0,math.rad(130),0)
end

local function site(detail: Model, folder: Instance, user: number, village: any): Vector3?
	if detail.Parent ~= folder or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail"
		or detail:GetAttribute("PrivatePlayerGuiSource") or detail:GetAttribute("Foreign") ~= false
		or detail:GetAttribute("OwnerUserId") ~= user or detail:GetAttribute("VillageId") ~= village.id then return nil end
	local court = detail:FindFirstChild("GateCourt")
	local x,z = detail:GetAttribute("CenterX"),detail:GetAttribute("CenterZ")
	if type(x)~="number" or type(z)~="number" or not court or not court:IsA("BasePart") then return nil end
	local center = Vector3.new(x,0,z)
	if (court.CFrame.Position-center-Vector3.new(0,.32,147)).Magnitude > .02 then return nil end
	for _,name in {"warehouse","timber"} do
		local lot = detail:FindFirstChild("B_"..name)
		if not lot or lot:GetAttribute("VillageId")~=village.id or lot:GetAttribute("Building")~=name
			or not village.buildings or lot:GetAttribute("Level")~=village.buildings[name] then return nil end
	end
	return center
end

local function wizard(home: Model): ProximityPrompt?
	local actor = home:FindFirstChild("Merlin")
	local prompt = actor and actor:FindFirstChild("MeetMerlin",true)
	if prompt and prompt:IsA("ProximityPrompt") and prompt.Parent and prompt.Parent:IsA("BasePart") then return prompt end
	return nil
end

local function bladeAt(home: Model): BasePart?
	local craft = home:FindFirstChild("CampCarpenter")
	local blade = craft and craft:FindFirstChild("SawBlade")
	if blade and blade:IsA("BasePart") and craft and craft:FindFirstChild("Runner") and craft:FindFirstChild("SawHook") then return blade end
	return nil
end

function Watch.start(run: RunService, world: Workspace, details: {[string]: Model}, player: Player, gui: ScreenGui,
	buildings: any, current: () -> (any,boolean), lock: (boolean) -> (), meet: (ProximityPrompt) -> ())
	local function get(name: string) return require(script.Parent:WaitForChild(name,8)) end
	local desk,walk,card,marks = get("RowanDesk"),get("RowanWalk"),get("RowanCard"),get("RowanWaymarks")
	local rig,action,root,place = nil :: any,nil :: ProximityPrompt?,nil :: BasePart?,nil :: Model?
	local age,attention,delta = 0,0,0
	local seen,owned = nil :: any,{} :: {[string]:any}
	local state: any = nil
	local function clearDesk()
		if rig then rig:destroy() end
		rig,action,place,age,attention = nil,nil,nil,0,0
	end
	local function clearArt(s: any)
		if s.art then s.art:Destroy() end
		s.art,s.light,s.path,s.follow = nil,nil,nil,nil
	end
	local function close()
		local s = state
		if not s then return end
		state = nil
		lock(false)
		clearArt(s)
		if s.card then s.card.destroy() end
	end
	local function context()
		local snap,ready = current()
		local kingdom = snap and snap.kingdom and snap.kingdom.id
		local folder,camera = world:FindFirstChild("Settlements"),world.CurrentCamera
		local body = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not snap or not snap.world or type(kingdom)~="string" or kingdom==""
			or not body or not body:IsA("BasePart") or not folder or not camera then return nil end
		if snap ~= seen then
			seen = snap
			table.clear(owned)
			for _,village in snap.world.villages or {} do
				if village.kingdomId==kingdom then owned[village.id] = village end
			end
		end
		local here = body.Position
		for id,home in details do
			local village = owned[id]
			if not village or village.id~=id or village.kingdomId~=kingdom then continue end
			local center = site(home,folder,player.UserId,village)
			if not center then continue end
			local feet = Watch.feet(center)
			local distance = (here-feet.Position).Magnitude
			if distance>138 or math.abs(here.Y-center.Y)>12 then continue end
			return {
				snap=snap,ready=ready and camera.CameraType==Enum.CameraType.Custom,home=home,village=village,center=center,
				feet=feet,distance=distance,body=body,here=here,view=camera,merlin=wizard(home),
			}
		end
		return nil
	end
	local function nearDesk(c: any): boolean
		if not rig or place~=c.home or not action or action.Parent~=rig.anchor or rig.model.Parent~=c.home then return false end
		local localPos = c.feet:PointToObjectSpace(c.here)
		return localPos.Z < -2 and (c.here-rig.anchor.CFrame.Position).Magnitude <= Watch.range
	end
	local function atBench(c: any): boolean
		local seal = c.center + walk.stops[#walk.stops]
		local delta = c.here-seal
		if delta.Magnitude <= 5.7 then return true end
		-- The seal is a viewing spot, several steps short of the tool.
		-- Let the player walk along the front edge, never behind the rack.
		if delta.Magnitude > 10 or math.abs(delta.Y)>5.7 then return false end
		local shop = c.home:FindFirstChild("CampCarpenter")
		local bench = shop and shop:FindFirstChild("Bench")
		if not bench or not bench:IsA("BasePart") then return false end
		local position = bench.CFrame:PointToObjectSpace(c.here)
		return math.abs(position.X)<=bench.Size.X/2 and position.Z>=bench.Size.Z/2
			and position.Z<=bench.CFrame:PointToObjectSpace(seal).Z
	end
	local function atMerlin(c: any): boolean
		local p = c.merlin
		return p and (c.here-p.Parent.CFrame.Position).Magnitude <= p.MaxActivationDistance-.2
	end
	local function ownsWalk(s: any,c: any): boolean
		return c~=nil and c.ready and s.home==c.home and s.root==c.body and s.center==c.center
			and s.merlin~=nil and s.merlin==c.merlin
	end
	local function valid(s: any,c: any): boolean
		if not ownsWalk(s,c) then return false end
		if s.page=="desk" or s.page=="warehouse" or s.page=="timber" then return nearDesk(c) end
		if s.page=="ask" or s.page=="hint" or s.page=="spell" or s.page=="found" or s.page=="missing" then
			return atBench(c) and (s.page=="missing" or (s.blade and s.blade==bladeAt(c.home)))
		end
		if s.page=="wizard" then return atMerlin(c) end
		return true
	end

	local function paint(s: any,c: any)
		if s.light and s.elapsed<=1.12 then s.light(s.elapsed,guiService.ReducedMotionEnabled) end
		if s.path then
			local here = c.here-s.center
			local aim,distance,walked,gap = walk.aim(s.path,here)
			s.follow(walked)
			local heading = walk.bearing(c.view.CFrame,here,aim)
			local label = if s.page=="out" then "Carpenter" else "Merlin"
			local goal = if s.waiting>0 then "Timber Camp" else label.." · "..distance.." studs"
			local cue = if s.waiting>0 then "Wait by the bench" else walk.direction(heading,gap)
			s.card.layout(c.view,goal,cue,heading)
		else
			if s.page=="timber" or s.page=="warehouse" then
				s.title,s.line=walk.read(c.snap,c.village,buildings,s.page)
			end
			local target
			if s.page=="ask" or s.page=="hint" then
				target = s.blade.Parent:FindFirstChild("Runner")
			elseif s.page=="spell" or s.page=="found" then
				target = s.blade
			elseif s.page=="wizard" then
				target = c.merlin.Parent
			end
			local cue = if target and target:IsA("BasePart") then walk.look(c.view,target.CFrame.Position) else nil
			s.card.layout(c.view,cue or s.title,s.line)
		end
	end
	local function speak(s: any,page: string,c: any)
		clearArt(s)
		s.page,s.elapsed,s.waiting = page,0,0
		s.serial += 1
		local serial = s.serial
		local heading,line,a,b,first,second
		if page=="desk" then
			heading,line = "Steward Rowan","“Arthur’s roof leaks. His saw’s gone. Merlin swears it walked off.” Find the carpenter in the green cap."
			a,b,first,second = "Find the saw","Read ledger","out","timber"
		elseif page=="timber" or page=="warehouse" then
			a,b = if page=="timber" then "Warehouse" else "Timber Camp","Find Merlin"
			first,second = if page=="timber" then "warehouse" else "timber","short"
		elseif page=="out" or page=="back" or page=="short" then
			s.path = if page=="out" then walk.stops elseif page=="back" then walk.home else walk.direct
			s.art,s.follow = marks.trail(s.home,s.center,s.path)
		elseif page=="ask" or page=="hint" then
			heading = "The king’s saw"
			line = if page=="ask" then "Which tool is the carpenter in the green cap holding?"
				else "Arthur’s saw has a frame. This tool shaves thin curls."
			a,b,first,second = "A saw","A plane","hint","spell"
		elseif page=="spell" then
			heading,line = "The plane","“You’re right. That’s a plane.” Cast True Sight on the rack."
			a,first = "Cast True Sight","found"
		elseif page=="found" then
			heading,line = "The king’s saw","“That gold sun is Merlin’s mark. Why hide a saw?”"
			a,first = "Find Merlin","back"
			s.art,s.light = marks.reveal(s.blade.Parent,s.blade)
		elseif page=="missing" then
			heading,line = "The empty bench","I can’t see the carpenter. Let’s go straight to Merlin by the keep."
			a,first = "Find Merlin","back"
		elseif page=="wizard" then
			heading = "Merlin"
			line = if s.solved then "“Arthur asked for a saw that never dulls. I told him to leave it on the hook.”"
				else "“Rowan sent you? Good. I need someone who knows when a longer road can save a life.”"
			a,first = "Learn magic","open"
		else error("Unknown walk page") end
		s.title,s.line = heading,line
		s.card.show(s.path~=nil,a,b,function(choice: number)
			if s~=state or serial~=s.serial then return end
			local ok = pcall(function()
				local c = context()
				if not valid(s,c) then close(); return end
				local nextPage = if choice==1 then first else second
				if nextPage=="open" then
					local target = s.merlin
					close()
					if target.Enabled then meet(target) end
				else
					if nextPage=="found" then s.solved=true end
					speak(s,nextPage,c)
				end
			end)
			if not ok then close(); warn("[World] Unable to continue the walk.") end
		end, page=="ask" or page=="hint" or page=="spell" or page=="found")
		paint(s,c)
	end
	local function begin(source: ProximityPrompt,who: Player)
		if who~=player or state or source~=action or not source.Enabled then return end
		local c = context()
		if not c or not c.ready or not c.merlin or not nearDesk(c) or root~=c.body then return end
		local s = {home=c.home,center=c.center,root=c.body,merlin=c.merlin,serial=0} :: any
		state = s
		source.Enabled=false
		lock(true)
		s.card = card.new(gui,function() if state==s then close() end end)
		speak(s,"desk",c)
	end
	local function update(dt: number)
		local c = context()
		if not c then close(); clearDesk(); seen=nil; table.clear(owned); return end
		if rig and (place~=c.home or root~=c.body or rig.model.Parent~=place or not action or action.Parent~=rig.anchor
			or c.distance>54) then clearDesk() end
		local still = guiService.ReducedMotionEnabled
		if c.distance<=46 and not rig and c.ready then
			rig,root,place = desk.create(c.home,c.feet),c.body,c.home
			local p = Instance.new("ProximityPrompt")
			p.Name,p.ActionText,p.ObjectText = "AskRowan","Ask Rowan","Steward  ·  King’s saw"
			p.Enabled,p.ClickablePrompt,p.RequiresLineOfSight = false,true,false
			p.MaxActivationDistance,p.HoldDuration = Watch.range,.2
			p.Triggered:Connect(function(who)
				if not pcall(begin,p,who) then close() end
			end)
			action,p.Parent = p,rig.anchor
		end
		if rig and action then
			local face = c.feet:PointToObjectSpace(c.here).Z < -2
			local offer = if c.ready and face and c.distance<12 then 1 else 0
			attention = if still then offer else math.clamp(offer,attention-dt/2.7,attention+dt/2.7)
			age += dt
			rig:pose(age,attention,still or not c.ready)
			action.Enabled = not state and c.ready and c.merlin~=nil and nearDesk(c)
		end
		local s = state
		if not s then return end
		if not valid(s,c) then
			if not ownsWalk(s,c) then close(); return end
			if s.page=="wizard" then
				speak(s,if s.solved then "back" else "short",c)
			elseif s.blade and not s.path and not atBench(c) then
				speak(s,"out",c)
			else close(); return end
		end
		s.elapsed += dt
		if s.page=="out" and atBench(c) then
			s.waiting += dt
			s.blade = bladeAt(c.home)
			if s.blade then speak(s,"ask",c)
			elseif s.waiting>2 then speak(s,"missing",c) end
		elseif s.page=="out" then
			s.waiting = 0
		elseif (s.page=="back" or s.page=="short") and atMerlin(c) then
			speak(s,"wizard",c)
		end
		paint(s,c)
	end
	local connection: RBXScriptConnection?
	connection = run.Heartbeat:Connect(function(dt)
		delta += dt
		if delta<1/15 then return end
		local ok = pcall(update,math.min(delta,.12))
		delta = 0
		if not ok then
			close()
			clearDesk()
			if connection then connection:Disconnect() end
			warn("[World] Rowan is unavailable. Visit Merlin by the keep.")
		end
	end)
	return function()
		if connection then connection:Disconnect() end
		close()
		clearDesk()
	end,close
end
return Watch
