--!strict
-- Actual practice resolver and client geometry. No world, live player,
-- native input, frame-time or device rendering evidence is implied.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local serde,process=require("@lune/serde"),require("@lune/process")
local config=require("../src/shared/PracticeSiegeConfig")
local v=r.Vector3.new
local plans={}
for _,wall in {28,50,72} do
	for _,yard in {28,50,72} do
		local routes,objectives=config.defaults()
		table.insert(routes.riders,3,{x=50,y=34})
		routes.archers[3]={x=yard,y=66}
		if wall~=28 then table.insert(routes.archers,3,{x=wall,y=34}) end
		local plan={version=config.VERSION,defensePlan=config.DEFENSE_PLAN,routes=routes,objectives=objectives}
		assert(config.validateRequest(plan))
		table.insert(plans,plan)
	end
end
local child=process.exec("node",{"--input-type=module","--experimental-strip-types","-e",[[
	import { resolvePracticeSiege } from './packages/game-core/src/practice-siege.ts';
	const plans = JSON.parse(process.argv[1]);
	process.stdout.write(JSON.stringify(plans.map(plan => resolvePracticeSiege(plan))));
]],serde.encode("json",plans)})
assert(child.ok,child.stderr)
local reports=serde.decode("json",child.stdout)
assert(#reports==9)
local gui={ReducedMotionEnabled=false}
local step
local services={GuiService=gui,RunService={Heartbeat={Connect=function(_,fn)
	assert(not step,"duplicate heartbeat")
	step=fn
	return {Disconnect=function() step=nil end}
end}}}
local path="roblox/src/client/LastBannerScene.luau"
local scene=luau.load(fs.readFile(path),{debugName=path,environment={
	game={GetService=function(_,name) return assert(services[name],name) end},
	CFrame=r.CFrame,Vector3=r.Vector3,Color3=r.Color3,UDim2=r.UDim2,Instance=r.Instance,Enum=r.Enum,
}})()
local function frame()
	local parent=r.Instance.new("Frame")
	parent.Visible,parent.ZIndex,parent.Parent=true,6,r.Instance.new("Folder")
	return parent
end
local shown=true
local function visible() return shown end
local function open(parent,report,width,time)
	assert(scene.mount(parent,config,report,width,visible,time))
	local view=assert(parent.LastBannerScene)
	assert(view:IsA("ViewportFrame") and not view.Active and view.ZIndex==7 and #parent:GetChildren()==1)
	assert(view.Size==r.UDim2.new(1,0,0,132))
	return view
end
local function bounds(camera,p,width)
	local f=66/math.tan(math.rad(camera.FieldOfView/2))
	local left,right,top,bottom=math.huge,-math.huge,math.huge,-math.huge
	for i=-1,1,2 do for j=-1,1,2 do for k=-1,1,2 do
		local q=camera.CFrame:PointToObjectSpace(p.CFrame*(v(i,j,k)*p.Size/2))
		local x,y=width/2-f*q.X/q.Z,66+f*q.Y/q.Z
		assert(q.Z<0 and x>0 and x<width and y>0 and y<132,p.Name.." clipped "..x.." "..y)
		left,right,top,bottom=math.min(left,x),math.max(right,x),math.min(top,y),math.max(bottom,y)
	end end end
	return {x=left,y=top,w=right-left,h=bottom-top}
end
local function tangent(p,s)
	return p.CFrame*v(0,0,s*(p.Size.Z-0.274)/2)
end
local function distance(p,point)
	local d=p.CFrame:PointToObjectSpace(point)
	local a=p.Size*0.5
	return v(math.max(0,math.abs(d.X)-a.X),math.max(0,math.abs(d.Y)-a.Y),math.max(0,math.abs(d.Z)-a.Z)).Magnitude
end
local function near(parts,point)
	local d=math.huge
	for _,p in parts do d=math.min(d,distance(p,point)) end
	assert(d<0.002,"detached "..parts[1].Name.." "..d)
end
-- A separating plane between ellipsoid shoes. In the first diagonal
-- walk the inside foot cut into the planted boot in ten frames.
local function apart(a,b)
	local delta=a.CFrame.Position-b.CFrame.Position
	local function edge(p)
		return (p.CFrame:VectorToObjectSpace(delta.Unit)*p.Size).Magnitude/2
	end
	assert(delta.Magnitude>edge(a)+edge(b)+0.015,"boots crossed during a stride")
end
local count,peak=0,0
local function inspect(side,width)
	local parent,clock=frame(),{age=0}
	local view=open(parent,reports[5+side],width,clock)
	local camera=assert(view:FindFirstChildOfClass("Camera"))
	local named={}
	local parts=0
	for _,p in view:GetChildren() do
		if p==camera then continue end
		parts+=1
		assert(p:IsA("Part") and p.Anchored and not p.CastShadow and not p.CanTouch and not p.CanQuery
			and not p.CanCollide and p.Transparency==0 and #p:GetChildren()==0)
		named[p.Name]=named[p.Name] or {}
		table.insert(named[p.Name],p)
	end
	peak=math.max(peak,parts)
	assert(parts<=128 and #named.Brace==4 and #named.Guard==2 and #named.Eye==2 and #named.Boot==2 and #named.Flame==2)
	assert((named.Shard~=nil)==(side==0))
	-- The overlapping stones must not share a front plane at a joint.
	assert(#named.Arch==7)
	table.sort(named.Arch,function(a,b) return a.CFrame.X<b.CFrame.X end)
	for i=2,7 do
		local a,b=named.Arch[i-1],named.Arch[i]
		assert(math.abs((a.CFrame.Z+a.Size.Z/2)-(b.CFrame.Z+b.Size.Z/2))>0.03,"coplanar arch")
	end
	assert(view.Standard.Color==r.Color3.fromRGB(table.unpack(config.squad("archers").color)))
	assert(math.abs(view.Way.CFrame.X-side*3.218)<0.001)
	local last,grounded={},{}
	local lift,dip=0,0
	for instant=0,42 do
		if instant>0 then assert(step)(1/15) end
		count+=1
		for _,name in {"Finial","Standard","Yard","Face","Grip","Pole","BowHand","Boot","Tip","Rail","Fletching","Arrow","Flame"} do
			for _,p in named[name] or {} do
				local b=bounds(camera,p,width)
				if name=="Face" then assert(b.w>=9 and b.h>=11,"illegible face") end
				if name=="Standard" then assert(b.w>16 and b.h>17,"illegible standard") end
			end
		end
		near(named.Pole,view.Grip.CFrame.Position)
		near(named.Yew,view.BowHand.CFrame.Position)
		for _,p in named.Sleeve do
			near(named.Mantle,tangent(p,1))
			near(named.Guard,tangent(p,-1))
		end
		for _,p in named.Guard do near({view.Grip,view.BowHand},tangent(p,-1)) end
		for _,p in named.Thigh do
			near(named.Hem,tangent(p,1))
			near(named.Shin,tangent(p,-1))
		end
		for _,p in named.Shin do near(named.Boot,tangent(p,-1)) end
		apart(named.Boot[1],named.Boot[2])
		local planted=false
		for _,p in named.Boot do
			local q=p.CFrame.Position
			local gap=q.Y-p.Size.Y/2
			assert(gap>=-0.001 and gap<0.24)
			local down=gap<0.001
			if down and grounded[p] then assert((last[p]-q).Magnitude<0.002,"boot slid") end
			last[p],grounded[p]=q,down
			planted=planted or down
			lift=math.max(lift,gap)
			for _,brace in named.Brace do assert(distance(brace,q)>0.34,"boot through timber") end
		end
		assert(planted)
		for _,p in named.Tip do
			local dy=math.abs(p.CFrame.ZVector.Y)*p.Size.Z/2
			assert(p.CFrame.Y-dy>0.018,"bow hits floor")
		end
		assert(view.Ferrule.CFrame.Y>0.12)
		dip=math.max(dip,math.abs(view.Pole.CFrame.UpVector.X))
	end
	assert(not step and lift>0.21)
	if side==0 then
		assert(dip>0.75 and view.Face.CFrame.Y<2.92 and view.Coat.CFrame.Z<0)
		assert(view.Standard.CFrame.X>view.Face.CFrame.X+1.1)
	else
		assert(dip<0.17 and view.Face.CFrame.Y>3 and view.Coat.CFrame.X*side>3)
		assert(view.Coat.CFrame.Z>view.Rail.CFrame.Z)
	end
	local still=view.Standard.CFrame
	gui.ReducedMotionEnabled=true
	local quiet=open(parent,reports[5+side],width,{age=0})
	assert(not step and quiet.Standard.CFrame==still)
	gui.ReducedMotionEnabled=false
	parent:Destroy()
end
for _,width in {212,268,432} do
	for side=-1,1 do inspect(side,width) end
end
print("PASS  9 real reports, "..count.." poses, "..peak.." parts max")

-- Never substitute the Vanguard's contact, a guessed outcome, or a
-- partially revealed report for the selected squad's recorded passage.
local function refuse(report,width)
	local parent=frame()
	assert(not scene.mount(parent,config,report,width,visible,{age=0}))
	assert(not step and #parent:GetChildren()==0)
	parent:Destroy()
end
for i,report in reports do
	if i<4 or i>6 then refuse(report,212) end
end
for _,width in {0,-1,211,math.huge,0/0,"265"} do refuse(reports[4],width) end
for _,bad in {{},false,{mode="practice",phaseEvents={}}} do refuse(bad,212) end
local function broken(i,edit)
	local clone=serde.decode("json",serde.encode("json",reports[i]))
	local events=clone.phaseEvents
	local wall,block
	for j,e in events do
		if e.squad=="archers" then
			if e.phase=="wall" then wall=j end
			if e.phase=="courtyard" then block=j end
		end
	end
	edit(clone,events,wall,block)
	refuse(clone,212)
end
broken(4,function(rep) rep.mode="attack" end)
broken(4,function(rep) rep.validated=nil end)
broken(5,function(_,ev) table.remove(ev) end)
broken(5,function(_,ev,w) table.remove(ev,w) end)
broken(5,function(_,ev,w,b) table.remove(ev,b) end)
broken(5,function(_,ev,w,b) ev[b].squad="vanguard" end)
broken(5,function(_,ev,w,b) ev[b],ev[w]=ev[w],ev[b] end)
broken(5,function(_,ev,w,b) table.insert(ev,b,ev[b]) end)
broken(4,function(_,ev,w) table.insert(ev,w,ev[w]) end)
broken(4,function(_,ev,w) ev[w].position.x=56.02 end)
broken(4,function(_,ev,w,b) ev[b].casualties=1 end)
broken(5,function(_,ev,w,b) ev[b].casualties=0 end)
broken(5,function(_,ev,w,b) ev[b].feature="keep" end)
broken(5,function(_,ev,w,b) ev[b].position.y=34 end)
broken(6,function(_,ev,w,b) ev[b].code="barricadeHit" end)
broken(6,function(_,ev) ev[#ev].code="siegeLost" end)

local parent,clock=frame(),{age=0}
local view=open(parent,reports[4],212,clock)
local initial=view.Face.CFrame
shown=false
assert(step)(1)
assert(clock.age==0 and view.Face.CFrame==initial)
shown=true
parent.Visible=false
assert(step)(1)
assert(clock.age==0 and view.Face.CFrame==initial)
parent.Visible=true
assert(step)(1/15) -- the first beat is held on the threshold
for _=1,3 do
	assert(step)(1/60)
	assert(view.Face.CFrame==initial)
end
assert(step)(1/60)
assert(view.Face.CFrame~=initial)
assert(step)(1.23)
local held,age=view.Face.CFrame,clock.age
view:Destroy()
assert(step)(1)
assert(not step and clock.age==age)
view=open(parent,reports[4],268,clock)
assert(view.Face.CFrame==held)
gui.ReducedMotionEnabled=true
assert(step)(0.001)
assert(not step and clock.age==42/15)
local still=view.Face.CFrame
view=open(parent,reports[4],432,{age=0})
assert(not step and view.Face.CFrame==still)
assert(not scene.mount(parent,config,reports[1],432,visible,clock))
assert(not parent:FindFirstChild("LastBannerScene"))
gui.ReducedMotionEnabled=false
view=open(parent,reports[5],212,{age=0})
parent.Parent=nil
assert(step)(0.001)
assert(not step)
print("PASS  stopped Archers, invalid receipts, hidden pages, 15 Hz, remount, reduced motion and detach")
