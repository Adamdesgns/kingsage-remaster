--!strict
-- A local, hand-shaped bay courser. All measurements are in the existing
-- ten animated parts' local spaces. No files, published IDs or player data.
local Courser = {}
type Section = {number}
type Mesh = {
	vertices: {Vector3}, faces: {{number}}, colors: {number}, palette: {Color3},
}
local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x,y,z)
end
local coat, shade, deep, leather, coal, wet, light, satin = 1,2,3,4,5,6,7,8

function Courser.mesh(name: string): Mesh
	-- Vertex colors multiply the local piece's existing dye. Four coats can
	-- share the same templates and retain individual dark points.
	local data: Mesh = { vertices = {}, faces = {}, colors = {}, palette = {
		Color3.new(1,1,1), Color3.new(0.85,0.81,0.79), Color3.new(0.60,0.54,0.51),
		Color3.new(0.41,0.39,0.38), Color3.new(0.15,0.14,0.13), Color3.new(0.09,0.11,0.15),
		Color3.new(1,1,0.93), Color3.new(0.90,0.93,0.98),
	} }
	local function vertex(p: Vector3): number
		table.insert(data.vertices,p)
		return #data.vertices
	end
	local function tri(a: number, b: number, c: number, tone: number)
		table.insert(data.faces,{a,b,c})
		table.insert(data.colors,tone)
	end
	-- A section gives station, lateral radius, depth radius, optional
	-- lateral and depth shifts, and the color of the band leading to it.
	-- The barrel runs from tail to chest. Other pieces run from foot to poll.
	local function loft(n: number, sections: {Section}, tone: number, alongBack: boolean?)
		local prev, hub = 0, 0
		for k, ring in sections do
			local x, y, z = ring[4] or 0, ring[1], ring[5] or 0
			local tint = ring[6] or tone
			local function position(a: number, b: number)
				return if alongBack then v(x+a,z-b,y) else v(x+a,y,z+b)
			end
			local start = #data.vertices + 1
			for i = 0,n-1 do
				local angle = i*2*math.pi/n
				vertex(position(ring[2]*math.cos(angle), ring[3]*math.sin(angle)))
			end
			if k == 1 or k == #sections then hub = vertex(position(0,0)) end
			for i = 0,n-1 do
				local j = (i+1)%n
				if k == 1 then
					tri(hub,start+i,start+j,tint)
				else
					tri(prev+i,start+i,start+j,tint)
					tri(prev+i,start+j,prev+j,tint)
					if k == #sections then tri(hub,start+j,start+i,tint) end
				end
			end
			prev = start
		end
	end
	local function bead(x: number,y: number,z: number,rx: number,ry: number,rz: number,tone: number)
		loft(8, {
			{y-ry,rx*0.24,rz*0.24,x,z},{y-ry*0.57,rx*0.84,rz*0.84,x,z},
			{y,rx,rz,x,z},{y+ry*0.57,rx*0.84,rz*0.84,x,z},{y+ry,rx*0.24,rz*0.24,x,z},
		},tone)
	end
	if name == "Barrel" then
		-- Paired haunches, dipped back, hanging belly, high withers and
		-- the breast where the neck pivots. The lower line tucks at the flank.
		loft(16,{
			{-1.80,0.15,0.24,0,0.21},{-1.69,0.49,0.57,0,0.12},
			{-1.36,0.74,0.83,0,0.05},{-1.06,0.76,0.86,0,0.03},
			{-0.68,0.69,0.76,0,-0.015},{-0.25,0.72,0.77,0,-0.085},
			{0.24,0.76,0.88,0,-0.08},{0.69,0.72,0.92,0,0.02},
			{1.03,0.68,0.94,0,0.10},{1.31,0.67,0.81,0,0.06},
			{1.60,0.54,0.56,0,-0.04},{1.76,0.25,0.24,0,-0.06},
		},coat,true)
	elseif name == "Neck" then
		loft(12,{
			{-1.52,0.32,0.32,0,0.05},{-1.25,0.57,0.65,0,0.04},
			{-0.79,0.54,0.74,0,0.005},{-0.41,0.46,0.66,0,-0.08},
			{0.12,0.36,0.52,0,-0.14},{0.58,0.30,0.39,0,-0.13},
			{0.91,0.28,0.34,0,-0.06},{1.17,0.25,0.25,0,0.015},
			{1.28,0.13,0.12,0,0.045},
		},coat)
	elseif name == "Head" then
		loft(12,{
			{-0.64,0.235,0.21,0,0.06},{-0.49,0.23,0.235,0,0.06},
			{-0.23,0.26,0.28,0,0.055},{0.04,0.335,0.40,0,0},
			{0.24,0.37,0.424,0,-0.018},{0.45,0.32,0.37,0,-0.026},
			{0.59,0.23,0.22,0,-0.06},{0.64,0.135,0.12,0,-0.08},
		},coat)
		for _, sign in {-1,1} do
			-- Cheek, dark rim, iris, glint. Tilt each ear independently.
			bead(0.18*sign,0.065,-0.18,0.167,0.282,0.21,shade)
			bead(0.30*sign,0.247,0.188,0.079,0.097,0.12,deep)
			bead(0.346*sign,0.252,0.2,0.047,0.068,0.087,wet)
			bead(0.384*sign,0.283,0.219,0.014,0.021,0.022,light)
			local bend = if sign < 0 then 0.04 else -0.06
			loft(8,{
				{0.425,0.089,0.105,sign*0.156,-0.096},
				{0.61,0.09,0.131,sign*0.208,-0.05},
				{0.802,0.067,0.108,sign*0.267,0.052+bend,shade},
				{0.93,0.039,0.063,sign*0.29,0.115+bend,deep},
				{0.99,0.012,0.019,sign*0.302,0.148+bend,leather},
			},coat)
			-- The concha turns forward to catch a sound beyond the rail.
			loft(8,{
				{0.615,0.043,0.022,sign*0.209,0.063},
				{0.70,0.059,0.036,sign*0.235,0.121+bend*0.55},
				{0.806,0.049,0.032,sign*0.267,0.152+bend},
				{0.913,0.014,0.015,sign*0.29,0.166+bend},
			},deep)
		end
		-- A short forelock falling to one side of the brow.
		loft(8,{{0.235,0.014,0.01,0.075,0.413},{0.40,0.085,0.046,0.03,0.37},
			{0.56,0.15,0.163,0,0.185},{0.665,0.12,0.19,-0.04,0.018},
			{0.70,0.049,0.078,-0.04,-0.022}},leather)
	elseif name == "Muzzle" then
		loft(12,{{-0.256,0.125,0.12,0,0.065},{-0.20,0.227,0.22,0,0.046},
			{-0.10,0.257,0.252,0,0.033,shade},{-0.076,0.256,0.242,0,0.031,leather},
			{-0.033,0.285,0.255,0,0.038},{0.071,0.297,0.255,0,0.052},
			{0.202,0.254,0.218,0,0.045},{0.254,0.214,0.166,0,0.029}},coat)
		for _, sign in {-1,1} do
			bead(0.205*sign,0.041,0.204,0.074,0.088,0.063,coal)
		end
	elseif name:find("Leg") then
		local hind = name:find("Hind") ~= nil
		-- Dark hoof wall, coronet, pastern, fetlock and narrow cannon.
		-- The knee leads forward. The hock angles toward the tail.
		loft(10,{
			{-1.17,0.168,(if hind then 0.22 else 0.195)/math.cos(math.pi/10),0,0,leather},{-1.139,0.169,0.176,0,0.026,coal},
			{-1.004,0.146,0.147,0,-0.004,leather},{-0.963,0.144,0.142,0,-0.015,deep},
			{-0.829,0.09,0.104,0,-0.064,deep},{-0.71,0.126,0.129,0,-0.105,deep},
			{-0.595,0.096,0.095,0,-0.085,deep},{-0.28,0.081,0.099,0,if hind then -0.139 else -0.019,deep},
			{0.005,0.12,0.135,0,if hind then -0.186 else 0.055,shade},
			{0.14,0.137,0.151,0,if hind then -0.182 else 0.059,shade},
			{0.315,0.12,0.124,0,if hind then -0.12 else 0.047,shade},
			{0.65,0.153,if hind then 0.254 else 0.175,0,if hind then 0.047 else 0.004},
			{0.96,0.177,if hind then 0.361 else 0.208,0,if hind then 0.087 else 0},
			{1.335,0.202,if hind then 0.452 else 0.31,0,0.03},
			{1.69,0.214,if hind then 0.461 else 0.345,0,-0.06},
			{1.95,0.20,0.30,0,-0.031},{2.19,0.105,0.15,0,-0.019},
		},coat)
	elseif name == "Tail" then
		-- Loose locks moving together with the existing tail joint.
		for i=-1,1 do
			loft(8,{{-0.914+0.075*i,0.019,0.021,0.104*i,-0.022},
				{-0.615,0.081,0.088,0.093*i,-0.009},{-0.08,0.104,0.128,0.09*i,-0.048},
				{0.38,0.091,0.119,0.077*i,-0.059},{0.758,0.082,0.114,0.052*i,0.015},
				{0.97,0.059,0.092,0.046*i,0.109}},
				if i == 0 then shade else coat)
		end
	elseif name == "Mane" then
		loft(10,{{-1.14,0.156,0.178,0,0.14},{-0.85,0.18,0.18,0,0.01},
			{-0.4,0.162,0.17,0,-0.052},{0.26,0.145,0.148,0,0.015},
			{0.65,0.135,0.154,0,0.102},{0.925,0.113,0.111,0,0.293}},coat)
		for i=0,8 do
			local q = i/8
			local y = -0.73+1.56*q
			local z = 0.64*(q-0.41)^2 - 0.09
			local wave = 0.044*math.sin(3.8*i)
			local x = -0.60+0.23*q+wave*0.24
			loft(6,{{y-0.47+wave,0.015,0.023,x,z+0.34+wave},
				{y-0.255,0.068,0.114,x+0.039,z+0.16},{y-0.087,0.133,0.148,x*0.57,z},
				{y+0.079,0.114,0.119,-0.073,z},{y+0.123,0.078,0.082,0,z+0.025}},
				if i%2 == 0 then satin else coat)
		end
	else
		error("Unknown courser piece " .. name)
	end
	return data
end

return Courser
