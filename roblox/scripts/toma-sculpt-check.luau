--!strict
-- No live player, character, camera or services. Evaluate the real local
-- geometry in a rotated coordinate frame and again at a distant origin.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local v,cf,turn=r.Vector3.new,r.CFrame.new,r.CFrame.Angles
local file="roblox/src/client/TomaSculpt.luau"
local Toma=luau.load(fs.readFile(file),{debugName=file,environment={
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
local low,high=v(999,999,999),v(-999,-999,-999)
local count=0
local moving=0
local frames=0
local function test(feet,distant)
	local root=r.Instance.new("Model")
	local rig=Toma.build(root,feet)
	local parts=root:GetChildren()
	count=#parts
	local byName={}
	local initial={}
	assert(count<=128 and rig.torso==root.Torso and root.Parent==nil)
	for _,p in parts do
		assert(p:IsA("Part") and p.Anchored and not p.CastShadow and not p.CanCollide
			and not p.CanTouch and not p.CanQuery and #p:GetChildren()==0,p.Name)
		byName[p.Name]=byName[p.Name] or {}
		table.insert(byName[p.Name],p)
		initial[p]=p.CFrame
	end
	for _,key in {"Torso","Glove","Face","Kestrel","Leash","Quiver","Bell"} do assert(#byName[key]==1) end
	for _,key in {"Wing","Foot","Tarsus","Pupil","Iris","Sole"} do assert(#byName[key]==2) end
	assert(#byName.Primary==8 and #byName.Flight==3)
	local inv=feet:Inverse()
	local function localAt(p) return inv*p.CFrame end
	for i,foot in byName.Sole do
		local c=localAt(foot)
		assert(math.abs(c.Y-envelope(foot,c).Y)<0.012 and math.abs(c.X)<0.45 and math.abs(c.Z)<0.34)
		overlap(foot,byName.Toe[i])
	end
	for i,shaft in byName.Shaft do
		assert((shaft.CFrame.Position-root.QuiverRim.CFrame.Position).Magnitude<0.56)
		assert(norm(byName.Flight[i],endpoint(shaft,1))<1.04)
	end
	local function sample(t,attention,alarm)
		rig.pose(t,attention,alarm)
		frames+=1
		assert(root.Torso.CFrame==initial[root.Torso],"prompt shifted")
		local displaced=0
		for _,p in parts do
			local pose=inv*p.CFrame
			if initial[p]~=p.CFrame then displaced+=1 end
			if p.Name=="Sole" or p.Name=="FreeBracer" then assert(initial[p]==p.CFrame) end
			local half=envelope(p,pose)
			local a,b=pose.Position-half,pose.Position+half
			assert(a.X> -2.50 and b.X<2.50 and a.Y> -0.011 and b.Y<6.1 and a.Z> -1.45 and b.Z<1.45,p.Name.." escaped bounds")
			low=low:Min(a)
			high=high:Max(b)
		end
		moving=math.max(moving,displaced)
		assert(displaced<=80,"static ornament became mobile")
		near(endpoint(root.Sleeve,-1),feet*v(0.799,3.872,-0.105),0.012)
		near(endpoint(root.Sleeve,1),root.Elbow.CFrame.Position,0.012)
		near(endpoint(root.Bracer,-1),root.Elbow.CFrame.Position,0.012)
		near(endpoint(root.Bracer,1),root.Glove.CFrame*v(0,-0.026,-0.178),0.012)
		assert(math.abs(root.Sleeve.Size.X-0.914)<0.0001 and math.abs(root.Bracer.Size.X-0.867)<0.0001)
		overlap(root.Glove,root.Welt)
		overlap(root.Kestrel,root.Breast)
		overlap(root.Back,root.Breast)
		overlap(root.Tail,root.Back)
		overlap(root.Band,root.Tail)
		overlap(root.Band,root.TailTip)
		overlap(root.Face,root.Lining)
		overlap(root.Kestrel,root.Bib)
		overlap(root.Cere,root.Hook)
		overlap(root.Cere,root.Bib)
		overlap(root.Bell,root.Leash)
		for _,p in byName.Spot do overlap(root.Breast,p) end
		for _,p in byName.Fleck do overlap(root.Breast,p) end
		for i,p in byName.Foot do overlap(byName.Claw[i],p) end
		for i,p in byName.Orbital do
			overlap(root.Kestrel,p)
			overlap(p,byName.Pupil[i])
			overlap(byName.Pupil[i],byName.Catchlight[i])
		end
		for _,p in byName.Grip do overlap(p,root.Glove) end
		overlap(root.Chin,root.Cowl)
		for i,foot in byName.Foot do
			overlap(foot,root.Welt)
			local leg=byName.Tarsus[i]
			assert(norm(foot,endpoint(leg,-1))<1 and math.min(norm(root.Breast,endpoint(leg,1)),norm(root.Back,endpoint(leg,1)))<1,
				"bird left glove")
		end
		local reach=0
		for i,p in byName.Primary do
			local origin=endpoint(p,-1)
			assert(norm(root.Back,origin)<1.09,"primary left shoulder")
			local tip=endpoint(p,1)
			reach=math.max(reach,(inv*tip).X)
			if not distant and i<=4 then
				for _,shell in {root.Hood,root.Face,byName.HoodRoll[2],root.Cowl} do
					for j=0,5 do
						local d=shell.CFrame:PointToObjectSpace(tip:Lerp(origin,j/5))/(shell.Size/2+v(0.073,0.073,0.073))
						assert(d.Magnitude>1,p.Name.." through "..shell.Name.." at "..t)
					end
				end
			end
		end
		if alarm then
			assert(localAt(root.Glove).Y<2.86 and reach<1.88,"bird raised under warning")
		elseif attention==1 then
			assert(localAt(root.Glove).Y>3.61 and localAt(root.Face).ZVector.Z>0.98
				and localAt(root.Kestrel).ZVector.Z>0.95,"visitor not acknowledged")
		end
		return reach
	end
	local folded=sample(0,0,false)
	local opened=sample(1.32,1,false)
	assert(opened>folded+0.44 and opened>2.19)
	local motion={}
	for _,p in parts do motion[p]={p.CFrame,p.Size,p.Transparency} end
	sample(1.32,1,true)
	sample(4391.86,0.339,false)
	sample(1.32,1,false)
	for _,p in parts do
		assert(motion[p][1]==p.CFrame and motion[p][2]==p.Size and motion[p][3]==p.Transparency,"pose depends on history")
	end
	if not distant then
		local closed,swivel=false,false
		for i=0,105 do
			local t=i/15
			sample(t,if i<33 then 0 elseif i<42 then (i-33)/9 else 1,false)
			if localAt(root.Kestrel).ZVector.X< -0.62 then swivel=true end
			if root.Eye.Transparency==1 then closed=true end
			if i%13==0 then sample(t,1,true) end
		end
		assert(swivel and closed)
		-- Hold the reduced clock. A visitor may approach, leave, then
		-- approach again in the same instant without opening a wing.
		local atRest=sample(0,0,false)
		local down=localAt(root.Glove).Y
		local atAttention=sample(0,1,false)
		assert(localAt(root.Glove).Y>down+0.23 and atRest<1.91 and atAttention<1.91)
		assert(sample(0,1,false)==atAttention)
		sample(0,1,true)
		assert(sample(0,1,false)==atAttention)
	end
	assert(#root:GetDescendants()==count)
	root:Destroy()
end
test(cf(-12.5,1,25.65)*turn(0,math.rad(31),0),false)
test(cf(18987.5,1,33025.65)*turn(0,math.rad(31),0),true)
print(("PASS  Toma, %d rigid poses, %d parts, %d moving at most, alert, glove, talons, wing and neutral replay"):format(frames,count,moving))
print(("Local bounds X %.3f to %.3f, Y %.3f to %.3f, Z %.3f to %.3f"):format(low.X,high.X,low.Y,high.Y,low.Z,high.Z))
