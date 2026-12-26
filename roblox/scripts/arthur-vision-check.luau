--!strict
-- Drive the same carving the page mounts. Inspect each heartbeat pose
-- and project it using the local camera, with no world or practice calls.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local v=r.Vector3.new
local gui={ReducedMotionEnabled=false}
local tick
local services={GuiService=gui, RunService={Heartbeat={Connect=function(_,fn)
	assert(not tick,"previous page still ticking")
	tick=fn
	return {Disconnect=function() tick=nil end}
end}}}
local file="roblox/src/client/ArthurVision.luau"
local vision=luau.load(fs.readFile(file),{debugName=file,environment={
	game={GetService=function(_,name) return assert(services[name],name) end},
	Instance=r.Instance,Enum=r.Enum,Vector3=r.Vector3,CFrame=r.CFrame,Color3=r.Color3,UDim2=r.UDim2,
}})()
local function blank()
	local p=r.Instance.new("Frame")
	p.Parent,p.ZIndex=r.Instance.new("Folder"),6
	return p
end
local ignored=blank()
for _,page in {false,"gift",{},{bolt="gate"},{bolt=false},{bolt={}}} do assert(not vision.mount(ignored,page,268)) end
for _,width in {0,211,"320",0/0,math.huge} do assert(not vision.mount(ignored,{bolt="gift"},width)) end
assert(not tick and #ignored:GetChildren()==0)

local function draw(leaf,width,onPage,clock)
	local parent=blank()
	parent.Size=r.UDim2.fromOffset(width,132)
	local page=table.freeze({bolt=leaf})
	assert(vision.mount(parent,page,width,onPage,clock))
	local view=parent.ArthurVision
	assert(#parent:GetChildren()==1 and view:IsA("ViewportFrame") and not view.Active
		and view.Size==r.UDim2.fromScale(1,1) and view.ZIndex==7)
	return parent,view
end
local function holds(part,point)
	local q=part.CFrame:PointToObjectSpace(point)
	local h=part.Size/2
	assert(math.abs(q.X)<h.X+0.001 and math.abs(q.Y)<h.Y+0.001 and math.abs(q.Z)<h.Z+0.001,part.Name.." lost contact")
end
local function endpoint(part,sign)
	return part.CFrame*v(part.Size.X*sign*0.5,0,0)
end
local function near(a,b)
	assert((a-b).Magnitude<0.002,"joint opened")
end
local function projection(view,width)
	local camera=assert(view:FindFirstChildOfClass("Camera"))
	local focal=66/math.tan(math.rad(camera.FieldOfView/2))
	return function(p)
		local l,t,h,b=math.huge,math.huge,-math.huge,-math.huge
		for i=-1,1,2 do for j=-1,1,2 do for k=-1,1,2 do
			local q=camera.CFrame:PointToObjectSpace(p.CFrame*(v(i,j,k)*p.Size*0.5))
			local u,y=width/2-focal*q.X/q.Z,66+focal*q.Y/q.Z
			assert(q.Z<0 and u>0 and y>0 and u<width and y<132,p.Name.." clipped at "..width.." "..u.." "..y)
			l,t,h,b=math.min(l,u),math.min(t,y),math.max(h,u),math.max(b,y)
		end end end
		return {left=l,top=t,right=h,bottom=b,width=h-l,height=b-t}
	end
end
local function gap(box,point)
	local q=box.CFrame:PointToObjectSpace(point)
	local h=box.Size/2
	return v(math.max(0,math.abs(q.X)-h.X),math.max(0,math.abs(q.Y)-h.Y),math.max(0,math.abs(q.Z)-h.Z)).Magnitude
end
-- Verify the rendered primitives, including the portions of the king
-- that used to disappear inside nonuniform ball bounds.
local function relief(view, byName)
	local function contains(part, point)
		local p = part.CFrame:PointToObjectSpace(point)
		local h = part.Size/2
		if part.Shape == r.Enum.PartType.Ball then
			return p.Magnitude <= math.min(h.X, h.Y, h.Z)
		elseif part.Shape == r.Enum.PartType.Cylinder then
			return math.abs(p.X) <= h.X and p.Y^2+p.Z^2 <= math.min(h.Y,h.Z)^2
		end
		return math.abs(p.X)<=h.X and math.abs(p.Y)<=h.Y and math.abs(p.Z)<=h.Z
	end
	local function joined(a,b)
		for i=0,24 do
			local q = a.CFrame.Position:Lerp(b.CFrame.Position, i/24)
			if contains(a,q) and contains(b,q) then return end
		end
		error(a.Name.." separated from "..b.Name)
	end
	for _,shoulder in byName.Pauldron do joined(view.Cuirass,shoulder) end
	joined(view.Cuirass,view.Gorget)
	joined(view.Neck,view.Gorget)
	joined(view.Neck,view.Jaw)
	joined(view.Face,view.Hair)
	joined(view.Face,view.Jaw)
	joined(view.Face,view.Nose)
	joined(view.Hair,view.Circlet)
	joined(view.Face,view.Fringe)
	joined(view.Hair,view.Strand)
	joined(view.Hair,view.Temple)
	joined(view.Hair,view.Lock)
	joined(view.Surcoat,view.Cuirass)
	joined(view.Face,view.Mouth)
	for side, eye in byName.Eye do
		joined(eye, view.Face)
		joined(eye, byName.Iris[side])
		joined(view.Face, byName.Brow[side])
	end
	for _,finger in byName.Finger do joined(finger,view.Rest) end
	-- Use the iron directly under each finger, not the midpoint of
	-- the shaft. Keep the contacts inside its circular section.
	local function wraps(finger)
		local iron = view.Bolt
		local q = iron.CFrame:PointToObjectSpace(finger.CFrame.Position)
		local p = iron.CFrame * v(q.X, 0, 0)
		for i=0,16 do
			local point = p:Lerp(finger.CFrame.Position, i/16)
			if contains(finger,point) and contains(iron,point) then return end
		end
		error(finger.Name.." does not reach the iron")
	end
	for _,grip in byName.Grip do
		joined(grip,view.Palm)
		wraps(grip)
	end
	wraps(view.Thumb)
	joined(view.Thumb,view.Palm)
end

local final={}
local poses,peak=0,0
local function run(leaf,width)
	local parent,view=draw(leaf,width)
	local bounds=projection(view,width)
	local count,byName=0,{}
	for _,p in view:GetChildren() do
		if p:IsA("Camera") then continue end
		count+=1
		assert(p:IsA("Part") and p.Anchored and not p.CastShadow and not p.CanCollide and not p.CanTouch
			and not p.CanQuery and p.Transparency==0 and #p:GetChildren()==0)
		if p.Shape == r.Enum.PartType.Ball then
			assert(p.Size.X == p.Size.Y and p.Size.Y == p.Size.Z, p.Name.." would shrink to a sphere")
		elseif p.Shape == r.Enum.PartType.Cylinder then
			assert(p.Size.Y == p.Size.Z, p.Name.." unequal cylinder radii")
		end
		byName[p.Name]=byName[p.Name] or {}
		table.insert(byName[p.Name],p)
	end
	assert(count<=115 and #byName.Face==1 and #byName.Bolt==1 and #byName.Link==8 and #byName.Grip==3)
	peak=math.max(peak,count)
	assert(#byName.Socket==2 and #byName.Iris==2 and #byName.Post==2 and #byName.Merlon==3)
	assert(bounds(view.BrokenTower).width>15 and bounds(view.Gate).width>31)
	local gate,broken=view.Gate.CFrame,view.BrokenTower.CFrame
	local function rests(a,b)
		assert(math.abs(a.CFrame.Y-a.Size.Y/2-b.CFrame.Y-b.Size.Y/2)<0.001,a.Name.." floats")
	end
	rests(view.Chart,view.Trestle)
	rests(view.Base,view.Chart)
	rests(view.BrokenTower,view.Base)
	rests(view.Post,view.Base)
	rests(view.Gate,view.Post)
	rests(view.Merlon,view.Gate)
	rests(view.Rest,view.Trestle)
	for _,p in byName.Finger do rests(p,view.Trestle) end
	local start,head=view.Bolt.CFrame,view.Nose.CFrame
	if leaf~="offer" then
		local previous = if leaf=="gift" then final.proof else final.offer
		assert(start==previous.bolt and head==previous.nose, "the bolt jumped between memories")
	end
	local function glance()
		local head = view.Face.CFrame
		local pair = {}
		for i, iris in byName.Iris do
			pair[i] = head:PointToObjectSpace(iris.CFrame.Position)
		end
		return pair
	end
	local eyes = glance()
	if leaf ~= "offer" then
		local last = if leaf == "proof" then final.offer else final.proof
		for i,p in eyes do near(p,last.eyes[i]) end
	end
	local prev=start
	for beat=0,33 do
		if beat>0 then assert(tick)(1/15) end
		poses+=1
		if width == 212 then relief(view,byName) end
		if beat == 6 and leaf ~= "offer" then
			for i,p in glance() do
				local shift = (p.X - eyes[i].X) * (if leaf == "proof" then 1 else -1)
				assert(shift > 0.029 and shift < 0.06, "eyes did not lead the hand")
			end
		end
		local bolt=view.Bolt.CFrame
		assert((prev.Position-bolt.Position).Magnitude<0.153,"hand teleported")
		if leaf=="proof" then assert(bolt.X>=prev.X) else assert(bolt.Z>=prev.Z) end
		prev=bolt
		assert(view.Gate.CFrame==gate and view.BrokenTower.CFrame==broken)
		assert(bounds(view.Face).width>26 and bounds(view.Bolt).width>42)
		for _,key in {"Point","Eye","Elbow","Rest","Grip","Palm","Link","Tip","Circlet","Ruby"} do
			for _,p in byName[key] do bounds(p) end
		end
		for n,upper in byName.Sleeve do
			local brace=byName.Bracer[n]
			assert(math.abs(upper.Size.X-1.871)<0.001 and math.abs(brace.Size.X-1.871)<0.001,"arm stretched")
			near(endpoint(upper,1),byName.Elbow[n].CFrame.Position)
			near(endpoint(upper,1),endpoint(brace,-1))
			holds(byName.Pauldron[n],endpoint(upper,-1))
			holds(if n==1 then view.Rest else view.Palm,endpoint(brace,1))
			if n==2 and width==212 then
				for _,piece in {upper,brace,byName.Cuff[n],byName.Elbow[n]} do
					for i=0,9 do
						local q=piece.CFrame*v(if piece.Name=="Elbow" then 0 else piece.Size.X*(i/9-0.5),0,0)
						for _,box in {view.Base,view.Post,view.Gate,view.Merlon,view.OakDoor} do
							assert(gap(box,q)>piece.Size.Y/2,"arm through replica")
						end
					end
				end
			end
		end
		holds(view.Ferrule,view.Eyelet.CFrame.Position)
		holds(view.Eyelet,view.Link.CFrame.Position)
		for i,p in byName.Link do
			local q=byName.Link[i%8+1]
			local shared=(p.CFrame.Position+q.CFrame.Position)/2
			holds(p,shared)
			holds(q,shared)
			local half=(math.abs(p.CFrame.XVector.Y)*p.Size.X+math.abs(p.CFrame.YVector.Y)*p.Size.Y)/2
			assert(p.CFrame.Y-half>0.054,"ring hit the chart")
		end
		for _,p in byName.Grip do
			holds(p,bolt*v(p.CFrame.X-bolt.X,-0.058,0.149))
		end
		holds(view.Palm,bolt*v(-0.171,-0.13,0))
		local tip=endpoint(view.Tip,1)
		-- Clear both posts and the keeper. Contact only after proof.
		if tip.X>1.696 then
			assert((leaf=="proof" or leaf=="gift") and tip.Z-view.Tip.Size.Y/2>1.91)
		end
		if tip.X>2.05 then
			assert(math.abs(tip.Y-1.16)<0.001 and math.abs(tip.Z-2.108)<0.001)
			for _,part in {view.Hasp,byName.Socket[1],byName.Socket[2]} do
				assert(gap(part,tip)>view.Tip.Size.Y/2,"iron caught on keeper")
			end
		end
	end
	assert(not tick and (leaf=="offer" or view.Nose.CFrame~=head))
	local tip=endpoint(view.Tip,1)
	if leaf=="proof" then assert(tip.X>2.28 and tip.X<2.37 and view.Bolt.CFrame.Z<2.18)
	elseif leaf=="gift" then assert(view.Bolt.CFrame.Z>3.2 and tip.X<1.5)
	else assert(view.Bolt.CFrame.Z>2 and tip.X<1.5) end
	final[leaf]={bolt=view.Bolt.CFrame,nose=view.Nose.CFrame,eyes=glance()}
	parent:Destroy()
end
for _,width in {212,268,338,432} do
	for _,leaf in {"offer","proof","gift"} do run(leaf,width) end
end
print(("PASS  Arthur at 212/268/338/432 by 132, %d poses, %d parts max, keeper clearance, hand, ring and table support"):format(poses,peak))
local visible=false
local parent,view=draw("offer",212,function() return visible end)
local rest=view.Bolt.CFrame
assert(tick)(8)
assert(tick and rest==view.Bolt.CFrame)
visible=true
assert(tick)(0.056)
assert(view.Bolt.CFrame==rest)
assert(tick)(0.71)
local progress=view.Bolt.CFrame
assert(progress.Z>rest.Z)
visible=false
assert(tick)(5)
assert(tick and progress==view.Bolt.CFrame)
parent.Parent=nil
assert(tick)(0.1)
assert(not tick)
-- A table refresh can replace the frame during the reach or at rest.
local clock={age=0}
local old,partial=draw("gift",338,nil,clock)
assert(tick)(0.95)
local hand,head=partial.Bolt.CFrame,partial.Nose.CFrame
old:Destroy()
assert(tick)(0.05)
assert(not tick)
local _,resumed=draw("gift",212,nil,clock)
assert(resumed.Bolt.CFrame==hand and resumed.Nose.CFrame==head)
assert(tick)(2.2)
assert(not tick and resumed.Bolt.CFrame==final.gift.bolt)
local _,again=draw("gift",338,nil,clock)
assert(not tick and again.Nose.CFrame==final.gift.nose)
local _,removed=draw("proof",268)
removed:Destroy()
assert(tick)(0.01)
assert(not tick)
local _,moving=draw("gift",338)
assert(tick)(0.84)
gui.ReducedMotionEnabled=true
assert(tick)(0.001)
assert(not tick and moving.Bolt.CFrame==final.gift.bolt)
for leaf,pose in final do
	local _,still=draw(leaf,212)
	assert(not tick and still.Bolt.CFrame==pose.bolt and still.Nose.CFrame==pose.nose)
end
print("PASS  fallback, pause, detachment, reduced motion and final poses")
