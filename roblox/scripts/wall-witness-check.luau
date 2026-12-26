--!strict
-- Exercise the isolated wall carving with unedited game-core reports.
-- Lune computes geometric coverage, not native device or input evidence.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local serde,process=require("@lune/serde"),require("@lune/process")
local cfg=require("../src/shared/PracticeSiegeConfig")
local path="roblox/src/client/WallWitness.luau"
local Witness=luau.load(fs.readFile(path),{debugName=path,environment={
	CFrame=r.CFrame,Vector3=r.Vector3,UDim2=r.UDim2,Color3=r.Color3,Instance=r.Instance,Enum=r.Enum,
}})()
local plans={}
local function plan()
	local routes,objectives=cfg.defaults()
	table.insert(plans,{version=cfg.VERSION,routes=routes,objectives=objectives,defensePlan=cfg.DEFENSE_PLAN})
	return routes,objectives
end
plan()
for _,x in {0,50} do
	local routes=plan()
	routes.archers[3]={x=x,y=34}
	routes.riders[3]={x=100-x,y=34}
end
do
	local routes,objectives=plan()
	objectives.vanguard="keep"
	routes.archers[3],routes.riders[3]={x=50,y=34},{x=50,y=34}
end
for _,x in {56,57} do
	local routes=plan()
	routes.riders={{x=90,y=5},{x=72,y=33},{x=56,y=33},{x=x,y=83},{x=50,y=88}}
end
do
	local routes,objectives=plan()
	for _,id in {"archers","riders"} do
		objectives[id]="gate"
		routes[id]=cfg.defaultRoute(id,"gate")
	end
end
-- A full route, a route that would lose its assigned tower and a
-- snapped turn that will expose the Riders to lethal approach fire.
do
	local full=plan()
	full.riders={{x=90,y=5},{x=72,y=34},{x=72,y=48},{x=68,y=60},{x=58,y=72},{x=50,y=88}}
	local target=plan()
	target.riders={{x=90,y=5},{x=72,y=42},{x=50,y=88}}
	for _,extra in {false,true} do
		local routes,objectives=plan()
		objectives.riders,objectives.archers="keep","keep"
		routes.archers=cfg.defaultRoute("archers","keep")
		routes.riders={{x=90,y=5},{x=6,y=22},{x=80,y=22},{x=20,y=34},{x=50,y=88}}
		if extra then table.insert(routes.riders,5,{x=50,y=34}) end
	end
end
local child=process.exec("node",{"--input-type=module","--experimental-strip-types","-e",[[
	import { resolvePracticeSiege } from './packages/game-core/src/practice-siege.ts';
	const plans = JSON.parse(process.argv[1]);
	process.stdout.write(JSON.stringify(plans.map(plan => resolvePracticeSiege(plan))));
]],serde.encode("json",plans)})
assert(child.ok,child.stderr)
local reports=serde.decode("json",child.stdout)
assert(#reports==#plans)
local Review=require("../src/client/PracticeReview")
for _,i in {4,5,8,9} do
	local walk=assert(Review.walk(reports[i],"riders"))
	walk.id="riders"
	assert(not Review.bend(reports[i],walk,cfg),"offered an invalid turn at "..i)
end
local before,after=reports[10],reports[11]
local stamp=cfg.fingerprint(before.validated)
local change=assert(Review.bend(before,Review.walk(before,"riders"),cfg))
assert(cfg.fingerprint(change)==cfg.fingerprint(after.validated) and cfg.fingerprint(before.validated)==stamp)
assert(not Review.shortfall(before,cfg) and not Review.walk(after,"riders").steps.riders)
assert(Review.shortfall(after,cfg)=="Riders lost all 10 to tower fire before the wall.")
print("PASS  full line, protected tower, shut gate, edge entry and a new turn with no surviving Riders")
local parent=r.Instance.new("Frame")
local border=r.Instance.new("UIStroke")
parent.ZIndex,border.Parent=7,parent
local maxParts,n=0,0
local function show(events,shown,width)
	local prefix={}
	for i=1,shown do prefix[i]=events[i] end
	setmetatable(prefix,{__index=function() error("read beyond the selected event") end})
	local old=parent:FindFirstChild("WallWitness")
	assert(Witness.mount(parent,cfg,prefix,shown,width,n%2==0),"missing crossing "..shown)
	local view=assert(parent:FindFirstChild("WallWitness"))
	assert(old~=view and border.Parent==parent and #parent:GetChildren()==2)
	assert(view:IsA("ViewportFrame") and not view.Active and view.ZIndex==8 and view.Size==r.UDim2.new(1,0,0,112))
	local camera=assert(view:FindFirstChildOfClass("Camera"))
	local e=events[shown]
	local entered=e.code=="enteredFort"
	local x=(e.position.x-cfg.GATE.x)*0.24
	local token=view[e.squad]
	assert(math.abs(token.CFrame.X-x)<0.0002 and math.abs(view.Standard.CFrame.X-x)<0.0002)
	assert(view.Standard.Color==r.Color3.fromRGB(table.unpack(cfg.squad(e.squad).color)))
	assert((entered and token.CFrame.Z< -3.2) or (not entered and token.CFrame.Z>3.2))
	local gate,west,east=false,false,false
	for i=1,shown do
		local p=events[i]
		if p.code~="objectiveWon" then continue end
		if p.feature=="gate" then gate=true end
		if p.feature=="westTower" then west=true end
		if p.feature=="eastTower" then east=true end
	end
	local opening=cfg.GATE.openingHalfWidth*0.24
	assert((view:FindFirstChild("Bolt")==nil)==gate)
	for _,side in {"West","East"} do
		local won=if side=="West" then west else east
		assert((view:FindFirstChild(side.."Struck")~=nil)==won)
		assert((view:FindFirstChild(side.."Pennon")~=nil)~=won)
		local barrier=view[side.."Palisade"]
		local edge=math.abs(barrier.CFrame.X)-barrier.Size.X/2
		assert(math.abs(edge-opening)<0.001 and edge+barrier.Size.X>=12,"breach in the palisade")
		local leaf=view[side.."Leaf"]
		assert(math.abs(math.abs(leaf.CFrame.X)-leaf.Size.X/2-(if gate then opening else 0))<0.001)
		local tower=view[side.."Tower"]
		assert(math.abs(tower.CFrame.X-(cfg[side:upper().."_TOWER"].x-cfg.GATE.x)*0.24)<0.001)
	end
	local focal=56/math.tan(math.rad(camera.FieldOfView/2))
	local function bounds(p)
		local l,b,t,h=math.huge,-math.huge,math.huge,-math.huge
		for i=-1,1,2 do for j=-1,1,2 do for k=-1,1,2 do
			local q=camera.CFrame:PointToObjectSpace(p.CFrame*(p.Size*r.Vector3.new(i,j,k)/2))
			local u,y=width/2-focal*q.X/q.Z,56+focal*q.Y/q.Z
			assert(q.Z<0 and u>0 and u<width and y>0 and y<112,p.Name.." cropped at "..width.." x="..e.position.x)
			l,b,t,h=math.min(l,u),math.max(b,y),math.min(t,y),math.max(h,u)
		end end end
		return {left=l,right=h,top=t,bottom=b}
	end
	local parts,signs=0,0
	for _,p in view:GetChildren() do
		if p==camera then continue end
		assert(p:IsA("Part") and p.Anchored and not p.CanQuery and not p.CanTouch and not p.CanCollide and not p.CastShadow)
		parts+=1
		if cfg.squad(p.Name) then signs+=1 end
		if p.Name:find("Pennon") or p.Name:find("Struck") or p.Name:find("Staff")
			or p.Name:find("Tower") or p.Name:find("Leaf") or p.Name:find("Emblem")
			or p.Name=="Crosspiece" or p.Name=="Tail" or p.Name=="Shadow" then bounds(p) end
	end
	assert(signs==1 and parts<=90)
	maxParts=math.max(maxParts,parts)
	local standard,gateLine=bounds(view.Standard),bounds(view.Threshold)
	assert(standard.right-standard.left>11 and standard.bottom-standard.top>10)
	if entered then
		assert(standard.bottom+3<gateLine.top,"standard hidden behind gate")
	else
		assert(standard.top>gateLine.bottom+2,"marker crossed sill")
		if not gate then assert(standard.top>bounds(view.Lock).bottom,"badge hid the bolt") end
	end
	n+=1
	return view
end

for index,report in reports do
	local events=report.phaseEvents
	local crossings=0
	for i,e in events do
		if e.code~="enteredFort" and e.code~="blockedAtWall" then continue end
		crossings+=1
		for _,width in {212,230,330} do show(events,i,width) end
		if index==2 and e.squad~="vanguard" then assert(e.position.x==0 or e.position.x==100) end
		if index==5 and e.squad=="riders" then assert(e.position.x==56 and e.code=="enteredFort") end
		if index==6 and e.squad=="riders" then assert(e.code=="blockedAtWall" and e.position.x>=56 and e.position.x<56.1) end
	end
	assert(crossings==(if index==11 then 2 else 3))
end
print(("PASS  %d unedited reports, %d wall projections at 212/230/330 px, %d parts max"):format(#reports,n,maxParts))

local function sample(x,code,gate)
	return {{phase="wall",feature="gate",code=gate or "objectiveWon"},
		{phase="wall",code=code,squad="archers",position={x=x,y=34}}}
end
for _,x in {44,56} do
	show(sample(x,"enteredFort"),2,230)
	show(sample(x,"blockedAtWall"),2,230)
end
show(sample(56.02,"blockedAtWall"),2,230)
show(sample(43.98,"blockedAtWall"),2,230)
local function reject(events,shown,width)
	assert(not Witness.mount(parent,cfg,events,shown,width or 242,false))
	assert(not parent:FindFirstChild("WallWitness") and border.Parent==parent and #parent:GetChildren()==1)
end
for _,i in {0,1,2.5,3,0/0,math.huge} do reject(sample(50,"enteredFort"),i) end
for _,x in {-1,101,"44",0/0,math.huge,43.99,56.01} do reject(sample(x,"enteredFort"),2) end
reject(sample(50,"enteredFort"),2,211)
reject(sample(50,"enteredFort","objectiveHeld"),2)
reject(sample(51,"blockedAtWall"),2)
reject(reports[1].phaseEvents,#reports[1].phaseEvents)
reject(nil,1)
local bad=sample(50,"enteredFort")
bad[2].squad="unknown"
reject(bad,2)
bad=sample(50,"enteredFort")
bad[2].position.y=32
reject(bad,2)
bad=sample(50,"enteredFort")
bad[3]=bad[2]
reject(bad,3)
bad[2]=bad[1]
reject(bad,3)
print("PASS  edge receipts, hidden suffix guard, replacement and rejected prefixes")
