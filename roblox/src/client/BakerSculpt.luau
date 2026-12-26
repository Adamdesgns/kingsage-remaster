--!strict
-- Seven local carvings for the baker alone. Vertices follow the existing
-- pivots in Villagers. The front of the actor faces local +Z. Every
-- surface, including the torn crumb and edge of the apron, is geometry.
local Baker = {}
type Data = {vertices: {Vector3}, faces: {{number}}, colors: {number}, palette: {Color3}}
type Band = {number}
local rgb, v, cf, turn = Color3.fromRGB, Vector3.new, CFrame.new, CFrame.Angles
local bark,grain,heart,sap,wear = 1,2,3,4,5
local heel,brown,amber,honey,flour,crumb,cut = 6,7,8,9,10,11,12
local pleat,flax,linen,wash,white,red,fold = 13,14,15,16,17,18,19

local skin,palm,knuckle = 20,21,22
local function blank(): Data
	return {vertices={},faces={},colors={},palette={
		rgb(81,45,25),rgb(111,64,33),rgb(147,89,47),rgb(167,113,65),rgb(191,143,90),
		rgb(99,51,24),rgb(137,75,31),rgb(173,108,48),rgb(199,133,65),
		rgb(215,157,81),rgb(235,187,116),rgb(118,59,26),
		rgb(204,183,149),rgb(161,139,103),rgb(187,165,128),rgb(216,197,162),
		rgb(239,222,192),rgb(145,59,43),rgb(133,111,84),
		rgb(185,135,96),rgb(159,101,69),rgb(198,148,111),
	}}
end
local function triangle(d: Data,a: number,b: number,c: number,tone: number)
	table.insert(d.faces,{a,b,c})
	table.insert(d.colors,tone)
end

-- Consecutive cross sections share indexed edges. The caps of a folded
-- strip bridge its two faces in pairs so a fan cannot cut across a crease.
local function ring(d: Data, points: {Vector3}, tones: Band, first: boolean, last: boolean, strip: boolean?)
	if first and not strip then table.insert(d.vertices,v(0,0,0)) end
	local start,n = #d.vertices+1,#points
	for _,p in points do table.insert(d.vertices,p) end
	if not first then
		for i=0,n-1 do
			local a,b=start+i,start+(i+1)%n
			local shade=tones[i+1] or tones[1]
			triangle(d,a-n,a,b,shade)
			triangle(d,a-n,b,b-n,shade)
		end
	end
	if not first and not last then return end
	local function seal(a: number,b: number,c: number)
		if first then triangle(d,a,b,c,tones[1]) else triangle(d,a,c,b,tones[1]) end
	end
	if strip then
		for i=0,n/2-2 do
			local a,b=start+i,start+n-1-i
			seal(a,a+1,b-1)
			seal(a,b-1,b)
		end
	else
		local center=v(0,0,0)
		for _,p in points do center+=p end
		local index=if first then start-1 else #d.vertices+1
		d.vertices[index]=center/n
		for i=0,n-1 do seal(index,start+i,start+(i+1)%n) end
	end
end

-- A single chamfered oak board. Follow the long grain round the top,
-- then under the lip. The two broad shoulders land on the fixed wrists.
local function platter(d: Data)
	local stations={
		{-0.962,0.75,0.52},{-0.923,0.88,0.91},{-0.831,0.997,1},
		{-0.702,1,1},{-0.23,1,1},{0.206,1,1},{0.696,1,1},
		{0.818,0.998,1},{0.925,0.89,0.91},{0.961,0.76,0.58},
	}
	for k,row in stations do
		local x,depth,height=row[1],row[2],row[3]
		local fibers=math.sin(7*x)*0.006
		local endcut=k<=2 or k>=#stations-1
		local points,tones={},{}
		local function edge(y: number,z: number,shade: number)
			table.insert(points,v(x,y*height,z*depth))
			table.insert(tones,shade)
		end
		edge(-0.040,0.425,if endcut then bark else grain)
		edge(-0.012+fibers,0.425,heart)
		edge(0.018+fibers,0.425,if k==5 then sap else grain)
		edge(0.05,0.425,wear)
		edge(0.075,0.389,sap)
		edge(0.075,0.323+fibers,heart)
		edge(0.075,0.311+2*fibers,sap)
		edge(0.075,0.212+fibers,heart)
		edge(0.075,-0.096+2*fibers,sap)
		edge(0.075,-0.351+fibers,wear)
		edge(0.075,-0.397,heart)
		edge(0.029,-0.423,grain)
		edge(-0.042,-0.423,bark)
		edge(-0.075,-0.382,grain)
		edge(-0.075,0.38,bark)
		ring(d,points,tones,k==1,k==#stations)
	end
end

-- A knife opens one long ear in the dark loaf, two in the rounder one.
-- Each cut has a lifted ridge, a toasted wall and a pale, exposed floor.
-- The cuts taper out before both end caps. The flat soles sit at -0.15.
local function loaf(d: Data, single: boolean)
	local stations={
		{-0.31,0.16,0},{-0.293,0.48,0},{-0.252,0.754,0.21},
		{-0.188,0.906,0.77},{-0.104,0.958,1},{0.008,1,1},
		{0.089,0.99,0.98},{0.177,0.926,0.74},{0.241,0.79,0.32},
		{0.287,0.521,0},{0.309,0.16,0},
	}
	local yaw = turn(0,if single then -0.15 else 0.11,0)
	for k,row in stations do
		local z,scale,opening=row[1],row[2],row[3]
		local w=(if single then 0.276 else 0.299)*scale
		local rise=(if single then 0.259 else 0.238)*scale
		local floor=if math.abs(z)<0.20 then -0.15 else -0.052-0.098*scale
		local points,tones={},{}
		local function edge(x: number,y: number,color: number)
			local tint=if opening==0 and color==crumb then honey else color
			if scale<0.6 then tint=if y>-0.02 then amber else brown end
			table.insert(points,yaw:PointToWorldSpace(v(w*x,y,z)))
			table.insert(tones,tint)
		end
		local function crown(u: number,dy: number,tone: number)
			local x=u+z*(if single then 0.54 else -0.43)*(1-u*u)
			edge(x,-0.044+rise*math.sqrt(1-x*x)+dy*opening,tone)
		end
		local function score(x: number,width: number)
			-- The cut feathers shut at the ends and buckles in the oven.
			x+=0.037*math.sin(k*1.79+x*7)
			width*=0.17+opening*(0.83+0.083*math.sin(k*2.36))
			crown(x-width,0.005,honey)
			crown(x-width*0.61,0.025,if opening>0 then cut else amber)
			crown(x-width*0.47,-0.031,if opening>0.48 then crumb else honey)
			crown(x+width*0.47,-0.049,if opening>0 then flour else amber)
			crown(x+width*0.73,0.015,flour)
			crown(x+width,0.01,if single and k~=6 then amber else honey)
		end
		crown(-1,0,brown)
		crown(-0.95,0,amber)
		crown(-0.79,0,if single then amber else honey)
		if single then
			crown(-0.57,0.012,honey)
			score(-0.025,0.29)
			crown(0.53,0.005,honey)
		else
			score(-0.39,0.196)
			crown(-0.036,0.002,amber)
			score(0.31,0.207)
		end
		crown(0.76,0,amber)
		crown(0.94,0,brown)
		crown(1,0,heel)
		edge(0.915,-0.044-0.067*scale,brown)
		edge(0.745,floor,heel)
		edge(-0.742,floor,brown)
		edge(-0.927,-0.044-0.064*scale,heel)
		ring(d,points,tones,k==1,k==#stations)
	end
end

-- Height, radii, centre offsets, thread colour, gathers and fore-aft cant.
local function gathered(d: Data,pose: CFrame,n: number,stations: {Band})
	for k,row in stations do
		local points,tones={},{}
		for j=0,n-1 do
			local a=math.pi*2*j/n
			local cs,sn=math.cos(a),math.sin(a)
			local ripple=1+(row[7] or 0)*math.cos(7*a+0.15*k+math.cos(3*a))
			local p=v(row[4]+row[2]*cs*ripple,row[1]+(row[8] or 0)*sn,row[5]+row[3]*sn*ripple)
			table.insert(points,pose:PointToWorldSpace(p))
			table.insert(tones,if (row[7] or 0)>0.025 and ripple<0.975 then pleat else row[6])
		end
		ring(d,points,tones,k==1,k==#stations)
	end
end

local function kerchief(d: Data)
	-- Bias the crown towards one temple. The turned band stays clear
	-- of the portrait even as the baker dips his head towards the door.
	gathered(d,cf(),24,{
		{-0.239,0.444,0.443,0,0.036,fold,0,0.036},
		{-0.211,0.498,0.504,0,0.032,flax,0,0.037},
		{-0.184,0.518,0.514,0,0.031,wash,0,0.034},
		{-0.11,0.526,0.529,-0.003,0.021,white,0,0.023},
		{-0.082,0.492,0.492,0,0.017,linen,0,0.018},
		{-0.043,0.559,0.558,-0.004,-0.006,wash,0.035},
		{0.087,0.596,0.546,-0.05,-0.046,white,0.052},
		{0.199,0.512,0.462,-0.103,-0.057,wash,0.038},
		{0.287,0.335,0.342,-0.141,-0.071,white,0.018},
		{0.322,0.131,0.147,-0.176,-0.042,wash},
	})
	local tie=cf(0.459,-0.128,-0.203)*turn(0,0.37,0)
	gathered(d,tie,10,{
		{-0.096,0.071,0.062,0,0,flax},{-0.052,0.124,0.121,0,0,linen},
		{0.024,0.143,0.131,0,0,wash},{0.076,0.12,0.109,0.01,0.02,white},
		{0.117,0.054,0.042,0.021,0.029,linen},
	})
	for _,s in {-1,1} do
		gathered(d,tie,8,{
			{-0.333+s*0.065,0.042,0.052,0.071,0.149*s,linen},
			{-0.236+s*0.043,0.045,0.082,0.11,0.11*s,wash},
			{-0.114,0.057,0.064,0.093,0.076*s,white},
			{-0.032,0.05,0.049,0.041,0.033*s,linen},
		})
	end
end

local function apron(d: Data)
	-- A double woven stripe in the same madder as the street awnings.
	-- Sweep the hem out over a raised knee, including the rushed step
	-- when the offer is interrupted. Only the waist and bib tuck in.
	local bands={
		{-0.752,0.616,0.463,linen},{-0.717,0.629,0.45,wash},
		{-0.684,0.636,0.43,red},{-0.631,0.634,0.403,linen},
		{-0.614,0.632,0.391,red},{-0.392,0.622,0.267,wash},
		{-0.163,0.599,0.154,linen},{0.061,0.581,0.081,wash},
		{0.158,0.565,0.049,fold},{0.204,0.57,0.086,flax},
		{0.24,0.565,0.08,linen},{0.612,0.479,0.097,wash},
		{0.965,0.451,0.092,wash},{1.385,0.415,0.098,linen},
		{1.508,0.411,0.086,wash},{1.546,0.407,0.117,pleat},
		{1.611,0.404,0.104,white},{1.637,0.399,0.083,flax},
	}
	for k,row in bands do
		local points,tones={},{}
		for _,back in {false,true} do
			for i=0,14 do
				local u=(if back then i-7 else 7-i)/7
				local weight=math.clamp((0.22-row[1])*1.2,0.18,1)
				local ripple=math.cos(u*11.7+0.35+weight*u*0.79)
				local x=u*row[2]+0.029*weight
				local y=row[1]+weight*0.032*math.sin(5.45*u)+math.max(0,row[1]-1.15)*0.24*u*u
				local z=row[3]+weight*(0.042*ripple-0.026*u*u)
				if back then z-=if row[1]>0.12 then 0.14 else 0.043 end
				local shade=row[4]
				if back or i==14 then shade=fold
				elseif shade~=red and weight>0.35 and ripple< -0.6 then shade=flax
				elseif row[1]>0.5 and (i==0 or i==13) then shade=white
				elseif row[1]>0.5 and ripple>0.71 then shade=pleat end
				table.insert(points,v(x,y,z))
				table.insert(tones,shade)
			end
		end
		ring(d,points,tones,k==1,k==#bands,true)
	end
	-- The narrow ends of the bib run up to the two shoulders.
	for _,s in {-1,1} do
		gathered(d,cf(),6,{
			{1.58,0.05,0.042,0.338*s,0.066,flax},
			{1.73,0.067,0.043,0.356*s,0.076,white},
			{2.063,0.065,0.043,0.437*s,0.039,wash},
			{2.123,0.066,0.049,0.44*s,-0.011,linen},
			{2.136,0.047,0.032,0.422*s,-0.138,wash},
		})
	end
end

-- The baker's wrists move with the ends of his sleeves, but the tray
-- stays level. Carry the fingers with their purchase on the oak. The
-- wide, rolled cuffs turn over the heels of the palms as he lifts.
local function grip(d: Data, s: number)
	gathered(d,cf(),10,{
		{-0.247,0.081,0.098,1.067*s,0.012,palm},
		{-0.209,0.121,0.159,1.073*s,0.023,palm},
		{-0.149,0.152,0.191,1.084*s,0.016,skin},
		{-0.084,0.126,0.17,1.102*s,-0.016,knuckle},
		{-0.047,0.094,0.116,1.118*s,-0.041,skin},
		{-0.019,0.047,0.08,1.127*s,-0.054,palm},
	})
	for i=0,3 do
		local z=-0.118+0.088*i
		local reach=0.276-0.019*math.abs(i-1)-0.038*math.max(0,i-2)
		gathered(d,cf(1.067*s,-0.151,z)*turn(0,0,s*math.pi/2),7,{
			{0,0.059,0.047,-0.015*s,0,palm},
			{0.083,0.055,0.048,-0.012*s,0,skin},
			{0.143,0.048,0.046,0.018*s,0,knuckle},
			{reach-0.038,0.045,0.043,0.036*s,0,skin},
			{reach,0.025,0.025,0.046*s,0,knuckle},
		})
	end
	gathered(d,cf(1.078*s,-0.038,-0.12)*turn(0,0,s*0.74),8,{
		{-0.106,0.067,0.057,-0.046*s,0,palm},
		{-0.038,0.088,0.075,-0.012*s,0,skin},
		{0.056,0.08,0.081,0.028*s,0,knuckle},
		{0.146,0.073,0.08,0.053*s,0.021,skin},
		{0.212,0.068,0.071,0.035*s,0.06,knuckle},
		{0.262,0.052,0.064,-0.038*s,0.069,skin},
		{0.294,0.045,0.057,-0.104*s,0.08,knuckle},
		{0.319,0.023,0.033,-0.108*s,0.087,skin},
	})
end
local function sleeve(d: Data,s: number)
	gathered(d,cf(),14,{
		{-0.747,0.134,0.14,0.146*s,-0.041,fold},
		{-0.722,0.176,0.167,0.163*s,-0.032,flax},
		{-0.663,0.192,0.181,0.177*s,-0.024,wash},
		{-0.625,0.19,0.197,0.183*s,-0.015,linen},
		{-0.593,0.196,0.195,0.189*s,-0.014,white},
		{-0.557,0.185,0.174,0.178*s,-0.01,flax},
		{-0.428,0.197,0.234,0.192*s,-0.04,linen,0.032},
		{-0.297,0.213,0.254,0.181*s,-0.079,flax,0.024},
		{-0.174,0.222,0.27,0.155*s,-0.085,linen,0.042},
		{0.062,0.249,0.289,0.113*s,-0.063,linen,0.024},
		{0.342,0.282,0.298,0.026*s,-0.046,linen},
		{0.59,0.307,0.322,-0.041*s,-0.005,linen,0.033},
		{0.681,0.318,0.315,-0.077*s,-0.011,wash,0.022},
		{0.794,0.285,0.28,-0.112*s,-0.022,linen},
		{0.891,0.208,0.19,-0.144*s,-0.033,wash},
		{0.956,0.065,0.091,-0.217*s,-0.036,flax},
	})
end

function Baker.mesh(name: string): Data
	local out=blank()
	if name=="BreadBoard" then
		platter(out)
		grip(out,-1)
		grip(out,1)
	elseif name=="LeftSleeve" or name=="RightSleeve" then sleeve(out,if name=="LeftSleeve" then -1 else 1)
	elseif name=="LoafOne" or name=="LoafTwo" then loaf(out,name=="LoafOne")
	elseif name=="Headwear" then kerchief(out)
	elseif name=="Apron" then apron(out)
	else error("Unknown baker detail") end
	return out
end
return Baker
