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
	mods.TimberCraft.build(shop,base)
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
	end
	for _,still in {false,true} do
		t.selection.ReducedMotionEnabled=still
		visit()
		local delayed=card("Other")
		press("Choose")
		delayed.Activated:fire()
		tick()
		assert(card("Line").Text:find("shaves thin curls"))
		world.CurrentCamera={ViewportSize=r.Vector2.new(568,320),CameraType=r.Enum.CameraType.Custom,CFrame=cf(),
			GetPropertyChangedSignal=t.camera.GetPropertyChangedSignal}
		tick()
		local panel=t.node("RowansRounds")
		assert(panel.Position.X.Offset+panel.Size.X.Offset<284 and panel.Position.Y.Offset+panel.Size.Y.Offset<=308)
		press("Other")
		assert(card("Choose").Text=="Cast True Sight")
		press("Choose")
		local halo=check("Halo")
		local first = halo.CFrame
		tick()
		assert((first==halo.CFrame)==still and (halo.CFrame.Position-original.Position).Magnitude<2)
		assert(halo.Anchored and not halo.CanCollide and not halo.CanQuery and not halo.CanTouch)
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
	-- A warning during a spell must remove its world effect and any
	-- queued callback before the next heartbeat can open Merlin.
	visit()
	press("Other")
	press("Choose")
	check("TrueSight")
	local held=card("Choose")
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
	for _=1,28 do tick() end
	assert(card("Speaker").Text=="The empty bench")
	press("Choose")
	tick(4,74)
	assert(not card("Line").Text:find("hook"))
	stop()
	closed()
	assert(not find("RowanDesk") and not next(beat.listeners) and t.charged()==0)
	print("PASS  the king’s saw, both paths, private quotes, stale holds, True Sight, handoff, eight interruptions, missing actor")
end
