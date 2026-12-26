--!strict
-- No live player, character, camera or services. Evaluate the real local
-- geometry in a rotated coordinate frame and again at a distant origin.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local v,cf,turn=r.Vector3.new,r.CFrame.new,r.CFrame.Angles
local file="roblox/src/client/RowanDesk.luau"
local Desk=luau.load(fs.readFile(file),{debugName=file,environment={
	CFrame=r.CFrame,Vector3=r.Vector3,Color3=r.Color3,Enum=r.Enum,Instance=r.Instance,
}})()
local function endpoint(p,s)
	return p.CFrame*v(p.Size.X*s/2,0,0)
end
local function near(a,b,epsilon)
	assert((a-b).Magnitude<(epsilon or 0.002),"opened joint")
end
local function norm(p,q)
	local d=p.CFrame:PointToObjectSpace(q)/(p.Size/2)
	return d.Magnitude
end
local function overlap(a,b)
	-- Both shapes contain a point on the line joining their centres.
	local ca,cb=a.CFrame.Position,b.CFrame.Position
	local reach=1/norm(a,cb)+1/norm(b,ca)
	assert(reach>0.993,a.Name.." separated from "..b.Name.." "..reach)
end
local function envelope(p,pose)
	return (pose.XVector:Abs()*p.Size.X + pose.YVector:Abs()*p.Size.Y + pose.ZVector:Abs()*p.Size.Z)/2
end

local function gap(part,p)
	local q=part.CFrame:PointToObjectSpace(p)
	local h=part.Size/2
	return v(math.max(0,math.abs(q.X)-h.X),math.max(0,math.abs(q.Y)-h.Y),math.max(0,math.abs(q.Z)-h.Z)).Magnitude
end
local frames,peak,moving=0,0,0
local low,high=v(99,99,99),v(-99,-99,-99)
local function check(feet,distant)
	local container=r.Instance.new("Folder")
	local other=r.Instance.new("Part")
	other.Parent=container
	local rig=Desk.create(container,feet)
	local model,anchor=rig.model,rig.anchor
	local origin=anchor.CFrame
	assert(model:IsA("Model") and model.Parent==container and anchor.Parent==model and anchor:IsA("BasePart"))
	local inv=feet:Inverse()
	local function at(p) return inv*p.CFrame end
	assert(at(anchor).Z< -2.1 and at(anchor).Y>2 and math.abs(at(anchor).X)<0.01)
	local parts=model:GetChildren()
	peak=math.max(peak,#parts)
	assert(#parts<=158)
	local initial,group={},{}
	for _,p in parts do
		assert(p:IsA("Part") and p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery
			and not p.CastShadow and #p:GetChildren()==0 and p.Transparency==0)
		initial[p]=p.CFrame
		group[p.Name]=group[p.Name] or {}
		table.insert(group[p.Name],p)
	end
	for _,name in {"Sole","Sill","Upper","Sleeve","Cuff","Brow","Eye","Board","Leaf"} do assert(#group[name]==2) end
	assert(#group.Ray==4 and #group.Barb>=6 and #group.Flourish==8 and #group.Entries==6)
	local function bottom(p)
		local c=at(p)
		return c.Y-envelope(p,c).Y
	end
	for _,name in {"Sill","Sole"} do
		for _,p in group[name] do assert(math.abs(bottom(p))<0.004,p.Name.." off ground") end
	end
	local top=at(model.Oak).Y+model.Oak.Size.Y/2
	assert(math.abs(bottom(model.Inkwell)-top)<0.004)
	local function sample(t,u,still)
		rig:pose(t,u,still)
		frames+=1
		assert(anchor.CFrame==origin and #model:GetChildren()==#parts)
		local changed=0
		for _,p in parts do
			if p.CFrame~=initial[p] then changed+=1 end
			local c=at(p)
			local d=envelope(p,c)
			local a,b=c.Position-d,c.Position+d
			assert(a.X>=-2 and b.X<=2 and a.Z>=-2.7 and b.Z<=0.9 and a.Y>=-0.005 and b.Y<=6.5,p.Name.." left site")
			low,high=low:Min(a),high:Max(b)
		end
		moving=math.max(moving,changed)
		for _,name in {"DeskLeg","Oak","Inkwell","Scroll","Sun","Sole","Sill"} do
			for _,p in group[name] do assert(p.CFrame==initial[p],"moving desk or feet") end
		end
		for i,upper in group.Upper do
			local sleeve=group.Sleeve[i]
			assert(math.abs(upper.Size.X-0.956)<0.001 and math.abs(sleeve.Size.X-0.951)<0.001)
			near(endpoint(upper,1),group.Elbow[i].CFrame.Position,0.009)
			near(endpoint(sleeve,-1),group.Elbow[i].CFrame.Position,0.009)
			assert(norm(group.Shoulder[i],endpoint(upper,-1))<0.7,"shoulder lifted")
			assert(norm(if i==1 then model.Palm else model.GuidePalm,endpoint(sleeve,1))<0.75,"wrist left palm")
			for _,link in {upper,sleeve,group.Cuff[i]} do
				for j=0,6 do
					local q=endpoint(link,-1):Lerp(endpoint(link,1),j/6)
					local radius=link.Size.Y*0.5
					assert(gap(model.Oak,q)>radius-0.005,link.Name.." crossed desk "..u)
				end
			end
		end
		overlap(model.Palm,model.Thumb)
		for _,finger in group.Finger do overlap(finger,model.Palm) end
		near(endpoint(model.Nib,1),endpoint(model.Quill,-1)+model.Quill.CFrame.XVector*0.032,0.008)
		local pinch=endpoint(model.Nib,-1)+model.Nib.CFrame.XVector*0.49
		assert(norm(model.Palm,pinch)<1 and norm(group.Finger[2],pinch)<1,"quill loose")
		local board=group.Board[1]
		-- The middle finger rounds the rim as the book rotates in the
		-- horizontal plane. The forward edge stays supported on tilt.
		local touch=group.GuideFinger[1].CFrame*v(-0.058,-0.067,0.005)
		assert(norm(group.GuideFinger[1],touch)<1 and math.min(gap(board,touch),gap(group.Board[2],touch))<0.011,
			"hand left binding "..u)
		for i,p in group.Board do
			assert(math.abs(bottom(p)-top)<0.008,"cover lifted or sank "..u)
			assert(norm(model.Doublet,p.CFrame.Position)>1.05,"book crossed body")
			near(p.CFrame*v(if i==1 then p.Size.X/2 else -p.Size.X/2,0.052,0),model.Spine.CFrame.Position,0.008)
			for _,s in {-1,1} do for _,k in {-1,1} do
				local q=p.CFrame*v(s*p.Size.X/2,0,k*p.Size.Z/2)
				assert(norm(model.Doublet,q)>1 and norm(model.Belt,q)>1,"book clipped coat")
			end end
		end
		local tip=endpoint(model.Nib,-1)
		if u==0 and (still or t%2.16<=1.51) then
			local best=math.huge
			for _,mark in group.Flourish do best=math.min(best,gap(mark,tip)) end
			assert(best<0.017,"nib off line "..best)
			assert(math.abs(gap(group.Leaf[1],tip)-0.02)<0.006)
		elseif u>=0.27 then
			for _,p in group.Leaf do assert(gap(p,tip)>0.099,"quill stayed in ledger") end
		end
		return inv*tip
	end
	local pen=sample(0,0,false)
	local restBrow=model.Face.CFrame:PointToObjectSpace(model.Brow.CFrame.Position)
	local bookStart=group.Leaf[1].CFrame
	local eyes=at(model.Face).ZVector
	local endInk=sample(1.511,0,false)
	assert(pen.X-endInk.X>0.395 and math.abs(pen.Y-endInk.Y)<0.006)
	assert(sample(1.932,0,false).Y>pen.Y+0.107,"quill dragged on return")
	local clear=sample(1.614,0.268,false)
	assert(clear.Y>pen.Y+0.45 and group.Leaf[1].CFrame==bookStart)
	local steps=if distant then 8 else 64
	for i=0,steps do sample(i*0.036,i/steps,false) end
	local endBrow=model.Face.CFrame:PointToObjectSpace(model.Brow.CFrame.Position)
	assert(endBrow.Y>restBrow.Y+0.025 and at(model.Face).ZVector.Y>eyes.Y+0.32)
	assert(at(model.Face).ZVector.Z< -0.93 and at(model.Leaf).YVector.Z< -0.72,"not facing the guest")
	assert(group.Leaf[1].CFrame.XVector:Dot(bookStart.XVector)< -0.99,"missing half-turn")
	for _,u in {0,0.641,1} do
		sample(1.2,u,true)
		local still={}
		for _,p in parts do still[p]=p.CFrame end
		sample(2.72,u,true)
		for _,p in parts do assert(p.CFrame==still[p],"still pose moved") end
		sample(1.31,1-u,false)
		sample(903,u,true)
		for _,p in parts do assert(p.CFrame==still[p],"pose depends on history") end
	end
	if not distant then for i=1,38 do sample(i/17,0,false) end end
	rig:destroy()
	rig:destroy()
	rig:pose(3,1,false)
	assert(not model.Parent and #container:GetChildren()==1 and other.Parent==container)
	container:Destroy()
end
check(cf(19.65,0.595,130)*turn(0,math.rad(130),0),false)
check(cf(19019.65,0.595,33130)*turn(0,math.rad(130),0),true)
print(("PASS  Rowan %d poses, %d parts, at most %d moving, supported ledger, quill stroke, half-turn, stills and teardown"):format(frames,peak,moving))
print(("Bounds X %.3f..%.3f Y %.3f..%.3f Z %.3f..%.3f"):format(low.X,high.X,low.Y,high.Y,low.Z,high.Z))
