--!strict
-- A private steward with a goose quill. The caller owns visibility,
-- the advice window and the clock. Nothing on these pages is player data.
local Desk={}
local cf, v, turn, rgb = CFrame.new, Vector3.new, CFrame.Angles, Color3.fromRGB
local ink, slate, black=rgb(27,30,38),rgb(68,77,91),rgb(41,30,32)
local ball, cylinder = Enum.PartType.Ball, Enum.PartType.Cylinder
local cloth, metal = Enum.Material.Fabric, Enum.Material.Metal
local wood=Enum.Material.Wood
local oak,heart,walnut,wear=rgb(130,73,40),rgb(162,96,50),rgb(70,40,30),rgb(193,132,72)
local bronze,brass,amber=rgb(142,88,39),rgb(210,150,64),rgb(247,192,73)
local teal,sea,patina=rgb(23,61,66),rgb(36,92,94),rgb(82,141,136)
local wine,berry,scarlet=rgb(89,30,46),rgb(145,40,58),rgb(191,57,62)
local vellum,ivory,flax=rgb(236,196,133),rgb(250,234,193),rgb(188,145,89)
local weather,cheek,skin=rgb(153,79,57),rgb(197,109,73),rgb(210,142,99)
local grey,pearl,silver=rgb(108,98,90),rgb(235,218,183),rgb(185,173,149)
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

function Desk.create(parent: Instance,feet: CFrame)
	local root=Instance.new("Model")
	root.Name="RowanDesk"
	feet=feet*turn(0,math.pi,0)
	-- The figure is carved with +Z out of the face. The complete
	-- desk is turned once to face the visitor at local -Z.
	local count=0
	local function piece(name: string,at: CFrame,size: Vector3,color: Color3,shape: Enum.PartType?,material: Enum.Material?): Part
		count+=1
		assert(count<=158,"Rowan exceeded the local character budget")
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

	local top=2.768
	-- The unchanging front board carries the caller's anchor. The
	-- brass device is a sun in a worked field of dyed wool.
	piece("Oak",cf(0,top-0.133,1.507),v(3.793,0.266,1.892),oak,nil,wood)
	piece("Edge",cf(0,top-0.074,2.456),v(3.766,0.075,0.044),wear,nil,wood)
	local anchor=piece("DeskFront",cf(0,2.233,2.221),v(3.483,0.619,0.25),walnut,nil,wood)
	piece("Stretcher",cf(0,0.584,0.816),v(3.267,0.206,0.266),walnut,nil,wood)
	for _,s in {-1,1} do
		local x=1.576*s
		piece("Sill",cf(x,0.106,1.494),v(0.423,0.212,1.768),walnut,nil,wood)
		for _,z in {0.827,2.166} do
			piece("DeskLeg",cf(x,1.325,z),v(0.311,2.373,0.305),oak,nil,wood)
			piece("Shoe",cf(x,0.355,z),v(0.355,0.298,0.363),heart,nil,wood)
		end
		piece("Wear",cf(s*1.282,top+0.004,2.281)*turn(0,0.021*s,0),v(0.632,0.015,0.068),heart,ball)
		piece("Drawer",cf(s*1.069,2.218,2.363),v(0.986,0.462,0.102),heart,nil,wood)
		piece("DrawerPull",cf(s*1.069,2.231,2.434)*along,v(0.116,0.157,0.157),brass,cylinder,metal)
		piece("Binding",cf(x,2.637,2.46),v(0.183,0.277,0.066),bronze,nil,metal)
		piece("Stud",cf(x,2.637,2.491),v(0.083,0.083,0.061),amber,ball,metal)
	end
	piece("Hanging",cf(0,1.912,2.395),v(1.034,1.194,0.097),teal,nil,cloth)
	piece("Point",cf(0,1.329,2.394)*turn(0,0,math.pi/4),v(0.726,0.726,0.094),teal,nil,cloth)
	for _,s in {-1,1} do
		piece("Selvage",cf(s*0.456,1.928,2.447),v(0.042,1.102,0.021),patina)
	end
	piece("Braid",cf(0,2.397,2.456),v(1.034,0.092,0.04),patina)
	for k=0,3 do
		piece("Ray",cf(0,1.815,2.468)*turn(0,0,k*math.pi/4),v(0.066,0.798,0.058),brass,nil,metal)
	end
	piece("Sun",cf(0,1.815,2.51)*along,v(0.118,0.469,0.469),amber,cylinder,metal)
	piece("Stud",cf(0,1.815,2.583),v(0.173,0.173,0.083),bronze,ball,metal)
	local well=cf(-1.453,top,2.022)
	piece("Inkwell",well*cf(0,0.171,0),v(0.407,0.342,0.383),ink)
	piece("Rim",well*cf(0,0.337,0)*vertical,v(0.101,0.398,0.398),bronze,cylinder,metal)
	piece("Ink",well*cf(0,0.383,0)*vertical,v(0.02,0.309,0.309),black,cylinder)
	local roll=cf(1.646,top+0.149,1.768)*turn(0,1.484,0)
	piece("Scroll",roll,v(1.177,0.298,0.298),vellum,cylinder)
	piece("Ribbon",roll,v(0.184,0.319,0.319),berry,cylinder,cloth)
	piece("Seal",roll*cf(0,0.166,0)*vertical,v(0.054,0.173,0.173),brass,cylinder)

	-- Soft boots, an old house coat, and the double hood of office.
	for _,s in {-1,1} do
		local ankle=v(s*0.386,0.196,-0.071+s*0.076)
		local boot=cf(ankle)*turn(0,0.231*s,0)
		piece("Sole",boot*cf(0,-0.144,0.116)*vertical,v(0.104,0.506,0.857),black,cylinder)
		piece("Boot",boot*cf(0,0.011,0.119),v(0.532,0.388,0.918),walnut,ball)
		rod("Hose",ankle,v(s*0.302,2.396,-0.016),0.518,slate)
	end
	piece("Robe",cf(0,1.958,-0.049),v(1.625,2.617,1.053),wine,ball,cloth)
	for _,s in {-1,1} do
		piece("Skirt",cf(s*0.343,1.922,0.222)*turn(-0.069,0,0.091*s),v(0.772,2.49,0.551),berry,ball,cloth)
	end
	piece("Belt",cf(0,2.555,0),v(1.776,0.338,1.173),walnut,ball)
	local coat: {Bit}={}
	local face: {Bit}={}
	local book: {Bit}={}
	local quill: {Bit}={}
	local guiding: {Bit}={}
	local function dress(name: string,at: CFrame,size: Vector3,color: Color3)
		join(coat,name,at,size,color,ball,cloth)
	end
	dress("Doublet",cf(0,0.894,0),v(1.721,1.902,1.16),berry)
	dress("Collar",cf(0,1.544,0),v(2.096,0.711,1.107),teal)
	dress("Cape",cf(-0.267,1.466,0.321)*turn(0,0,-0.316),v(1.788,0.576,0.763),sea)
	dress("CapeFold",cf(-0.31,1.397,0.552)*turn(0,0,-0.403),v(1.39,0.228,0.386),patina)
	dress("Neck",cf(0,1.798,0.027),v(0.694,0.896,0.755),skin)
	for _,s in {-1,1} do
		dress("Shoulder",cf(s*0.781,1.39,0),v(0.682,0.701,0.825),wine)
		dress("Chain",cf(s*0.312,1.133,0.55)*turn(0,0,0.736*s),v(0.087,0.891,0.081),brass)
	end
	join(coat,"CloakPin",cf(-0.495,1.448,0.713)*along,v(0.105,0.277,0.277),brass,cylinder,metal)
	join(coat,"CloakGem",cf(-0.495,1.448,0.788),v(0.144,0.144,0.115),scarlet,ball)
	join(coat,"Pendant",cf(0,0.817,0.619)*along,v(0.102,0.319,0.319),amber,cylinder,metal)
	join(coat,"Garnet",cf(0,0.817,0.68)*turn(0,0,math.pi/4),v(0.116,0.116,0.053),wine)
	local function cut(name: string,at: CFrame,size: Vector3,color: Color3)
		join(face,name,at,size,color,ball)
	end
	cut("Hair",cf(0,0.069,-0.068),v(1.393,1.437,1.19),grey)
	cut("Face",cf(0,0.016,0.116),v(1.241,1.452,1.182),skin)
	cut("Jaw",cf(0,-0.371,0.233),v(1.042,0.82,0.886),skin)
	cut("Beard",cf(0,-0.508,0.343),v(1.021,0.781,0.825),silver)
	cut("Tuft",cf(0.079,-0.667,0.552)*turn(-0.131,0,0.175),v(0.531,0.692,0.353),pearl)
	cut("Mouth",cf(0,-0.399,0.747),v(0.338,0.091,0.072),weather)
	cut("Nose",cf(0,-0.085,0.709)*turn(-0.285,0,0),v(0.203,0.413,0.251),cheek)
	cut("Velvet",cf(-0.064,0.632,-0.063)*turn(0.119,0,0.121),v(1.594,0.719,1.421),berry)
	cut("CapBand",cf(0,0.517,0.068)*turn(0,0,0.082),v(1.433,0.332,1.351),wine)
	cut("CapPin",cf(0.448,0.583,0.618),v(0.202,0.216,0.142),brass)
	local brows={}
	for _,s in {-1,1} do
		cut("Ear",cf(s*0.607,-0.054,0.094),v(0.257,0.443,0.289),cheek)
		cut("SideLock",cf(s*0.531,0.117,0.288)*turn(0.179,0,-s*0.101),v(0.234,0.86,0.474),silver)
		cut("Wisp",cf(s*0.543,-0.278,0.084)*turn(-0.232,0,0.294*s),v(0.296,0.852,0.552),grey)
		cut("Eye",cf(s*0.236,0.078,0.652)*turn(0,0.363*s,0),v(0.22,0.119,0.083),ivory)
		cut("Iris",cf(s*0.226,0.061,0.682),v(0.119,0.14,0.084),ink)
		cut("Crease",cf(s*0.331,-0.017,0.604)*turn(0,0.467*s,-0.152*s),v(0.184,0.037,0.056),weather)
		cut("Moustache",cf(s*0.178,-0.257,0.712)*turn(0,0.178*s,-s*0.312),v(0.486,0.182,0.231),pearl)
		table.insert(brows,piece("Brow",cf(),v(0.387,0.117,0.132),pearl,ball))
	end

	-- The two oak boards and folded pages turn as one bound object.
	-- The marks are ruled columns, never live figures or names.
	local halfX,halfZ=0.895,0.573
	local center=1.605
	local pageY=0.169
	for _,s in {-1,1} do
		join(book,"Board",cf(s*halfX/2,0.034,0),v(halfX,0.068,2*halfZ),wine)
		join(book,"Leaf",cf(s*0.442,0.114,0),v(0.796,0.11,1.051),vellum)
		for _,edge in {-1,1} do
			join(book,"Folio",cf(s*0.442,0.118,edge*0.525),v(0.787,0.024,0.016),flax)
		end
		join(book,"Margin",cf(s*0.697,pageY+0.006,0),v(0.024,0.012,0.857),berry)
		join(book,"Heading",cf(s*0.385,pageY+0.006,0.363),v(0.417,0.012,0.066),teal)
		for i,d in {0.407,0.478,0.362} do
			join(book,"Entries",cf(s*(0.141+d/2),pageY+0.005,0.341-i*0.145),v(d,0.01,0.026),walnut)
		end
		join(book,"Clasp",cf(s*0.854,0.073,0.384),v(0.068,0.099,0.187),brass)
	end
	-- A single flourish across the last entry. The quill follows
	-- these same local coordinates, then lifts for the next line.
	local function point(i: number)
		return v(-0.574+i*0.051,pageY+0.005,-0.257+(if i%2==0 then 0.019 else -0.019))
	end
	for i=0,7 do
		local a,b=point(i),point(i+1)
		join(book,"Flourish",line(a,b),v((b-a).Magnitude+0.01,0.01,0.022),slate)
	end
	join(book,"Spine",cf(0,0.086,0),v(0.108,0.155,1.14),bronze)
	join(book,"Bookmark",cf(0.051,pageY+0.005,-0.086),v(0.071,0.012,0.909),scarlet)
	join(book,"Stamp",cf(0.461,pageY+0.013,-0.336)*vertical,v(0.026,0.166,0.166),berry,cylinder)
	join(book,"Wax",cf(0.461,pageY+0.034,-0.336)*turn(0,math.pi/4,0),v(0.069,0.018,0.069),amber)

	-- The lowest point of the nib is the origin of this group. A fan
	-- of split white barbs follows a single tapering shaft.
	join(quill,"Nib",cf(0,0.077,0)*vertical,v(0.154,0.044,0.044),ink,cylinder)
	join(quill,"Quill",cf(0,0.989,0)*vertical,v(1.734,0.063,0.063),flax,cylinder)
	join(quill,"Ferrule",cf(0,0.212,0)*vertical,v(0.139,0.086,0.086),brass,cylinder,metal)
	join(quill,"Rachis",cf(-0.039,1.334,0.068)*turn(0,0,0.072),v(0.028,1.201,0.03),flax)
	join(quill,"Vane",cf(-0.054,1.399,0)*turn(0,0,0.072),v(0.267,1.37,0.11),pearl,ball)
	for _,s in {-1,1} do
		for i=1,4 do
			local w=if i==4 then 0.17 else 0.249
			join(quill,"Barb",cf(0.084*s-0.01*i,0.763+0.234*i,0.019)
				*turn(0,0,-s*(0.47-i*0.047)),v(w,0.614,0.12),if s>0 then ivory else silver,ball)
		end
	end
	join(quill,"Palm",cf(-0.071,0.523,-0.112),v(0.43,0.41,0.34),skin,ball)
	join(quill,"Thumb",cf(0.091,0.449,0.004)*turn(-0.218,0,0.227),v(0.173,0.322,0.251),cheek,ball)
	for k=-1,1 do
		join(quill,"Finger",cf(-0.088,0.471+k*0.107,0.075)*turn(0,-0.379,0),v(0.351,0.152,0.24),skin,ball)
	end
	-- Fingers ride the outside of the binding, with the thumb on top.
	join(guiding,"GuidePalm",cf(0.174,0.222,-0.111),v(0.361,0.39,0.446),skin,ball)
	join(guiding,"GuideThumb",cf(-0.012,0.235,-0.083)*turn(0,0,-0.276),v(0.279,0.142,0.164),cheek,ball)
	for k=-1,1 do
		join(guiding,"GuideFinger",cf(0.058,0.131,0.085+k*0.09),v(0.174,0.216,0.172),skin,ball)
	end
	local arms={}
	for _,s in {-1,1} do
		local function link(name: string,length: number,width: number,tint: Color3)
			return piece(name,cf(),v(length,width,width),tint,cylinder)
		end
		table.insert(arms,{
			side=s,shoulder=v(s*0.816,1.401,0),
			upper=link("Upper",0.956,0.516,berry),
			elbow=piece("Elbow",cf(),v(0.522,0.566,0.56),wine,ball),
			lower=link("Sleeve",0.951,0.469,berry),
			cuff=link("Cuff",0.313,0.542,teal),
			braid=link("RibbonCuff",0.062,0.561,brass),
		})
	end
	local function reach(arm,wrist: Vector3,chest: CFrame)
		local start=chest*arm.shoulder
		local delta=wrist-start
		local raise=if arm.side>0 then 1 else pulse((wrist.Y-3.29)/0.62)
		local out=v(arm.side,-0.22-0.43*raise,0.076-0.59*raise)
		local normal=(out-delta.Unit*delta.Unit:Dot(out)).Unit
		local r=(0.956^2-0.951^2+delta:Dot(delta))/(2*delta.Magnitude)
		local joint=start+delta.Unit*r+normal*math.sqrt(math.max(0,0.956^2-r^2))
		local lower=feet*line(joint,wrist)
		arm.upper.CFrame=feet*line(start,joint)
		arm.elbow.CFrame=feet*cf(joint)
		arm.lower.CFrame=lower
		arm.cuff.CFrame=lower*cf(0.267,0,0)
		arm.braid.CFrame=lower*cf(0.383,0,0)
	end

	local rig={model=root,anchor=anchor}
	local closed=false
	local lastT: number?=nil
	local lastBlend: number?=nil
	function rig:pose(elapsedSeconds: number,offer: number,still: boolean)
		if closed then return end
		local u=math.clamp(offer,0,1)
		local t=if still then 0 else elapsedSeconds
		if lastT==t and lastBlend==u then return end
		lastT,lastBlend=t,u
		local lift=pulse(u/0.284)
		local show=pulse((u-0.279)/0.438)
		local raise=pulse((u-0.717)/0.283)
		local turnPage=turn(0,-math.pi*show,0)
		local tilt=0.861*raise
		local stand=cf(0,top+math.sin(tilt)*halfZ,center+0.093*raise)*turn(tilt,0,0)
		local ledger=stand*turnPage
		place(book,feet*ledger)

		-- Slide the guiding fingers around the actual rectangular edge
		-- of the cover, without letting the wrist drift off a corner.
		local angle=-0.178*math.sin(math.pi*show)
		local ray=v(math.cos(angle),0,math.sin(angle))
		local q=turnPage:VectorToObjectSpace(ray)
		local radius=1/math.max(math.abs(q.X)/halfX,math.abs(q.Z)/halfZ)
		local edge=stand*cf(ray*radius)*turn(0,-angle,0)
		place(guiding,feet*edge)

		local scrawl=t%2.16
		local stroke=pulse(scrawl/1.511)
		local reset=pulse((scrawl-1.582)/0.519)
		local off=pulse((scrawl-1.519)/0.061)-pulse((scrawl-2.104)/0.055)
		local entry=math.clamp((stroke-reset)*8,0,8)
		local j=math.floor(entry)
		local trace=point(j):Lerp(point(j+1),entry-j)
		local contact=trace+v(0,top+0.015+0.123*off,center)
		local nib=contact:Lerp(v(-1.03,3.514,1.114),lift)
		local pen=cf(nib)*turn(-0.28+0.109*lift,0,0.512-0.298*lift)
		place(quill,feet*pen)

		local breath=0.019*math.sin(1.447*t)
		local chest=cf(0,2.451,-0.105*lift)*turn(0.223-0.075*lift+breath,-0.175+0.261*lift,0.053*(1-lift))
		place(coat,feet*chest)
		local glance=pulse((u-0.048)/0.417)
		local nod=pulse((u-0.623)/0.183)-pulse((u-0.814)/0.185)
		local gaze=chest*cf(0,1.808,0.074)*turn(0.284-0.556*glance+0.146*nod,
			-0.127+0.059*glance+0.064*(1-lift)*stroke,0.023-0.076*glance)*cf(0,0.601,0.019)
		place(face,feet*gaze)
		for i,brow in brows do
			local s=if i==1 then -1 else 1
			brow.CFrame=feet*gaze*cf(s*0.25,0.213+glance*(0.064+0.029*s),0.622-0.033*glance)
				*turn(0,0.396*s,s*(0.189-0.329*glance))
		end
		reach(arms[1],pen*v(-0.082,0.544,-0.19),chest)
		reach(arms[2],edge*v(0.198,0.316,-0.193),chest)
	end
	function rig:destroy()
		if closed then return end
		closed=true
		root:Destroy()
	end
	rig:pose(0,0,false)
	root.Parent=parent
	return rig
end
return Desk
