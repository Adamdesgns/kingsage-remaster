--!strict
-- Simulated Studio mesh API and timing. Run the real street rig twice:
-- its original parts provide an independent reference for each pose.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v, new = r.CFrame.new, r.Vector3.new, r.Instance.new
local modules, jobs, mode = {}, {}, "ok"
local run, live = {}, {IsStudio=function() return false end}
local gui, api = {ReducedMotionEnabled=false}, {}
local requests, warnings, retired, made = 0, 0, 0, 0
local function service(_, name)
	if name == "RunService" then return run end
	if name == "GuiService" then return gui end
	if name == "TweenService" or name == "Lighting" then return {} end
	assert(name == "AssetService", name)
	requests += 1
	return api
end
local env: any = {
	game={GetService=service}, Instance=r.Instance, Enum=r.Enum, Vector3=r.Vector3, CFrame=r.CFrame, Color3=r.Color3, UDim2=r.UDim2,
	task={defer=function(f) table.insert(jobs,coroutine.create(f)) end},
	Content={fromObject=function(editor) return editor end},
	script={Parent={
		WaitForChild=function(_, key) return key end,
		FindFirstChild=function(_, key)
			assert(key ~= "Courser", "Merlin loaded the herd")
			if mode == "missing" and key == "WayfarerSculpt" then return nil end
			return key
		end,
	}},
	require=function(key) return assert(modules[key],key) end,
	warn=function(message)
		assert(message:find("keeping original Merlin",1,true),message)
		warnings += 1
	end,
}
local function load(name, server)
	local path = "roblox/src/" .. (if server then "server/" else "client/") .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(path),{environment=env,debugName=path})()
	return modules[name]
end
load("WorldStyle",true)
local builder = load("MerlinWayfarer",true)
local art = load("WayfarerSculpt")
load("PaddockGallery")
local gallery, acting, effigy = load("MerlinGallery"), load("MerlinActing"), load("MerlinEffigy")
local names = {"Face", "Coat", "StaffSleeve", "BookSleeve", "Forearm", "Grip", "BookHand"}
local shapes = {}
for _, name in names do
	local data = art.mesh(name)
	local lo, hi = data.vertices[1], data.vertices[1]
	for _, point in data.vertices do lo,hi = lo:Min(point),hi:Max(point) end
	shapes[name] = {data=data,offset=cf((lo+hi)/2),size=hi-lo}
	print(string.format("PASS  actual %s input, %d vertices, %d triangles, %d colors",name,#data.vertices,#data.faces,#data.palette))
end

local expected, allShells, rejected = nil, {}, 0
modules.WayfarerSculpt = {mesh=function(name)
	expected = assert(shapes[name])
	local data = art.mesh(name)
	if mode == "invalid" and name == "Coat" then data.vertices[1] = v(0/0,0,0) end
	return data
end}
function api:CreateEditableMesh()
	if mode == "memory" and expected == shapes.Coat then return nil end
	made += 1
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
		retired += 1
	end
	return editor
end
function api:CreateMeshPartAsync(editor,options)
	assert(options.CollisionFidelity == r.Enum.CollisionFidelity.Box)
	local data = expected.data
	assert(editor.vertices == #data.vertices and editor.normals == #data.vertices and editor.colors == #data.palette)
	assert(editor.lit == #data.faces and editor.painted == #data.faces)
	coroutine.yield("engine")
	if mode == "denied" and expected == shapes.Coat then error("unavailable") end
	if mode == "rollback" and expected == shapes.BookHand then
		-- A parenting error after all old pieces are detached and the
		-- first six are visible must roll back the whole costume immediately.
		return setmetatable({Destroy=function() rejected += 1 end},{
			__newindex = function(self,key,value)
				if key == "Parent" then
					assert(value.Face:IsA("MeshPart") and #value:GetChildren() == 14)
					rejected += 1
					error("cannot parent hand")
				end
				rawset(self,key,value)
			end,
		})
	end
	local shell = new("MeshPart")
	shell.LocalTransparencyModifier = 0
	table.insert(allShells,shell)
	return shell
end
local function resume(index)
	local worker = jobs[index or #jobs]
	local ok, reason = coroutine.resume(worker)
	assert(ok, tostring(reason))
	return reason
end
local function finish()
	for _ = 1,#names+1 do if not resume() then return end end
	error("Unbounded loader")
end
local function add(kind,name,parent)
	local item = new(kind)
	item.Name,item.Parent = name,parent
	return item
end
local scene = add("Folder","Scene",nil)
local folder = add("Folder","Settlements",scene)
local source = add("Model","OwnerSource",new("PlayerGui"))
for key,value in {VillageId="home",OwnerUserId=24,PrivatePlayerGuiSource=true,Foreign=false,VisibilityLayer="OwnerDetail"} do
	source:SetAttribute(key,value)
end
builder.build(source,cf(230,0,-375))
local function copy()
	local detail = source:Clone()
	detail.Parent = folder
	detail:SetAttribute("PrivatePlayerGuiSource",nil)
	for _, item in detail.Merlin:GetChildren() do item.LocalTransparencyModifier = 0 end
	return detail
end
local details, reference = {home=copy()},{home=copy()}
local function stamp(model)
	local poses = {}
	for _, item in model:GetChildren() do poses[item] = item.CFrame end
	return poses
end
local sourceRest = stamp(source.Merlin)
local player = {UserId=24,Character=add("Model","Visitor",scene)}
local root = add("Part","HumanoidRootPart",player.Character)
local base = source.Merlin.Mantle.CFrame
root.CFrame = base * cf(0,0,24)
local time, snapshot = 1.6, nil
local world = {CurrentCamera={CFrame=base * cf(0,0,10)},GetServerTimeNow=function() return time end,
	FindFirstChild=function(_,name) return scene:FindFirstChild(name) end,
	BulkMoveTo=function(_,parts,poses)
		assert(#poses == #parts and (#parts == 23 or #parts == 13))
		for i,part in parts do
			assert(part.Parent == details.home.Merlin or part.Parent == reference.home.Merlin)
			part.CFrame = poses[i]
		end
	end,
}
local function state(owner,alert)
	snapshot = {kingdom={id="ours"},world={villages={{id="home",kingdomId=owner or "ours"}}},
		watchReports=if alert then {{status="at_walls",targetVillageId="home"}} else {}}
end
local function launch(clock,models)
	clock.Heartbeat = {Connect=function(_,fn)
		assert(not clock.step)
		clock.step=fn
		return {Disconnect=function() clock.step=nil end}
	end}
	return acting.start(clock,world,models,player,function() return snapshot end)
end
function run:IsStudio() return mode ~= "production" end
local function frame(both)
	if both then live.step(0.1) end
	run.step(0.1)
	assert(run.step)
end
local function restored(model, rest)
	assert(not gallery.originals(model) and #model:GetChildren() == 32 and model.Mantle.LocalTransparencyModifier == 0)
	assert(model.Mantle.MeetMerlin.Parent == model.PrimaryPart)
	for part,pose in rest do assert(part.Parent == model and part.CFrame == pose, part.Name .. " not restored") end
end
state()
local model = details.home.Merlin
local rest, prompt = stamp(model), model.Mantle.MeetMerlin
for _, condition in {"production","missing","memory","denied","invalid"} do
	mode = condition
	local q, n, prior = #jobs, requests, warnings
	local stop = launch(run,details)
	for _ = 1,6 do frame() end
	if condition == "production" or condition == "missing" then
		assert(#jobs == q and requests == n and prior == warnings)
	else
		finish()
		assert(warnings == prior+1 and requests == n+1)
		for _ = 1,18 do frame() end
		assert(#jobs == q+1 and not gallery.originals(model) and model.Pages.FacingPage)
	end
	stop()
	restored(model,rest)
	assert(retired == made)
end
print("PASS  no production work, missing art, memory, permission and malformed geometry retain acting without retry")

mode = "rollback"
local rollback = launch(run,details)
for _ = 1,5 do frame() end
finish()
local queued = #jobs
for _ = 1,15 do frame() end
assert(#jobs == queued and rejected == 2 and #model:GetChildren() == 32)
assert(model.Face:IsA("Part") and model.Pages.FacingPage and model.Mantle.LocalTransparencyModifier == 0)
rollback()
restored(model,rest)
assert(made == retired)
print("PASS  refused final shell restores the complete actor and continues reading")

mode = "ok"
local stop, control = launch(run,details), launch(live,reference)
for _ = 1,5 do frame(true) end
for _ = 1,#names do
	assert(resume() == "engine")
	frame(true)
end
assert(not resume())
assert(#model:GetChildren() == 32 and model.Face:IsA("Part"), "Async completion installed a costume")
local function near(a,b)
	for _, d in {a.Position-b.Position,a.XVector-b.XVector,a.YVector-b.YVector} do assert(d.Magnitude < 0.001) end
end
local high = 0
local function pose()
	frame(true)
	local actual = reference.home.Merlin
	assert(model.PrimaryPart == prompt.Parent and model.Mantle.MeetMerlin == prompt)
	assert(model.Mantle.LocalTransparencyModifier == 1 and model.Mantle.CFrame == base)
	assert(#model:GetChildren() == 15)
	local count = 0
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then count += 1 end
	end
	assert(count <= 27)
	high = math.max(high,count)
	for name, shape in shapes do
		local part = model:FindFirstChild(name)
		assert(part:IsA("MeshPart") and part.Anchored and not part.CanTouch and not part.CanCollide and not part.CanQuery)
		assert(not part.Archivable and (part.Size-shape.size).Magnitude < 0.00005 and part.Color == r.Color3.new(1,1,1))
		local original = actual:FindFirstChild(name)
		if name == "StaffSleeve" or name == "BookSleeve" then
			for _, sleeve in actual:GetChildren() do
				if sleeve.Name ~= "Sleeve" then continue end
				if (base:ToObjectSpace(sleeve.CFrame).X < 0) == (name == "StaffSleeve") then original = sleeve end
			end
		end
		near(part.CFrame,original.CFrame * shape.offset)
	end
	for _,name in {"RowanStaff","Pages","LeatherCover","Amber"} do
		near(model:FindFirstChild(name).CFrame,actual:FindFirstChild(name).CFrame)
	end
	assert(#model.Pages:GetChildren() == #actual.Pages:GetChildren())
	for _, part in model.Pages:GetChildren() do
		if part.Name == "Cuff" then
			assert(part.Transparency == 1 and actual.Pages.Cuff.Transparency == 0)
			near(part.CFrame,actual.Pages.Cuff.CFrame)
		else
			assert(part.Transparency < 1)
		end
	end
end
for _ = 1,20 do pose() end
assert(high == 27 and model.Pages.FacingPage)
local parent = new("Frame")
effigy.mount(parent,model,false)
local view = assert(parent:FindFirstChild("MerlinPortrait"))
assert(#view:GetChildren() == 33 and view.Face:IsA("Part") and view.Coat:IsA("Part"))
assert(view.Mantle.LocalTransparencyModifier == 0 and model.Mantle.LocalTransparencyModifier == 1)
assert(not view:FindFirstChild("MeetMerlin",true) and not view:FindFirstChild("FocalLight",true))
near(view.Face.CFrame,base:ToObjectSpace(source.Merlin.Face.CFrame))
for _, x in {-5,4} do
	root.CFrame = base*cf(x,0,6)
	for _ = 1,10 do pose() end
end
state(nil,true)
for _ = 1,15 do pose() end
assert(#model.Pages:GetChildren() == 0)
gui.ReducedMotionEnabled = true
frame(true)
restored(model,rest)
assert(view.Face and view.Mantle.LocalTransparencyModifier == 0 and made == retired)
control()
stop()
stop()
print("PASS  55 moving poses across all seven shells match the original actor, 15 direct parts, 27 with book, prompt and independent 32-part portrait")
gui.ReducedMotionEnabled = false
state()
stop = launch(run,details)
local function start()
	for _ = 1,5 do frame() end
	finish()
	frame()
	assert(gallery.originals(model) and model.Face:IsA("MeshPart"))
end
for _, loss in {"owner","role","stale","far","prompt","detach","missing shell"} do
	start()
	if loss == "owner" then state("other")
	elseif loss == "role" then details.home:SetAttribute("PrivatePlayerGuiSource",true)
	elseif loss == "stale" then snapshot=nil
	elseif loss == "far" then root.CFrame=base*cf(0,0,56)
	elseif loss == "prompt" then prompt.Parent=nil
	elseif loss == "detach" then details.home.Parent=nil
	else model.Face.Parent=nil end
	frame()
	state()
	details.home.Parent=folder
	details.home:SetAttribute("PrivatePlayerGuiSource",nil)
	root.CFrame=base*cf(3,0,8)
	prompt.Parent=model.Mantle
	restored(model,rest)
	assert(made == retired)
end
-- Finish the second engine job while the current snapshot belongs to
-- someone else, then try a late arrival against a fresh installation.
for _ = 1,5 do frame() end
for _ = 1,#names do assert(resume() == "engine") end
state("other")
assert(not resume() and #model:GetChildren() == 32)
frame()
restored(model,rest)
state()
for _ = 1,5 do frame() end
local pending = #jobs
assert(resume() and resume())
details.home = copy()
local previous = model
model = details.home.Merlin
start()
restored(previous,rest)
local head = model.Face
assert(not resume(pending) and model.Face == head and gallery.originals(model))
local obsolete = details.home
local record = gallery.originals(model)
details.home = copy()
model = details.home.Merlin
rest = stamp(model)
obsolete:Destroy()
start()
for _, part in record.whole do
	assert(not pcall(function() return part.Name end), "Detached original survived destroyed publication")
end
stop()
restored(model,rest)
for part, at in sourceRest do assert(part.CFrame == at and part.Parent == source.Merlin) end
for _, part in allShells do assert(not pcall(function() return part.Name end), "Leaked mesh") end
assert(made == retired)
print("PASS  owner, source, stale, distance, prompt, detach, shell loss, changed publication, late job and destroy")
