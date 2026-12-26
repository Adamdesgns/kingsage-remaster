--!strict
-- Test the original carved model at the moving Wayfarer pivots, with simulated owner transport, heartbeat
-- and camera. This exercises geometry and lifetime, not Studio rendering.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local cf, v = r.CFrame.new, r.Vector3.new
local modules, settings = {}, {ReducedMotionEnabled=false}
local container = {WaitForChild=function(_, key) return key end}
local env: any = {
	game={GetService=function(_, name) return if name == "GuiService" then settings else container end},
	script={Parent=container}, require=function(name) return assert(modules[name]) end,
	Vector3=r.Vector3, Color3=r.Color3, CFrame=r.CFrame, Instance=r.Instance, Enum=r.Enum,
	warn=error,
}
local function load(path)
	local file = "roblox/src/"..path..".luau"
	return luau.load(fs.readFile(file), {environment=env, debugName=file})()
end
modules.WorldStyle = load("server/WorldStyle")
local builder = load("server/MerlinWayfarer")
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
away:SetAttribute("VillageId","away")
away:SetAttribute("OwnerUserId",17)
local details = {home=detail, away=away}
local base = detail.Merlin.Mantle.CFrame
local function stand(x, z)
	head.CFrame = base * cf(x,0.76,z)
	root.CFrame = head.CFrame * cf(0,-1.5,0)
end
stand(0,24)
local clock, moves = 1.2, 0
local camera = {CFrame=base * cf(0,1,15)}
local world = {
	CurrentCamera=camera, GetServerTimeNow=function() return clock end,
	FindFirstChild=function(_, key) return scene:FindFirstChild(key) end,
	BulkMoveTo=function(_, parts, poses, mode)
		assert(mode == r.Enum.BulkMoveMode.FireCFrameChanged and #parts == 23 and #poses == 23)
		for i, part in parts do
			assert(part.Parent == details.home.Merlin and part.Parent.Parent.Parent == folder)
			part.CFrame = poses[i]
		end
		moves += 1
	end,
}
local tick: any
local run = {Heartbeat={Connect=function(_, callback)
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

local sculpt = load("client/WayfarerSculpt")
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
	assert(#mesh.colors == #faces and #palette>0 and #palette<=64, name.." missing colour")
	local xyz, triangles, radius = {},{},0
	for _,c in palette do
		assert(typeof(c)=="Color3" and c.R>=0 and c.R<=1 and c.G>=0 and c.G<=1 and c.B>=0 and c.B<=1, name.." invalid palette")
	end
	for i=1,#points do
		local p = points[i]
		assert(typeof(p)=="Vector3" and p.Magnitude<math.huge,name.." nonfinite vertex")
		xyz[i] = {p.X,p.Y,p.Z}
		radius = math.max(radius,p.Magnitude)
	end
	-- A shell is connected through edges, never just through a shared
	-- point. Check every edge once in each direction, then the orientation
	-- of each component independently (even on a tiny pupil or glint).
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
	for component,volume in signed do
		assert(volume>1e-10 and volume<math.huge,name.." inward or flat shell at triangle "..groups[component].first)
		shells += 1
	end
	for _,triangle in triangles do
		table.insert(groups[root(triangle[16])].triangles,triangle)
	end
	if #components>1 then connected(name,components) end
	vertices += #points
	cost += #faces
	return {points=xyz, faces=faces, triangles=triangles, colors=mesh.colors, radius=radius}
end

local forms = {}
local names = {"Face","Coat","StaffSleeve","BookSleeve","Forearm","Grip","BookHand"}
for _,name in names do forms[name]=validate(name,sculpt.mesh(name)) end
local face,coat = forms.Face,forms.Coat

-- Clip each carved triangle against all six planes of a block or book
-- part. Box-only checks reject empty corners of the swept hood. Testing
-- just vertices instead would miss a thin page cutting a triangle.
local function clip(poly, axis, sign, half)
	local out = {}
	local a = poly[#poly]
	local da = half-sign*a[axis]
	for _,b in poly do
		local db = half-sign*b[axis]
		if (da<0)~=(db<0) then
			local t = da/(da-db)
			table.insert(out,{a[1]+t*(b[1]-a[1]),a[2]+t*(b[2]-a[2]),a[3]+t*(b[3]-a[3])})
		end
		if db>=0 then table.insert(out,b) end
		a,da = b,db
	end
	return out
end
local function intersects(a,b,c,h)
	for i=1,3 do
		if math.min(a[i],b[i],c[i])>h[i] or math.max(a[i],b[i],c[i]) < -h[i] then return false end
	end
	local poly = {a,b,c}
	for i=1,3 do
		for _,side in {-1,1} do
			poly = clip(poly,i,side,h[i])
			if #poly==0 then return false end
		end
	end
	return true
end
local positions = {}
for _,form in forms do
	for i=#positions+1,#form.points do positions[i]={0,0,0} end
end
local function hitsBox(form,part)
	local pivot = form.anchor.CFrame
	local center = pivot:PointToObjectSpace(part.CFrame.Position)
	local size = part.Size
	if center.Magnitude > form.radius+size.Magnitude/2+0.002 then return end
	local half = {size.X/2+0.001,size.Y/2+0.001,size.Z/2+0.001}
	local x,y,z,ax,bx,cx,ay,by,cy,az,bz,cz = part.CFrame:ToObjectSpace(pivot):GetComponents()
	local lx,ly,lz,hx,hy,hz = 99,99,99,-99,-99,-99
	for i,p in form.points do
		local q = positions[i]
		local u,w,t = p[1],p[2],p[3]
		local X,Y,Z = x+ax*u+bx*w+cx*t, y+ay*u+by*w+cy*t, z+az*u+bz*w+cz*t
		lx,ly,lz = math.min(lx,X),math.min(ly,Y),math.min(lz,Z)
		hx,hy,hz = math.max(hx,X),math.max(hy,Y),math.max(hz,Z)
		q[1],q[2],q[3] = X,Y,Z
	end
	if lx>half[1] or hx < -half[1] or ly>half[2] or hy < -half[2] or lz>half[3] or hz < -half[3] then return end
	for i,f in form.faces do
		if intersects(positions[f[1]],positions[f[2]],positions[f[3]],half) then
			return i
		end
	end
	if embedded(form.triangles,center.X,center.Y,center.Z) then return 0 end
	return nil
end
local function bookClear(part)
	local hit = hitsBox(face,part)
	if hit then error(("Frame %d, %s clips the head at triangle %d"):format(moves,part.Name,hit)) end
end

local actor = detail.Merlin
local original = actor.Face.CFrame
local torso = actor.Coat.CFrame
for _,p in actor:GetChildren() do
	local key = p.Name
	if key=="Sleeve" then key=if base:ToObjectSpace(p.CFrame).X<0 then "StaffSleeve" else "BookSleeve" end
	if forms[key] then
		assert(not forms[key].anchor,"ambiguous "..key)
		forms[key].anchor = p
	end
end
for _,name in names do
	local form = forms[name]
	assert(form.anchor,"missing pivot for "..name)
	if form==face or form==coat then continue end
	local half = form.anchor.Size/2
	-- The reader's carved wrist includes the turned cuff behind the palm.
	local wrist = if name=="BookHand" then 0.6 else half.Z+0.2
	for _,p in form.points do
		assert(math.abs(p[1])<=half.X+0.2 and math.abs(p[2])<=half.Y+0.2 and p[3]>=-wrist and p[3]<=half.Z+0.2,
			name.." exceeds its original reach")
	end
end

-- Each sole must support the original stance across width and length,
-- not just touch the street at one point or overlap a boot in projection.
local floor = actor.Boot.CFrame.Y-actor.Boot.Size.Y/2
local feet = {}
for _,part in actor:GetChildren() do
	if part.Name=="Boot" then
		local center = torso:PointToObjectSpace(part.CFrame.Position)
		feet[math.sign(center.X)] = {center=center, left=9,right=-9,back=9,front=-9}
	end
end
for _,p in coat.points do
	local x,y,z = p[1],p[2],p[3]
	local gap = torso.Y+y-floor
	assert(math.abs(x)<=1.4 and math.abs(z)<=1.25 and y<=1.25 and gap>=-0.002,"coat exceeds the original stance")
	if gap>0.002 then continue end
	local foot = feet[math.sign(x)]
	assert(foot and math.abs(x-foot.center.X)<0.37 and math.abs(z-foot.center.Z)<0.59,"shoe misplaced")
	foot.left,foot.right = math.min(foot.left,x),math.max(foot.right,x)
	foot.front,foot.back = math.max(foot.front,z),math.min(foot.back,z)
end
for _,side in {-1,1} do
	local foot = feet[side]
	assert(foot.right-foot.left>0.45 and foot.front-foot.back>0.89,"boot off the street")
end

-- The two pupil surfaces in the carving's palette determine gaze.
-- Measure the actual centers, independently of the hidden block eyes.
local pupils = {}
for i,shade in face.colors do
	if shade~=20 then continue end
	for _,index in face.faces[i] do pupils[index]=face.points[index] end
end
local eyes = v(0,0,0)
for _,side in {-1,1} do
	local total,n = v(0,0,0),0
	for _,p in pupils do
		if math.sign(p[1])==side then
			total += v(p[1],p[2],p[3])
			n += 1
		end
	end
	assert(n>5,"missing pupil")
	local pupil = total/n
	assert(math.abs(pupil.X-side*0.2)<0.05 and math.abs(pupil.Y-0.1)<0.05
		and pupil.Z>0.4 and pupil.Z<0.5,"eyes misplaced or backwards")
	eyes += pupil/2
end
local hood,beard = {},{}
for _,p in face.points do
	local point = v(p[1],p[2],p[3])
	assert(point.Magnitude<=1.68 and math.abs(point.X)<=0.98 and point.Y<=1.02
		and point.Z>=-1.25 and point.Z<=0.98,"face outside the hood envelope")
	if point.Y < -0.33 and point.Z<0.08 then table.insert(hood,point) end
	if point.Y < -0.30 and point.Z>0.30 then table.insert(beard,point) end
end
local function collar(pose)
	for _,point in hood do
		local q = pose:PointToWorldSpace(point)
		if embedded(coat.triangles,q.X,q.Y,q.Z) then return true end
	end
	return false
end
-- During the original reading pose the entire length of Merlin's
-- beard disappeared into his mantle. Test the actual overlapping solids,
-- including the lifted book sleeve, not the height of the pivot.
local function checkBeard()
	local mantle = torso:ToObjectSpace(actor.Face.CFrame)
	local arm = forms.BookSleeve.anchor.CFrame:ToObjectSpace(actor.Face.CFrame)
	local visible, low = 0,0
	for _,p in beard do
		local a,b = mantle:PointToWorldSpace(p),arm:PointToWorldSpace(p)
		if not embedded(coat.triangles,a.X,a.Y,a.Z) and not embedded(forms.BookSleeve.triangles,b.X,b.Y,b.Z) then
			visible += 1
			low = math.min(low,p.Y)
		end
	end
	assert(#beard>40 and visible>=#beard*0.75 and low < -1.23,
		("beard buried in clothing, %d/%d points outside, lowest %.2f"):format(visible,#beard,low))
end
-- A joint often retains the same embedded vertex between poses. Reuse
-- that witness only after retesting its new position against the solid.
local lastOverlap = {}
local function joins(a,b)
	local function test(source,target,previous)
		local pose = target.anchor.CFrame:ToObjectSpace(source.anchor.CFrame)
		local function enters(p)
			local q = pose:PointToWorldSpace(v(p[1],p[2],p[3]))
			return embedded(target.triangles,q.X,q.Y,q.Z)
		end
		if previous then return enters(previous) end
		for _,p in source.points do
			if enters(p) then
				lastOverlap[a] = {source,target,p,b}
				return true
			end
		end
		return false
	end
	local prior = lastOverlap[a]
	if prior and prior[4]==b and test(prior[1],prior[2],prior[3]) then return true end
	return test(a,b) or test(b,a)
end
local function contacts()
	local pivot = actor.Face.CFrame
	assert(actor.Coat.CFrame==torso and collar(torso:ToObjectSpace(pivot)), "hood detached in pose "..moves)
	assert(joins(forms.BookSleeve,coat) and joins(forms.StaffSleeve,coat),"detached sleeve in pose "..moves)
	assert(joins(forms.Forearm,forms.StaffSleeve),"elbow gap in pose "..moves)
	assert(joins(forms.Grip,forms.Forearm) and hitsBox(forms.Grip,actor.RowanStaff),"lost staff in pose "..moves)
	assert(joins(forms.BookHand,forms.BookSleeve),"broken wrist in pose "..moves)
	assert(hitsBox(forms.BookHand,actor.Pages) or hitsBox(forms.BookHand,actor.LeatherCover),"lost book in pose "..moves)
	bookClear(actor.Pages)
	bookClear(actor.LeatherCover)
	for _,p in actor.Pages:GetChildren() do
		if p.Name=="Cuff" then continue end
		bookClear(p)
		-- The second leaf sweeps past the wrist before the book opens.
		assert(not hitsBox(forms.BookHand,p) and not hitsBox(forms.BookSleeve,p),
			"wrist crosses "..p.Name.." in pose "..moves)
	end
end
local acting = load("client/MerlinActing")
local stop = acting.start(run,world,details,player,current)
local function advance(n)
	for _=1,n do
		local dt = if moves==0 then 0.4 else 1/15
		local before = moves
		clock += dt
		tick(dt)
		assert(moves==before+1,"expected a fresh pose")
		contacts()
	end
	return base:ToObjectSpace(actor.Face.CFrame).ZVector
end
local function open()
	return actor.Pages:FindFirstChild("FacingPage")~=nil
end

contacts()
snapshot = state("approaching","away")
local read = advance(16)
assert(open() and read.X>0.34 and read.Y < -0.24, "the visitor's warning interrupted Merlin")
checkBeard()
local paper = actor.Pages.CFrame
local origin = paper:PointToObjectSpace(actor.Face.CFrame:PointToWorldSpace(eyes))
local direction = paper:VectorToObjectSpace(actor.Face.CFrame.ZVector)
assert(origin.Z < -actor.Pages.Size.Z/2 and direction.Z>0.2)
local hit = origin+direction*((-actor.Pages.Size.Z/2-origin.Z)/direction.Z)
assert(math.abs(hit.X)<0.18 and math.abs(hit.Y)<0.24,"gaze misses the writing")
stand(-5,6)
assert(advance(15).X < -0.57 and not open(),"missed visitor to the left")
stand(4,7)
assert(advance(15).X>0.43 and not open(),"missed visitor to the right")
stand(0,24)
clock = 1.2
advance(6)
assert(open(),"book failed to reopen before alarm")
snapshot = state("approaching","home")
stand(-6,5)
advance(17)
assert(not open() and actor.Face.CFrame.ZVector.Z>0.99,"failed to turn toward the gate")
stop()
assert(tick==nil and actor.Face.CFrame==original and #actor.Pages:GetChildren()==0)
print(("PASS  Wayfarer sculpture, %d vertices, %d triangles in %d closed shells, %d animated poses"):format(vertices,cost,shells,moves))
