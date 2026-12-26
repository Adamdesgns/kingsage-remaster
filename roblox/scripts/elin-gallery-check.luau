--!strict
-- Real Captain Elin at Emberfall scale, simulated owner transport, heartbeat
-- and camera. This exercises geometry and lifetime, not Studio rendering.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local modules, settings = {}, {ReducedMotionEnabled=false}
local container = {WaitForChild=function(_, key) return key end, FindFirstChild=function(_, key) return if modules[key] then key else nil end}
local warnings, requests, mode = 0, 0, "ok"
local services, jobs, editors, shells = {}, {}, {}, {}
local studio = true
local env: any = {
	game={GetService=function(_, name) return if name == "GuiService" then settings else services[name] or container end},
	script={Parent=container}, require=function(name) return assert(modules[name]) end,
	Content={fromObject=function(item) return item end},
	task={defer=function(fn) table.insert(jobs,coroutine.create(fn)) end},
	Vector3=r.Vector3, Color3=r.Color3, CFrame=r.CFrame, Instance=r.Instance, Enum=r.Enum,
	warn=function(message) warnings += 1; assert(message:find("keeping original captain",1,true),message) end,
}
local function load(path)
	local file = "roblox/src/"..path..".luau"
	return luau.load(fs.readFile(file), {environment=env, debugName=file})()
end
modules.WorldStyle = load("server/WorldStyle")
local builder = load("server/CaptainElin")
local function add(kind, name, parent)
	local part = r.Instance.new(kind)
	part.Name, part.Parent = name, parent
	return part
end
local scene = add("Folder", "Scene", nil)
local folder = add("Folder", "Settlements", scene)
local gui = add("PlayerGui", "PlayerGui", nil)
local source = add("Model", "SettlementDetail_home", gui)
local player = {UserId=88, Character=add("Model","Character",scene)}
local root = add("Part","HumanoidRootPart",player.Character)
local head = add("Part","Head",player.Character)
for key, value in {VillageId="home", Foreign=false, OwnerUserId=88, VisibilityLayer="OwnerDetail", PrivatePlayerGuiSource=true} do
	source:SetAttribute(key,value)
end
builder.build(source, cf(19*220,0,33*220))
local function copy()
	local clone = source:Clone()
	clone:SetAttribute("PrivatePlayerGuiSource",nil)
	clone.Parent = folder
	return clone
end
local detail, away = copy(), copy()
env.workspace=scene
services.Players={LocalPlayer=player}
services.AssetService={}
for _,part in detail.CaptainElin:GetChildren() do part.LocalTransparencyModifier=if part.Name=="Braid" then .24 else 0 end
away:SetAttribute("VillageId","away")
away:SetAttribute("OwnerUserId",17)
local details = {home=detail, away=away}
local base = detail.CaptainElin.Breastplate.CFrame
local function stand(x,z,y: number?)
	head.CFrame = base * cf(x,y or 1.25,z)
	root.CFrame = head.CFrame * cf(0,-1.5,0)
end
stand(0,22)
local camera = {CFrame=base*cf(0,2.1,14), CameraType=r.Enum.CameraType.Custom}
local clock, moves, rollback = 1.25, 0, 0
local world = {
	CurrentCamera=camera, GetServerTimeNow=function() return clock end,
	FindFirstChild=function(_, key) assert(key=="Settlements"); return scene:FindFirstChild(key) end,
	BulkMoveTo=function(_, parts, poses, mode)
		assert(mode == r.Enum.BulkMoveMode.FireCFrameChanged and #parts == 17 and #poses == 17)
		for i, part in parts do
			assert(part.Parent == details.home.CaptainElin and part.Parent.Parent.Parent == folder)
			assert(part.Name ~= "Breastplate" and part.Anchored and not part.CanQuery and not part.CanCollide and not part.CanTouch)
			part.CFrame = poses[i]
		end
		moves += 1
	end,
}
local tick: any
local run = {IsStudio=function() return studio end,Heartbeat={Connect=function(_, callback)
	assert(not tick)
	tick = callback
	return {Disconnect=function() tick=nil end}
end}}
local function state(status, id)
	local home = {id="home", kingdomId="ours"}
	return {kingdom={id="ours"}, world={villages={home,{id="away",kingdomId="other"}}},
		watchReports=if status then {{status=status,targetVillageId=id}} else {}}
end
local snapshot: any = state()
local function current() return snapshot end
local captain = load("client/ElinActing")
local warning = load("client/MerlinActing").warning
services.RunService=run
modules.PaddockGallery=load("client/PaddockGallery")
modules.ElinGallery=load("client/ElinGallery")
local art=load("client/ElinSculpt")
local names={"Face","ShieldRim","Glove","Sleeve","Vambrace","Pauldrons"}
local shapes, expected={},nil
local verts,faces=0,0
for _,name in names do
	local data=art.mesh(name)
	local lo,hi=data.vertices[1],data.vertices[1]
	for _,point in data.vertices do lo,hi=lo:Min(point),hi:Max(point) end
	shapes[name]={data=data,offset=cf((lo+hi)/2),size=hi-lo,name=name}
	verts+=#data.vertices
	faces+=#data.faces
	local edges={}
	for _,triangle in data.faces do
		local a,b,c=data.vertices[triangle[1]],data.vertices[triangle[2]],data.vertices[triangle[3]]
		assert((b-a):Cross(c-a).Magnitude>0.0000001,name.." collapsed triangle")
		for k,i in triangle do
			local j=triangle[k%3+1]
			local key=math.min(i,j)*8192+math.max(i,j)
			edges[key]=(edges[key] or 0)+(if i<j then 1 else -1)
		end
	end
	for _,n in edges do assert(n==0,name.." open surface or reversed triangle") end
end
assert(verts<=7168 and faces<=14336)
print(string.format("PASS  six closed carvings, %d vertices and %d triangles",verts,faces))
modules.ElinSculpt={mesh=function(name)
	expected=assert(shapes[name])
	local data=art.mesh(name)
	if mode=="oversize" and name=="Face" then data.vertices=table.create(4097,v(0,0,0)) end
	if mode=="broken" and name=="Face" then data.vertices[1]=v(0/0,0,0) end
	return data
end}
local api=services.AssetService
function api:CreateEditableMesh()
	if mode == "memory" and expected == shapes.Vambrace then return nil end
	requests += 1
	local editor = {vertices=0,normals=0,faces=0,colors=0,lit=0,painted=0}
	local data, middle = expected.data, expected.offset.Position
	function editor:AddVertex(p)
		self.vertices += 1
		assert((p + middle - data.vertices[self.vertices]).Magnitude < 0.00001)
		return 3*self.vertices
	end
	function editor:AddNormal(normal)
		assert(normal == nil)
		self.normals += 1
		return self.normals*7
	end
	function editor:AddColor(color,alpha)
		self.colors += 1
		assert(color == data.palette[self.colors] and alpha == 1)
		return 41 + self.colors
	end
	function editor:AddTriangle(a,b,c)
		self.faces += 1
		for i,id in {a,b,c} do assert(id == 3*data.faces[self.faces][i]) end
		return self.faces
	end
	function editor:SetFaceColors(id,colors)
		for _, color in colors do assert(color == 41 + data.colors[id]) end
		self.painted += 1
	end
	function editor:SetFaceNormals(id,normals)
		for i,n in normals do assert(n == 7*data.faces[id][i]) end
		self.lit += 1
	end
	function editor:Destroy()
		assert(not self.dead)
		self.dead = true
		assert(not self.shell or not self.shell.Parent)
	end
	table.insert(editors,editor)
	return editor
end
function api:CreateMeshPartAsync(editor,options)
	assert(options.CollisionFidelity == r.Enum.CollisionFidelity.Box)
	local data = expected.data
	assert(editor.vertices == #data.vertices and editor.normals == #data.vertices and editor.colors == #data.palette)
	assert(editor.lit == #data.faces and editor.painted == #data.faces)
	coroutine.yield("engine")
	if mode=="denied" and expected==shapes.Glove then error("no permission") end
	if mode=="rollback" and expected==shapes.Glove then
		return setmetatable({Destroy=function() end},{
			__newindex=function(t,k,value)
				if k=="Parent" then
					assert(#value:GetChildren()==25 and value.Pauldrons:IsA("MeshPart"))
					rollback+=1
					error("late refusal")
				end
				rawset(t,k,value)
			end
		})
	end
	local p=r.Instance.new("MeshPart")
	editor.shell=p
	shells[p]=editor
	return p
end

local function resume(job)
	local ok,reason=coroutine.resume(job)
	assert(ok,tostring(reason))
	return reason
end
local function finish()
	for _,job in jobs do while coroutine.status(job)~="dead" do resume(job) end end
end
local function noResources()
	for _,editor in editors do assert(editor.dead) end
	for p in shells do assert(not p.Parent,"mesh survived a handback") end
end
local function start()
	clock=1.25
	snapshot=state()
	stand(0,22)
	return captain.start(run,world,details,player,current,warning)
end
local function step(dt)
	clock+=dt
	assert(tick)(dt)
end
local actor=detail.CaptainElin
local chest=actor.Breastplate
local prompt=chest.TrainDefense
local rest,fade={},{}
for _,part in actor:GetChildren() do rest[part]=part.CFrame; fade[part]=part.LocalTransparencyModifier end
local function verifyChest()
	assert(#actor:GetChildren()==26 and #actor:GetDescendants()==27)
	assert(actor.PrimaryPart==chest and chest.CFrame==base and chest.TrainDefense==prompt and prompt.Parent==chest)
	assert(chest.LocalTransparencyModifier==0)
end
local function blocks()
	verifyChest()
	for p,frame in rest do
		assert(p.Parent==actor and p.CFrame==frame,p.Name.." pose not restored")
		assert(p.LocalTransparencyModifier==fade[p],p.Name.." invisible after stop")
	end
end
local function move(i)
	if i==16 then stand(4,7)
	elseif i==40 then stand(-3,6)
	elseif i==58 then snapshot=state("approaching","home")
	elseif i==82 then snapshot=state()
	elseif i==98 then stand(0,21) end
	local before=moves
	step(1/15)
	assert(moves==before+1 and tick,"lost the original batch")
end
-- Capture the genuine plain figure as an independent pose reference.
local frames={}
studio=false
local stop=start()
step(.4)
for i=1,120 do
	move(i)
	local frame={}
	for _,name in names do frame[name]=actor[name].CFrame end
	frames[i]=frame
end
stop()
blocks()
assert(#jobs==0 and requests==0)
studio=true
assert(not modules.ElinGallery.start(source.CaptainElin) and not modules.ElinGallery.start(away.CaptainElin))
stop=start()
step(.4)
assert(#jobs==1 and requests==0)
finish()
local maxError,highestSeam=0,-math.huge
local cap=cf(.961,0,-.064)*r.CFrame.Angles(0,0,-.192)
for i=1,120 do
	move(i)
	verifyChest()
	local meshes,hidden=0,0
	for _,p in actor:GetChildren() do
		local s=shapes[p.Name]
		if s then
			meshes+=1
			assert(p:IsA("MeshPart") and shells[p] and p.Color==r.Color3.new(1,1,1) and not p.Archivable)
			assert(p.Anchored and not p.CanTouch and not p.CanQuery and not p.CanCollide and not p.CastShadow)
			local expectedPose=frames[i][p.Name]*s.offset
			local error=(p.CFrame.Position-expectedPose.Position).Magnitude
			maxError=math.max(error,maxError)
			assert(error<.002 and (p.CFrame.XVector-expectedPose.XVector).Magnitude<.0001
				and (p.CFrame.YVector-expectedPose.YVector).Magnitude<.0001,p.Name.." pivot drift")
		elseif p.LocalTransparencyModifier==1 then hidden+=1 end
	end
	assert(meshes==6 and hidden==8)
	-- The old square shoulder pierced the steel above its brass trim
	-- at full extension. Only the folds toward the elbow emerge.
	local plate=actor.Pauldrons.CFrame*shapes.Pauldrons.offset:Inverse()*cap
	local arm=plate:ToObjectSpace(actor.Sleeve.CFrame*shapes.Sleeve.offset:Inverse())
	for _,point in shapes.Sleeve.data.vertices do
		if point.Z>0 then
			local q=arm:PointToWorldSpace(point)
			highestSeam=math.max(highestSeam,q.Y)
			assert(q.Y<.375 and (q.X/.447)^2+(q.Z/.509)^2<.90,"sleeve seam through shoulder")
		end
	end
	if i%6==0 then
		-- In the leaf frame the fingertips sit above the lower edge,
		-- with points on each side of the metal at all four knuckles.
		local hand=actor.HingeLeaf.CFrame:ToObjectSpace(actor.Glove.CFrame*shapes.Glove.offset:Inverse())
		local tips,knuckles,thumb={},{},false
		for _,q in shapes.Glove.data.vertices do
			local p=hand:PointToWorldSpace(q)
			for j,x in {-.061,.059,.189,.307} do
				if math.abs(p.X-x)<.045 then
					if p.Y>-.126 and p.Y<.055 and p.Z>.095 then tips[j]=true end
					if p.Y<-.17 and p.Z<-.08 then knuckles[j]=true end
				end
			end
			if p.Y>.173 and p.Z>.074 and p.X>.14 then thumb=true end
		end
		for j=1,4 do assert(tips[j] and knuckles[j],"lost finger "..j) end
		assert(thumb)
	end
end
assert(requests==6 and warnings==0,warnings)
assert(highestSeam>.25)
print(string.format("PASS  upper seam height %.3f studs, shoulder crown height 0.423 studs",highestSeam))
settings.ReducedMotionEnabled=true
step(.1)
blocks()
noResources()
stop()
settings.ReducedMotionEnabled=false
print(string.format("PASS  120 paired poses, four curled fingers and thumb, 26 slots, one moving batch, %.6f stud worst pivot error",maxError))

-- Async work must never attach after a distant viewer comes back.
stop=start()
step(.4)
local old=jobs[#jobs]
for i=1,6 do assert(resume(old)=="engine") end
stand(0,52)
step(.1)
blocks()
stand(0,6)
step(.4)
local fresh=jobs[#jobs]
while coroutine.status(fresh)~="dead" do resume(fresh) end
step(.1)
local newFace=actor.Face
assert(newFace:IsA("MeshPart"))
resume(old)
assert(actor.Face==newFace and #actor:GetChildren()==26)
detail:SetAttribute("OwnerUserId",11)
step(.1)
blocks()
stop()
noResources()
detail:SetAttribute("OwnerUserId",player.UserId)
for _,fault in {"oversize","memory","denied","broken","rollback"} do
	local before=warnings
	mode=fault
	stop=start()
	step(.4)
	finish()
	step(.1)
	assert(warnings==before+(if fault=="rollback" then 0 else 1),fault)
	noResources()
	for p in rest do assert(p.Parent==actor and p.LocalTransparencyModifier==fade[p]) end
	local n=#jobs
	for _=1,5 do step(.1) end
	assert(#jobs==n,"retried a failed optional costume")
	stop()
	blocks()
end
assert(rollback==1)
print("PASS  no live load, owner-only, reduced motion, delayed retirement, memory cap, denied mesh and last-slot rollback")
