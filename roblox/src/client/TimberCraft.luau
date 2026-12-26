--!strict
-- The west timber yard. An owner-only carving, driven entirely by a
-- supplied clock and pose blends. No service, listener, prompt or order.
local Timber = {}
local cf, v, turn, rgb = CFrame.new, Vector3.new, CFrame.Angles, Color3.fromRGB
local ball, cylinder = Enum.PartType.Ball, Enum.PartType.Cylinder
local cloth, metal = Enum.Material.Fabric, Enum.Material.Metal
local wood=Enum.Material.Wood
local ink, peat, umber = rgb(28,26,32), rgb(61,38,29), rgb(92,56,35)
local hide, sienna, cream = rgb(142,80,42), rgb(172,98,52), rgb(238,208,138)
local heart, endgrain, honey = rgb(174,111,60), rgb(214,159,91), rgb(241,189,104)
local skin, sun, crease = rgb(140,75,49), rgb(172,96,61), rgb(99,47,39)
local black, silver, ash = rgb(43,35,36), rgb(161,158,144), rgb(91,82,79)
local gold, ochre, saffron = rgb(191,125,39), rgb(171,89,24), rgb(229,156,42)
local pine, fir, sage = rgb(36,65,48), rgb(46,89,65), rgb(77,120,86)
local grey, sand, flax = rgb(67,72,80), rgb(202,164,114), rgb(218,188,147)
local vertical=turn(0,0,math.pi/2)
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

function Timber.build(root: Model,feet: CFrame)
	local count=0
	local function piece(name: string,at: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?,material: Enum.Material?): Part
		count+=1
		assert(count<=140,"Timber exceeded the local character budget")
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

	-- A drawbored trestle on two sole plates. A long stretcher runs
	-- through the frames below the slab. The front edge overhangs the feet.
	local benchY,beamY=2.248,2.70
	local z=0.531
	local stockHalf=3.688
	piece("Bench",cf(0,2.094,0.618),v(7.91,0.308,1.492),hide,nil,wood)
	piece("ApronRail",cf(0,1.817,1.087),v(6.297,0.294,0.229),umber,nil,wood)
	piece("Stretcher",cf(0,0.854,0.442),v(6.365,0.285,0.283),hide,nil,wood)
	for _,s in {-1,1} do
		local x=2.766*s
		piece("Foot",cf(x,0.091,0.429),v(0.637,0.182,1.295),umber,nil,wood)
		piece("Trestle",cf(x,1.051,0.442),v(0.423,1.783,0.685),heart,nil,wood)
		piece("Ferrule",cf(x,0.361,0.442),v(0.47,0.222,0.726),peat,nil,wood)
		piece("Bolt",cf(x,0.36,0.808)*along,v(0.079,0.124,0.124),gold,cylinder,metal)
		piece("Cap",cf(x,1.750,0.567),v(0.579,0.389,1.356),umber,nil,wood)
		piece("Key",cf(x+s*0.325,0.86,0.442)*turn(0,0,-s*0.083),v(0.126,0.555,0.242),peat,nil,wood)
		piece("Brace",cf(x-s*0.593,1.353,0.491)*turn(0,0,-s*0.788),v(1.541,0.223,0.224),umber,nil,wood)
		piece("Peg",cf(x,1.728,1.246)*along,v(0.082,0.142,0.142),endgrain,cylinder,wood)
		piece("Stop",cf(s*(stockHalf+0.086),2.351,z),v(0.172,0.278,0.535),peat,nil,wood)
		piece("Dog",cf(x,2.277,1.146)*vertical,v(0.063,0.18,0.18),grey,cylinder,metal)
	end
	piece("Beam",cf(0,2.474,z),v(2*stockHalf,0.452,0.724),endgrain,nil,wood)
	piece("Sapwood",cf(0,2.616,z+0.361),v(7.348,0.094,0.018),honey,nil,wood)
	for _,x in {-2.138,2.883} do
		piece("Knot",cf(x,2.428,z+0.36)*turn(0,0,0.143),v(0.413,0.151,0.041),heart,ball)
		piece("Heart",cf(x+0.016,2.439,z+0.377),v(0.184,0.079,0.021),umber,ball)
	end
	-- A few curled shavings have caught behind the front dog.
	for _,x in {-2.158,1.964} do
		local roll=cf(x,benchY+0.018,1.139)*turn(0,-0.134*x,0)
		for i=0,4 do
			piece("Curl",roll*cf(0.076,0,0),v(0.171,0.036,0.099),cream)
			roll=roll*cf(0.152,0,0)*turn(0,0,1.103)
		end
	end

	-- Weight stays between the boots. The forward foot points along
	-- the beam, leaving a clear trough for the worker's apron.
	for _,s in {-1,1} do
		local boot=cf(s*0.569,0,-0.824+s*0.182)*turn(0,0.232+s*0.296,0)
		local ankle=boot*v(0,0.232,0)
		local knee=v(s*0.503+0.045,1.372,-0.694+s*0.138)
		local hip=v(s*0.367,2.455,-0.792)
		piece("Sole",boot*cf(0,0.057,0.115)*vertical,v(0.114,0.568,0.953),peat,cylinder)
		piece("Toe",boot*cf(0,0.223,0.128),v(0.597,0.416,0.978),umber,ball)
		rod("Leg",knee,hip,0.595,grey)
		piece("Knee",cf(knee),v(0.608,0.682,0.658),grey,ball)
		rod("Boot",ankle,knee,0.54,peat)
		rod("Wrap",ankle:Lerp(knee,0.164),ankle:Lerp(knee,0.282),0.561,hide)
		rod("Turnover",ankle:Lerp(knee,0.698),ankle:Lerp(knee,0.898),0.604,sienna)
		piece("Lappet",cf(0.371*s,2.033,-0.342)*turn(-0.097,0.135*s,0.078*s),v(0.663,1.244,0.15),fir)
		piece("Hem",cf(0.407*s,1.494,-0.284)*turn(-0.097,0.135*s,0.078*s),v(0.662,0.074,0.167),sage)
	end
	piece("Hips",cf(0,2.391,-0.807),v(1.631,0.953,1.049),pine,ball,cloth)
	piece("Belt",cf(0,2.584,-0.754),v(1.77,0.337,1.189),umber,ball)
	piece("Buckle",cf(-0.242,2.588,-0.174),v(0.359,0.234,0.118),gold,nil,metal)

	local coat: {Bit}={}
	local head: {Bit}={}
	local brows: {Bit}={}
	local eyes: {Bit}={}
	local tool: {Bit}={}
	local curl: {Bit}={}
	local function wear(name: string,at: CFrame,size: Vector3,tint: Color3,shape: Enum.PartType?)
		join(coat,name,at,size,tint,shape)
	end
	wear("Shirt",cf(0,0.923,0),v(1.783,1.979,1.109),sand,ball)
	wear("Bib",cf(0,0.823,0.451),v(1.122,1.482,0.186),fir)
	wear("Pocket",cf(0.16,0.699,0.551),v(0.571,0.448,0.089),pine)
	wear("PocketEdge",cf(0.16,0.874,0.568),v(0.595,0.109,0.098),sage)
	for _,s in {-1,1} do
		wear("Shoulder",cf(s*0.751,1.382,-0.008),v(0.687,0.651,0.631),sand,ball)
		wear("ApronTie",cf(s*0.462,1.392,0.345)*turn(0.301,0,s*0.172),v(0.125,0.974,0.145),umber)
		wear("Rivet",cf(s*0.424,1.44,0.542),v(0.103,0.103,0.076),gold,ball)
	end
	wear("Neck",cf(0,1.778,0.064),v(0.739,0.91,0.762),skin,ball)
	wear("Scarf",cf(-0.039,1.573,0.044)*turn(0,0,-0.093),v(1.449,0.554,1.26),ochre,ball)
	wear("Fold",cf(0.058,1.601,0.284)*turn(0,0,0.181),v(1.299,0.404,0.932),saffron,ball)
	wear("KnotScarf",cf(-0.468,1.504,0.543),v(0.385,0.344,0.484),gold,ball)
	wear("EndScarf",cf(-0.538,1.221,0.569)*turn(-0.124,0,-0.288),v(0.264,0.794,0.152),ochre,ball)
	wear("Fringe",cf(-0.583,0.935,0.61)*turn(-0.124,0,-0.288),v(0.232,0.091,0.135),saffron)
	local function face(name: string,at: CFrame,size: Vector3,tint: Color3)
		join(head,name,at,size,tint,ball)
	end
	face("Hair",cf(0,0.094,-0.081),v(1.279,1.389,1.183),black)
	face("Face",cf(0,0.033,0.096),v(1.218,1.343,1.18),skin)
	face("Jaw",cf(0,-0.349,0.182),v(1.085,0.791,1.014),skin)
	face("Beard",cf(0,-0.523,0.331),v(1.014,0.703,0.858),ash)
	face("Chin",cf(-0.078,-0.649,0.532),v(0.492,0.539,0.449),silver)
	for _,s in {-1,1} do
		face("Ear",cf(s*0.615,-0.031,0.038),v(0.212,0.379,0.244),sun)
		face("Temple",cf(0.535*s,0.074,0.223)*turn(0.275,0,0),v(0.189,0.659,0.435),ash)
		face("Eye",cf(s*0.248,0.071,0.628)*turn(0,s*0.41,0),v(0.211,0.12,0.079),cream)
		join(eyes,"Iris",cf(s*0.24,0.052,0.656),v(0.128,0.122,0.095),ink,ball)
		face("Crease",cf(s*0.317,-0.028,0.597)*turn(0,s*0.492,-s*0.118),v(0.168,0.031,0.037),crease)
		join(brows,"Brow",cf(s*0.25,0.209,0.609)*turn(0,s*0.381,s*0.145),v(0.354,0.099,0.113),silver,ball)
		face("Whiskers",cf(s*0.17,-0.281,0.683)*turn(0,s*0.214,-s*0.314),v(0.477,0.185,0.234),silver)
	end
	face("Nose",cf(0,-0.077,0.683)*turn(-0.168,0,0),v(0.222,0.322,0.226),sun)
	face("Mouth",cf(0,-0.39,0.745),v(0.32,0.065,0.058),crease)
	face("WoolCap",cf(-0.051,0.561,-0.064)*turn(0,0,0.113),v(1.431,0.762,1.387),pine)
	face("RolledEdge",cf(0,0.444,0.018)*turn(0,0,0.086),v(1.436,0.342,1.379),sage)

	-- Oak jack plane. The rear hand drives a swept tote. The leading
	-- hand cups the knob and bears down just ahead of the throat.
	local function plane(name: string,at: CFrame,size: Vector3,tint: Color3,shape: Enum.PartType?,mat: Enum.Material?)
		join(tool,name,at,size,tint,shape,mat)
	end
	plane("Runner",cf(0,0.039,0),v(1.664,0.078,0.483),peat,nil,wood)
	plane("Stock",cf(0,0.159,0),v(1.661,0.214,0.482),umber,nil,wood)
	plane("Cheek",cf(-0.003,0.171,0.24),v(1.496,0.117,0.049),sienna,nil,wood)
	plane("Tote",cf(-0.558,0.508,0)*turn(0,0,-0.178),v(0.194,0.671,0.219),hide,nil,wood)
	plane("Horn",cf(-0.545,0.813,0)*turn(0,0,-0.146),v(0.393,0.132,0.226),umber,ball)
	plane("Post",cf(0.553,0.393,0)*vertical,v(0.29,0.166,0.166),gold,cylinder)
	plane("Collar",cf(0.553,0.294,0)*vertical,v(0.078,0.275,0.275),peat,cylinder)
	plane("Knob",cf(0.553,0.528,0),v(0.323,0.306,0.333),hide,ball)
	plane("Wedge",cf(-0.123,0.365,0)*turn(0,0,0.581),v(0.168,0.538,0.386),peat)
	plane("Iron",cf(-0.208,0.394,0)*turn(0,0,0.581),v(0.072,0.568,0.406),grey,nil,metal)
	plane("ToePlate",cf(0.762,0.162,0.003),v(0.079,0.205,0.506),gold,nil,metal)
	plane("Throat",cf(0.105,0.27,0),v(0.205,0.051,0.338),ink)
	plane("Pin",cf(-0.103,0.173,0.247)*along,v(0.077,0.088,0.088),gold,cylinder,metal)
	local mouth=cf(0.098,0.272,0.095)
	local rolling=cf()
	for _=1,6 do
		join(curl,"Shaving",rolling*cf(0,0.07,0),v(0.138,0.164,0.038),cream)
		rolling=rolling*cf(0,0.14,0)*turn(0.879,0,0)
	end
	local arms={}
	for _,s in {-1,1} do
		local grip=cf(if s<0 then -0.558 else 0.553,if s<0 then 0.561 else 0.601,0)
		plane("Palm",grip*cf(s*0.048,0.035,-0.147),v(0.439,0.426,0.348),skin,ball)
		plane("Thumb",grip*cf(-s*0.124,0.101,0.045)*turn(-0.426,0,s*0.242),v(0.17,0.237,0.331),sun,ball)
		for i=-1,1 do
			plane("Finger",grip*cf(s*0.139,i*0.104,0.069)*turn(0,s*0.479,0),v(0.37,0.153,0.262),if i==1 then sun else skin,ball)
		end
		local a,b=0.934,0.923
		local function bone(name: string,len: number,d: number,tint: Color3)
			return piece(name,cf(),v(len,d,d),tint,cylinder)
		end
		table.insert(arms,{
			a=a,b=b,side=s,root=v(s*0.819,1.414,-0.007),wrist=grip*v(0.059*s,0.007,-0.195),
			sleeve=bone("Sleeve",a,0.589,sand),
			roll=bone("Roll",0.262,0.641,flax),
			joint=piece("Elbow",cf(),v(0.491,0.507,0.484),skin,ball),
			forearm=bone("Forearm",b,0.391,skin),
			wrap=bone("Wristband",0.203,0.42,umber),
		})
	end
	local lastTime: number?=nil
	local lastEffort: number?=nil
	local lastAlarm: number?=nil
	local lastFocus = 0
	local function pose(clockSeconds: number,effort: number,alarm: number,notice: number?)
		local hush=math.clamp(alarm,0,1)
		local work=math.clamp(effort,0,1)*(1-hush)
		local focus=math.clamp(notice or 0,0,1)*(1-hush)
		local t=if hush==1 then 0 else clockSeconds
		if t==lastTime and work==lastEffort and hush==lastAlarm and focus==lastFocus then return end
		local movingTool=work>0 or lastEffort~=0
		lastTime,lastEffort,lastAlarm=t,work,hush
		lastFocus=focus
		local phase=t%2.68
		local drive=pulse((phase-0.1)/1.106)
		local reset=pulse((phase-1.481)/0.847)
		local reach=work*(drive-reset)
		local lifted=work*(pulse((phase-1.211)/0.26)-pulse((phase-2.336)/0.257))
		-- Complete the lift before withdrawing, then set down before
		-- cutting again. The sole's heel stays above the stock on return.
		local pitch=0.067*lifted
		local base=cf(-0.941+1.964*reach,beamY+0.142*lifted+0.832*math.sin(pitch),z)*turn(0,0,pitch)
		if movingTool then
			-- The carpenter can breathe without moving the resting plane.
			place(tool,feet*base)
			local spring=work*math.sin(math.pi*drive)*(1-reset)
			place(curl,feet*base*mouth*turn(-0.483*spring,0,0))
		end

		local loading=work*(pulse((phase-0.071)/0.39)-pulse((phase-1.138)/0.376))
		local shift=reach-0.521
		local breath=math.sin(t*1.79)*(1-hush)
		local hips=cf(0,2.423,-0.807)
		local chest=hips*turn(0.172+0.132*loading+0.052*hush+0.015*breath,0.145,-0.386*shift)
		place(coat,feet*chest)
		local neck=chest*cf(0,1.805,0.069)
			*turn(0.112+0.266*hush+0.025*breath,0.463*shift-0.129,0.193*shift)
		-- Catch the flash with the eyes first, then turn over the shoulder.
		-- Pivot at the neck so neither hand leaves the tool during a cut.
		if focus>0 then
			local glance=cf(neck.Position)*turn(0,1.515,0)*turn(.325,0,-.05)
			neck=neck:Lerp(glance,pulse((focus-.14)/.86))
			-- Draw the chin back over the scarf before the brim sweeps
			-- past the blade, even at the far end of a full stroke.
			neck-=v(math.max(0,neck.X-.04)*pulse(focus*2),0,0)
		end
		local gaze=feet*(neck*cf(0,0.633,0.035))
		local alert=pulse(focus*3.5)
		place(head,gaze)
		place(eyes,gaze*cf(.027*alert,.009*alert,0))
		place(brows,gaze*cf(0,.056*alert,0))
		for _,arm in arms do
			local joint=chest*arm.root
			local wrist=base*arm.wrist
			local delta=wrist-joint
			local out=v(arm.side,-0.587,-0.049)
			local normal=(out-delta.Unit*delta.Unit:Dot(out)).Unit
			local length=(arm.a^2-arm.b^2+delta:Dot(delta))/(2*delta.Magnitude)
			local elbow=joint+delta.Unit*length+normal*math.sqrt(math.max(0,arm.a^2-length^2))
			local u,l=feet*line(joint,elbow),feet*line(elbow,wrist)
			arm.sleeve.CFrame=u
			arm.roll.CFrame=u*cf(0.288,0,0)
			arm.joint.CFrame=feet*cf(elbow)
			arm.forearm.CFrame=l
			arm.wrap.CFrame=l*cf(0.272,0,0)
		end
	end
	pose(0,0,0)
	return {pose=pose}
end
-- A free-standing tool rack stays within the same footprint as the
-- trestle, including at an empty plot. Four pale faces on the left
-- show fifths of paid work. The final change belongs to the building.
function Timber.rack(root: Model,feet: CFrame)
	local function fix(name: string,at: CFrame,size: Vector3,tint: Color3,mat: Enum.Material?,shape: Enum.PartType?): Part
		local p=Instance.new("Part")
		p.Name,p.CFrame,p.Size,p.Color=name,feet*at,size,tint
		p.Material,p.Shape=mat or wood,shape or Enum.PartType.Block
		p.Anchored,p.CanCollide,p.CanTouch,p.CanQuery,p.CastShadow=true,false,false,false,false
		p.Parent=root
		return p
	end
	for _,s in {-1,1} do
		local x=s*3.72
		fix("PostShoe",cf(x,.101,-.84),v(.55,.202,1.37),peat)
		fix("Upright",cf(x,3.245,-1.31),v(.373,6.35,.39),umber)
		fix("PostBand",cf(x,.48,-1.31),v(.43,.36,.442),grey,metal)
		fix("Spur",cf(x-s*.57,5.605,-1.286)*turn(0,0,-s*.785),v(1.66,.24,.258),hide)
		fix("DrawPin",cf(x,6.253,-.891)*along,v(.10,.139,.139),gold,metal,cylinder)
	end
	fix("Tie",cf(0,6.253,-1.094),v(8.49,.39,.328),umber)
	fix("Lip",cf(0,6.434,-1.099),v(8.72,.100,.48),sienna)
	local faces: {Part}={}
	for i=1,4 do
		local x=-3.200+(i-1)*.433
		local height=4.06+i*.288
		fix("Birch",cf(x,height/2,-1.21),v(.408,height,.387),peat)
		faces[i]=fix("Stave"..i,cf(x,height/2,-1.01),v(.378,height-.03,.034),hide)
	end
	fix("Binder",cf(-2.55,2.94,-.968),v(1.776,.128,.066),flax,cloth)
	fix("Crossbar",cf(2.59,4.595,-1.421),v(2.25,.315,.22),hide)
	-- Folded oxblood apron beside a frame saw with a burnished blade.
	fix("Leather",cf(3.01,3.565,-1.243)*turn(0,0,.039),v(.89,2.374,.168),rgb(122,42,37),cloth)
	fix("Turnback",cf(3.15,4.292,-1.121)*turn(0,0,.106),v(.656,1.05,.097),rgb(168,58,40),cloth)
	fix("SawHook",cf(2.29,4.601,-1.335)*along,v(.37,.108,.108),grey,metal,cylinder)
	local saw=cf(2.034,4.005,-1.241)*turn(0,0,-.156)
	for _,s in {-1,1} do
		fix("SawArm",saw*cf(0,s*.728,0),v(.977,.131,.105),honey)
		fix("Peg",saw*cf(0,s*.728,.075)*along,v(.072,.087,.087),grey,metal,cylinder)
	end
	fix("SawBlade",saw*cf(-.355,0,0),v(.183,1.436,.084),silver,metal)
	fix("Stile",saw,v(.114,1.435,.091),hide)
	fix("Twine",saw*cf(.401,0,0),v(.045,1.45,.046),flax,cloth)
	local previous=0
	return function(progress: number)
		local nextStep=math.clamp(math.floor(progress*5),0,4)
		if nextStep==previous then return end
		for i,p in faces do p.Color=if i<=nextStep then endgrain else hide end
		previous=nextStep
	end
end
return Timber
