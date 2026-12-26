--!strict
-- An owner-local figure at the war table. The caller owns placement,
-- visibility, clock, prompt and teardown. Poses never inspect the world.
local Toma = {}
local cf, v, turn, rgb = CFrame.new, Vector3.new, CFrame.Angles, Color3.fromRGB
local ball, cylinder = Enum.PartType.Ball, Enum.PartType.Cylinder
local cloth, metal = Enum.Material.Fabric, Enum.Material.Metal
local ink, hair, lash = rgb(23,23,32), rgb(54,32,26), rgb(87,44,32)
local skin, glow, lip = rgb(176,103,65), rgb(205,130,85), rgb(116,54,40)
local pine, fir, fern = rgb(30,69,59), rgb(43,94,76), rgb(69,118,88)
local peat, cord, hide = rgb(55,35,29), rgb(104,61,37), rgb(146,88,49)
local tawny, rust, lining = rgb(195,100,40), rgb(150,64,28), rgb(101,46,30)
local brass, honey, flax = rgb(193,127,47), rgb(245,179,59), rgb(230,199,143)
local storm, blue, cream = rgb(69,79,92), rgb(110,128,139), rgb(244,223,179)
local plum, ginger, cinnamon = rgb(68,45,40), rgb(185,95,48), rgb(123,60,36)
local along = turn(0,math.pi/2,0)
type Bit = {part: Part, offset: CFrame}

local function place(group: {Bit}, base: CFrame)
	for _,bit in group do bit.part.CFrame=base*bit.offset end
end
local function line(a: Vector3,b: Vector3): CFrame
	return CFrame.lookAt((a+b)/2,b)*along
end
local function pulse(t: number): number
	t=math.clamp(t,0,1)
	return t*t*(3-2*t)
end

function Toma.build(root: Model,feet: CFrame)
	local count=0
	local function piece(name: string,at: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?,material: Enum.Material?): Part
		count+=1
		assert(count<=128,"Toma exceeded the local character budget")
		local p=Instance.new("Part")
		p.Name,p.CFrame,p.Size,p.Color=name,feet*at,size,color
		p.Shape,p.Material=shape or Enum.PartType.Block,material or Enum.Material.SmoothPlastic
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=true,false,false,false,false
		p.Parent=root
		return p
	end
	local function rod(name: string,a: Vector3,b: Vector3,d: number,tint: Color3)
		return piece(name,line(a,b),v((b-a).Magnitude,d,d),tint,cylinder)
	end
	local function join(group: {Bit},name: string,offset: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?,mat: Enum.Material?)
		local p=piece(name,offset,size,color,shape,mat)
		table.insert(group,{part=p,offset=offset})
	end

	-- Staggered boots and a turned-out supporting foot under the bird.
	for _,s in {-1,1} do
		local boot=cf(0.377*s,0,0.137*s)*turn(0,0.173*s,0)
		local ankle=boot*v(0,0.198,0)
		local knee=v(0.357*s,1.464,0.113*s+0.029)
		local hip=v(0.304*s,2.411,-0.068)
		piece("Sole",boot*cf(0,0.049,0.127)*turn(0,0,math.pi/2),v(0.098,0.475,0.861),peat,cylinder)
		piece("Toe",boot*cf(0,0.202,0.136),v(0.521,0.358,0.939),cord,ball)
		rod("Leg",knee,hip,0.523,storm)
		piece("Knee",cf(knee),v(0.56,0.65,0.602),storm,ball)
		rod("Boot",ankle,knee,0.473,peat)
		rod("AnkleWrap",ankle:Lerp(knee,0.139),ankle:Lerp(knee,0.237),0.503,cord)
		piece("BootBuckle",cf(ankle:Lerp(knee,0.848))*cf(0.183*s,0,0.183)*turn(0,0.754*s,0),v(0.127,0.099,0.073),brass,nil,metal)
		rod("BootTurn",ankle:Lerp(knee,0.759),ankle:Lerp(knee,0.933),0.541,hide)
	end
	piece("Cloak",cf(0,2.902,-0.48)*turn(0.144,0,-0.122),v(1.71,2.824,0.614),pine,ball,cloth)
	piece("Skirt",cf(0,2.356,-0.02),v(1.591,1.32,1.012),pine,ball,cloth)
	for _,s in {-1,1} do
		piece("Split",cf(0.313*s,2.325,0.319)*turn(-0.124,0.17*s,0.138*s),v(0.636,1.063,0.401),fir,ball,cloth)
	end
	piece("Tabard",cf(0.038,2.163,0.498)*turn(-0.031,0,0.039),v(0.442,1.12,0.114),pine,nil,cloth)
	piece("TabardHem",cf(0.057,1.676,0.521)*turn(-0.031,0,0.039),v(0.451,0.098,0.131),fern,nil,cloth)
	local torso=piece("Torso",cf(0,3.349,-0.015),v(1.689,1.856,1.089),fir,ball,cloth)
	piece("Sling",cf(-0.092,3.329,0.497)*turn(0,0,0.759),v(0.191,1.739,0.115),cord)
	piece("Keeper",cf(0.109,3.121,0.512)*turn(0,0,0.759),v(0.239,0.084,0.142),brass,nil,metal)
	piece("Belt",cf(0,2.747,0),v(1.72,0.381,1.233),cord,ball)
	piece("Buckle",cf(-0.03,2.741,0.611),v(0.356,0.265,0.098),brass,nil,metal)
	piece("BuckleInset",cf(-0.03,2.741,0.664),v(0.212,0.126,0.044),peat)
	local pouch=cf(0.606,2.508,0.369)*turn(0,0.513,-0.123)
	piece("Pouch",pouch,v(0.459,0.617,0.33),cord)
	piece("PouchLid",pouch*cf(0,0.146,0.163),v(0.473,0.278,0.098),hide)
	piece("PouchStud",pouch*cf(0,0.078,0.226),v(0.093,0.093,0.069),brass,ball,metal)

	-- The mouth of the quiver sits behind the free shoulder, with three
	-- different lengths of fletching above the hood line.
	local bottom,lipAt=v(-0.257,2.592,-0.883),v(-1.041,4.453,-0.765)
	rod("Quiver",bottom,lipAt,0.459,cord)
	rod("QuiverRim",bottom:Lerp(lipAt,0.916),lipAt,0.523,brass)
	rod("QuiverHeel",bottom,bottom:Lerp(lipAt,0.095),0.488,hide)
	rod("QuiverMouth",bottom:Lerp(lipAt,0.985),bottom:Lerp(lipAt,1.009),0.429,peat)
	for i=-1,1 do
		local from=lipAt+v(i*0.109,0,0.064*i)
		local tip=from+v(-0.278+i*0.098,0.738-i*0.088,-0.062)
		rod("Shaft",from-v(0,0.158,0),tip,0.051,flax)
		local start=from:Lerp(tip,0.527)
		piece("Flight",line(start,tip),v((tip-start).Magnitude,0.158,0.091),if i==0 then rust else cream,ball)
	end

	piece("Neck",cf(0,4.181,0),v(0.706,0.86,0.706),skin,ball)
	piece("Mantle",cf(-0.058,3.982,-0.064)*turn(0,0,-0.064),v(2.078,0.712,1.385),rust,ball,cloth)
	piece("Cowl",cf(-0.094,4.065,0.128)*turn(0,0,-0.18),v(1.735,0.677,1.297),tawny,ball,cloth)
	piece("CowlFold",cf(0.181,3.976,0.542)*turn(0,0,0.295),v(1.211,0.365,0.543),rust,ball,cloth)
	piece("Clasp",cf(-0.381,3.919,0.724)*along,v(0.119,0.368,0.368),brass,cylinder,metal)
	piece("NorthStar",cf(-0.381,3.919,0.801)*turn(0,0,math.pi/4),v(0.158,0.158,0.062),flax)
	-- The free hand rests against the belt.
	local right,joint,knuckles=v(-0.784,3.873,-0.106),v(-1.106,3.044,0.014),v(-0.582,2.774,0.493)
	rod("FreeSleeve",right,joint,0.51,fir)
	piece("FreeElbow",cf(joint),v(0.506,0.524,0.489),pine,ball,cloth)
	rod("FreeBracer",joint,knuckles,0.396,cord)
	rod("FreeStrap",joint:Lerp(knuckles,0.61),joint:Lerp(knuckles,0.751),0.423,hide)
	piece("Knuckles",cf(knuckles)*turn(0,0.389,-0.185),v(0.421,0.354,0.398),skin,ball)
	piece("FreeThumb",cf(-0.476,2.909,0.628)*turn(0,0,-0.78),v(0.146,0.27,0.122),glow,ball)

	-- Warm face enclosed by the turned rim of the hood. Eyelids close
	-- over the iris for just a beat between long looks down the road.
	local head: {Bit}={}
	local function feature(name: string,at: CFrame,size: Vector3,tint: Color3)
		join(head,name,at,size,tint,ball)
	end
	feature("Hood",cf(0,0.104,-0.173),v(1.417,1.634,1.389),rust)
	feature("Seam",cf(0.033,0.181,-0.402)*turn(-0.214,0,-0.106),v(0.119,1.187,0.975),tawny)
	feature("Lining",cf(0,0.046,0.119),v(1.248,1.433,1.141),lining)
	feature("Face",cf(0,0.003,0.255),v(1.047,1.226,1.016),skin)
	feature("Chin",cf(0,-0.327,0.272),v(0.756,0.654,0.767),skin)
	feature("Fringe",cf(-0.171,0.433,0.568)*turn(0,0,0.189),v(0.727,0.291,0.269),hair)
	feature("Peak",cf(0,0.631,0.219)*turn(-0.198,0,-0.059),v(1.282,0.579,1.085),tawny)
	local eyes={}
	for _,s in {-1,1} do
		feature("HoodRoll",cf(s*0.542,-0.053,0.217)*turn(-0.178,0,0.083*s),v(0.28,1.359,0.754),tawny)
		feature("Temple",cf(s*0.411,0.074,0.474)*turn(0.067,0,-s*0.132),v(0.158,0.621,0.349),hair)
		local eye=cf(s*0.211,0.052,0.709)*turn(0,s*0.374,0)
		feature("Eye",eye,v(0.184,0.096,0.058),cream)
		feature("Iris",eye*cf(0,0,0.031),v(0.091,0.111,0.05),ink)
		feature("Brow",cf(s*0.216,0.168,0.683)*turn(0,s*0.362,s*0.153),v(0.303,0.071,0.088),hair)
		table.insert(eyes,{white=head[#head-2].part,iris=head[#head-1].part})
	end
	feature("Nose",cf(0,-0.063,0.758)*turn(-0.244,0,0),v(0.152,0.298,0.173),glow)
	feature("Mouth",cf(0,-0.266,0.696)*turn(0,0,0.061),v(0.266,0.051,0.08),lip)

	-- Two rigid arm segments carry the glove. All toes, jesses and
	-- feathers share its translation. The bird balances independently.
	local shoulder=v(0.799,3.872,-0.105)
	local upper=piece("Sleeve",cf(),v(0.914,0.536,0.536),fir,cylinder,cloth)
	local elbow=piece("Elbow",cf(),v(0.544,0.542,0.551),pine,ball,cloth)
	local lower=piece("Bracer",cf(),v(0.867,0.437,0.437),cord,cylinder)
	local strap=piece("Strap",cf(),v(0.124,0.472,0.472),hide,cylinder)
	local cuff=piece("Gauntlet",cf(),v(0.314,0.53,0.53),peat,cylinder)
	local gauntlet: {Bit}={}
	join(gauntlet,"Glove",cf(),v(0.617,0.503,0.657),cord,ball)
	join(gauntlet,"Thumb",cf(-0.201,-0.024,0.166)*turn(0,-0.248,0),v(0.231,0.264,0.418),hide,ball)
	for i=-1,1 do
		join(gauntlet,"Grip",cf(i*0.133,-0.046,0.237)*turn(-0.272,0,0),v(0.164,0.354,0.203),hide,ball)
	end
	join(gauntlet,"Welt",cf(0,0.178,0.004),v(0.538,0.138,0.47),peat,ball)

	local bird: {Bit}={}
	local mask: {Bit}={}
	local function plume(name: string,at: CFrame,size: Vector3,tint: Color3)
		join(bird,name,at,size,tint,ball)
	end
	local function mark(name: string,at: CFrame,size: Vector3,tint: Color3)
		join(mask,name,at,size,tint,ball)
	end
	for _,s in {-1,1} do
		join(gauntlet,"Foot",cf(s*0.104,0.244,0.047),v(0.105,0.077,0.251),honey,ball)
		join(gauntlet,"Claw",cf(s*0.115,0.213,0.159)*turn(-0.749,0,0),v(0.058,0.113,0.066),ink,ball)
		join(gauntlet,"Tarsus",cf(s*0.104,0.365,0.004)*turn(0,0,math.pi/2),v(0.241,0.08,0.08),honey,cylinder)
		join(gauntlet,"Anklet",cf(s*0.104,0.334,0.004)*turn(0,0,math.pi/2),v(0.068,0.107,0.107),cord,cylinder)
	end
	join(gauntlet,"Jess",cf(0.205,0.293,0.004)*turn(0,0,-0.317),v(0.291,0.049,0.064),hide)
	join(gauntlet,"Leash",cf(0.358,-0.047,0.004)*turn(0,0,0.066),v(0.061,0.613,0.067),hide)
	join(gauntlet,"Bell",cf(0.378,-0.374,0.004),v(0.129,0.158,0.129),brass,ball,metal)
	plume("Back",cf(0,0.691,-0.082)*turn(0.479,0,0),v(0.554,0.722,0.511),ginger)
	plume("Breast",cf(0,0.706,0.049)*turn(0.366,0,0),v(0.492,0.641,0.428),cream)
	local tailStart,tailEnd=v(0,0.615,-0.126),v(0.104,0.123,-0.901)
	local tailPose=line(tailStart,tailEnd)
	plume("Tail",tailPose,v((tailEnd-tailStart).Magnitude,0.161,0.353),blue)
	plume("Band",tailPose*cf(0.315,0,0),v(0.156,0.142,0.304),plum)
	plume("TailTip",tailPose*cf(0.41,0,0),v(0.112,0.095,0.221),cream)
	for _,s in {-1,1} do
		plume("Spot",cf(s*0.113,0.697,0.233)*turn(0,0,-0.139*s),v(0.05,0.101,0.048),cinnamon)
		plume("Fleck",cf(s*0.061,0.593,0.208),v(0.04,0.084,0.048),cinnamon)
	end
	mark("Kestrel",cf(),v(0.494,0.483,0.468),blue)
	mark("Bib",cf(0,-0.088,0.116),v(0.451,0.321,0.329),cream)
	for _,s in {-1,1} do
		local side=cf(s*0.169,0.018,0.147)*turn(0,0.741*s,0)
		mark("Teardrop",side*cf(0,-0.10,0.029)*turn(0,0,0.111*s),v(0.083,0.214,0.069),plum)
		mark("Orbital",side,v(0.163,0.166,0.091),honey)
		mark("Pupil",side*cf(0,0,0.042),v(0.121,0.133,0.083),ink)
		mark("Catchlight",side*cf(-0.018,0.023,0.079),v(0.031,0.033,0.025),cream)
	end
	mark("Cere",cf(0,-0.043,0.27)*turn(0.249,0,0),v(0.153,0.127,0.187),honey)
	mark("Hook",cf(0,-0.101,0.342)*turn(-0.328,0,0),v(0.096,0.151,0.094),ink)
	local wings={}
	for _,s in {-1,1} do
		local pivot=v(s*0.192,0.827,-0.006)
		local flight={}
		for j=0,3 do
			local length=0.921-j*0.065
			local folded=v(s*(0.052+j*0.023),-0.56-j*0.071,-0.803+j*0.158).Unit
			local spread=v(s*(0.938-j*0.073),0.802-j*0.246,-0.413-j*0.134).Unit
			local p=piece("Primary",cf(),v(length,0.146,0.146),if j%2==0 then plum else cinnamon,ball)
			table.insert(flight,{p=p,folded=folded,spread=spread,length=length})
		end
		local wing=piece("Wing",cf(),v(0.674,0.234,0.363),ginger,ball)
		local bar=piece("Covert",cf(),v(0.489,0.143,0.145),cinnamon,ball)
		table.insert(wings,{anchor=pivot,s=s,flight=flight,wing=wing,bar=bar})
	end

	local closed=false
	local previousTime: number?=nil
	local previousLook: number?=nil
	local previousAlarm: number?=nil
	local function pose(seconds: number,attention: number,alarm: boolean,blend: number?)
		local t=seconds
		local look=math.clamp(attention,0,1)
		-- The caller may hold time fixed for reduced motion. Avoid
		-- replaying dozens of unaltered transforms on a parked pose.
		local alert=if blend then pulse(blend) elseif alarm then 1 else 0
		if previousTime==t and previousLook==look and previousAlarm==alert then return end
		previousTime,previousLook,previousAlarm=t,look,alert
		local breath=math.sin(t*1.68)
		local scan=math.sin(t*0.826+0.164)
		local yaw=-0.362*alert+(1-alert)*((1-look)*(0.303+0.372*scan)+0.032*math.sin(1.199*t))
		local tilt=-0.132*alert+(1-alert)*(0.111-0.162*look+0.027*breath)
		local face=cf(0,4.254,0.005)*turn(0,yaw,0)*turn(tilt,0,0.033*scan)*cf(0,0.522,0)
		place(head,feet*face)
		local blink=alert<0.5 and ((t+2.09)%5.73<0.127)
		if blink~=closed then
			closed=blink
			for _,pair in eyes do
				pair.white.Transparency=if blink then 1 else 0
				pair.iris.Size=v(0.091,if blink then 0.027 else 0.111,0.05)
			end
		end
		local phase=(t-0.721)%6.84
		local open=(1-alert)*(pulse(phase/0.513)-pulse((phase-0.695)/0.662))*(0.72+look*0.28)
		local raise=-0.699*alert+(1-alert)*(0.259*look+0.026*breath-0.076*open)
		local hand=v(1.335+0.067*open,3.506+raise,0.716-0.122*alert)
		local wrist=hand+v(0,-0.026,-0.178)
		local axis=wrist-shoulder
		local out=v(0.388,-1,-0.47)
		local normal=(out-axis.Unit*axis.Unit:Dot(out)).Unit
		local reach=(0.914^2-0.867^2+axis:Dot(axis))/(2*axis.Magnitude)
		local bend=shoulder+axis.Unit*reach+normal*math.sqrt(math.max(0,0.914^2-reach^2))
		local brace=feet*line(bend,wrist)
		upper.CFrame=feet*line(shoulder,bend)
		elbow.CFrame=feet*cf(bend)
		lower.CFrame=brace
		strap.CFrame=brace*cf(-0.201,0,0)
		cuff.CFrame=brace*cf(0.282,0,0)
		local perch=feet*cf(hand)
		place(gauntlet,perch)
		local body=perch*cf(0,0.437,0)*turn(0.073*breath+0.147*alert,0,-0.062*open)*cf(0,-0.437,0)
		place(bird,body)
		local swivel=0.958*alert+(1-alert)*(-0.596+0.524*look+0.546*math.tanh(5*math.sin(t*1.55))*(1-0.78*look))
		place(mask,body*cf(0,1.019,0.105)*turn(-0.081+0.074*scan,swivel,0.084*scan))
		for _,w in wings do
			-- Open the outside primaries into free air. The nearer
			-- wing stays tucked enough to clear the hood on a turn.
			local fan=if w.s<0 then open*0.28 else open
			local axisWing=Vector3.zero
			for i,f in w.flight do
				local dir=f.folded:Lerp(f.spread,fan).Unit
				if i==2 then axisWing=dir end
				f.p.CFrame=body*line(w.anchor,w.anchor+dir*f.length)
			end
			local rootWing=w.anchor+v(w.s*0.027,0,0)
			w.wing.CFrame=body*line(rootWing-axisWing*0.087,rootWing+axisWing*0.587)
			local edge=rootWing+v(w.s*0.087,0,0.022)
			w.bar.CFrame=body*line(edge,edge+axisWing*0.489)
		end
	end
	pose(0,0,false)
	return {pose=pose,torso=torso}
end
return Toma
