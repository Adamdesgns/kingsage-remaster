--!strict
-- A single standard bearer stands for the Archers. This is a private
-- illustration of the accepted report, never a simulation of the fight.
local Scene = {}
local Run, Gui = game:GetService("RunService"), game:GetService("GuiService")
local v,cf,turn,rgb=Vector3.new,CFrame.new,CFrame.Angles,Color3.fromRGB
local ball=Enum.PartType.Ball
local ink,navy,slate,ash=rgb(24,24,40),rgb(39,48,69),rgb(65,74,91),rgb(101,107,123)
local iron,steel,moon=rgb(43,44,53),rgb(139,155,168),rgb(240,232,199)
local tar,bark,oak,cut=rgb(54,32,31),rgb(95,51,39),rgb(151,82,41),rgb(207,141,82)
local red,scarlet,flame,sun=rgb(110,26,30),rgb(223,63,36),rgb(255,127,34),rgb(255,226,134)
local bronze,honey,linen,skin=rgb(141,74,27),rgb(243,173,51),rgb(255,228,163),rgb(213,133,76)
local pine,teal=rgb(22,52,60),rgb(34,88,86)
local frames=42
local function ease(t: number): number
	t=math.clamp(t,0,1)
	return t*t*(3-2*t)
end

-- The caller matches the full request. A barricade marker names the
-- obstacle, not the path. Only a recorded avoidance uses the flank turn.
local function reading(config: any,report: any): number?
	if type(report)~="table" or report.mode~="practice" or type(config)~="table"
		or type(config.validateRequest)~="function" or not config.validateRequest(report.validated)
		or type(report.phaseEvents)~="table" then return nil end
	local events=report.phaseEvents
	local n=#events
	if n<3 or n>32 then return nil end
	local last=events[n]
	local expected=if report.outcome=="attackerWin" then "siegeWon"
		elseif report.outcome=="defenderWin" then "siegeLost" else nil
	if not expected or type(last)~="table" or last.phase~="keep" or last.code~=expected or last.feature~="keep" then return nil end
	local entered=false
	local side: number?=nil
	for i=1,n do
		local e=events[i]
		if type(e)~="table" then return nil end
		if e.squad~="archers" then continue end
		if e.code=="enteredFort" then
			if entered or e.phase~="wall" or e.casualties~=0 or type(e.position)~="table"
				or e.position.y~=config.FRONT_WALL_Y or type(e.position.x)~="number"
				or not (math.abs(e.position.x-config.GATE.x)<=config.GATE.openingHalfWidth) then return nil end
			entered=true
		elseif e.code=="barricadeAvoided" or e.code=="barricadeHit" then
			if not entered or side~=nil or e.feature~="barricade" or e.phase~="courtyard" then return nil end
			local box=config.BARRICADE
			if type(e.position)~="table" or e.position.x~=(box.minimum.x+box.maximum.x)/2
				or e.position.y~=(box.minimum.y+box.maximum.y)/2 then return nil end
			if e.code=="barricadeHit" then
				if type(e.casualties)~="number" or not (e.casualties>=1 and e.casualties%1==0
					and e.casualties<=config.FORCES.archers) then return nil end
				side=0
			else
				if e.casualties~=0 then return nil end
				local route=report.validated.routes.archers
				local bend=route[#route-1]
				if bend.y<=box.maximum.y then return nil end
				if bend.x<box.minimum.x then side=-1 elseif bend.x>box.maximum.x then side=1 else return nil end
			end
		elseif entered or e.phase~="approach" or (e.code~="towerFire" and e.code~="outsideTowerRange") then return nil end
	end
	return side
end

type Bit = {p: Part, at: CFrame}
function Scene.mount(holder: Frame,config: any,report: any,width: number,shown: () -> boolean,motion: any): boolean
	local old=holder:FindFirstChild("LastBannerScene")
	if old and old:IsA("ViewportFrame") then old:Destroy() end
	if type(width)~="number" or not (width>=212 and width<math.huge) or type(shown)~="function" then return false end
	local side=reading(config,report)
	if side==nil then return false end
	local hit=side==0
	local hand=if side==1 then -1 else 1
	local tint=config.squad("archers").color
	local saffron=rgb(tint[1],tint[2],tint[3])
	local view=Instance.new("ViewportFrame")
	view.Name,view.Active,view.ZIndex="LastBannerScene",false,holder.ZIndex+1
	view.Size=UDim2.new(1,0,0,132)
	view.BackgroundColor3,view.BorderSizePixel=navy,0
	view.Ambient,view.LightColor=rgb(148,153,185),rgb(255,217,160)
	view.LightDirection=v(-0.68,-1,-0.64).Unit
	local camera=Instance.new("Camera")
	camera.FieldOfView=25
	camera.CFrame=CFrame.lookAt(v(0,6.8,15.65),v(0,2.05,0.22))
	camera.Parent,view.CurrentCamera=view,camera
	local count=0
	local function piece(name: string, at: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?): Part
		count+=1
		assert(count<=128,"Last Banner carving budget exceeded")
		local p=Instance.new("Part")
		p.Name,p.CFrame,p.Size,p.Color=name,at,size,color
		p.Anchored,p.CastShadow=true,false
		p.CanCollide,p.CanTouch,p.CanQuery=false,false,false
		p.Material=if color==sun or color==flame or color==moon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Shape=shape or Enum.PartType.Block
		p.Parent=view
		return p
	end
	local function span(a: Vector3,b: Vector3): CFrame
		return CFrame.lookAt(a:Lerp(b,0.5),b,if math.abs((b-a).Unit.Y)>0.98 then v(0,0,1) else v(0,1,0))
	end
	local function beam(name: string,a: Vector3,b: Vector3,w: number,h: number,color: Color3)
		piece(name,span(a,b),v(w,h,(a-b).Magnitude+0.035),color)
	end
	local function add(group: {Bit},name: string,at: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?)
		table.insert(group,{p=piece(name,at,size,color,shape),at=at})
	end
	local function move(group: {Bit},at: CFrame)
		for _,bit in group do bit.p.CFrame=at*bit.at end
	end

	-- Moon above the far battlements. The splayed inner face catches
	-- torchlight while the outer stones recede into blue shadow.
	piece("Setts",cf(0,-0.31,0),v(45,0.62,20),slate)
	for i=-1,1 do
		local z=i*2.46
		piece("Joint",cf(0,0,z),v(45,0.02,0.063),rgb(54,61,81))
		for _,s in {-1,1} do
			piece("Joint",cf(s*3.4+i*1.528,0,z+1.217),v(0.057,0.02,2.446),rgb(54,61,81))
		end
	end
	piece("Sky",cf(0,5,-13),v(45,15,0.22),rgb(55,81,121))
	piece("Moon",cf(0,2.12,-12.76),v(1.62,1.62,0.18),moon,ball)
	piece("Curtain",cf(0,0.65,-8),v(12,1.3,1),navy)
	for i=-2,2 do piece("Merlon",cf(i*1.33,1.53,-8),v(0.71,0.49,0.85),navy) end
	for _,s in {-1,1} do
		piece("Wall",cf(10.31*s,3.2,-4.76),v(16,6.4,1.36),navy)
		piece("Pier",cf(3.05*s,2.7,-4.09),v(1.6,5.4,1.49),slate)
		piece("Plinth",cf(3.05*s,0.31,-4.05),v(1.92,0.62,1.73),ash)
		piece("Rebate",cf(2.33*s,1.94,-3.28),v(0.19,3.82,0.22),ash)
		piece("Ember",cf(4.76*s,3.49,-4.097),v(3.67,4.57,0.253),rgb(76,58,65),ball)
		piece("Glow",cf(4.76*s,3.49,-4.004),v(2.23,2.768,0.198),rgb(122,71,48),ball)
		piece("Sconce",cf(4.76*s,2.08,-3.81),v(0.24,0.31,0.99),iron)
		piece("Torch",cf(4.76*s,2.42,-3.46)*turn(0.18,0,0),v(0.25,1.44,0.25),bark)
		piece("Bowl",cf(4.76*s,3,-3.35),v(0.66,0.35,0.63),bronze)
		piece("Flame",cf(4.76*s,3.55,-3.35)*turn(0,0,0.22),v(0.52,1.09,0.54),flame,ball)
		piece("Heart",cf(4.76*s,3.42,-3.14)*turn(0,0,-0.24),v(0.32,0.76,0.31),sun,ball)
		piece("GiltJoint",cf(5.51*s,0.29,-4.01),v(3.33,0.58,0.51),rgb(91,76,78))
	end
	for i=-3,3 do
		local angle=i*math.pi/8
		piece("Arch",cf(0,2.28,-3.68)*turn(0,0,angle)*cf(0,2.65,0),v(1.29,1.01,if i%2==0 then 1.05 else 0.96),if i%2==0 then ash else slate)
	end

	-- Low crossed trestles with iron-bound rails. A red trail on a hit
	-- runs through the timbers. On a clear run the gold line skirts them.
	for _,s in {-1,1} do
		beam("Brace",v(1.28*s,0,-0.23),v(1.28*s,1.47,1.13),0.25,0.21,oak)
		beam("Brace",v(1.28*s,0,1.13),v(1.28*s,1.47,-0.23),0.25,0.21,bark)
		piece("Binding",cf(1.28*s,0.82,0.795),v(0.27,0.43,0.58),iron)
		piece("Rivet",cf(1.28*s,0.82,1.085),v(0.135,0.135,0.085),linen,ball)
	end
	piece("ShadeRail",cf(0,0.003,0.447),v(4.18,0.037,2.07),navy,ball)
	piece("Rail",cf(0,0.804,0.799),v(3.68,0.33,0.42),oak)
	piece("Split",cf(0,0.946,1.013),v(3.65,0.05,0.025),cut)
	piece("LowRail",cf(0,0.35,0.396),v(3.42,0.22,0.45),bark)
	for _,s in {-1,1} do
		beam("Saltire",v(-0.34*s,0.47,1.062),v(0.34*s,1.093,1.062),0.126,0.108,linen)
	end
	local lane=side*3.218
	beam("Approach",v(0,0.012,-7.6),v(0,0.012,-3.982),0.29,0.032,honey)
	beam("Trail",v(0,0.014,-4),v(lane,0.014,-0.41),0.29,0.032,if hit then scarlet else honey)
	beam("Way",v(lane,0.014,-0.43),v(lane,0.014,3.6),0.29,0.032,if hit then scarlet else honey)
	if hit then
		beam("Shaft",v(-1.5,0.055,1.47),v(-0.14,0.055,1.81),0.079,0.079,cut)
		beam("Fletching",v(-1.52,0.08,1.465),v(-1.13,0.08,1.563),0.159,0.154,honey)
		beam("Shard",v(0.012,0.055,1.74),v(0.72,0.055,1.5),0.079,0.079,cut)
	end

	local body,head,staff,bow={},{},{},{}
	add(body,"Coat",cf(0,0.36,0),v(1,1.43,0.714),pine,ball)
	add(body,"Hem",cf(0,-0.136,-0.035),v(1.055,0.65,0.788),teal,ball)
	add(body,"Belt",cf(0,0.166,0),v(1.015,0.235,0.783),tar,ball)
	add(body,"Buckle",cf(0,0.166,0.388),v(0.226,0.179,0.059),honey)
	add(body,"Mantle",cf(0,0.799,0),v(1.328,0.519,0.953),saffron,ball)
	add(body,"Collar",cf(0,0.988,0),v(1.149,0.371,0.857),honey,ball)
	add(body,"Pin",cf(hand*0.285,0.811,0.44),v(0.174,0.187,0.113),linen,ball)
	local quiver=cf(-hand*0.5,0.578,-0.44)*turn(0,0,hand*0.415)
	add(body,"Quiver",quiver,v(0.455,1.615,0.388),bark)
	add(body,"Lip",quiver*cf(0,0.762,0),v(0.523,0.135,0.425),cut)
	for i=-1,1 do
		local shaft=quiver*cf(i*0.127,0.712,0)*turn(0,0,-i*0.077)
		add(body,"Arrow",shaft*cf(0,0.331,0),v(0.062,0.695,0.063),cut)
		add(body,"Flights",shaft*cf(0,0.612-0.082*i*i,0),v(0.119,0.34,0.121),linen)
	end
	add(head,"Hood",cf(0,0.035,-0.119),v(1.085,1.193,1.047),saffron,ball)
	add(head,"Stitch",cf(0,0.022,0.177),v(0.983,1.05,0.569),honey,ball)
	add(head,"Shade",cf(0,-0.033,0.226),v(0.872,0.932,0.602),tar,ball)
	add(head,"Face",cf(0,-0.052,0.343),v(0.716,0.836,0.555),skin,ball)
	add(head,"Fringe",cf(0,0.239,0.43)*turn(0,0,0.127),v(0.747,0.286,0.336),tar,ball)
	for _,s in {-1,1} do
		add(head,"Eye",cf(s*0.15,0.009,0.585),v(0.088,0.121,0.058),ink,ball)
		add(head,"Brow",cf(s*0.154,0.104,0.582)*turn(0,0,s*0.196),v(0.184,0.058,0.081),tar)
	end
	add(head,"Nose",cf(0,-0.074,0.598),v(0.131,0.135,0.132),skin,ball)
	add(head,"Muffler",cf(0,-0.356,0.333),v(0.821,0.321,0.552),red,ball)
	add(staff,"Pole",cf(0,0.62,0),v(0.099,4.18,0.101),cut)
	add(staff,"Ferrule",cf(0,-1.387,0),v(0.151,0.236,0.149),iron)
	add(staff,"Finial",cf(0,2.76,0)*turn(0,0,math.pi/4),v(0.236,0.236,0.185),sun)
	add(staff,"Yard",cf(hand*0.593,2.554,0),v(1.576,0.095,0.116),cut)
	add(staff,"Standard",cf(hand*0.626,1.912,0),v(1.193,1.274,0.087),saffron)
	add(staff,"Border",cf(hand*1.214,1.858,0),v(0.092,1.352,0.113),honey)
	for _,s in {-1,1} do
		add(staff,"Tail",cf(hand*0.626+s*0.34,1.193,0)*turn(0,0,s*0.31),v(0.547,0.424,0.08),saffron)
		add(staff,"Vane",cf(hand*0.626+s*0.097,1.625,0.072)*turn(0,0,s*0.654),v(0.079,0.334,0.05),linen)
	end
	add(staff,"Sigil",cf(hand*0.626,1.93,0.072),v(0.094,0.721,0.05),linen)
	add(staff,"Point",cf(hand*0.626,2.179,0.084)*turn(0,0,math.pi/4),v(0.328,0.328,0.083),moon)
	for _,s in {-1,1} do
		local a,b,c=v(0,0,0),v(-hand*0.203,0.853*s,0),v(hand*0.159,1.5*s,0)
		add(bow,"Yew",span(a,b),v(0.113,0.111,(b-a).Magnitude+0.057),cut)
		add(bow,"Tip",span(b,c),v(0.093,0.091,(c-b).Magnitude+0.057),oak)
	end
	add(bow,"String",cf(hand*0.159,0,0),v(0.026,3,0.028),linen)
	local function socket(name: string,w: number,color: Color3): Part
		return piece(name,CFrame.identity,v(w,w,w),color,ball)
	end
	local legs,arms={},{}
	for _,s in {-1,1} do
		legs[s]={
			upper=socket("Thigh",0.376,pine),lower=socket("Shin",0.325,bark),
			shade=piece("ShadeBoot",CFrame.identity,v(0.959,0.039,1.125),navy,ball),
			boot=piece("Boot",CFrame.identity,v(0.415,0.331,0.67),tar,ball),
		}
		arms[s]={
			upper=socket("Sleeve",0.429,teal),lower=socket("Guard",0.347,bark),
			glove=socket(if s==hand then "Grip" else "BowHand",0.379,cut),
		}
	end
	local function limb(p: Part,a: Vector3,b: Vector3)
		p.Size=v(p.Size.X,p.Size.Y,(a-b).Magnitude+0.274)
		p.CFrame=span(a,b)
	end
	-- Plant one foot while its mate swings through. Check the stride
	-- against the timber on the costly line and let the standard dip.
	local function landing(step: number,s: number): CFrame
		local t=step/6
		local heading=side*0.85*(1-ease((step-2.25)/3))
		-- Separate the feet across the walking direction, including
		-- the diagonal. Screen-horizontal offsets cross the ankles.
		return cf(lane*math.min(1,t*1.75),0.166,-3.28+t*(if hit then 2.41 else 4.83))
			*turn(0,heading,0)*cf((if hit then 0.252 else 0.3)*s,0,0)
	end
	local function pose(frame: number)
		local walk=math.clamp((frame-1)/6,0,6)
		local step=math.min(5,math.floor(walk))
		local phase=walk-step
		local beat=math.sin(phase*math.pi)
		local swing=if step%2==0 then -1 else 1
		local feet: {[number]: Vector3}={}
		for _,s in {-1,1} do
			local foot=if s==swing then landing(math.max(step-1,0),s):Lerp(landing(step+1,s),ease(phase))+v(0,beat*0.232,0)
				else landing(step,s)
			feet[s]=foot.Position
			legs[s].boot.CFrame=foot
			legs[s].shade.CFrame=cf(foot.X,0.004,foot.Z)
		end
		local crouch=if hit then ease((frame-23)/11)-0.22*ease((frame-34)/8) else 0
		local hips=(feet[-1]+feet[1])*0.5+v(-0.062*beat*swing,1.432-0.06*beat-0.391*crouch,0)
		local axis=cf(hips)*turn(0.099+0.252*crouch,side*0.25*(1-ease((walk-2)/3)),-0.056*beat*swing)
		move(body,axis)
		move(head,axis*cf(0,1.474,0.038)*turn(0.257*crouch-0.088,-hand*0.164*ease(walk/4),0.086*hand*crouch))
		for _,s in {-1,1} do
			local hip=axis*v(s*0.241,-0.127,0)
			local ankle=legs[s].boot.CFrame*v(0,0.086,-0.097)
			local knee=hip:Lerp(ankle,0.54)+v(s*0.042,0,0.186+0.32*crouch+(if s==swing then 0.171*beat else 0))
			local leg=legs[s]
			limb(leg.upper,hip,knee)
			limb(leg.lower,knee,ankle)
			local arm=arms[s]
			local shoulder=axis*v(0.475*s,0.776,0)
			local elbow=axis*v(0.691*s,0.234,0.055)
			local grip=axis*v(0.956*s,0.551-0.094*crouch,0.416)
			limb(arm.upper,shoulder,elbow)
			limb(arm.lower,elbow,grip)
			arm.glove.CFrame=cf(grip)
			if s==hand then
				move(staff,cf(grip)*turn(0.041,0,-hand*(0.077+0.032*beat*swing+0.861*crouch)))
			else
				move(bow,cf(grip)*turn(-0.081,0,0.154*hand))
			end
		end
	end
	local clock=if type(motion)=="table" then motion else {age=0}
	local age=clock.age
	if type(age)~="number" or not (age>=0 and age<math.huge) then age=0 end
	clock.age=if Gui.ReducedMotionEnabled then frames/15 else math.min(age,frames/15)
	local current=math.floor(clock.age*15+0.00001)
	pose(current)
	view.Parent=holder
	if current==frames then return true end
	local tick: RBXScriptConnection?=nil
	local function stop()
		if tick then tick:Disconnect(); tick=nil end
	end
	tick=Run.Heartbeat:Connect(function(dt)
		if view.Parent~=holder or not holder.Parent then stop(); return end
		local still=Gui.ReducedMotionEnabled
		if not still and (not holder.Visible or not view.Visible or not shown()) then return end
		clock.age=if still then frames/15 else math.min(clock.age+dt,frames/15)
		local frame=math.floor(clock.age*15+0.00001)
		if current==frame then return end
		current=frame
		pose(current)
		if frame==frames then stop() end
	end)
	return true
end
return Scene
