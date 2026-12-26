--!strict
-- Exercise the actual carving with only a GUI and a simulated frame clock.
-- Projection checks cannot certify native rendering or touch-device timing.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v = r.Vector3.new
local gui = {ReducedMotionEnabled=false}
local tick
local services = {GuiService=gui, RunService={Heartbeat={Connect=function(_,fn)
	assert(not tick,"old relief left running")
	tick=fn
	return {Disconnect=function() tick=nil end}
end}}}
local file = "roblox/src/client/AfterlightVision.luau"
local vision = luau.load(fs.readFile(file), {debugName=file,environment={
	game={GetService=function(_,key) return assert(services[key],key) end},
	CFrame=r.CFrame,Color3=r.Color3,Vector3=r.Vector3,Instance=r.Instance,UDim2=r.UDim2,Enum=r.Enum,
}})()
local function blank()
	local p=r.Instance.new("Frame")
	p.ZIndex,p.Parent=7,r.Instance.new("Folder")
	return p
end
local ignored=blank()
for _,page in {false,"late",{}, {chair=true},{afterlight=false},{afterlight="ash"},{afterlight={}}} do
	assert(not vision.mount(ignored,page,268))
end
for _,w in {0,128,239,0/0,math.huge,"338"} do
	assert(not vision.mount(ignored,{afterlight="home"},w))
end
assert(not tick and #ignored:GetChildren()==0)
local function draw(leaf,w,onPage)
	local p=blank()
	p.Size=r.UDim2.fromOffset(w,136)
	local page=table.freeze({afterlight=leaf})
	assert(vision.mount(p,page,w,onPage))
	local view=p.AfterlightVision
	assert(view:IsA("ViewportFrame") and not view.Active and view.ZIndex==8 and view.Size==r.UDim2.fromScale(1,1))
	assert(#p:GetChildren()==1 and view:FindFirstChildOfClass("Camera"))
	return p,view
end
local function near(a,b)
	assert((a-b).Magnitude<0.002,"joint separated")
end
local function endOf(part,sign)
	return part.CFrame*v(sign*part.Size.X/2,0,0)
end
local function holds(p,point)
	local localPoint=p.CFrame:PointToObjectSpace(point)
	local h=p.Size/2
	assert(math.abs(localPoint.X)<h.X+0.001 and math.abs(localPoint.Y)<h.Y+0.001
		and math.abs(localPoint.Z)<h.Z+0.001,p.Name.." lost its connection")
end
local function project(view,width,height)
	local camera=view:FindFirstChildOfClass("Camera")
	local f=height*0.5/math.tan(math.rad(camera.FieldOfView/2))
	local function pixel(pos)
		local q=camera.CFrame:PointToObjectSpace(pos)
		assert(q.Z<0)
		return width*0.5-f*q.X/q.Z,height*0.5+f*q.Y/q.Z
	end
	return function(p)
		local l,t,h,b=math.huge,math.huge,-math.huge,-math.huge
		for i=-1,1,2 do for j=-1,1,2 do for k=-1,1,2 do
			local u,y=pixel(p.CFrame*(v(i,j,k)*p.Size/2))
			assert(u>0 and y>0 and u<width and y<height,p.Name.." clipped on "..width)
			l,t,h,b=math.min(l,u),math.min(t,y),math.max(h,u),math.max(b,y)
		end end end
		return {left=l,top=t,right=h,bottom=b,width=h-l,height=b-t}
	end
end
local frameCount,maxParts=0,0
local signatures={}
local function run(leaf,width)
	local parent,view=draw(leaf,width)
	local home=leaf=="home" or leaf=="oak"
	local lit=home or leaf=="turn"
	local rider=lit or leaf=="late"
	local count,riders=0,0
	local byName={}
	for _,p in view:GetChildren() do
		if p==view:FindFirstChildOfClass("Camera") then continue end
		count+=1
		assert(p:IsA("Part") and p.Anchored and not p.CanCollide and not p.CanTouch and not p.CanQuery
			and not p.CastShadow and #p:GetChildren()==0 and p.Transparency==0)
		if p.Name=="Rider" then riders+=1 end
		byName[p.Name]=byName[p.Name] or {}
		table.insert(byName[p.Name],p)
	end
	assert(count<=96 and riders==(if rider then 1 else 0))
	maxParts=math.max(count,maxParts)
	assert((view.Pane.Material==r.Enum.Material.Neon)==lit and (view.Threshold.Material==r.Enum.Material.Neon)==lit)
	assert(view.Road.CFrame.Y+view.Road.Size.Y/2==0)
	assert((byName.Barrel~=nil)==rider and (byName.Hoof~=nil)==rider and (byName.Shadow~=nil)==rider)
	if rider then
		assert(#byName.Hoof==4 and #byName.Barrel==1 and #byName.Ear==2)
		assert((view.Mantle.Color.G>view.Mantle.Color.R)==(leaf=="oak") and view.Hood.Color==view.Mantle.Color)
	end
	local bounds=project(view,width,136)
	-- At the end of the short landscape scroll the full 105-pixel
	-- window must contain both irons above the gate and every hoof.
	local short=project(view,width,105)
	assert(short(view.Hook).height>12 and short(view.BurnedHook).height>9 and short(view.Break).width>2)
	assert(short(view.Tip).right+11<short(view.BurnedHook).left)
	local hook,stub=bounds(view.Hook),bounds(view.BurnedHook)
	assert(hook.height>16 and stub.height>12 and bounds(view.Break).width>3)
	assert(bounds(view.Tip).right+15<stub.left and bounds(view.Tip).top+3<bounds(view.Crook).top)
	assert(bounds(view.Moon).width>20 and bounds(view.Hall).width>30)
	holds(view.Hook,view.Hook.CFrame*v(0,-0.48,0.063))
	holds(view.Crook,view.Hook.CFrame*v(0,-0.48,0.063))
	holds(view.BurnedHook,view.Break.CFrame.Position)
	holds(view.Lintel,view.BurnedHook.CFrame*v(0,0.35,-0.17))
	holds(view.Lintel,view.Hook.CFrame*v(0,0.38,-0.17))
	local oldX,oldPane=view.Pane.CFrame.X,view.Pane.CFrame
	local oldBody
	local feet,lifts={},0
	local firstX=if rider then view.Barrel.CFrame.X else nil
	for beat=0,36 do
		if beat>0 then assert(tick)(1/15) end
		frameCount+=1
		local lamp=bounds(view.Pane)
		assert(short(view.Pane).width>8 and short(view.Pane).height>10)
		assert(lamp.width>11 and lamp.height>14 and lamp.right<stub.left)
		assert(math.abs(view.Pane.CFrame.X-oldX)<0.19 and view.Pane.CFrame.Z>0)
		oldX=view.Pane.CFrame.X
		local pivot=v(3.51,4.878,0.1)
		holds(view.Crook,pivot)
		holds(view.Link,pivot)
		holds(view.Cap,view.Link.CFrame*v(0,-0.246,0))
		near(view.Pane.CFrame*v(0,0.854,0),pivot)
		if not rider then continue end
		for _,name in {"Cloak","Hood","Mantle","Muzzle","Ear","Barrel","Tail","Boot","Hoof"} do
			for _,part in byName[name] do bounds(part); short(part) end
		end
		local body=view.Barrel.CFrame
		if oldBody then assert(body.X>=oldBody and body.X-oldBody<0.135,"teleport or reversal") end
		oldBody=body.X
		assert(bounds(view.Muzzle).top>lamp.bottom+2,"rider obscured the light")
		local hanger=bounds(view.Foot)
		for _,ear in byName.Ear do
			local rim=bounds(ear)
			assert(rim.right<hanger.left or rim.top>hanger.bottom+0.35,"ear at lamp")
		end
		assert(view.Muzzle.CFrame.Z-view.Muzzle.Size.Z/2>view.Impost.CFrame.Z+view.Impost.Size.Z/2)
		holds(view.Glove,endOf(view.Rein,-1))
		holds(view.Bridle,endOf(view.Rein,1))
		holds(view.Saddle,view.Rider.CFrame*v(0,-0.522,0))
		local planted=0
		for i,hoof in byName.Hoof do
			local upper,shin,cannon=byName.Upper[i],byName.Shin[i],byName.Cannon[i]
			near(endOf(upper,1),endOf(shin,-1))
			near(endOf(shin,1),endOf(cannon,-1))
			near(endOf(cannon,1),hoof.CFrame.Position)
			holds(if i%2==0 then view.Chest else view.Haunch,endOf(upper,-1))
			assert(math.abs(upper.Size.X-0.541)<0.001 and math.abs(shin.Size.X-0.541)<0.001
				and math.abs(cannon.Size.X-0.533)<0.001,"leg stretched")
			local y=hoof.CFrame.Y-hoof.Size.Y/2
			assert(y>=-0.0001 and y<=0.256,"hoof clipping")
			if y<0.0001 then
				planted+=1
				if feet[i] then assert(math.abs(feet[i]-hoof.CFrame.X)<0.016,"ground slide") end
				feet[i]=hoof.CFrame.X
			else
				if feet[i] then lifts+=1 end
				feet[i]=nil
			end
		end
		assert(planted>=2)
		if beat==0 or beat==36 then assert(planted==4) end
	end
	assert(not tick and view.Pane.CFrame~=oldPane)
	if rider then
		assert(lifts==8 and oldBody>firstX+1.9)
		local threshold=view.Threshold.CFrame.X-view.Threshold.Size.X/2
		assert(if home then view.Muzzle.CFrame.X>=threshold else view.Muzzle.CFrame.X<threshold-2)
	end
	signatures[leaf]={start=firstX,finish=oldBody,pane=view.Pane.CFrame}
	parent:Destroy()
end
for _,width in {268,338,432} do
	for _,leaf in {"silence","turn","home","lost","oak","late"} do run(leaf,width) end
	assert(signatures.turn.finish==signatures.home.start and signatures.home.finish==signatures.oak.finish)
end
print(("PASS  six leaves at 268/338/432 by 136 and 105, %d sampled poses, %d parts max, 8 lifts, rein, threshold and hooks"):format(frameCount,maxParts))

local visible=false
local parent,view=draw("turn",268,function() return visible end)
local parked=view.Barrel.CFrame
assert(tick)(60)
assert(tick and view.Barrel.CFrame==parked)
visible=true
assert(tick)(0.05)
assert(view.Barrel.CFrame==parked)
assert(tick)(0.74)
local now=view.Barrel.CFrame
assert(now.X>parked.X)
visible=false
assert(tick)(7)
assert(tick and view.Barrel.CFrame==now)
parent.Parent=nil
assert(tick)(0.001)
assert(not tick)
local _,other=draw("late",338)
other:Destroy()
assert(tick)(1)
assert(not tick)
local _,moving=draw("home",338)
assert(tick)(0.83)
gui.ReducedMotionEnabled=true
assert(tick)(0.001)
assert(not tick and moving.Barrel.CFrame.X==signatures.home.finish)
for leaf,sig in signatures do
	local _,still=draw(leaf,268)
	assert(not tick and still.Pane.CFrame==sig.pane)
	if sig.finish then assert(still.Barrel.CFrame.X==sig.finish) end
end
print("PASS  invalid leaf fallback, visibility pause, 15 Hz cap, detachment, stop, immediate and mid-play stills")
