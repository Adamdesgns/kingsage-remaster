--!strict
-- Invoked with merlin-story-check --rowan. Exercise the actual signal path
-- into Merlin's first page, using the same simulated local client.
local fs,luau,r = require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local v,cf = r.Vector3.new,r.CFrame.new
local Buildings = require("../src/shared/Buildings")

return function(t: any)
	local env,create,home,merlin = t.env,t.create,t.root,t.merlin
	local ui,player,world,snapshot = env.gui,env.player,env.workspace,env.latest.snapshot
	local mods,beat,queued = {},t.signal(),{}
	local kit = table.clone(env)
	kit.Vector3,kit.CFrame,kit.require = r.Vector3,r.CFrame,function(id) return assert(mods[id],id) end
	kit.warn=function(msg) error(msg) end
	for _,name in {"RowanWalk","RowanDesk","RowanWaymarks","RowanCard","RowanWatch","TimberCraft"} do
		local file = "roblox/src/client/"..name..".luau"
		mods[name]=luau.load(fs.readFile(file),{environment=kit,debugName=file})()
	end
	local path = mods.RowanWalk
	local north = v(0,0,-8)
	assert(path.bearing(cf(),v(),north)==0)
	assert(path.bearing(cf(),v(),v(5,0,0))==90)
	assert(path.bearing(cf(),v(),v(-5,0,0))==-90)
	assert(math.abs(path.bearing(r.CFrame.lookAt(v(),v(-2,0,0)),v(),north)-90)<.01)
	-- Correct the view only with words. A target just outside a portrait
	-- frame can be visible without a turn when the phone rotates.
	local sight = {CFrame=cf(), FieldOfView=70, ViewportSize=r.Vector2.new(320,568)}
	assert(path.look(sight,v(5,0,-10))=="Look right")
	assert(path.look(sight,v(-5,0,-10))=="Look left")
	assert(path.look(sight,v(0,8,-10))=="Look up" and path.look(sight,v(0,-8,-10))=="Look down")
	assert(path.look(sight,v(0,0,10))=="Turn around")
	sight.ViewportSize=r.Vector2.new(568,320)
	assert(path.look(sight,v(5,0,-10))==nil)
	assert(path.direction(0,8)=="Rejoin the trail" and path.direction(90,8)=="Trail on right")
	assert(path.direction(90,0)=="Turn right" and path.direction(-165,0)=="Turn around")
	local origin = v(805,0,604)
	local stock = {wood=90,stone=60,iron=3}
	local village = {id="home",kingdomId="ours",buildings={timber=1,warehouse=1},resources=stock}
	t.holdings.home=village
	snapshot.kingdom={id="ours"}
	snapshot.world={villages={{id="east",kingdomId="theirs"},village}}
	snapshot.villageEconomy={{villageId="east",storageCapacity=1,buildQuotes={timber={problem="Secret"}}},
		{villageId="home",storageCapacity=400,buildQuotes={
			timber={targetLevel=2,cost={wood=12,stone=20,iron=4}},
			warehouse={targetLevel=2,cost={wood=88,stone=430,iron=52}},
		}}}
	local folder = create("Folder","Settlements",world)
	home.Parent,home.OwnerUserId,home.Foreign,home.CenterX,home.CenterZ = folder,player.UserId,false,origin.X,origin.Z
	local town = create("Part","GateCourt",home)
	town.CFrame = cf(origin+v(0,.32,147))
	merlin.Parent.Parent = create("Model","Merlin",home)
	merlin.Parent.Position = origin+v(7,4,70)
	merlin.Parent.CFrame = cf(merlin.Parent.Position)
	local doors = {}
	for _,name in {"timber","warehouse","barracks"} do
		local lot = create("Model","B_"..name,home)
		lot.Level,lot.Building,lot.VillageId = 1,name,"home"
		local door = create("ProximityPrompt",if name=="barracks" then "RecruitPrompt" else "InteractPrompt",create("Model","Structure",lot))
		t.hook(door)
		table.insert(doors,door)
	end
	local shop = create("Model","CampCarpenter",home)
	local base = cf(origin+v(-48.72,0,62.8))*r.CFrame.Angles(0,math.pi/2,0)
	local carpenter=mods.TimberCraft.build(shop,base)
	mods.TimberCraft.rack(shop,base)
	local blade = assert(shop:FindFirstChild("SawBlade"))
	local original = blade.CFrame
	env.task.spawn = function(fn) table.insert(queued,fn) end
	local function tick(x: number?,z: number?)
		if x and z then t.feet.Position = origin+v(x,3.5,z) end
		beat:fire(.08)
	end
	local function find(name) return home:FindFirstChild(name,true) end
	local function check(name) return assert(find(name),"No scene "..name) end
	local function card(name)
		return assert(t.node("RowansRounds"):FindFirstChild(name,true),"No control "..name)
	end
	local function press(name)
		local control=card(name)
		assert(control.Size.Y.Offset >=44)
		control.Activated:fire()
		tick()
	end
	local function closed()
		assert(not t.find("RowansRounds") and not find("TrueSight") and not find("SunTrail") and blade.CFrame==original)
	end
	local function walkToDesk()
		tick(15.6,133.4)
		local ask=check("AskRowan")
		assert(ask.Enabled and ask.MaxActivationDistance==5)
		ask.Triggered:fire({})
		closed()
		ask.Triggered:fire(player)
		tick()
		assert(not ask.Enabled and not merlin.Enabled and not doors[1].Enabled and not doors[2].Enabled and not doors[3].Enabled)
		assert(card("Choose").Text=="Find the saw")
	end
	local stop
	t.camera.CameraType,t.camera.CFrame = r.Enum.CameraType.Custom,cf()
	t.camera.ViewportSize=r.Vector2.new(320,568)
	t.selection.ReducedMotionEnabled=false
	t.mount(function(name,fn) stop=fn(mods[name]) end,{Heartbeat=beat},Buildings)
	-- The owner prompt is opt-in. A desk cannot open from behind, at
	-- arrival, during an alarm, or from a replaced private copy.
	t.refresh()
	tick(0,160)
	assert(not check("AskRowan").Enabled)
	tick(20,129)
	assert(not check("AskRowan").Enabled)
	for _,door in doors do
		assert(door.Enabled)
		door.PromptButtonHoldBegan:fire()
		door.Triggered:fire()
	end
	assert(#queued==3)
	walkToDesk()
	press("Other")
	assert(card("Line").Text:find("Short 1 iron") and not card("Line").Text:find("Secret"))
	stock.iron=4
	tick()
	assert(card("Line").Text:find("Enough now"))
	press("Choose")
	assert(card("Line").Text:find("Storage stops at 400 stone"))
	snapshot.constructionJobs={{villageId="home",building="warehouse",targetLevel=2}}
	tick()
	assert(card("Line").Text:find("Lv 2 is paid"))
	snapshot.constructionJobs=nil
	press("Other")
	assert(check("SunTrail") and not merlin.Enabled)
	tick(3,74)
	assert(card("Choose").Text=="Learn magic" and not card("Line").Text:find("hook"))
	press("Leave")
	closed()
	for _,door in doors do assert(door.Enabled); door.Triggered:fire() end
	for _,fn in queued do fn() end
	assert(t.charged()==0 and #queued==3,"A pending door charge survived the walk")
	-- Approach along the route, step across it and double back. A
	-- choice of camera or path cannot change or complete the lesson.
	do
		local camera = world.CurrentCamera
		local start = camera.CFrame
		walkToDesk()
		press("Choose")
		local trail = check("SunTrail")
		local function tally()
			local bright, quiet, count = 0,0,0
			for _,part in trail:GetDescendants() do
				if part.Name=="Guide" then
					assert(part.Anchored and not part.CanCollide and not part.CanQuery and not part.CanTouch)
					if part.Material==r.Enum.Material.Metal then quiet+=1
					elseif part.Color==r.Color3.fromRGB(255,242,189) then bright+=1 end
					count+=1
				end
			end
			assert(count>24 and bright==2,"one bright fork should mark the next step")
			return quiet
		end
		assert(tally()==0)
		assert(card("Direction").Text=="Turn left")
		assert(card("Speaker").Size.Y.Offset>=19 and card("Direction").Size.Y.Offset>=19)
		assert(card("Direction").TextSize>=14 and card("Leave").Size.Y.Offset>=44)
		local function face(pos,direction)
			local view=r.CFrame.lookAt(pos,pos+direction)
			camera.CFrame=view
			tick()
			assert(camera.CFrame==view)
		end
		local point=origin+v(0,4,115)
		tick(0,115)
		face(point,north)
		assert(tally()>=6 and card("Direction").Text=="Follow the gold")
		face(point,-north)
		assert(card("Direction").Text=="Turn around")
		tick(12,111)
		face(point,north)
		assert(card("Direction").Text=="Trail on left")
		tick(15.6,133.4)
		assert(tally()==0 and trail==find("SunTrail"))
		local bench = origin+v(-41,4,62.8)
		tick(-41,62.8)
		face(bench,v(7,0,0))
		assert(card("Speaker").Text=="Turn around" and card("Other").Text=="A plane")
		assert(not card("Direction").Visible and not card("Bearing").Visible)
		face(bench,north)
		assert(card("Speaker").Text=="Look left")
		face(bench,-north)
		assert(card("Speaker").Text=="Look right")
		face(bench,check("Runner").CFrame.Position-bench)
		assert(card("Speaker").Text=="The king’s saw")
		press("Other")
		face(bench,v(7,0,0))
		assert(card("Speaker").Text=="Turn around")
		press("Choose")
		face(bench,blade.CFrame.Position-bench)
		assert(card("Speaker").Text=="The king’s saw")
		press("Choose")
		tick(4,74)
		local at = origin+v(4,4,74)
		face(at,at-merlin.Parent.Position)
		assert(card("Speaker").Text=="Turn around" and card("Choose").Text=="Learn magic")
		face(at,merlin.Parent.Position-at)
		assert(card("Speaker").Text=="Merlin")
		press("Leave")
		closed()
		assert(t.charged()==0)
		camera.CFrame=start
		print("PASS  reversible paving, detour, rear approach, hand, rack and Merlin cues, no camera or order writes")
	end
	-- Third-person camera at the endpoint, angled down at the avatar.
	-- Project the real plane, workman's eyes and blade against live GUI
	-- rectangles. A collision-free street alone does not prove visibility.
	local function sightline(camera)
		local target=origin+v(-41,3.9,62.8)
		local pitch=math.rad(18)
		camera.CFrame=r.CFrame.lookAt(target+v(12*math.cos(pitch),12*math.sin(pitch),0),target)
		tick()
		local screen=camera.ViewportSize
		local f=screen.Y/(2*math.tan(math.rad(35)))
		local panel=t.node("RowansRounds")
		local x0,y0=panel.Position.X.Offset,panel.Position.Y.Offset
		local w,h=panel.Size.X.Offset,panel.Size.Y.Offset
		local question,answers=card("Question"),card("Answers")
		local headerH=question.Size.Y.Offset
		local picks=y0+h-answers.Size.Y.Offset
		assert(not panel.Active and panel.BackgroundTransparency==1 and panel.ClipsDescendants)
		local inset,edge=t.selection:GetGuiInset()
		assert(x0>=inset.X and x0+w<=screen.X-edge.X and y0>=inset.Y+46 and y0+h<=screen.Y-edge.Y)
		if screen.Y>screen.X and answers.Visible then
			assert(y0+h<=screen.Y*.76 and picks-y0-headerH>60,"The answer bar crowds the world or controls")
		end
		local function rect(id,top,height)
			local obj=card(id)
			local pos,size=obj.Position,obj.Size
			local x=x0+pos.X.Scale*w+pos.X.Offset
			local y=top+pos.Y.Scale*height+pos.Y.Offset
			local dx=size.X.Scale*w+size.X.Offset
			local dy=size.Y.Scale*height+size.Y.Offset
			assert(dx>=44 and dy>=44 and x>=x0 and x+dx<=x0+w and y>=top and y+dy<=top+height,id)
			return x,x+dx
		end
		local _,right=rect("Look",y0,headerH)
		assert(right<rect("Leave",y0,headerH))
		if answers.Visible then
			local _,edge=rect("Choose",picks,62)
			if panel:FindFirstChild("Other",true) then assert(edge<rect("Other",picks,62)) end
		end
		local function visible(part, point)
			local localPt=camera.CFrame:PointToObjectSpace(point or part.CFrame.Position)
			local x=screen.X/2-localPt.X*f/localPt.Z
			local y=screen.Y/2+localPt.Y*f/localPt.Z
			assert(localPt.Z<0 and x>0 and y>0 and x<screen.X and y<screen.Y)
			assert(x<x0 or x>x0+w or y<y0 or y>y0+h or (y>y0+headerH and (not answers.Visible or y<picks)),
				string.format("%s hidden by Rowan card at (%.1f,%.1f) on %dx%d",part.Name,x,y,screen.X,screen.Y))
		end
		local function entire(part)
			local half=part.Size/2
			for _,x in {-half.X,half.X} do
				for _,y in {-half.Y,half.Y} do
					for _,z in {-half.Z,half.Z} do visible(part,part.CFrame*v(x,y,z)) end
				end
			end
		end
		local still=t.selection.ReducedMotionEnabled
		local runner,eye=check("Runner"),check("Eye")
		for i=0,if still then 0 else 40 do
			carpenter.pose(i/15,if still then 0 else 1,0)
			entire(runner)
			visible(eye)
		end
		entire(blade)
		if find("TrueSight") then visible((check("Star"))) end
	end
	local function visit()
		walkToDesk()
		press("Choose")
		assert(card("Bearing").Visible and check("SunTrail"))
		local prior = math.huge
		for i,point in path.stops do
			tick(point.X,point.Z)
			if i<#path.stops then
				local left=assert(tonumber(card("Speaker").Text:match("(%d+) studs")))
				assert(left < prior)
				prior=left
			end
		end
		assert(not find("SunTrail") and card("Other").Text=="A plane")
		sightline(world.CurrentCamera)
	end
	for _,still in {false,true} do
		t.selection.ReducedMotionEnabled=still
		visit()
		local fit=world.CurrentCamera
		local oldSize=fit.ViewportSize
		for _,size in {r.Vector2.new(480,320),r.Vector2.new(320,480)} do
			fit.ViewportSize=size
			sightline(fit)
		end
		local plain=t.selection.GetGuiInset
		t.selection.GetGuiInset=function() return r.Vector2.new(44,36),r.Vector2.new(44,21) end
		fit.ViewportSize=r.Vector2.new(568,320)
		sightline(fit)
		t.selection.GetGuiInset=function() return r.Vector2.new(0,54),r.Vector2.new(0,24) end
		fit.ViewportSize=r.Vector2.new(320,568)
		sightline(fit)
		t.selection.GetGuiInset=plain
		fit.ViewportSize=oldSize
		tick()
		local delayed,oldLook=card("Other"),card("Look")
		press("Look")
		assert(not card("Answers").Visible and not card("Line").Visible and card("Look").Text=="Back")
		delayed.Activated:fire()
		tick()
		assert(card("Other")==delayed and card("Look").Text=="Back","A hidden tap answered")
		sightline(world.CurrentCamera)
		press("Look")
		assert(card("Answers").Visible and card("Line").Visible)
		press("Choose")
		oldLook.Activated:fire()
		assert(card("Look").Text=="Look")
		delayed.Activated:fire()
		tick()
		assert(card("Line").Text:find("shaves thin curls"))
		world.CurrentCamera={ViewportSize=r.Vector2.new(568,320),CameraType=r.Enum.CameraType.Custom,CFrame=cf(),
			GetPropertyChangedSignal=t.camera.GetPropertyChangedSignal}
		tick()
		sightline(world.CurrentCamera)
		local panel=t.node("RowansRounds")
		assert(panel.Position.X.Offset+panel.Size.X.Offset<284 and panel.Position.Y.Offset+panel.Size.Y.Offset<=308)
		press("Other")
		assert(card("Choose").Text=="Cast True Sight")
		local cast=card("Choose")
		tick(-46,62.8)
		assert(not find("SunTrail") and card("Choose")==cast,"Closing in on the plane reset the question")
		press("Choose")
		tick(-41,62.8)
		sightline(world.CurrentCamera)
		world.CurrentCamera.ViewportSize=r.Vector2.new(320,568)
		sightline(world.CurrentCamera)
		world.CurrentCamera.ViewportSize=r.Vector2.new(568,320)
		sightline(world.CurrentCamera)
		local halo=check("Halo")
		local first = halo.CFrame
		tick()
		assert((first==halo.CFrame)==still and (halo.CFrame.Position-original.Position).Magnitude<2)
		assert(halo.Anchored and not halo.CanCollide and not halo.CanQuery and not halo.CanTouch)
		for i=1,10 do
			tick(-46,61.2)
			assert(find("Halo")==halo,"Inspecting the saw removed the spell")
			tick(-45,65.5)
			tick(-41,62.8)
			assert(find("Halo")==halo and card("Choose").Text=="Find Merlin")
		end
		local late=card("Choose")
		tick(-24.4,69.5)
		late.Activated:fire()
		assert(not find("TrueSight") and check("SunTrail") and card("Speaker").Text:find("Carpenter"))
		tick(-41,62.8)
		press("Other")
		press("Choose")
		press("Choose")
		assert(not find("TrueSight") and card("Speaker").Text:find("Merlin"))
		for _,point in path.home do tick(point.X,point.Z) end
		assert(card("Line").Text:find("hook") and not merlin.Enabled)
		press("Choose")
		closed()
		assert(t.find("MerlinCouncil") and t.find("MagicLesson"))
		t.press("CloseStory")
		t.closed()
		world.CurrentCamera=t.camera
	end
	-- An approach from the side works without crossing the gold seal.
	-- Leaving the front of the bench or losing the tool still disarms a tap.
	walkToDesk()
	press("Choose")
	tick(-46,61.2)
	assert(not find("SunTrail") and card("Other").Text=="A plane")
	press("Other")
	local oldCast=card("Choose")
	tick(-50,61.2)
	oldCast.Activated:fire()
	assert(find("SunTrail") and not find("TrueSight"),"Casting through the rack")
	tick(-46,61.2)
	press("Other")
	local pending=card("Choose")
	blade.Parent=nil
	pending.Activated:fire()
	closed()
	blade.Parent=shop
	assert(t.charged()==0)
	print("PASS  side approach and ten inspections per motion setting, no cast behind the rack or after blade loss")
	for _,case in {"alarm","outage","transfer","foreign","respawn","stale","missing","walk"} do
		walkToDesk()
		local late=card("Choose")
		if case=="alarm" then snapshot.watchReports={{status="approaching"}}; t.refresh()
		elseif case=="outage" then env.latest.status="offline"; t.refresh()
		elseif case=="transfer" then village.kingdomId="theirs"
		elseif case=="foreign" then home.Foreign=true
		elseif case=="respawn" then player.CharacterRemoving:fire()
		elseif case=="stale" then env.localDetails.home=nil
		elseif case=="missing" then merlin.Parent.Parent.Parent=nil
		else tick(0,158) end
		late.Activated:fire()
		tick()
		closed()
		home.Foreign,village.kingdomId,snapshot.watchReports,env.latest.status,env.localDetails.home=false,"ours",nil,"online",home
		merlin.Parent.Parent.Parent=home
		t.refresh()
	end
	visit()
	press("Look")
	press("Leave")
	closed()
	assert(merlin.Enabled and doors[1].Enabled)
	-- A warning during a spell must remove its world effect and any
	-- queued callback before the next heartbeat can open Merlin.
	visit()
	press("Other")
	press("Choose")
	check("TrueSight")
	local held=card("Choose")
	press("Look")
	snapshot.watchReports={{status="approaching"}}
	t.refresh()
	held.Activated:fire()
	closed()
	assert(not merlin.Enabled and doors[1].Enabled)
	snapshot.watchReports=nil
	t.refresh()
	visit()
	press("Other")
	local spell=card("Choose")
	shop.Parent=nil
	spell.Activated:fire()
	closed()
	walkToDesk()
	press("Choose")
	tick(-41,62.8)
	assert(card("Bearing").Visible)
	for _=1,19 do tick() end
	tick(-24.4,69.5)
	tick(-41,62.8)
	for _=1,10 do tick() end
	assert(card("Bearing").Visible and card("Direction").Text=="Wait by the bench","A previous visit used up the wait")
	for _=1,18 do tick() end
	assert(card("Speaker").Text=="The empty bench")
	press("Choose")
	tick(4,74)
	assert(not card("Line").Text:find("hook"))
	stop()
	closed()
	assert(not find("RowanDesk") and not next(beat.listeners) and t.charged()==0)
	print("PASS  the king’s saw, projected sightlines, Look, hidden answers, portrait and landscape, both paths, private quotes, stale holds, True Sight, handoff, eight interruptions, missing actor")
end
