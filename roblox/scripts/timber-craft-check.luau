--!strict
-- No live player, character, camera or services. Evaluate the real local
-- geometry in a rotated coordinate frame and again at a distant origin.
local fs,luau,r=require("@lune/fs"),require("@lune/luau"),require("@lune/roblox")
local v,cf,turn=r.Vector3.new,r.CFrame.new,r.CFrame.Angles
local file="roblox/src/client/TimberCraft.luau"
local Timber=luau.load(fs.readFile(file),{debugName=file,environment={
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
local function holds(part,point)
	local q=part.CFrame:PointToObjectSpace(point)
	local h=part.Size/2
	assert(math.abs(q.X)<=h.X+0.006 and math.abs(q.Y)<=h.Y+0.006
		and math.abs(q.Z)<=h.Z+0.006,part.Name.." lost contact")
end
-- A sleeve clipped the saw on the forward stroke. Check the full
-- rotated envelopes against the separate rack, including at map scale.
local clearance = math.huge
local function test(feet,distant)
	local root=r.Instance.new("Model")
	local rig=Timber.build(root,feet)
	local parts=root:GetChildren()
	count=#parts
	assert(count<=140 and root.Parent==nil)
	local group,initial={},{}
	local inv=feet:Inverse()
	local function localAt(part) return inv*part.CFrame end
	local rack = r.Instance.new("Model")
	Timber.rack(rack,feet)
	local fixed = {}
	for _,item in rack:GetChildren() do
		local frame = localAt(item)
		table.insert(fixed,{name=item.Name,at=frame.Position,extent=envelope(item,frame)})
	end
	assert(#fixed<=32)

	for _,p in parts do
		assert(p:IsA("Part") and p.Anchored and not p.CanCollide and not p.CanTouch
			and not p.CanQuery and not p.CastShadow and #p:GetChildren()==0)
		group[p.Name]=group[p.Name] or {}
		table.insert(group[p.Name],p)
		initial[p]=p.CFrame
	end
	for _,key in {"Bench","Beam","Runner","Shirt","Tote","Knob","Throat","Face","Wedge"} do assert(#group[key]==1) end
	for _,key in {"Trestle","Foot","Cap","Shoulder","Palm","Stop","Forearm","Sole","Lappet"} do assert(#group[key]==2) end
	assert(#group.Finger==6 and #group.Shaving>=5 and #group.Curl>=10)
	local function edge(p,s)
		local c=localAt(p)
		return c.Y+envelope(p,c).Y*s
	end
	local function contact(top,base)
		assert(math.abs(edge(top,-1)-edge(base,1))<0.009,top.Name.." lacks support")
	end
	contact(root.Beam,root.Bench)
	for i,foot in group.Foot do
		assert(math.abs(edge(foot,-1))<0.005 and math.abs(edge(group.Sole[i],-1))<0.005)
		assert(edge(foot,1)>=edge(group.Trestle[i],-1)-0.001)
		assert(edge(group.Trestle[i],1)>=edge(group.Cap[i],-1))
		assert(edge(group.Cap[i],1)>=edge(root.Bench,-1)-0.003)
		assert(math.abs(math.abs(localAt(group.Stop[i]).X)-group.Stop[i].Size.X/2-root.Beam.Size.X/2)<0.006)
		contact(group.Curl[1+(i-1)*5],root.Bench)
	end
	local top=edge(root.Beam,1)
	local function sample(t,effort,alarm,notice)
		rig.pose(t,effort,alarm,notice)
		frames+=1
		local changed=0
		for _,p in parts do
			if initial[p]~=p.CFrame then changed+=1 end
			local c=localAt(p)
			local half=envelope(p,c)
			local a,b=c.Position-half,c.Position+half
			assert(a.X> -4.5 and b.X<4.5 and a.Y> -0.006 and b.Y<6.5 and a.Z> -1.55 and b.Z<1.55,p.Name.." left the yard")
			if a.Y<0.65 then assert(b.Z<1.10,p.Name.." in the lane") end
			if p.Name=="Sleeve" or p.Name=="Roll" or p.Name=="Shoulder" or p.Name=="Elbow" or p.Name=="WoolCap" then
				for _,item in fixed do
					local d=(c.Position-item.at):Abs()-half-item.extent
					local gap=math.max(d.X,d.Y,d.Z)
					assert(gap>.009,p.Name.." clips "..item.name)
					clearance=math.min(clearance,gap)
				end
			end
			low,high=low:Min(a),high:Max(b)
		end
		moving=math.max(moving,changed)
		assert(changed<=86 and #root:GetChildren()==count,"moving or spawning scenery")
		for _,key in {"Foot","Sole","Brace","Trestle","Beam","Stop","Bench"} do
			for _,p in group[key] do assert(initial[p]==p.CFrame,p.Name.." moved under load") end
		end
		local runner=localAt(root.Runner)
		local bottom=edge(root.Runner,-1)
		assert(bottom>=top-0.005,"sole bit into beam")
		assert(math.abs(runner.Z-localAt(root.Beam).Z)+root.Runner.Size.Z/2<root.Beam.Size.Z/2)
		assert(math.abs(runner.X)+root.Runner.Size.X/2<root.Beam.Size.X/2)
		for i,sleeve in group.Sleeve do
			local wrist=group.Forearm[i]
			local palm=group.Palm[i]
			near(endpoint(sleeve,1),group.Elbow[i].CFrame.Position,0.008)
			near(endpoint(wrist,-1),group.Elbow[i].CFrame.Position,0.008)
			assert(math.abs(sleeve.Size.X-0.934)<0.001 and math.abs(wrist.Size.X-0.923)<0.001)
			assert(norm(group.Shoulder[i],endpoint(sleeve,-1))<0.59 and norm(palm,endpoint(wrist,1))<0.66)
			local grip=palm.CFrame*v(if i==1 then 0.048 else -0.048,-0.035,0.078)
			assert(norm(palm,grip)<1)
			if i==1 then holds(root.Tote,grip) else assert(norm(root.Knob,grip)<1) end
			overlap(palm,group.Thumb[i])
			for j=1,3 do overlap(palm,group.Finger[3*(i-1)+j]) end
			-- Check the two rigid links against the actual bench and stock.
			for _,p in {sleeve,wrist,group.Wristband[i],group.Roll[i]} do
				local a,b=endpoint(p,-1),endpoint(p,1)
				for j=0,6 do
					local q=inv*a:Lerp(b,j/6)
					for _,block in {root.Beam,root.Bench} do
						local side=localAt(block)
						local dx=math.max(side.Z-block.Size.Z/2-q.Z,0)
						local dy=math.max(q.Y-side.Y-block.Size.Y/2,0)
						assert(dx*dx+dy*dy>(p.Size.Y/2)^2,p.Name.." in "..block.Name)
					end
				end
			end
		end
		local last
		for _,p in group.Shaving do
			local from=p.CFrame*v(0,-0.07,0)
			if last then near(last,from,0.009) else holds(root.Throat,from) end
			last=p.CFrame*v(0,0.07,0)
		end
		-- Measure the sole, not the stock centre. Tilting alone shifts
		-- the centre slightly before the return stroke begins.
		local sole=runner*v(0,-root.Runner.Size.Y/2,0)
		return sole.X,bottom-top,localAt(root.Face).Y,localAt(root.Shirt).X
	end
	local x0,_,y0,shoulder=sample(0,0,0)
	for _,t in {0.54,1.68,2.01} do
		local x,depth=sample(t,0,0)
		assert(math.abs(x-x0)<0.004 and math.abs(depth)<0.005,"unpaid movement")
	end
	local tip=group.Shaving[#group.Shaving]
	local resting=root.Runner.CFrame:PointToObjectSpace(tip.CFrame.Position)
	sample(0.651,1,0)
	local cutting=root.Runner.CFrame:PointToObjectSpace(tip.CFrame.Position)
	assert((cutting-resting).Magnitude>0.022,"fresh shaving did not flex")
	local x1,depth,_,finish=sample(1.208,1,0)
	assert(x1-x0>1.94 and math.abs(depth)<0.005 and finish-shoulder>0.27)
	local x2,lift=sample(1.873,1,0)
	assert(x2>x0 and x2<x1 and lift>0.13)
	local lifted={}
	for _,p in parts do lifted[p]=p.CFrame end
	local _,gap,y1=sample(1.873,1,1)
	assert(y1<y0-0.058 and math.abs(gap)<0.005,"warning did not settle")
	near(root.Runner.CFrame:PointToObjectSpace(tip.CFrame.Position),resting,0.008)
	local stop={}
	for _,p in parts do stop[p]=p.CFrame end
	sample(8675.2,0.31,1)
	for _,p in parts do assert(stop[p]==p.CFrame,"warning pose kept moving") end
	sample(1.873,1,0)
	for _,p in parts do assert(lifted[p]==p.CFrame,"pose depends on history") end
	-- Isolate the reaction without advancing the stroke. Eyes and brows
	-- lead the head. The grips, shaving and paid work must not change.
	local function offset(name)
		return root.Face.CFrame:PointToObjectSpace(root[name].CFrame.Position)
	end
	local iris,brow=offset("Iris"),offset("Brow")
	sample(1.873,1,0,.32)
	assert(offset("Iris").X>iris.X+.019 and offset("Brow").Y>brow.Y+.033,"no startled glance")
	sample(1.873,1,0,1)
	local toward=(rack.SawBlade.CFrame.Position-root.Face.CFrame.Position).Unit
	assert(root.Face.CFrame.ZVector:Dot(toward)>.77,"carpenter missed the mark on the rack")
	for _,key in {"Runner","Palm","Shaving","Forearm","Elbow","Shirt"} do
		for _,p in group[key] do assert(lifted[p]==p.CFrame,"glance changed "..key) end
	end
	sample(1.873,1,1,1)
	for _,p in parts do assert(stop[p]==p.CFrame,"a flash overrode the warning") end
	-- The cast can land at any phase. In particular, a half turn at
	-- full reach used to put the brim of the cap through the saw.
	for i=0,12 do
		for _,notice in {.35,.55,.65,.8,1} do
			sample(2.68*i/12,1,0,notice)
			if notice==1 then
				local sight=(rack.SawBlade.CFrame.Position-root.Face.CFrame.Position).Unit
				assert(root.Face.CFrame.ZVector:Dot(sight)>.77,"glance drifted off the saw during the cut")
			end
		end
	end
	sample(1.873,1,0,0)
	for _,p in parts do assert(lifted[p]==p.CFrame,"glance did not release") end
	do
		local oldX=x0
		-- At 33,063 studs neighboring floats are 1/256 stud apart.
		-- A rounded tilt on set-down is not another cutting stroke.
		local stride=if distant then 0.0045 else 0.0005
		local cuts,returns=0,0
		for i=0,80 do
			local x,clear=sample(i*2.68/80,1,0)
			if x>oldX+stride then
				assert(math.abs(clear)<0.003,"skipped the cut")
				cuts+=1
			elseif x<oldX-stride then
				assert(clear>0.112,"dragged the return")
				returns+=1
			end
			oldX=x
		end
		assert(cuts>=30 and returns>=23 and math.abs(oldX-x0)<0.002)
		for i=0,30 do sample(i*0.225,(i%9)/8,(i%7)/6) end
	end
	rack:Destroy()
	root:Destroy()
end
test(cf(-48.72,0,62.8)*turn(0,math.pi/2,0),false)
test(cf(18951.28,0,33062.8)*turn(0,math.pi/2,0),true)
print(("PASS  carpenter %d samples, %d inert parts, %d moving, two hands, cut, lift, alarm, blending and restart"):format(frames,count,moving))
print(("Bench bounds X %.3f..%.3f Y %.3f..%.3f Z %.3f..%.3f"):format(low.X,high.X,low.Y,high.Y,low.Z,high.Z))

print(string.format("PASS  sleeves, shoulders, elbows and cap clear the tool rack by %.3f studs or more",clearance))
