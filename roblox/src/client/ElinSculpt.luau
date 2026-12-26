--!strict
-- Captain of the west gate. Six optional, rigid carvings in the original
-- Face, Pauldrons, ShieldRim, Sleeve, Vambrace and Glove frames. All distances are in studs.
local Elin = {}
type Shape = {vertices: {Vector3}, faces: {{number}}, colors: {number}, palette: {Color3}}
type Ring = {number}
local cf,spin,v,rgb = CFrame.new,CFrame.Angles,Vector3.new,Color3.fromRGB
local pi = math.pi
local skin,sun,rouge,shade,lip,ochre = 1,2,3,4,5,6
local ink,bark,sienna,copper,ivory,pine,light = 7,8,9,10,11,12,13
local iron,blue,steel,glaze,carbon,brass,gold,bronze = 14,15,16,17,18,19,20,21
local teal,dye,sea,hide,tan,welt,thread,clay = 22,23,24,25,26,27,28,29
local function create(): Shape
	return {vertices={},faces={},colors={},palette={
		rgb(175,109,76),rgb(197,130,87),rgb(180,94,67),rgb(123,70,51),rgb(129,54,48),rgb(227,154,103),
		rgb(33,25,27),rgb(63,35,30),rgb(97,46,30),rgb(146,70,35),rgb(226,207,168),rgb(37,84,75),rgb(250,234,196),
		rgb(54,64,82),rgb(80,97,112),rgb(124,143,153),rgb(171,184,184),rgb(37,41,55),rgb(186,123,49),rgb(238,179,83),rgb(121,72,32),
		rgb(36,99,97),rgb(25,69,73),rgb(65,144,131),rgb(67,40,34),rgb(115,64,40),rgb(155,95,56),rgb(198,155,99),rgb(143,53,36),
	}}
end

-- A section is height, radii, lateral/forward offsets, dye and slope.
-- Smooth normals are shared around each ring. Split out the narrow
-- metal edging and turned cuffs so they catch a different light.
local function form(d: Shape,base: CFrame,n: number,color: number,section: {Ring})
	local function tri(a: number,b: number,c: number,tone: number)
		table.insert(d.faces,{a,b,c})
		table.insert(d.colors,tone)
	end
	local prev = 0
	for k,row in section do
		local u,h,w = row[4] or 0,row[1],row[5] or 0
		local tone = row[6] or color
		local first = #d.vertices+1
		for i=0,n-1 do
			local a = 2*pi*i/n
			local z = math.sin(a)
			local p = v(u+row[2]*math.cos(a),h+(row[7] or 0)*z,w+row[3]*z)
			table.insert(d.vertices,base:PointToWorldSpace(p))
		end
		if k==1 or k==#section then table.insert(d.vertices,base:PointToWorldSpace(v(u,h,w))) end
		for i=0,n-1 do
			local j=(i+1)%n
			if k==1 then
				tri(#d.vertices,first+i,first+j,tone)
			else
				tri(prev+i,first+i,first+j,tone)
				tri(prev+i,first+j,prev+j,tone)
				if k==#section then tri(#d.vertices,first+j,first+i,tone) end
			end
		end
		prev=first
	end
end

local function bead(d: Shape,pose: CFrame,x: number,y: number,z: number,tone: number,count: number?)
	form(d,pose,count or 7,tone,{
		{-y,x*.26,z*.26},{-.48*y,x*.89,z*.89},{.36*y,x*.94,z*.94},{y,x*.25,z*.25},
	})
end

local function captain(d: Shape)
	-- The jaw turns slightly towards the shield. The cheeks widen under
	-- the eye sockets and the mouth is set higher at one corner.
	form(d,cf(),18,skin,{
		{-.622,.209,.184,0,-.04,shade},{-.494,.241,.252,0,.016},
		{-.455,.164,.277,-.018,.107},{-.397,.253,.327,-.016,.084},
		{-.325,.351,.371,-.008,.069},{-.184,.424,.402,0,.047},
		{-.093,.467,.416,0,.035},{-.048,.473,.424,0,.03,sun},{.047,.481,.399,0,.011},
		{.127,.473,.388,0,.01},{.196,.451,.421,0,.012,sun},
		{.315,.451,.409},{.433,.346,.31},
	})
	for _,s in {-1,1} do
		-- Copper curls frame the ears under the lining.
		bead(d,cf(.472*s,-.046,0),.098,.153,.081,shade)
		form(d,cf(),9,bark,{
			{-.413,.044,.062,.363*s,-.205},{-.218,.171,.241,.399*s,-.133},
			{.008,.154,.271,.454*s,-.078,sienna},{.259,.149,.282,.437*s,-.053},
			{.407,.164,.295,.349*s,-.03},
		})
		local gaze=cf(.184*s,.057,.36)*spin(0,.34*s,.06*s)
		bead(d,gaze*cf(0,-.001,.02),.139,.077,.052,shade,10)
		bead(d,gaze*cf(.004*s,.012,.044),.121,.064,.044,ink,10)
		bead(d,gaze*cf(0,-.003,.052),.105,.047,.048,ivory,10)
		bead(d,gaze*cf(-.014*s,-.004,.091),.053,.051,.021,pine,10)
		bead(d,gaze*cf(-.014*s,.003,.106),.031,.034,.013,ink)
		bead(d,gaze*cf(-.014*s+.014,.015,.117),.012,.011,.007,light,6)
		-- Thin dark arch and a break over the right temple.
		local arch=gaze*cf(-.009*s,.106+.007*s,.039)*spin(0,0,s*.104)
		bead(d,arch,.145,.034,.058,bark,9)
		bead(d,arch*cf(.117*s,-.011,-.001)*spin(0,0,-.48*s),.069,.018,.043,bark)
		if s>0 then bead(d,arch*cf(.085,.002,.039)*spin(0,0,-.24),.01,.041,.009,ochre,6) end
	end
	form(d,cf(),10,sun,{
		{-.172,.045,.059,0,.447,shade},{-.139,.089,.102,0,.488,rouge},
		{-.078,.067,.097,0,.478},{.047,.041,.082,0,.419,skin},{.157,.071,.057,0,.384},
	})
	for _,s in {-1,1} do
		bead(d,cf(.071*s,-.145,.464),.048,.037,.055,skin)
		bead(d,cf(.067*s,-.166,.507),.021,.011,.01,shade,6)
		bead(d,cf(.066*s,-.241-.003*s,.441)*spin(-.08,.14*s,-.121*s),.09,.023,.035,lip)
	end
	bead(d,cf(-.007,-.262,.442)*spin(0,0,-.043),.151,.012,.028,bark)
	bead(d,cf(-.007,-.284,.438)*spin(-.17,0,-.04),.113,.021,.029,rouge)
	-- The plait falls over one shoulder. Two interlocked locks, tied
	-- with a short brass band below the last turn.
	for i=0,6 do
		local a=i*2.58
		local y=.181-.108*i
		local at=cf(.487+.04*math.sin(a),y,.093+.071*i+.025*math.cos(a))
		bead(d,at*spin(-.56,0,if i%2==0 then .55 else -.52),.106-.005*i,.134,.09,if i%2==0 then sienna else bark,8)
		bead(d,at*cf(.02,0,.059)*spin(-.56,0,if i%2==0 then .47 else -.47),.062,.092,.047,copper)
	end
	bead(d,cf(.489,-.492,.533)*spin(-.47,0,0),.099,.043,.119,brass)
	bead(d,cf(.484,-.556,.578)*spin(-.47,0,-.14),.064,.086,.076,bark)

	-- The original low helm is still a kettle brim, with a peened
	-- crown, worn edges and brass rivets set into a rolled leather band.
	local helm=cf(0,0,-.112)*spin(-.048,0,-.026)
	form(d,helm,24,iron,{
		{.233,.55,.585,0,0,carbon},{.284,.651,.661,0,.014},
		{.34,.666,.678,0,.014,blue},{.414,.651,.675,0,0,iron},
		{.51,.624,.65,0,0,blue},{.699,.526,.545,0,-.015},
		{.834,.342,.399,0,-.028,steel},{.877,.217,.267,0,-.061,blue},
		{.913,.084,.137,0,-.085,iron},
	})
	form(d,helm,30,blue,{
		{.255,.577,.596,0,0,carbon},{.279,.795,.817,0,.044,iron,.022},
		{.3,.851,.853,0,.041,steel,.016},{.327,.846,.851,0,.041,glaze,.014},
		{.373,.668,.695,0,0,blue},{.395,.647,.67,0,0,carbon},
	})
	form(d,helm,28,brass,{
		{.378,.654,.678,0,0,bronze},{.391,.666,.692,0,0,gold},
		{.432,.662,.689,0,0,brass},{.445,.648,.664,0,0,bronze},
	})
	for i=0,11 do
		local a=pi*i/6
		bead(d,helm*cf(.622*math.sin(a),.487,.649*math.cos(a)),.031,.032,.03,if i%4==0 then steel else brass,6)
	end
	-- A narrow iron rib guards the centre seam. Fine chips interrupt
	-- its polished edge rather than painting an even white stripe.
	form(d,helm,8,steel,{
		{.426,.07,.067,0,.651,brass},{.531,.049,.046,0,.637},
		{.688,.041,.055,0,.541,blue},{.851,.05,.091,0,.319,steel},
		{.92,.039,.115,0,.032,blue},
	})
	bead(d,helm*cf(-.002,.435,.699)*spin(0,0,pi/4),.073,.074,.047,gold,6)
	bead(d,helm*cf(-.002,.436,.735),.036,.042,.018,teal,7)
	for _,i in {-.57,-.49,.29} do
		bead(d,helm*cf(i,.331,.041+.843*math.sqrt(1-(i/.846)^2))*spin(.16,i,.43),.03,.019,.019,iron,5)
	end
end

local function harness(d: Shape)
	-- A hammered throat guard, scale-edged shoulders and the green
	-- point of her company colours over the centre of the original
	-- breastplate. This whole carving remains on the still shoulder bar.
	local band=cf(0,0,-.189)
	form(d,band,20,iron,{
		{-.143,.639,.44},{.059,.795,.564,0,0,blue,-.078},
		{.233,.846,.621,0,0,steel,-.134},{.257,.834,.615,0,0,brass,-.131},
		{.375,.548,.476,0,-.042,blue,-.069},{.427,.366,.354,0,-.048,iron},
		{.463,.339,.349,0,-.051,brass},{.475,.295,.307,0,-.054,carbon},
	})
	-- The arch rolls over the two leather ends, following the lower
	-- edge of the gorget and clearing both moving arms.
	local arch,trim={},{}
	for i=-6,6 do
		local t=i/6
		local top=.391-.023*t*t
		local low=-.097+.189*t*t
		local x=t*.854
		local width=if math.abs(i)==6 then .073 else .122
		table.insert(arch,{x,(top-low)/2,width,-(top+low)/2,.413})
		table.insert(trim,{x,.029,.038,-low-.045,.478+.025*t*t})
	end
	local across=spin(0,0,-pi/2)
	form(d,across,12,blue,arch)
	form(d,across,8,brass,trim)
	for _,s in {-1,1} do
		local shoulder=cf(.961*s,0,-.064)*spin(0,0,-.192*s)
		form(d,shoulder,15,iron,{
			{-.357,.321,.348},{-.323,.409,.399,0,0,brass},
			{-.168,.376,.384,0,0,blue},{-.155,.435,.445,0,0,iron},
			{-.132,.442,.462,0,0,steel},{.036,.397,.433,0,0,blue},
			{.062,.453,.509,0,0,brass},{.102,.447,.509,0,0,gold},
			{.252,.393,.438,0,0,steel},{.375,.306,.356,0,0,blue},
			{.41,.207,.258,0,0,iron},{.423,.133,.139,0,0,steel},
		})
		for _,a in {-.49,.16,.82} do
			bead(d,shoulder*cf(.425*math.sin(a),.159,.481*math.cos(a)),.036,.036,.036,brass,6)
		end
		local strap=cf(.598*s,-.469,.364)*spin(0,0,-.251*s)
		form(d,strap,8,hide,{
			{-.558,.079,.058},{-.439,.088,.069,0,0,tan},
			{.394,.101,.115,0,0,hide},{.627,.097,.087,0,-.051,welt},
		})
		bead(d,strap*cf(0,.291,.097),.039,.039,.028,gold,6)
	end
	form(d,cf(0,-.41,.365),10,teal,{
		{-.595,.138,.046},{-.486,.353,.057,0,0,brass},{-.456,.355,.065,0,0,sea},
		{-.061,.402,.088},{.386,.476,.112,0,0,dye},{.552,.448,.11,0,0,teal},
	})
	local seal=cf(0,-.113,.478)*spin(0,0,pi/4)
	bead(d,seal,.206,.206,.054,brass,8)
	bead(d,seal*cf(0,0,.036),.159,.16,.054,gold,8)
	bead(d,seal*cf(0,0,.076),.101,.102,.039,teal,8)
end

local function shield(d: Shape)
	-- ShieldRim is the old cylinder. Its outward normal is local -X.
	local front=spin(0,-pi/2,0)
	local disc=front*spin(pi/2,0,0)
	form(d,disc,32,iron,{
		{-.124,.868,.868,0,0,hide},{-.102,.978,.978,0,0,tan},
		{-.077,1.008,1.008,0,0,iron},{.058,1.013,1.013,0,0,steel},
		{.114,.991,.991,0,0,glaze},{.121,.945,.945,0,0,blue},
		{.133,.898,.898,0,0,brass},{.115,.868,.868,0,0,bronze},
		{.127,.836,.836,0,0,dye},{.146,.78,.78,0,0,teal},
		{.16,.544,.544,0,0,teal},{.169,.535,.535,0,0,sea},
		{.174,.38,.38,0,0,dye},{.181,.15,.15,0,0,teal},
	})
	-- Split rays radiate across the blue-green ground. One chipped
	-- quarter and three copper staples mark an old split in the boards.
	for i=0,11 do
		local a=i*pi/6
		local mark=front*spin(0,0,a)
		local reach=if i==8 then .415 elseif i%3==0 then .793 else .601
		form(d,mark,6,if i%3==0 then brass else bronze,{
			{.201,.05,.022,0,.17},{.35,.076,.031,0,.167},
			{reach,.012,.019,0,.146,if i%3==0 then gold else brass},
		})
		bead(d,mark*cf(0,.923,.126),.031,.032,.033,if i%4==0 then gold else steel,6)
	end
	for i=0,2 do
		local stave=front*spin(0,0,-1.39-.071*i)
		bead(d,stave*cf(0,.707+.076*i,if i==2 then .133 else .145)*spin(.06,0,.25),.081,.021,.024,copper,6)
	end
	form(d,disc,20,bronze,{
		{.152,.331,.331},{.205,.34,.34,0,0,gold},{.22,.31,.31,0,0,brass},
		{.214,.269,.269,0,0,bronze},{.26,.234,.234,0,0,iron},
		{.346,.184,.184,0,0,blue},{.388,.104,.104,0,0,steel},
		{.405,.073,.073,0,0,brass},
	})
end

local function quilt(d: Shape)
	-- Shoulder and elbow remain at the original sleeve ends. Taper
	-- the upper seam under the plate as the ironwork is offered.
	form(d,spin(-pi/2,0,0),14,teal,{
		{-.49,.071,.082,0,0,dye},{-.343,.145,.154,0,0,dye},
		{-.205,.158,.166,0,0,dye},{-.026,.179,.186,0,0,teal},
		{.122,.206,.209,0,0,teal},{.212,.223,.235,0,0,sea},
		{.237,.208,.222,0,0,dye},{.297,.248,.243,0,0,teal},
		{.326,.244,.242,0,0,dye},{.412,.216,.22,0,0,teal},
		{.482,.178,.19,0,0,dye},{.514,.138,.132,0,0,hide},
	})
end

local function arm(d: Shape)
	local axis=spin(-pi/2,0,0)
	form(d,axis,14,hide,{
		{-.497,.218,.209},{-.426,.283,.278,0,0,dye},
		{-.349,.298,.29,0,0,teal},{-.307,.289,.289,0,0,hide},
		{-.207,.284,.282,0,0,tan},{.037,.245,.248,0,0,tan},
		{.263,.212,.214,0,0,hide},{.349,.202,.207,0,0,tan},
		{.45,.174,.168,0,0,hide},
	})
	-- Overlapping leather ties above and below a raised steel plate.
	for i,s in {-.232,.285} do
		local r=if i==1 then .282 else .214
		form(d,axis*cf(0,s,0),16,hide,{
			{-.063,r-.01,r-.01},{-.047,r+.027,r+.027,0,0,welt},
			{.033,r+.024,r+.024,0,0,hide},{.046,r+.004,r+.004,0,0,brass},
		})
		bead(d,axis*cf(-r-.021,s,0),.031,.044,.043,gold,7)
	end
	form(d,axis,10,blue,{
		{-.329,.14,.045,0,-.247,iron},{-.255,.163,.051,0,-.273,steel},
		{-.165,.171,.063,0,-.239},{.163,.142,.06,0,-.187},
		{.316,.096,.059,0,-.19,iron},{.367,.064,.041,0,-.16,steel},
	})
end

local function grip(d: Shape)
	-- Centre on the flat iron leaf, preserving its exact 0.22-radian
	-- cant. Four exposed fingertips curl over the lower edge and the
	-- thumb braces the top, leaving the old bend and pin unobstructed.
	local rail=spin(0,0,-.22)*cf(0,.12,.15)
	form(d,rail,13,hide,{
		{-.349,.109,.119,0,-.216},{-.297,.184,.159,0,-.155},
		{-.24,.245,.155,-.01,-.112,tan},{-.165,.279,.125,-.004,-.135,welt},
		{-.056,.256,.102,.012,-.143,tan},{.116,.199,.084,.017,-.142},
	})
	for i,x in {-.211,-.091,.039,.157} do
		local curl=({.015,.061,.044,-.017})[i]
		local frame=rail*cf(x,0,0)*spin(0,0,(i-2.5)*.03)
		form(d,frame,8,skin,{
			{-.309,.042,.061,0,-.002,hide},{-.275,.071,.129,0,.006,tan},
			{-.232,.074,.162,0,.016,welt},{-.194,.069,.144,0,.039,hide},
			{-.145,.066,.077,0,.111,shade},{-.111,.064,.069,0,.116,sun},
			{curl-.043,.058,.062,-.004,.11,skin},{curl,.049,.048,-.004,.091,sun},
			{curl+.017,.024,.027,-.004,.086,skin},
		})
		bead(d,frame*cf(-.005,curl-.032,.151)*spin(-.231,0,0),.036,.036,.011,ochre,6)
	end
	form(d,rail,9,shade,{
		{-.084,.071,.049,.209,-.152,hide},{.036,.094,.09,.221,-.12,tan},
		{.16,.103,.1,.173,-.084,skin},{.199,.096,.129,.135,-.008,sun},
		{.238,.059,.082,.117,-.012},
	})
	bead(d,rail*cf(.085,.148,.094)*spin(.02,.16,-.95),.068,.125,.067,sun,9)
	bead(d,rail*cf(.031,.11,.147)*spin(.02,.12,-.86),.04,.049,.019,ochre,6)
end

function Elin.mesh(name: string): Shape
	local data=create()
	if name=="Face" then captain(data)
	elseif name=="Pauldrons" then harness(data)
	elseif name=="ShieldRim" then shield(data)
	elseif name=="Sleeve" then quilt(data)
	elseif name=="Vambrace" then arm(data)
	elseif name=="Glove" then grip(data)
	else error("unknown captain piece") end
	return data
end

return Elin
