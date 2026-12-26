--!strict
-- Two isolated Lune towns, one with the actual Studio costume and one
-- with the normal blocks. Simulate mesh creation, scheduling and failures.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, new = r.CFrame.new, r.Instance.new
local artNames = {"Apron","Headwear","LeftSleeve","RightSleeve","BreadBoard","LoafOne","LoafTwo"}
local shapes, jobs, modules, scenes = {}, {}, {}, {}
local editors, shells, mode, warnings, requests = {}, {}, "ok", 0, 0
local shared = {WaitForChild=function(self,name) return if name=="WorldShared" then self else name end}
local assets, expected, denied = {}, nil, 0
local function environment(sim)
	local run = {IsStudio=function() return sim.studio end,Heartbeat={Connect=function(_,f)
		assert(not sim.step)
		sim.step=f
		return {Disconnect=function() sim.step=nil end}
	end}}
	return {
		Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,Vector2=r.Vector2,UDim2=r.UDim2,CFrame=r.CFrame,Color3=r.Color3,
		workspace=sim.world,Content={fromObject=function(editor) return editor end},
		game={GetService=function(_,name)
			if name=="RunService" then return run end
			if name=="GuiService" then return {ReducedMotionEnabled=false} end
			if name=="ReplicatedStorage" then return shared end
			assert(name=="AssetService" and sim.studio,name)
			requests+=1
			return assets
		end},
		script={Parent={FindFirstChild=function(_,name)
			assert(sim.studio and name~="Courser","unexpected gallery load")
			if mode==name then return nil end
			return name
		end}},
		require=function(name)
			if mode=="slow" and name=="BakerGallery" then coroutine.yield("require") end
			return assert(modules[name],name)
		end,
		task={defer=function(f) assert(sim.studio);table.insert(jobs,coroutine.create(f)) end},
		warn=function(s) assert(s:find("keeping original baker",1,true),s); warnings+=1 end,
	}
end
local function load(env,path)
	local src="roblox/src/"..path..".luau"
	return luau.load(fs.readFile(src),{environment=env,debugName=src})()
end
local function town(studio)
	local t:any={world=new("Workspace"),studio=studio,calls=0}
	scenes[t.world]=t
	t.env=environment(t)
	t.world.CurrentCamera.CFrame=cf(220,5,530)
	return t
end
local a,b = town(false),town(true)
for _,name in {"SoldierBuild","VillagerSpec","Config"} do modules[name]=load(a.env,"shared/"..name) end
a.folk,b.folk=load(a.env,"client/Villagers"),load(b.env,"client/Villagers")
local sculpt=load(b.env,"client/BakerSculpt")
modules.PaddockGallery=load(b.env,"client/PaddockGallery")
modules.BakerGallery=load(b.env,"client/BakerGallery")
local vertices,faces=0,0
for _,name in artNames do
	local data=sculpt.mesh(name)
	local lo,hi=data.vertices[1],data.vertices[1]
	for _,p in data.vertices do lo,hi=lo:Min(p),hi:Max(p) end
	shapes[name]={name=name,data=data,size=hi-lo,offset=cf((lo+hi)/2)}
	vertices+=#data.vertices
	faces+=#data.faces
end
assert(vertices<=4096 and faces<=8192)
print(string.format("INPUT %d original pieces, %d vertices, %d triangles",#artNames,vertices,faces))
modules.BakerSculpt={mesh=function(name)
	expected=assert(shapes[name])
	local data=sculpt.mesh(name)
	if mode=="oversize" and name=="BreadBoard" then data.vertices=table.create(1025,data.vertices[1]) end
	if mode=="palette" and name=="BreadBoard" then data.palette=table.create(33,data.palette[1]) end
	if mode=="damaged" and name=="BreadBoard" then data.faces[1][1]=0 end
	if mode=="aggregate" then
		for i=#data.vertices+1,1024 do data.vertices[i]=data.vertices[1] end
	end
	return data
end}
function assets:CreateEditableMesh()
	if mode=="memory" and expected.name=="LoafOne" then return nil end
	local edit={shape=expected,points={},normals=0,faces=0,colors=0}
	local data=expected.data
	function edit:AddVertex(p)
		local i=#self.points+1
		if mode~="aggregate" then assert((p+expected.offset.Position-data.vertices[i]).Magnitude<0.00001) end
		self.points[i]=p
		return 7*i
	end
	function edit:AddNormal() self.normals+=1;return 3*self.normals end
	function edit:AddTriangle(x,y,z)
		self.faces+=1
		for i,id in {x,y,z} do assert(id==data.faces[self.faces][i]*7) end
		return self.faces
	end
	function edit:AddColor(color,alpha)
		self.colors+=1
		assert(color==data.palette[self.colors] and alpha==1)
		return 5*self.colors
	end
	function edit:SetFaceColors(face,ids)
		for _,id in ids do assert(id==5*data.colors[face]) end
	end
	function edit:SetFaceNormals(face,ids)
		for i,id in ids do assert(id==3*data.faces[face][i]) end
	end
	function edit:Destroy()
		assert(not self.dead and (not self.shell or not self.shell.Parent))
		self.dead=true
	end
	table.insert(editors,edit)
	return edit
end
function assets:CreateMeshPartAsync(editor,options)
	assert(options.CollisionFidelity==r.Enum.CollisionFidelity.Box and #editor.points==editor.normals)
	assert(editor.faces==#editor.shape.data.faces)
	coroutine.yield("engine")
	if mode=="denied" and editor.shape.name=="LoafTwo" then error("mesh disabled") end
	if mode=="rollback" and editor.shape.name=="LoafTwo" then
		return setmetatable({Destroy=function() denied+=1 end},{__newindex=function(t,k,val)
			if k=="Parent" then
				assert(#val:GetChildren()==55 and val.BreadBoard:IsA("MeshPart"))
				denied+=1
				error("cannot install final piece")
			end
			rawset(t,k,val)
		end})
	end
	local shell=new("MeshPart")
	editor.shell=shell
	shells[shell]=editor
	return shell
end
local function resume(job)
	local ok,reason=coroutine.resume(job)
	assert(ok,tostring(reason))
	return reason
end
local function finish()
	for _,job in jobs do while coroutine.status(job)~="dead" do resume(job) end end
end
local function released()
	for _,editor in editors do assert(editor.dead,"retained editor") end
	for shell in shells do assert(not shell.Parent,"retained costume") end
end
local home={id="one",kingdomId="ours",x=1,y=2,isCapital=true,realmOfPower=1000}
local other={id="two",kingdomId="them",x=1,y=2,isCapital=true}
local snapshot:any={kingdom={id="ours"},world={id="first",villages={other,home}}}
local function update(value)
	for _,t in {a,b} do t.folk.update(value,10) end
end
r.implementMethod("Workspace","BulkMoveTo",function(world,parts,frames,method)
	local sim=assert(scenes[world])
	assert(#parts==56 and #frames==56 and method==r.Enum.BulkMoveMode.FireCFrameChanged)
	local folder=assert(world:FindFirstChild("VillageFolk"))
	assert(#folder:GetChildren()==56 and #folder:GetDescendants()==88 and folder:GetAttribute("VisualPartCount")==56)
	for i,p in parts do
		assert(p.Parent==folder and p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery)
		p.CFrame=frames[i]
	end
	sim.parts,sim.calls=parts,sim.calls+1
end)
local original,baker,slots={}, {},0
local maxError,samples=0,0
local function inspect(dressed)
	local count=0
	for i,p in b.parts do
		local source=a.parts[i]
		assert(p.Name==source.Name)
		local shape=if dressed and baker[i] then shapes[source.Name] else nil
		if shape then
			count+=1
			local editor=assert(shells[p])
			assert(not editor.dead and editor.shape==shape)
			assert(p:IsA("MeshPart") and p.Color==r.Color3.new(1,1,1) and not p.CastShadow and not p.Archivable)
			assert((p.Size-shape.size).Magnitude<0.00001)
			local expectedFrame=source.CFrame*shape.offset
			local delta=(p.CFrame.Position-expectedFrame.Position).Magnitude
			maxError=math.max(maxError,delta)
			assert(delta<0.0003 and (p.CFrame.XVector-source.CFrame.XVector).Magnitude<0.0001
				and (p.CFrame.YVector-source.CFrame.YVector).Magnitude<0.0001,p.Name)
			assert(original[i].Parent==nil and p.Parent==b.world.VillageFolk)
		else
			assert(p==original[i] and p:IsA("Part") and p.CFrame==source.CFrame,"lost original "..source.Name)
		end
	end
	assert(count==(if dressed then #artNames else 0))
	if dressed then samples+=1 end
end
local function advance(dt,dressed)
	for _,t in {a,b} do
		local n=t.calls
		t.step(dt)
		assert(t.calls==n+1,"animation batch count changed")
	end
	if not next(original) then
		original=table.clone(b.parts)
		local actor=0
		for i,part in b.parts do
			if part.Name=="Kirtle" then actor+=1 end
			baker[i]=modules.VillagerSpec.ARCHETYPES[actor]=="baker"
			if part.Name=="BreadBoard" then slots=i end
		end
	end
	inspect(dressed)
end
local function begin(test)
	mode=test
	original={}
	update(snapshot)
	advance(0.25,false)
	return jobs[#jobs]
end
local function leave()
	update(nil)
	assert(not a.step and not b.step and not b.world:FindFirstChild("VillageFolk"))
	finish()
	released()
end

-- Raise the tray while the final async conversion is suspended. Check
-- the exact display before the next heartbeat, then interrupt the offer.
local start=begin("ok")
assert(requests==0 and #jobs==1)
resume(start)
local worker=jobs[#jobs]
for _=1,#artNames do
	assert(resume(worker)=="engine")
	advance(0.25,false)
end
local arrival=0.8+65/6+0.7
advance(arrival+1.10-(#artNames+1)*0.25,false)
assert(a.parts[slots].CFrame.Y>3.96)
resume(worker)
inspect(true)
snapshot.watchReports={{targetVillageId=home.id,status="approaching"}}
local from=a.parts[slots].CFrame
update(snapshot)
advance(1/30,true)
assert((a.parts[slots].CFrame.Position-from.Position).Magnitude>0.1)
for _=1,90 do advance(1/30,true) end
snapshot.watchReports=nil
update(snapshot)
for _=1,150 do advance(1/30,true) end
for _=1,420 do advance(1/24,true) end
assert(#jobs==2 and #editors==#artNames and warnings==0)
snapshot.watchReports={{targetVillageId=home.id,status="at_walls"}}
update(snapshot)
assert(not a.step and not b.step)
snapshot.watchReports=nil
leave()
print(string.format("PASS  %d paired poses, worst pivot error %.6f studs, one 56-part batch, warning and battle",samples,maxError))
for _,test in {"BakerGallery","PaddockGallery","BakerSculpt","memory","denied","oversize","palette","aggregate","damaged","rollback"} do
	local prior,old,count=warnings,requests,#editors
	begin(test)
	finish()
	advance(0.4,false)
	local fired=requests
	update(snapshot)
	finish()
	advance(0.4,false)
	assert(fired==requests,"retried optional load")
	if string.find(test,"Gallery") or test=="BakerSculpt" then
		assert(old==requests and prior==warnings)
	else
		assert(old+1==requests and prior+1==warnings,test)
	end
	if test=="aggregate" then assert(#editors-count==4,"ignored total budget") end
	released()
	leave()
end
assert(denied==2,"final parent rollback never exercised")
print("PASS  absent module, reduced memory, denied API, damaged art, per-shape and total limits, final-slot rollback")
-- A slow require or a late engine result can finish after the same
-- physical street has been reused by an entirely new publication.
for _,test in {"slow","ok"} do
	local pending=begin(test)
	if test=="slow" then
		assert(resume(pending)=="require")
	else
		resume(pending)
		pending=jobs[#jobs]
		for _=1,#artNames do assert(resume(pending)=="engine") end
	end
	local prior=warnings
	snapshot.world.id..="2"
	local latest=begin("ok")
	resume(latest)
	local current=jobs[#jobs]
	while coroutine.status(current)~="dead" do resume(current) end
	inspect(true)
	resume(pending)
	assert(warnings==prior and jobs[#jobs]==current)
	advance(1/60,true)
	snapshot.world.villages={other}
	update(snapshot)
	assert(not b.step and not a.step)
	released()
	snapshot.world.villages={other,home}
	leave()
end
local blocked=begin("ok")
resume(blocked)
assert(resume(jobs[#jobs])=="engine")
b.world.VillageFolk.Parent=nil
b.step(0.1)
assert(not b.step)
leave()
local queued=begin("ok")
resume(queued)
assert(resume(jobs[#jobs])=="engine")
local cap=b.world.VillageFolk:GetAttribute("VisualPartBudget")
b.world.VillageFolk:SetAttribute("VisualPartBudget",55)
finish()
b.world.VillageFolk:SetAttribute("VisualPartBudget",cap)
advance(0.1,false)
leave()
print("PASS  stale require, late seventh mesh, owner loss, detached folder, capacity change and release")
