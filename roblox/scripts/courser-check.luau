--!strict
-- Original closed triangle shells on the actual client herd poses.
-- Lune exercises local geometry only, not GPU upload, Roblox or a device.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local function noop() end
local modules: any = {
	Buildings = require("../src/shared/Buildings"), Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"), MarchPath = require("../src/shared/MarchPath"),
	PaddockSpec = require("../src/shared/PaddockSpec"),
}
local container: any = {}
function container:FindFirstChild(name) return if modules[name] then name else nil end
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local heartbeat
local run = { Heartbeat = { Connect = function(_, fn)
	assert(not heartbeat)
	heartbeat = fn
	return { Disconnect = function() heartbeat = nil end }
end } }
local gui = r.Instance.new("PlayerGui")
local person = { Parent = players, UserId = 88, FindFirstChildOfClass = function(_, name)
	return if name == "PlayerGui" then gui else nil
end }
local prefs = {ReducedMotionEnabled = false}
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"),
	Players = players, RunService = run, GuiService = prefs }
local env: any = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = r.Instance.new("Folder"), game = { GetService = function(_, name) return services[name] end },
	script = { Parent = container }, require = function(name) return assert(modules[name], name) end,
	task = { spawn = noop, defer = function(fn, ...) fn(...) end }, print = noop,
}
local function load(path)
	local file = "roblox/src/" .. path .. ".luau"
	return luau.load(fs.readFile(file), {debugName = file, environment = env})()
end
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder" } do
	modules[name] = load("server/" .. name)
end
local file = require("@lune/process").args[1] or "roblox/src/client/Courser.luau"
local Courser = luau.load(fs.readFile(file),{debugName=file,environment=env})()
local home: any = { id = "home", name = "Court", isCapital = true, x = 19, y = 33, buildings = {},
	kingdomId = "ours", horses = 96, stateVersion = 1 }
local away = { id = "away", kingdomId = "other", isCapital = true, x = 17, y = 45, horses = 96 }
local snapshot: any = {world={id="valley", villages={away, home}}, kingdom={id="ours"}}
local stable = cf(home.x * modules.Config.TILE_STUDS + 115, 0, home.y * modules.Config.TILE_STUDS - 60)
	* r.CFrame.Angles(0, -math.pi/2, 0)
local function box(pose, size)
	local half = size/2
	local a, b, c = pose.XVector * half.X, pose.YVector * half.Y, pose.ZVector * half.Z
	local extent = v(math.abs(a.X)+math.abs(b.X)+math.abs(c.X), math.abs(a.Y)+math.abs(b.Y)+math.abs(c.Y),
		math.abs(a.Z)+math.abs(b.Z)+math.abs(c.Z))
	return pose.Position - extent, pose.Position + extent
end
local blocks = {}
for _, level in {0,1,10,20} do
	home.buildings.stable = level
	home.stateVersion += 1
	modules.SettlementBuilder.onState(person, snapshot, "ours")
	local detail = assert(gui:FindFirstChild("SettlementDetail_home", true))
	local lot = detail.B_stable
	assert(lot:GetAttribute("Level") == level and lot:FindFirstChild("InteractPrompt",true))
	assert(math.abs(detail.Ground.CFrame.Y + detail.Ground.Size.Y/2) < 0.001)
	for _, part in lot:GetDescendants() do
		if not part:IsA("BasePart") then continue end
		local lo, hi = box(stable:ToObjectSpace(part.CFrame), part.Size)
		if hi.Z > 13 and lo.Y < 9 then
			table.insert(blocks, {lo=lo, hi=hi, name=part.Name, level=level})
		end
	end
end
local world = r.Instance.new("Workspace")
world.CurrentCamera.CFrame = stable * cf(-9,4.5,30)
env.workspace = world
modules.SoldierBuild = load("shared/SoldierBuild")
local herd = load("client/Paddock")
local parts, frames, calls = {}, {}, 0
r.implementMethod("Workspace","BulkMoveTo", function(_, items, poses, mode)
	assert(#items == #poses and #items <= 80 and mode == r.Enum.BulkMoveMode.FireCFrameChanged)
	parts, frames, calls = items, poses, calls + 1
end)
herd.update(snapshot)
heartbeat(0)
assert(#parts == 80)
local spec = modules.PaddockSpec
local meshes, order = {}, {}
local cost, vertices, shells = 0,0,0
local function inRange(n,limit)
	return type(n) == "number" and n>=1 and n<=limit and n==math.floor(n)
end
-- Signed ray crossings work on overlapping shells too. A vertex firmly
-- inside the adjoining piece proves contact, unlike overlapping boxes.
local function inside(triangles,x,y,z)
	local winding = 0
	for _,t in triangles do
		if y<t[1] or y>t[2] or z<t[3] or z>t[4] then continue end
		local dy,dz = y-t[6],z-t[7]
		local a,b = (dy*t[13]-dz*t[12])*t[14], (dz*t[9]-dy*t[10])*t[14]
		if a>0 and b>0 and a+b<1 and t[5]+a*t[8]+b*t[11]>x then winding += t[15] end
	end
	return winding>0
end
local function embedded(triangles,x,y,z)
	-- Opposite tiny offsets avoid accepting a coincident seam.
	return inside(triangles,x+0.0002,y-0.00013,z+0.00017)
		and inside(triangles,x-0.0002,y+0.00013,z-0.00017)
end
local function connected(name,components)
	local function enters(a,b)
		for _,p in a.points do
			if embedded(b.triangles,p[1],p[2],p[3]) then return true end
		end
		return false
	end
	local attached = {table.remove(components,1)}
	while #components>0 do
		local previous = #components
		for i=#components,1,-1 do
			local shell = components[i]
			for _,linked in attached do
				if enters(shell,linked) or enters(linked,shell) then
					table.insert(attached,table.remove(components,i))
					break
				end
			end
		end
		if previous==#components then error(name.." has a detached shell near triangle "..components[1].first) end
	end
end

local function validate(name, mesh)
	local points, faces, palette = mesh.vertices, mesh.faces, mesh.palette
	assert(#points>=4 and #points<=4096 and #faces>=4 and #faces<=8192, name.." shape cost")
	assert(#mesh.colors == #faces and #palette>0, name.." missing colour")
	local xyz, triangles = {},{}
	for _,c in palette do
		assert(typeof(c)=="Color3" and c.R>=0 and c.R<=1 and c.G>=0 and c.G<=1 and c.B>=0 and c.B<=1, name.." invalid palette")
	end
	for i=1,#points do
		local p = points[i]
		assert(typeof(p)=="Vector3" and p.Magnitude<math.huge,name.." nonfinite vertex")
		xyz[i] = {p.X,p.Y,p.Z}
	end
	-- A shell is connected through edges, never just through a shared
	-- point. Check every edge once in each direction, then the orientation
	-- of each component independently (tiny ears count as much as a body).
	local parent, edges, volumes, used = {},{},{},{}
	local function root(i)
		while parent[i]~=i do
			parent[i] = parent[parent[i]]
			i = parent[i]
		end
		return i
	end
	local function pair(i,a,b)
		local key = math.min(a,b)*4097+math.max(a,b)
		local previous = edges[key]
		if previous == nil then edges[key] = if a<b then i else -i; return end
		assert(previous~=0 and (previous<0)==(a<b),name.." non-manifold or reversed edge")
		edges[key] = 0
		parent[root(math.abs(previous))] = root(i)
	end
	for i=1,#faces do
		local f = faces[i]
		assert(#f == 3 and inRange(mesh.colors[i],#palette),name.." triangle or colour index")
		for j=1,3 do
			assert(inRange(f[j],#points),name.." vertex index")
			used[f[j]] = true
		end
		local a,b,c = points[f[1]],points[f[2]],points[f[3]]
		local u,w = b-a,c-a
		local n = u:Cross(w)
		assert(n.Magnitude>1e-10 and n.Magnitude<math.huge,name.." invalid normal at triangle "..i)
		parent[i], volumes[i] = i,a:Dot(n)
		pair(i,f[1],f[2])
		pair(i,f[2],f[3])
		pair(i,f[3],f[1])
		-- Project onto YZ for fast signed intersections along local +X.
		if math.abs(n.X)>1e-11 then
			table.insert(triangles,{math.min(a.Y,b.Y,c.Y),math.max(a.Y,b.Y,c.Y),
				math.min(a.Z,b.Z,c.Z),math.max(a.Z,b.Z,c.Z),a.X,a.Y,a.Z,
				u.X,u.Y,u.Z,w.X,w.Y,w.Z,1/n.X,math.sign(n.X),i})
		end
	end
	for _, unmatched in edges do assert(unmatched==0,name.." open edge") end
	for i=1,#points do assert(used[i],name.." orphan vertex") end
	local signed, groups, components = {},{},{}
	for i,volume in volumes do
		local component = root(i)
		signed[component] = (signed[component] or 0)+volume
		local group = groups[component]
		if not group then
			group = {points={},triangles={},first=i}
			groups[component] = group
			table.insert(components,group)
		end
		for _,index in faces[i] do group.points[index] = xyz[index] end
	end
	for _,volume in signed do
		assert(volume>1e-10 and volume<math.huge,name.." inward or flat shell")
		shells += 1
	end
	for _,triangle in triangles do
		table.insert(groups[root(triangle[16])].triangles,triangle)
	end
	if #components>1 then connected(name,components) end
	vertices += #points
	cost += #faces
	return {points=xyz, triangles=triangles}
end
for i,shape in spec.horseSpecs(1) do
	local name = shape.name
	assert(not meshes[name] and name == parts[i].Name)
	meshes[name] = validate(name,assert(Courser.mesh(name),name.." missing mesh"))
	order[i] = name
end
assert(#order == spec.HORSE_PARTS and cost < 7000,"courser triangle budget")
print(string.format("Courser  %d vertices, %d triangles, %d closed outward shells",vertices,cost,shells))

local witnesses = {}
local function overlaps(i,j)
	local source, target = meshes[parts[i].Name], meshes[parts[j].Name]
	local x,y,z,ax,bx,cx,ay,by,cy,az,bz,cz = frames[j]:ToObjectSpace(frames[i]):GetComponents()
	local function buried(p)
		local u,w,h = p[1],p[2],p[3]
		local px,py,pz = x+u*ax+w*bx+h*cx,y+u*ay+w*by+h*cy,z+u*az+w*bz+h*cz
		return embedded(target.triangles,px,py,pz)
	end
	local key = i*100+j
	if witnesses[key] and buried(witnesses[key]) then return true end
	for _,p in source.points do
		if buried(p) then witnesses[key] = p; return true end
	end
	return false
end

local function envelope(mesh,pose)
	local x,y,z,ax,bx,cx,ay,by,cy,az,bz,cz = pose:GetComponents()
	local x0,x1,y0,y1,z0,z1 = math.huge,-math.huge,math.huge,-math.huge,math.huge,-math.huge
	for _,p in mesh.points do
		local u,w,h = p[1],p[2],p[3]
		local px,py,pz = x+u*ax+w*bx+h*cx,y+u*ay+w*by+h*cy,z+u*az+w*bz+h*cz
		x0,x1 = math.min(x0,px),math.max(x1,px)
		y0,y1 = math.min(y0,py),math.max(y1,py)
		z0,z1 = math.min(z0,pz),math.max(z1,pz)
	end
	return v(x0,y0,z0),v(x1,y1,z1)
end
local bones = {{2,1},{3,2},{4,3},{5,1},{6,1},{7,1},{8,1},{9,1},{10,2}}
local swept, contact, lift, grass, worst = {},0,{},math.huge,0
for i=1,spec.MAX_DISPLAY do swept[i]={lo=v(100,100,100),hi=v(-100,-100,-100),muzzle=math.huge} end
-- Sample the full-resolution mesh at rest, the grazing plateau and
-- staggered footfalls. Another test sweeps 600 steps of the base rig.
local times = {0,0.44,1.1,1.5,2.5,3.3,4.45,4.60,4.75,4.88,5.02,5.18,5.33,5.5,5.7,6,7.4,9.7,11,13.5,15,16,18,19.8}
local last = 0
for _,time in times do
	heartbeat(time-last)
	last = time
	assert(#parts==spec.BUDGET and #frames==#parts)
	for horse,area in swept do
		local base = (horse-1)*#order
		local planted = 0
		for j,name in order do
			local index = base+j
			assert(parts[index].Name == name)
			local pose = stable:ToObjectSpace(frames[index])
			local lo,hi = envelope(meshes[name],pose)
			area.lo,area.hi = area.lo:Min(lo),area.hi:Max(hi)
			assert(lo.Y>=-0.004,string.format("%s below ground at %.2fs, %.4f",name,time,lo.Y))
			if name == "Muzzle" then
				area.muzzle = math.min(area.muzzle,lo.Y)
				grass = math.min(grass,lo.Y)
			elseif name:find("Leg") then
				local foot = box(pose,parts[index].Size)
				if foot.Y<0.001 then
					worst = math.max(worst,math.abs(lo.Y))
					planted += 1
				elseif lo.Y>0.16 then lift[name]=true end
			end
		end
		assert(planted>=2,"lost stance")
		for _,link in bones do
			local i,j = base+link[1],base+link[2]
			assert(overlaps(i,j) or overlaps(j,i),string.format("%s detached from %s, horse %d at %.2fs",parts[i].Name,parts[j].Name,horse,time))
			contact += 1
		end
	end
end
local clearance = math.huge
for i,area in swept do
	local lo,hi = area.lo,area.hi
	assert(lo.X>6 or hi.X< -6,"stable steps blocked")
	assert(area.muzzle<0.2,"horse "..i.." cannot graze")
	for _,block in blocks do
		local a,b = block.lo,block.hi
		local gap = math.max(a.X-hi.X,lo.X-b.X,a.Y-hi.Y,lo.Y-b.Y,a.Z-hi.Z,lo.Z-b.Z)
		assert(gap>0.05,string.format("horse %d near %s at level %d, gap %.3f",i,block.name,block.level,gap))
		clearance = math.min(clearance,gap)
	end
	for j=1,i-1 do
		local gap = math.max(swept[j].lo.X-hi.X,lo.X-swept[j].hi.X)
		assert(gap>0.1,"horses overlapped")
		clearance = math.min(clearance,gap)
	end
end
print(string.format("Motion  %d poses, %d mesh contacts, stance error %.4f, muzzle %.3f, clearance %.3f",#times*#swept,contact,worst,grass,clearance))
assert(worst<0.004,"hoof above grass in stance")
for _,name in order do
	if name:find("Leg") then assert(lift[name],name.." never lifted") end
end
herd.update(nil)
assert(not heartbeat and not world:FindFirstChild("PaddockHerd"))
print("PASS  connected closed shells, valid indices, palette, normals, planted stance, grazing, clearance at stable levels 0/1/10/20")
