--!strict
-- Follow the actual Villagers rig and its fixed local pivots, including
-- both a complete offer and an interrupting warning. Simulated heartbeat,
-- real scene geometry, no client mesh allocation or device assumptions.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local v,cf=r.Vector3.new,r.CFrame.new
local scene=r.Instance.new("Workspace")
local home={id="village-1-capital",kingdomId="ours",x=19,y=33,realmOfPower=1100,isCapital=true}
local origin=cf(19*220,.6,33*220)
local snapshot:any={world={id="Emberfall",villages={home}},kingdom={id="ours"}}
scene.CurrentCamera.CFrame=origin*cf(-11,4,71)
local step:any
local shared={WaitForChild=function(self,name) return if name=="WorldShared" then self else name end}
local services={ReplicatedStorage=shared, GuiService={ReducedMotionEnabled=false}, RunService={Heartbeat={Connect=function(_,fn)
	assert(not step)
	step=fn
	return {Disconnect=function() step=nil end}
end}}}
local modules={}
local env={workspace=scene,game={GetService=function(_,name)return assert(services[name]) end},
	Vector3=r.Vector3,Vector2=r.Vector2,Color3=r.Color3,CFrame=r.CFrame,UDim2=r.UDim2,Instance=r.Instance,Enum=r.Enum,
	require=function(name) return assert(modules[name]) end}
local function load(path)
	local file="roblox/src/"..path..".luau"
	return luau.load(fs.readFile(file),{environment=env,debugName=file})()
end
for _,name in {"Config","SoldierBuild","VillagerSpec"} do modules[name]=load("shared/"..name) end
local folk=load("client/Villagers")
local frames,props={},{}
r.implementMethod("Workspace","BulkMoveTo",function(_,parts,poses,mode)
	assert(#parts==56 and #parts==#poses and mode==r.Enum.BulkMoveMode.FireCFrameChanged)
	local person,pose=0,{}
	for i,p in parts do
		if p.Name=="Kirtle" then person+=1 end
		if modules.VillagerSpec.ARCHETYPES[person]~="baker" then continue end
		if not props[p.Name] then props[p.Name]=p.Size end
		pose[p.Name]=origin:ToObjectSpace(poses[i])
	end
	table.insert(frames,pose)
end)
local arrival=.8+65/6+.7
folk.update(snapshot,0)
step(.8)
for _=1,72 do step(1/24) end
step(arrival-3.8-1/48)
for _=1,60 do step(1/24) end
folk.update(nil,15)
folk.update(snapshot,16)
step(arrival+1.10)
local alert=#frames
snapshot.watchReports={{targetVillageId=home.id,status="approaching"}}
folk.update(snapshot,30)
for _=1,72 do step(1/24) end
step(9)
local sheltered=#frames
snapshot.watchReports=nil
folk.update(snapshot,42)
for _=1,72 do step(1/24) end
step(11)
folk.update(nil,56)

local sculpt = load("client/BakerSculpt")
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
	assert(#points>=4 and #points<=1024 and #faces>=4 and #faces<=2048, name.." shape cost")
	assert(#mesh.colors == #faces and #palette>0 and #palette<=32, name.." missing colour")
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
	-- of each component independently (including both tails of the knot).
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
local names = {"BreadBoard","LoafOne","LoafTwo","Apron","Headwear","LeftSleeve","RightSleeve"}
for _,name in names do
	forms[name]=validate(name,sculpt.mesh(name))
	forms[name].anchor={}
end
assert(vertices<=4096 and cost<=8192 and shells>=10,"baker cost or incomplete shapes")
-- Clip each carved triangle against the six planes of the actual
-- moving limb. Box-only checks reject empty corners of the skirt. Testing
-- just vertices instead could miss a thigh cutting between two folds.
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

-- The uncarved head still carries the original seven portrait strokes.
-- Keep the folded band over the brow and the tied ends behind the cheek.
local cap=frames[1].Head:ToObjectSpace(frames[1].Headwear)
local rooted,knot=false,false
for _,p in forms.Headwear.points do
	local q=cap:PointToWorldSpace(v(p[1],p[2],p[3]))
	if (q/(props.Head/2)).Magnitude<0.995 then rooted=true end
	if q.Z>0.28 and math.abs(q.X)<0.27 then assert(q.Y>0.119,"covered brow") end
	if math.abs(q.X)>0.53 and q.Y<0.09 and q.Z<0 then knot=true end
end
assert(rooted and knot,"detached or untied cap")

-- Both thin cuts must actually open in the lighter loaf. Measure the
-- creases and footprint in board space. All bearing points have solid
-- oak directly below them and the heels stay clear of the thumbs.
local board=forms.BreadBoard
local fingers={LeftSleeve={},RightSleeve={}}
for i,f in board.faces do
	if board.colors[i]<20 then continue end
	for _,index in f do
		local p=board.points[index]
		local name=if p[1]<0 then "LeftSleeve" else "RightSleeve"
		assert(math.abs(p[1])>0.72,"hand reaches the bread")
		if math.abs(p[1])>1 and p[2]<0 then fingers[name][index]=v(p[1],p[2],p[3]) end
	end
end
for _,name in {"LoafOne","LoafTwo"} do
	local loaf=forms[name]
	local seat=frames[1].BreadBoard:ToObjectSpace(frames[1][name])
	local support,front,back,left,right=0,-9,9,9,-9
	local splits=0
	for _,tone in loaf.colors do if tone==11 then splits+=1 end end
	assert(splits==(if name=="LoafOne" then 10 else 20),"missing split in "..name)
	for _,p in loaf.points do
		local q=seat:PointToWorldSpace(v(p[1],p[2],p[3]))
		assert(math.abs(q.X)<0.705 and math.abs(q.Z)<0.355 and math.abs(q.X)>0.02 and q.Y>=0.074,
			"loaf outside its place")
		if q.Y>0.076 then continue end
		assert(embedded(board.triangles,q.X,q.Y-0.002,q.Z),"loaf floats above the board")
		support+=1
		front,back=math.max(front,q.Z),math.min(back,q.Z)
		left,right=math.min(left,q.X),math.max(right,q.X)
	end
	assert(support>=6 and front-back>0.3 and right-left>0.35,"unstable bread")
end

-- A wrist is supported only if the sculpted palm enters the moving
-- cuff, not merely because two boxes or their projections overlap.
local witness={}
local function held(f,name)
	local localPose=f[name]:ToObjectSpace(f.BreadBoard)
	local function touches(p)
		local q=localPose:PointToWorldSpace(p)
		return embedded(forms[name].triangles,q.X,q.Y,q.Z)
	end
	if witness[name] and touches(witness[name]) then return true end
	for _,p in fingers[name] do
		if touches(p) then witness[name]=p; return true end
	end
	return false
end
local raised,oldClip=0,false
for i,f in frames do
	for _,name in names do forms[name].anchor.CFrame=f[name] end
	local function hit(shape,bone)
		return hitsBox(forms[shape],{CFrame=f[bone],Size=props[bone]})
	end
	assert(f.BreadBoard.UpVector.Y>0.9999,"tray tipped")
	for side,name in {"LoafOne","LoafTwo"} do
		local position=f.BreadBoard:ToObjectSpace(f[name])
		assert((position.Position-v(if side==1 then -0.36 else 0.36,0.225,0)).Magnitude<0.002
			and position.UpVector.Y>0.9999 and position.ZVector.Z>0.9999,"loaf slipped")
	end
	assert((f.Head:ToObjectSpace(f.Headwear).Position-cap.Position).Magnitude<0.002,"hat slipped")
	for _,side in {"Left","Right"} do
		local arm,leg=side.."Sleeve",side.."Leg"
		assert(held(f,arm),arm.." misses palm at pose "..i)
		assert(hit(arm,"Overlayer"),arm.." detached at shoulder "..i)
		assert(not hit(arm,"BreadBoard"),arm.." through oak at pose "..i)
		assert(not hit("Apron",leg),"knee through apron in pose "..i)
		-- Negative control. The old flat hem at z=0.12 passes through
		-- a raised knee in the first hurried steps after the warning.
		if i> alert and i<=alert+8 then
			local frame=f[leg]:ToObjectSpace(f.Apron)
			for x=-5,5 do
				local q=frame:PointToWorldSpace(v(x/10,-0.72,0.12))
				if math.abs(q.X)<props[leg].X/2 and math.abs(q.Y)<props[leg].Y/2 and math.abs(q.Z)<props[leg].Z/2 then
					oldClip=true
				end
			end
		end
	end
	assert(hit("Apron","Belt") and hit("Apron","Overlayer"),"detached apron")
	assert(not hit("Apron","BreadBoard"),"board sinks into apron")
	if i<alert and f.BreadBoard.Y>3.36 and f.Head.ZVector.Y < -0.10 then raised+=1 end
end
assert(raised>=12 and oldClip and frames[alert].BreadBoard.Y>3.36)
assert((frames[alert+1].Kirtle.Position-frames[alert].Kirtle.Position).Magnitude>0.30)
assert(frames[sheltered].Kirtle.Z<62 and frames[sheltered].BreadBoard.Y<3.13)
assert((frames[#frames].Kirtle.Position-frames[alert].Kirtle.Position).Magnitude<0.002)
assert(not step and not scene:FindFirstChild("VillageFolk"))
print(("PASS  baker, %d vertices, %d triangles, %d closed shells, %d poses, %d held frames"):format(
	vertices,cost,shells,#frames,raised))
print("PASS  tied cap, oak under both loaves, grip on both wrists, old hem clipping reproduced and clear through shelter and return")
