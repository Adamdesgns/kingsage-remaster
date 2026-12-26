--!strict
-- Local carving for the travelling scholar. Distances are in studs around
-- the original head, coat, wrist, elbow and shoulder poses. All colors are
-- original vertex dyes. There is no asset lookup or character controller.
local Wayfarer = {}
type Ring = {number}
type Carving = {
	vertices: {Vector3}, faces: {{number}}, colors: {number}, palette: {Color3},
}
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local rgb, pi = Color3.fromRGB, math.pi
local blue, shadow, faded, ink, seam, wool = 1,2,3,4,5,6
local skin, warm, cheek, aged, lip, crease = 7,8,9,10,11,12
local ivory, silver, ash, slate, hair, snow = 13,14,15,16,17,18
local iris, pupil, eye, glint, lash = 19,20,21,22,23
local gold, edge, bronze, leather, sole, bark, garnet = 24,25,26,27,28,29,30
local function carving(): Carving
	return {vertices={},faces={},colors={},palette={
		rgb(53,61,99),rgb(35,39,69),rgb(82,94,133),rgb(28,31,54),rgb(113,126,155),rgb(62,77,121),
		rgb(193,141,103),rgb(209,152,111),rgb(175,113,88),rgb(153,95,73),rgb(125,65,52),rgb(100,66,58),
		rgb(221,214,189),rgb(191,193,184),rgb(151,159,163),rgb(99,107,122),rgb(119,127,139),rgb(237,230,209),
		rgb(65,106,101),rgb(32,30,36),rgb(220,205,174),rgb(255,244,213),rgb(80,58,52),
		rgb(220,155,58),rgb(255,208,111),rgb(144,89,43),rgb(91,53,39),rgb(50,35,35),rgb(123,77,48),rgb(130,54,38),
	}}
end

-- Each station is height, width and depth radii, center shifts, and
-- optional dye, axial slope and radial pleat depth. Working in tilted
-- sections lets the lip of the hood shade the brow while opening below.
local function loft(data: Carving, pose: CFrame, steps: number, shade: number, rings: {Ring}, folds: number?)
	local points, faces, colors = data.vertices, data.faces, data.colors
	local function tri(a: number,b: number,c: number,tone: number)
		table.insert(faces,{a,b,c})
		table.insert(colors,tone)
	end
	local previous = 0
	for k, ring in rings do
		local x,y,z,tint = ring[4] or 0,ring[1],ring[5] or 0,ring[6] or shade
		local slope,pleat = ring[7] or 0,ring[8] or 0
		local start = #points+1
		for i=0,steps-1 do
			local theta = i*2*pi/steps
			local cs,sn = math.cos(theta),math.sin(theta)
			local radius = 1 + pleat * math.cos((folds or 6)*theta)
			table.insert(points,pose:PointToWorldSpace(v(x+ring[2]*cs*radius,y+sn*slope,z+ring[3]*sn*radius)))
		end
		if k==1 or k==#rings then table.insert(points,pose:PointToWorldSpace(v(x,y,z))) end
		for i=0,steps-1 do
			local j=(i+1)%steps
			if k==1 then
				tri(#points,start+i,start+j,tint)
			else
				tri(previous+i,start+i,start+j,tint)
				tri(previous+i,start+j,previous+j,tint)
				if k==#rings then tri(#points,start+j,start+i,tint) end
			end
		end
		previous=start
	end
end

local function oval(data: Carving, at: CFrame, rx: number, ry: number, rz: number, tone: number, sides: number?)
	loft(data,at,sides or 8,tone,{
		{-ry,rx*0.21,rz*0.21},{-ry*0.61,rx*0.80,rz*0.80},{0,rx,rz},
		{ry*0.61,rx*0.80,rz*0.80},{ry,rx*0.21,rz*0.21},
	})
end

local function portrait(d: Carving)
	-- A continuous hood. Turn the outer cloth back into its own lining.
	-- The trailing crown sits behind the head, clear of the open book.
	local forward = turn(pi/2,0,0)
	loft(d,forward,24,blue,{
		{-1.018,0.10,0.10,-0.14,-0.28},{-0.94,0.37,0.41,-0.11,-0.23},
		{-0.79,0.626,0.65,-0.065,-0.128},{-0.53,0.746,0.799,-0.031,-0.062},
		{-0.20,0.779,0.839,-0.016,-0.039,blue,-0.047,0.018},
		{0.065,0.794,0.82,0,-0.015,blue,-0.14,0.031},
		{0.196,0.75,0.77,0,0,shadow,-0.17,0.024},
		{0.283,0.774,0.788,0,0,faded,-0.17,0.023},
		{0.341,0.735,0.752,0,0,seam,-0.172,0.019},
		{0.366,0.673,0.69,0,0,faded,-0.173,0.012},
		{0.339,0.607,0.612,0,0,faded,-0.174},
		{0.26,0.581,0.589,0,0,shadow,-0.18},
		{0.099,0.59,0.625,0,0,ink,-0.157},
		{-0.164,0.50,0.62,0,0,ink,-0.096},
		{-0.43,0.34,0.411,0,0,ink},
	})
	-- The eye sockets sit behind the ridge of the cheeks and brows.
	loft(d,cf(),16,skin,{
		{-0.465,0.21,0.24,0,0.109},{-0.357,0.32,0.318,0,0.098},
		{-0.24,0.375,0.356,0,0.062},{-0.07,0.422,0.407,0,0.028},
		{0.032,0.46,0.413,0,0.014,warm},{0.127,0.451,0.381,0,0.009},
		{0.208,0.449,0.418,0,0.012},{0.31,0.437,0.425,0,0.008,warm},
		{0.435,0.403,0.412},{0.543,0.321,0.344},{0.60,0.145,0.163},
	})
	for _,side in {-1,1} do
		local s=side
		-- Unequal sideburns under the hood and a flattened temple lock.
		loft(d,cf(),9,hair,{
			{-0.54,0.027,0.022,s*0.348,0.214},{-0.345,0.12,0.134,s*0.399,0.189},
			{-0.092,0.14,0.186,s*0.422,0.11},{0.161,0.155,0.196,s*0.42,0.106,ash},
			{0.36,0.146,0.17,s*0.374,0.186,silver},{0.549,0.083,0.139,s*0.246,0.208,ash},
		})
		oval(d,cf(s*0.252,-0.029,0.315)*turn(-0.09,s*0.31,0),0.153,0.102,0.08,cheek)
		local look=cf(s*0.19,0.096,0.359)*turn(0,0.276*s,0.055*s)
		oval(d,look*cf(0,0.007,0.012),0.124,0.086,0.054,aged,10)
		oval(d,look*cf(0,0.008,0.034),0.106,0.065,0.046,lash,10)
		oval(d,look*cf(0,-0.002,0.042),0.099,0.051,0.047,eye,10)
		oval(d,look*cf(-s*0.008,0,0.078),0.048,0.053,0.024,iris)
		oval(d,look*cf(-s*0.008,0.003,0.097),0.029,0.037,0.012,pupil)
		oval(d,look*cf(-s*0.008+0.014,0.018,0.108),0.009,0.01,0.006,glint)
		oval(d,look*cf(0,-0.066,0.032)*turn(0,0,-0.025*s),0.103,0.015,0.016,aged)
		oval(d,look*cf(0.007*s,0.107,0.029)*turn(0,0,-0.115*s),0.178,0.054,0.055,silver)
		oval(d,look*cf(0.044*s,0.127,0.035)*turn(0,0,-0.24*s),0.131,0.028,0.051,ivory)
	end
	-- Nose, bridge and two turned wings. A dark lip between moustache
	-- and chin is still readable at the bedside height of the book.
	loft(d,cf(),10,warm,{
		{-0.144,0.052,0.063,0,0.48,cheek},{-0.104,0.103,0.112,0,0.505,skin},
		{-0.042,0.094,0.127,0,0.489},{0.019,0.066,0.112,0,0.443},
		{0.154,0.061,0.095,0,0.382,skin},{0.264,0.076,0.072,0,0.356},
	})
	for _,s in {-1,1} do
		oval(d,cf(0.088*s,-0.105,0.486),0.066,0.048,0.059,cheek)
		oval(d,cf(0.093*s,-0.124,0.529),0.026,0.015,0.018,crease)
	end
	loft(d,cf(),13,ash,{
		{-1.217,0.055,0.038,0.035,0.53},{-1.041,0.189,0.105,0,0.515},
		{-0.81,0.26,0.148,0,0.449},{-0.586,0.36,0.215,0,0.37},
		{-0.398,0.408,0.214,0,0.31,silver},{-0.243,0.416,0.185,0,0.245},
		{-0.125,0.38,0.12,0,0.21,slate},
	})
	oval(d,cf(0,-0.345,0.516),0.178,0.038,0.04,lip)
	for i=-3,3 do
		local a=i/3
		local x=0.313*a
		local l=1.365-math.abs(a)*0.524+0.079*math.sin(3.7*i+0.7)
		local z=0.523-0.104*a*a
		loft(d,cf(),7,if i%2==0 then silver else ash,{
			{-l,0.008,0.011,x*0.57+0.038,z+0.10},{-l+0.108,0.053,0.046,x*0.68,z+0.039},
			{-l*0.68,0.089,0.061,x*0.84,z+0.019},
			{-0.547,0.095,0.097,x,z,if i%2==0 then ivory else silver},
			{-0.39,0.081,0.075,x,z-0.016},{-0.31,0.041,0.036,x,z-0.085},
		})
	end
	for _,s in {-1,1} do
		loft(d,cf(),9,silver,{
			{-0.442,0.014,0.022,s*0.36,0.423},{-0.333,0.084,0.083,s*0.27,0.494},
			{-0.262,0.142,0.078,s*0.15,0.523,ivory},{-0.186,0.113,0.095,s*0.081,0.493,snow},
			{-0.13,0.047,0.048,s*0.067,0.476},
		})
	end
end

local function clothes(d: Carving)
	-- A pleated riding robe with a turned hem and a deep indigo lining.
	-- Work up from the ground in Coat space. The boot soles share the
	-- exact street elevation of the original block figure.
	for _,s in {-1,1} do
		local boot=cf(s*0.435,-3.26,0.17+s*0.093)*turn(0,s*0.14,0)
		loft(d,boot,12,leather,{
			{0,0.292,0.524,0,0.029,sole},{0.072,0.30,0.546,0,0.029,sole},
			{0.105,0.291,0.533,0,0.026,bark},{0.198,0.275,0.505,0,0.026},
			{0.274,0.257,0.429,0,-0.032},{0.325,0.224,0.331,0,-0.097},
			{0.515,0.216,0.302,0,-0.131,sole},{0.63,0.249,0.303,0,-0.131},
		})
	end
	loft(d,cf(),32,blue,{
		{-2.94,0.891,0.568,0,0.01,ink,0.027,0.057},
		{-2.893,0.944,0.604,0,0.013,shadow,0.027,0.052},
		{-2.814,0.933,0.596,0,0.018,faded,0.03,0.053},
		{-2.777,0.924,0.598,0,0.016,seam,0.03,0.054},
		{-2.687,0.917,0.59,0,0.011,blue,0.031,0.059},
		{-2.564,0.904,0.582,0,0,faded,0.033,0.056},
		{-2.11,0.84,0.546,0,0,blue,0.02,0.051},
		{-1.78,0.812,0.522,0,0,blue,0,0.057},
		{-1.139,0.769,0.492,0,0,blue,0,0.042},
		{-0.765,0.711,0.463,0,0,shadow,0,0.02},
		{-0.51,0.631,0.422},
	},9)
	-- The coat flares at the sleeves, then tucks under the belt.
	loft(d,cf(),18,shadow,{
		{-0.76,0.681,0.467},{-0.60,0.728,0.498},{-0.46,0.75,0.496},
		{-0.105,0.742,0.499},{0.11,0.776,0.521,0,0,blue},
		{0.436,0.856,0.501,0,0,blue},{0.701,0.955,0.473,0,0,faded},
		{0.851,0.619,0.412},{0.956,0.382,0.32},
	})
	loft(d,cf(),20,leather,{
		{-0.859,0.755,0.51},{-0.833,0.793,0.549,0,0,bark},
		{-0.798,0.79,0.543,0,0,sole},{-0.617,0.775,0.534},
		{-0.586,0.77,0.53,0,0,bark},{-0.561,0.731,0.491,0,0,sole},
	})
	oval(d,cf(0,-0.704,0.548),0.187,0.154,0.058,bronze,10)
	oval(d,cf(0,-0.704,0.581),0.144,0.128,0.056,gold,10)
	oval(d,cf(0,-0.704,0.616),0.065,0.065,0.045,garnet)
	for _,s in {-1,1} do
		for i=1,3 do
			local angle=i*0.347*s
			oval(d,cf(0.783*math.sin(angle),-0.694,0.537*math.cos(angle)),0.034,0.038,0.036,bronze,6)
		end
		-- A brass-edged climbing seam, flanking the row of clasps.
		loft(d,cf(),7,faded,{
			{-0.62,0.029,0.032,s*0.199,0.474},{-0.292,0.031,0.031,s*0.209,0.478},
			{0.116,0.031,0.027,s*0.23,0.494},{0.487,0.043,0.038,s*0.284,0.469},
		})
	end
	for i=0,3 do
		oval(d, cf(0,-0.417+0.239*i,0.49),0.059,0.059,0.044,bronze,7)
	end
	-- The hem of the travelling cloak lifts away from the heels.
	loft(d,cf(),28,shadow,{
		{-2.829,0.932,0.143,0.047,-0.921,ink,-0.084,0.074},
		{-2.735,1.054,0.166,0.029,-0.914,blue,-0.088,0.082},
		{-2.651,1.046,0.192,0.029,-0.905,faded,-0.091,0.085},
		{-2.226,0.996,0.203,0.023,-0.876,shadow,0,0.094},
		{-1.526,0.972,0.223,0.013,-0.818,blue,0,0.065},
		{-0.795,0.919,0.217,0.006,-0.713,blue,0,0.065},
		{0.329,1.013,0.226,0,-0.525,blue,0,0.061},
		{0.632,1.055,0.262,0,-0.414,faded},{0.81,0.971,0.25,0,-0.402},
	},7)
	-- Mantle and rolled collar wrap around the fixed conversation point.
	loft(d,cf(),24,faded,{
		{0.419,1.134,0.59,0,0,shadow,-0.041},
		{0.445,1.228,0.646,0,0,blue,-0.067},
		{0.491,1.255,0.662,0,0,seam,-0.064},
		{0.615,1.265,0.674,0,0,wool,-0.049},
		{0.766,1.219,0.667,0,0,faded,-0.016},
		{0.877,1.098,0.615,0,0,faded,0.029},
		{0.983,0.833,0.577,0,0,blue,0.074},
		{1.082,0.718,0.536,0,0,shadow,0.069},
		{1.115,0.616,0.457,0,0,wool,0.053},
	})
	local pin=cf(0.59,0.734,0.592)*turn(0,0.26,-0.1)
	local face=pin*turn(pi/2,0,0)
	loft(d,face,16,gold,{
		{-0.064,0.168,0.168,0,0,bronze},{0.003,0.203,0.203,0,0,bronze},
		{0.026,0.199,0.199,0,0,edge},{0.039,0.158,0.158,0,0,gold},
		{0.045,0.15,0.15,0,0,bronze},
	})
	for i=0,7 do
		loft(d,pin*turn(0,0,i*pi/4),6,edge,{
			{0.142,0.039,0.024,0,0.015},{0.192,0.052,0.035,0,0.013},
			{if i%2==0 then 0.285 else 0.254,0.009,0.008,0,0.014,gold},
		})
	end
	oval(d,pin*cf(0,0,0.055),0.113,0.113,0.066,edge,12)
end

-- The two sleeves have different anatomy. The short one ends at a moving
-- elbow. On the other side the last 0.45 studs turn with the folio, so the
-- lining and palm belong to BookHand. The pages can roll without a gap.
local function sleeve(d: Carving, reading: boolean)
	local reach = if reading then 0.769 else 0.488
	local outward = if reading then -0.095 else 0.025
	loft(d,turn(pi/2,0,0),16,blue,{
		{-reach-0.16,0.087,0.092},{-reach-0.091,0.197,0.205},
		{-reach+0.051,0.24,0.246,0,0,blue,0,0.028},
		{-reach+0.124,0.259,0.271,0,0,faded,0.022,0.031},
		{-reach+0.228,0.243,0.258,outward*0.48,0,blue,0.012,0.039},
		{0,0.29,0.279,outward,0.033,blue,0,0.041},
		{reach-0.37,0.287,0.30,outward*0.84,0.028,blue,0,0.04},
		{reach-0.252,0.329,0.329,outward*0.55,0.024,wool,0.03,0.028},
		{reach-0.191,0.341,0.362,outward*0.22,0.011,seam,0.021},
		{reach-0.092,0.343,0.362,0,0,faded,0.01},
		{reach+0.08,0.296,0.295,0,0,faded},{reach+0.176,0.166,0.193,0,0,wool},
	},5)
	if reading then
		-- The other leaf folds across the wrist before the hand turns.
		-- Ease the inner sleeve back from the hinge, leaving a rounded tip.
		for i,p in d.vertices do
			local k=math.clamp((-p.Z-0.45)/0.36,0,1)
			d.vertices[i]=v(p.X,p.Y*(1-0.48*k)-0.126*k,p.Z+0.134*k)
		end
	end
end

local function forearm(d: Carving)
	-- A turned cuff and two bands of embroidery on the staff arm.
	loft(d,turn(pi/2,0,0),14,blue,{
		{-0.376,0.127,0.143,0,0,ink},{-0.358,0.198,0.213,0,0,shadow},
		{-0.297,0.235,0.247,0,0,faded},{-0.261,0.242,0.252,0,0,edge},
		{-0.208,0.25,0.257,0,0,wool},{-0.184,0.254,0.257,0,0,gold},
		{-0.128,0.259,0.263,0,0,faded},{-0.086,0.247,0.251,0,0,shadow},
		{0.056,0.253,0.25,0,0,blue,0.015,0.055},
		{0.282,0.25,0.258,0,0,blue,0.015,0.061},
		{0.429,0.265,0.259,0,0,blue,0.012,0.04},
		{0.531,0.23,0.215},{0.63,0.118,0.123},
	},5)
end

local function grip(d: Carving)
	-- Four curled fingers wrap the square rowan shaft. Their tips reach
	-- the far edge while the thumb closes over the first knuckle.
	oval(d,cf(-0.034,0,-0.115)*turn(0.013,0.109,-0.068),0.187,0.218,0.135,skin,12)
	oval(d,cf(-0.121,0.007,-0.014),0.104,0.221,0.164,skin,10)
	for i=0,3 do
		local y=0.145-i*0.096
		local x= -0.023-0.011*math.abs(i-1)
		oval(d,cf(x,y,0.112)*turn(0,0.124,0.04),0.183,0.058,0.073,warm,10)
		oval(d,cf(x+0.14,y,0.074)*turn(0,0.17,0),0.06,0.055,0.087,skin)
	end
	oval(d,cf(0.142,0.122,-0.051)*turn(0.38,-0.161,0.08),0.072,0.093,0.138,skin)
	oval(d,cf(0.13,0.168,0.077)*turn(-0.139,-0.431,-0.167),0.068,0.063,0.126,warm)
end

local function support(d: Carving)
	loft(d,turn(pi/2,0,0),14,blue,{
		{-0.565,0.105,0.117},{-0.472,0.207,0.207},
		{-0.381,0.224,0.227,0,0,blue,0,0.051},
		{-0.281,0.207,0.213,0,0,shadow},
		{-0.242,0.216,0.213,0,0,faded},{-0.211,0.217,0.217,0,0,gold},
		{-0.169,0.222,0.22,0,0,wool},{-0.148,0.223,0.221,0,0,edge},
		{-0.121,0.219,0.217,0,0,faded},{-0.094,0.116,0.117,0,0,shadow},
	},5)
	-- Flatten the lining under the closed board, stopping at the palm.
	for i,p in d.vertices do
		local k=math.clamp((-p.Z-0.055)/0.15,0,1)
		d.vertices[i]=v(p.X,p.Y*(1-0.39*k)-0.13*k,p.Z)
	end
	oval(d,cf(0,-0.009,-0.018),0.206,0.127,0.176,skin,12)
	for i=0,3 do
		local x=0.135-i*0.094
		local y=0.095-0.022*math.abs(i-1)
		oval(d,cf(x,y,0.131)*turn(0.079,-0.079,0.103),0.055,0.161,0.059,warm)
		oval(d,cf(x-0.015,y+0.075,0.182)*turn(0.075,0,0.13),0.029,0.042,0.009,skin)
	end
	oval(d,cf(0.198,0.117,-0.062)*turn(-0.059,-0.021,-0.571),0.073,0.201,0.074,skin)
end

function Wayfarer.mesh(name: string): Carving
	local result=carving()
	if name=="Face" then portrait(result)
	elseif name=="Coat" then clothes(result)
	elseif name=="StaffSleeve" or name=="BookSleeve" then sleeve(result, name=="BookSleeve")
	elseif name=="Forearm" then forearm(result)
	elseif name=="Grip" then grip(result)
	elseif name=="BookHand" then support(result)
	else error("Unknown wayfarer sculpture") end
	return result
end
return Wayfarer
