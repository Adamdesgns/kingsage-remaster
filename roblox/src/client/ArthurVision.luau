--!strict
-- Arthur's Bolt. The caller owns the page and the practice result. This
-- private carving has no input, inventory, orders, or knowledge of a siege.
local Vision = {}
local Run, Gui = game:GetService("RunService"), game:GetService("GuiService")
local v, cf, turn, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local ball, cylinder = Enum.PartType.Ball, Enum.PartType.Cylinder
-- A sphere takes its shortest dimension as its diameter. Cut the
-- elongated relief from circular stock on local X. Turn only the
-- primitive, keeping the hand, elbow and face pivots where they were.
local upright = turn(0,0,math.pi/2)
local depthAxis = turn(0,math.pi/2,0)
local ink, shadow, slate = rgb(26,28,45), rgb(43,53,72), rgb(74,93,119)
local steel, silver, dew = rgb(111,135,154), rgb(172,194,201), rgb(211,231,221)
local bronze, gold, sun = rgb(144,77,34), rgb(221,151,54), rgb(255,215,118)
local walnut, oak, leather = rgb(64,36,34), rgb(134,74,41), rgb(99,49,34)
local skin, flush, lip = rgb(235,163,118), rgb(189,108,77), rgb(125,55,48)
local hair, locks = rgb(54,31,32), rgb(82,43,31)
local indigo, blue, silk = rgb(29,45,85), rgb(36,75,143), rgb(68,115,171)
local duration = 33
type Bit = {p: Part, at: CFrame}
local function ease(t: number): number
	t = math.clamp(t,0,1)
	return t*t*(3-2*t)
end

function Vision.mount(parent: Frame, page: any, width: number, onPage: (() -> boolean)?, clock: {age: number}?): boolean
	if type(page)~="table" or type(width)~="number" or not (width>=212 and width<math.huge) then return false end
	local leaf=page.bolt
	local proof,gift=leaf=="proof",leaf=="gift"
	if not proof and not gift and leaf~="offer" then return false end
	local view=Instance.new("ViewportFrame")
	view.Name,view.Active,view.ZIndex="ArthurVision",false,parent.ZIndex+1
	view.Size=UDim2.fromScale(1,1)
	view.BackgroundColor3,view.BorderSizePixel=ink,0
	view.Ambient,view.LightColor=rgb(157,160,190),rgb(255,221,169)
	view.LightDirection=v(-0.82,-1,-0.65).Unit
	local camera=Instance.new("Camera")
	camera.FieldOfView=27.75
	camera.CFrame=CFrame.lookAt(v(0,6.94,13.5),v(0,2.269,1.15))
	camera.Parent,view.CurrentCamera=view,camera
	local count=0
	local function piece(name: string, at: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?): Part
		count+=1
		assert(count<=115,"Arthur relief budget exceeded")
		local p=Instance.new("Part")
		p.Name,p.CFrame,p.Size,p.Color=name,at,size,color
		p.Anchored,p.CastShadow=true,false
		p.CanCollide,p.CanTouch,p.CanQuery=false,false,false
		p.Material=if color==sun or color==dew then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Shape=shape or Enum.PartType.Block
		p.Parent=view
		return p
	end
	local function join(group: {Bit},name: string,at: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?)
		table.insert(group,{p=piece(name,at,size,color,shape),at=at})
	end
	local function pose(group: {Bit},base: CFrame)
		for _,bit in group do bit.p.CFrame=base*bit.at end
	end

	-- The tide is still high in the window behind the king.
	piece("Wall",cf(0,3,-6),v(36,16,0.6),shadow)
	piece("Rain",cf(1.36,3,-5.63),v(7.8,16,0.21),rgb(103,143,164))
	piece("Bay",cf(1.36,0.92,-5.49),v(7.8,4.32,0.09),silver)
	piece("Headland",cf(2.87,2.62,-5.38)*turn(0,0,0.14),v(6.65,1.43,0.11),slate)
	piece("Mullion",cf(3.14,3,-5.22),v(0.25,15,0.4),shadow)
	piece("Sill",cf(1.36,1.65,-5.09),v(8.36,0.35,1.27),ink)
	for _,x in {-3.12,5.84} do
		piece("Pier",cf(x,2.3,-4.79),v(1.39,14,1.85),ink)
		piece("Banner",cf(x,3.2,-3.81),v(1.05,9,0.15),rgb(130,38,52))
		piece("Device",cf(x,3.41,-3.7)*turn(0,0,math.pi/4),v(0.66,0.66,0.11),gold)
	end
	-- The iron and the miniature both rest over the same trestle board.
	piece("Trestle",cf(0,-0.18,2.03),v(21,0.36,3.7),oak)
	piece("Apron",cf(0,-0.585,3.53),v(20.9,0.45,0.44),walnut)
	for _,sign in {-1,1} do
		piece("Foot",cf(sign*3.89,-1.48,3.29)*turn(0,0,sign*0.23),v(0.49,2.36,0.57),oak)
		piece("Seam",cf(0,0.006,2.07+sign*0.65),v(21,0.012,0.041),walnut)
	end
	piece("Border",cf(0,-0.11,3.887),v(20.97,0.061,0.025),bronze)
	for _,x in {-7.64,9.09} do
		piece("BayWall",cf(x,3.99,-5.56),v(3.89,5.02,0.285),slate)
		piece("Lancet",cf(x,4.1,-5.34),v(0.835,3.69,0.16),silver)
	end
	piece("Chart",cf(2.88,0.027,1.87)*turn(0,0.061,0),v(4.21,0.054,2.81),rgb(212,173,110))

	-- A carved Gate and a snapped watchtower. The socket has a real
	-- open approach along +X. No change to the model hints at a route.
	piece("Base",cf(3.19,0.152,1.57),v(3.16,0.196,1.59),slate)
	piece("OakDoor",cf(2.55,1,1.45),v(1.28,1.5,0.56),leather)
	piece("Band",cf(2.55,0.59,1.77),v(1.25,0.134,0.14),ink)
	for _,x in {1.89,3.21} do
		piece("Post",cf(x,1,1.43),v(0.387,1.5,0.96),silver)
	end
	piece("Gate",cf(2.55,1.881,1.43),v(1.902,0.262,1.065),steel)
	for i=-1,1 do piece("Merlon",cf(2.55+0.674*i,2.16,1.43),v(0.374,0.296,0.882),silver) end
	for _,s in {-1,1} do
		piece("Socket",cf(2.21,1.16+s*0.287,2.031),v(0.32,0.149,0.644),ink)
	end
	piece("Hasp",cf(2.21,1.16,2.396),v(0.3,0.663,0.147),bronze)
	piece("BrokenTower",cf(4.047,0.713,1.343),v(1.03,0.926,1.03),steel)
	piece("Stump",cf(4.32,1.338,1.141),v(0.435,0.324,0.495),silver)
	piece("Rubble",cf(3.97,0.448,2.09)*turn(0,-0.26,0.24),v(0.63,0.257,0.353),silver)

	-- The blue mantle is wet and heavy. Its round clasp catches the
	-- same warm light as the rubbed high spots of the old pull ring.
	local torso=cf(-1.08,0,-0.545)
	piece("Cape",torso*cf(-0.24,1.23,-0.47)*turn(0,0,-0.124),v(3.08,2.65,0.97),indigo)
	piece("Tunic",torso*cf(0,0.036,-0.059),v(2.022,1.98,1.144),indigo)
	piece("Cuirass",torso*cf(0,1.275,-0.31)*upright,v(2.51,2.48,2.48),steel,cylinder)
	piece("Surcoat",torso*cf(0,1.121,0.88),v(1.21,2.28,0.26),blue)
	piece("Neck",torso*cf(0,2.781,0.013)*upright,v(1.19,0.82,0.82),flush,cylinder)
	piece("Gorget",torso*cf(0,2.53,0.097)*upright,v(0.42,1.56,1.56),slate,cylinder)
	piece("Mantle",torso*cf(-0.702,2.242,0.469)*turn(0,0,-0.397),v(1.93,0.91,0.91),blue,cylinder)
	piece("Fold",torso*cf(-0.78,2.254,0.831)*turn(0,0,-0.421),v(1.55,0.33,0.33),silk,cylinder)
	piece("Brooch",torso*cf(0.069,2.053,1.045)*turn(0,math.pi/2,0),v(0.195,0.632,0.632),gold,cylinder)
	piece("Clasp",torso*cf(0.07,2.036,1.139)*turn(0,0,0.089),v(0.127,0.774,0.069),bronze)
	piece("Seal",torso*cf(0.069,2.053,1.191)*turn(0,0,math.pi/4),v(0.28,0.28,0.085),sun)
	local left,right=v(-2.285,2.286,-0.374),v(0.125,2.286,-0.374)
	for _,center in {left,right} do
		piece("Pauldron",cf(center),v(1.12,1.12,1.12),silver,ball)
		piece("Scale",cf(center-v(0,0.33,0))*upright,v(0.36,1.04,1.04),steel,cylinder)
		piece("Edging",cf(center-v(0,0.179,0))*upright,v(0.118,1.15,1.15),gold,cylinder)
	end

	local face: {Bit}={}
	local eyes: {Bit}={}
	local function head(name: string,at: CFrame,size: Vector3,tint: Color3,shape: Enum.PartType?)
		join(face,name,at,size,tint,shape)
	end
	head("Hair",cf(0,0.128,-0.131),v(1.907,1.907,1.907),hair,ball)
	head("Face",cf(0,0.017,0.153),v(1.665,1.665,1.665),skin,ball)
	head("Jaw",cf(0,-0.452,0.251),v(1.135,1.135,1.135),skin,ball)
	for _,s in {-1,1} do
		head("Ear",cf(s*0.799,-0.111,0.082),v(0.354,0.354,0.354),flush,ball)
		head("Lock",cf(s*0.806,0.005,0.324)*turn(-0.23,0,0.077*s)*upright,v(1.16,0.332,0.332),hair,cylinder)
		head("Eye",cf(s*0.311,0.025,0.913)*turn(0,s*0.384,0)*depthAxis,v(0.103,0.22,0.22),dew,cylinder)
		join(eyes,"Iris",cf(s*0.323,0.022,0.963),v(0.143,0.143,0.143),ink,ball)
		head("Brow",cf(s*0.329,0.216,0.884)*turn(0,s*0.415,s*0.105),v(0.404,0.110,0.110),hair,cylinder)
	end
	head("Nose",cf(0,-0.135,0.962)*turn(-0.284,0,0)*upright,v(0.339,0.175,0.175),skin,cylinder)
	head("Mouth",cf(0,-0.455,0.837)*turn(0,0,-0.037),v(0.354,0.070,0.070),lip,cylinder)
	head("Fringe",cf(-0.357,0.502,0.682)*turn(0,0,-0.866)*upright,v(0.76,0.265,0.265),locks,cylinder)
	head("Strand",cf(0.468,0.464,0.638)*turn(0,0,0.509)*upright,v(0.68,0.155,0.155),hair,cylinder)
	head("Temple",cf(0.583,0.245,0.555)*turn(-0.245,0,0.311)*upright,v(0.72,0.152,0.152),locks,cylinder)
	head("RainBead",cf(-0.66,0.045,0.636)*upright,v(0.16,0.075,0.075),dew,cylinder)
	head("Streak",cf(0.658,-0.349,0.55)*upright,v(0.135,0.059,0.059),dew,cylinder)
	head("Circlet",cf(0,0.846,0.079)*turn(0,0,math.pi/2),v(0.328,1.952,1.952),gold,cylinder)
	head("CrownRim",cf(0,0.727,0.079)*turn(0,0,math.pi/2),v(0.071,1.998,1.998),sun,cylinder)
	for k=-2,2 do
		local post=cf(0,0.976,0.079)*turn(0,k*math.pi/4,0)*cf(0,0,0.911)
		head("Point",post*turn(0,0,math.pi/4),v(0.393,0.393,0.12),gold)
	end
	head("Ruby",cf(0,0.905,1.075)*turn(0,0,math.pi/4),v(0.23,0.23,0.09),rgb(168,38,49))

	local function bone(name: string,color: Color3)
		return piece(name,cf(),v(1,1,1),color,cylinder)
	end
	local function span(p: Part,a: Vector3,b: Vector3,d: number)
		p.Size=v((b-a).Magnitude,d,d)
		p.CFrame=CFrame.lookAt((a+b)/2,b)*turn(0,math.pi/2,0)
	end
	local function arm(root: Vector3,side: number)
		local upper,lower=bone("Sleeve",indigo),bone("Bracer",steel)
		local elbow=piece("Elbow",cf(),v(0.69,0.69,0.69),slate,ball)
		local cuff=bone("Cuff",gold)
		return function(wrist: Vector3)
			local delta=wrist-root
			local out=v(side,-0.361,0)
			local normal=(out-delta.Unit*delta.Unit:Dot(out)).Unit
			local joint=(root+wrist)/2+normal*math.sqrt(math.max(0,1.871^2-delta:Dot(delta)/4))
			span(upper,root,joint,0.68)
			span(lower,joint,wrist,0.495)
			span(cuff,joint:Lerp(wrist,0.845),joint:Lerp(wrist,0.956),0.57)
			elbow.CFrame=cf(joint)
		end
	end
	local rest,reach=arm(left,-1),arm(right,1)
	rest(v(-2.899,0.381,1.45))
	piece("Rest",cf(-2.869,0.237,1.65)*depthAxis,v(0.831,0.474,0.474),skin,cylinder)
	piece("Knuckle",cf(-2.567,0.206,1.744)*turn(0,0.374,0)*depthAxis,v(0.665,0.29,0.29),skin,cylinder)
	for j=-1,1 do
		piece("Finger",cf(-2.83+j*0.22,0.126,2.004-0.069*j)*depthAxis,v(0.728,0.252,0.252),skin,cylinder)
	end
	local hand: {Bit}={}
	local function hold(name: string,at: CFrame,size: Vector3,tint: Color3,shape: Enum.PartType?)
		join(hand,name,at,size,tint,shape)
	end
	hold("Palm",cf(0,-0.241,-0.103)*upright,v(0.415,0.972,0.972),skin,cylinder)
	hold("Thumb",cf(-0.324,0.023,-0.163)*turn(-0.428,0,0.28)*upright,v(0.598,0.237,0.237),skin,cylinder)
	for j=-1,1 do
		hold("Grip",cf(0.085+j*0.223,-0.124,0.218)*turn(-0.337,0,0)*upright,v(0.482-j*0.047,0.234,0.234),skin,cylinder)
	end
	hold("Bolt",cf(0.171,0,0),v(2.397,0.333,0.333),shadow,cylinder)
	hold("Wear",cf(0.863,0.119,0.083),v(0.542,0.064,0.082),steel)
	hold("Tip",cf(1.315,0,0),v(0.146,0.359,0.359),silver,cylinder)
	hold("Ferrule",cf(-0.865,0,0),v(0.285,0.421,0.421),bronze,cylinder)
	hold("Eyelet",cf(-0.865,-0.17,0.057),v(0.174,0.357,0.187),gold)
	local hinge=cf(-0.865,-0.267,0.068)
	local ring: {Bit}={}
	for i=0,7 do
		local edge=turn(0,0,i*math.pi/4)*cf(0,0.336,0)
		join(ring,"Link",cf(0,-0.336,0)*edge,v(0.324,0.117,0.105),if i==3 or i==7 then sun else gold)
	end

	local offer=v(-0.12,1.366,2.269)
	local socket=v(0.961,1.16,2.108)
	local first=if gift then socket elseif proof then offer else v(-0.667,1.501,1.11)
	local last=if proof then socket elseif gift then v(-0.36,1.33,3.46) else offer
	local function act(frame: number)
		local t=frame/duration
		local send=ease((t-0.071)/0.743)
		local arc=math.sin(send*math.pi)
		local base=cf(first:Lerp(last,send)+v(0,arc*(if proof then 0 else 0.176),0))
		if proof then
			-- Line up the shaft before it reaches the keeper.
			local aligned=first:Lerp(last,ease(send/0.57))
			base=cf(base.X,aligned.Y,aligned.Z)
		elseif gift then
			-- Draw the iron sideways out of the hasp before lifting it
			-- toward the reader. Start exactly where the proof stopped.
			local slide=first:Lerp(last,ease(t/0.68))
			local forward=ease((t-0.36)/0.61)
			local pass=first:Lerp(last,forward)
			base=cf(slide.X,pass.Y+0.176*math.sin(forward*math.pi),pass.Z)
		end
		reach(base*v(0,-0.235,-0.423))
		pose(hand,base)
		pose(ring,base*hinge*turn(0,0,0.251*math.sin(t*4*math.pi)*(1-t)))
		local nod=ease((t-0.124)/0.289)-ease((t-0.61)/0.34)
		local gaze=if proof then 0.33*send elseif gift then 0.33*(1-send)-0.202*send else 0
		local pitch=if gift then 0.119*(1-send)-0.325*send elseif proof then 0.119*send else 0
		local headAt=torso*cf(0,2.824,0.14)*turn(0,0.266+gaze,0)*turn(0.155+pitch+0.094*nod,0,-0.049)*cf(0,0.856,0)
		pose(face,headAt)
		-- Arthur looks to the keeper before the iron arrives, then
		-- back to the reader as he eases it free. Match the page seams.
		local glance=if proof then ease(t/0.17) elseif gift then 1-ease(t/0.17) else 0
		pose(eyes,headAt*cf(0.041*glance,-0.019*glance,0))
	end
	local progress=clock or {age=0}
	if Gui.ReducedMotionEnabled then progress.age=duration/15 end
	local lastFrame=math.clamp(math.floor(progress.age*15+0.00001),0,duration)
	act(lastFrame)
	view.Parent=parent
	if lastFrame==duration then return true end
	local tick: RBXScriptConnection?=nil
	local function stop()
		if tick then tick:Disconnect(); tick=nil end
	end
	tick=Run.Heartbeat:Connect(function(dt)
		if not view.Parent or not parent.Parent then stop(); return end
		local reduced=Gui.ReducedMotionEnabled
		if not reduced and onPage and not onPage() then return end
		progress.age=if reduced then duration/15 else math.min(progress.age+dt,duration/15)
		local frame=math.min(duration,math.floor(progress.age*15+0.00001))
		if frame==lastFrame then return end
		lastFrame=frame
		act(frame)
		if frame==duration then stop() end
	end)
	return true
end
return Vision
