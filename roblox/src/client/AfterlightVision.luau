--!strict
-- Last Light. A carved horse on the wet causeway is one memory of a
-- party. The book supplies the image, never an army or its orders.
local Vision = {}
local Run, Gui = game:GetService("RunService"), game:GetService("GuiService")
local v, cf, turn, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local ball, cylinder = Enum.PartType.Ball, Enum.PartType.Cylinder
local ink, jet, iron = rgb(28,28,44), rgb(17,18,31), rgb(66,78,99)
local brass, gilt, moon = rgb(192,120,51), rgb(255,209,105), rgb(241,222,175)
local slate, pewter, salt = rgb(78,91,114), rgb(126,143,158), rgb(184,193,195)
local ash, oak = rgb(180,47,43), rgb(42,138,131)
local beats = 36
local function ease(x: number): number
	x = math.clamp(x,0,1)
	return x*x*(3-2*x)
end

function Vision.mount(parent: Frame, page: any, width: number, onPage: (() -> boolean)?): boolean
	if type(page) ~= "table" or type(width) ~= "number" or not (width >= 240 and width < math.huge) then return false end
	local leaf = page.afterlight
	local home = leaf == "home" or leaf == "oak"
	local lit = home or leaf == "turn"
	local riding = lit or leaf == "late"
	if not riding and leaf ~= "silence" and leaf ~= "lost" then return false end
	local view = Instance.new("ViewportFrame")
	view.Name, view.Active, view.ZIndex = "AfterlightVision", false, parent.ZIndex + 1
	view.Size = UDim2.fromScale(1,1)
	view.Ambient, view.LightColor = rgb(153,159,194), rgb(255,226,178)
	view.LightDirection = v(-0.65,-1,-0.52).Unit
	view.BackgroundColor3, view.BorderSizePixel = rgb(46,57,84), 0
	local camera = Instance.new("Camera")
	camera.FieldOfView = 22
	camera.CFrame = CFrame.lookAt(v(0,5.34,19.4),v(0,2.72,0))
	camera.Parent, view.CurrentCamera = view, camera

	local count = 0
	local function piece(name: string, at: CFrame, size: Vector3, tint: Color3, shape: Enum.PartType?): Part
		count += 1
		assert(count <= 96, "Last Light exceeded the relief budget")
		local p = Instance.new("Part")
		p.Name, p.CFrame, p.Size, p.Color = name, at, size, tint
		p.Anchored, p.CastShadow = true, false
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Material = if tint == gilt or tint == moon then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Shape = shape or Enum.PartType.Block
		p.Parent = view
		return p
	end
	local function disc(name: string, x: number, y: number, z: number, d: number, tint: Color3)
		return piece(name,cf(x,y,z)*turn(0,math.pi/2,0),v(0.08,d,d),tint,cylinder)
	end
	local function span(p: Part, a: Vector3, b: Vector3, d: number)
		p.Size = v((b-a).Magnitude,d,d)
		p.CFrame = CFrame.lookAt((a+b)/2,b)*turn(0,math.pi/2,0)
	end

	-- A blue squall torn open over the downs. The nearest cloud drifts
	-- across the lower limb of the moon, even on the two deserted leaves.
	piece("Horizon",cf(0,-1.3,-10.8),v(45,11.3,0.1),rgb(199,153,123))
	piece("Squall",cf(-1,4.52,-10.4)*turn(0,0,0.024),v(43,1.35,1),pewter,ball)
	disc("Moon",-5.63,5.07,-9.7,2.04,moon)
	piece("Thunderhead",cf(-1.31,6.76,-9.16)*turn(0,0,-0.028),v(12.72,1.88,1),iron,ball)
	local wisp = piece("Scud",cf(),v(7.2,0.42,0.5),slate,ball)
	piece("Cloudbreak",cf(0.55,3.94,-7.95),v(6.9,0.34,0.5),salt,ball)
	piece("Downs",cf(-8.4,1.31,-6.72)*turn(0,0,-0.131),v(23,3.31,1.21),slate,ball)
	piece("Downs",cf(3.85,0.75,-4.86)*turn(0,0,0.218),v(20.5,3.7,1.13),iron,ball)
	piece("Ridge",cf(-11.7,-0.11,-4.1)*turn(0,0,-0.191),v(20.3,3.23,1.39),iron,ball)
	piece("Watch",cf(-8.09,1.125,-5.6),v(0.86,4.08,0.87),ink)
	piece("WatchCap",cf(-8.09,3.30,-5.6),v(1.22,0.33,1.08),ink)
	piece("WatchSlit",cf(-8.06,2.82,-5.14),v(0.135,0.38,0.08),brass)

	piece("Road",cf(0,-0.16,0),v(36,0.32,17),slate)
	piece("Causeway",cf(-7,0.22,-1.92),v(18.5,0.44,0.66),iron)
	piece("Coping",cf(-7,0.49,-1.92),v(18.55,0.14,0.73),pewter)
	piece("Rut",cf(0,0.007,1.16),v(33,0.014,0.19),iron)
	piece("Rut",cf(0,0.007,-0.93),v(33,0.014,0.16),iron)
	for i,x in {3.95,3.29,4.17} do
		piece("Gleam",cf(x,0.023,0.65*i-0.61),v(2.42-0.35*i,0.018,0.31),if lit then brass else pewter,ball)
	end

	-- The round arch is recessed behind a forward pier. A single old
	-- iron still takes the weight of the lamp. The other has sheared.
	piece("Fort",cf(10,3.64,-2.55),v(15.38,7.28,2.38),iron)
	local function arch(name: string,z: number,radius: number,color: Color3)
		disc(name.."Crown",4.53,2.63,z,radius*2,color)
		piece(name,cf(4.53,1.324,z+0.012),v(radius*2,2.648,0.085),color)
	end
	arch("Stone",-1.33,1.89,pewter)
	arch("Reveal",-1.275,1.59,ink)
	arch("Opening",-1.219,1.34,if lit then rgb(156,76,42) else rgb(46,45,62))
	arch("Hall",-1.161,1.075,if lit then rgb(245,157,74) else ink)
	piece("Threshold",cf(4.53,0.024,-0.63),v(2.34,0.048,1.21),if lit then gilt else iron)
	piece("Standard",cf(8.91,3.67,-1.29),v(1.7,4.94,0.21),rgb(121,42,57))
	piece("Point",cf(8.91,1.26,-1.29)*turn(0,0,math.pi/4),v(1.198,1.198,0.2),rgb(121,42,57))
	piece("Crossbar",cf(8.91,6.02,-1.14),v(2.28,0.19,0.23),brass)
	disc("Sun",8.91,4.07,-1.145,1.025,brass)
	piece("Pier",cf(2.64,2.19,-1.19),v(0.76,4.38,1.45),slate)
	piece("Impost",cf(2.64,2.65,-1.15),v(1.0,0.33,1.52),pewter)
	piece("Jamb",cf(6.54,2.18,-1.18),v(0.92,4.36,1.46),slate)
	piece("Mantel",cf(4.56,5.23,-1.08),v(4.97,1.68,1.57),salt)
	piece("Eaves",cf(4.56,6.11,-1),v(5.29,0.26,1.93),slate)
	piece("Lintel",cf(4.56,5.81,-0.26),v(4.48,0.33,0.32),rgb(99,61,45))
	piece("Scorch",cf(5.41,5.16,-0.256)*turn(0,0,-0.27),v(1.07,1.36,0.19),iron,ball)
	piece("BurnedHook",cf(5.42,5.46,-0.028)*turn(0,0,-0.21),v(0.21,0.85,0.35),jet)
	piece("Break",cf(5.33,5.067,-0.02)*turn(0,0,-0.4),v(0.22,0.13,0.36),brass)
	piece("Hook",cf(3.18,5.4,-0.028),v(0.17,1.02,0.35),jet)
	piece("Crook",cf(3.47,4.91,0.035),v(0.75,0.18,0.2),jet)
	piece("Tip",cf(3.79,5.093,0.035)*turn(0,0,-0.14),v(0.165,0.5,0.2),jet)

	local lantern = {}
	local pivot = cf(3.51,4.878,0.1)
	local function lamp(name: string, at: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?)
		local p = piece(name,pivot*at,size,color,shape)
		table.insert(lantern,{part=p,offset=at})
	end
	lamp("Link",cf(0,-0.153,0),v(0.13,0.52,0.12),brass)
	lamp("Cap",cf(0,-0.423,0),v(0.96,0.18,0.84),ink)
	lamp("Pane",cf(0,-0.854,0),v(0.69,0.805,0.64),if lit then gilt else slate)
	lamp("Foot",cf(0,-1.285,0),v(0.88,0.17,0.77),ink)
	for _, side in {-1,1} do
		lamp("Cage",cf(side*0.355,-0.854,0.26),v(0.084,0.815,0.15),ink)
	end

	local ride: ((number) -> ())? = nil
	if riding then
		local mantle = if leaf == "oak" then oak else ash
		local still, head = {}, {}
		local function carve(name: string, at: CFrame, size: Vector3, tint: Color3, shape: Enum.PartType?, nod: boolean?)
			local p = piece(name,at,size,tint,shape)
			table.insert(if nod then head else still,{p=p,at=at})
		end
		local function bone(name: string,color: Color3)
			return piece(name,cf(),v(1,1,1),color,cylinder)
		end
		local shadow = piece("Shadow",cf(),v(3.8,0.014,1.04),ink,ball)
		carve("Barrel",cf(0,1.56,0),v(2.33,1.09,0.91),ink,ball)
		carve("Haunch",cf(-0.74,1.65,0),v(1.08,1.13,0.95),ink,ball)
		carve("Chest",cf(0.77,1.61,0),v(0.91,1.14,0.86),ink,ball)
		carve("Tail",cf(-1.47,1.25,0)*turn(0,0,-0.46),v(0.36,1.62,0.32),jet,ball)
		carve("Dock",cf(-1.18,1.84,0)*turn(0,0,0.41),v(0.62,0.34,0.33),jet,ball)
		carve("Neck",cf(1.05,2.18,0)*turn(0,0,-0.44),v(0.75,1.5,0.72),ink,ball,true)
		carve("Mane",cf(0.832,2.381,0)*turn(0,0,-0.525),v(0.39,1.4,0.58),jet,ball,true)
		carve("Brow",cf(1.518,2.707,0)*turn(0,0,0.69),v(0.558,1.026,0.56),ink,ball,true)
		carve("Muzzle",cf(1.824,2.37,0)*turn(0,0,0.61),v(0.439,0.548,0.48),jet,ball,true)
		carve("Bridle",cf(1.758,2.458,0)*turn(0,0,-0.77),v(0.45,0.086,0.526),brass,nil,true)
		carve("Eye",cf(1.59,2.772,0.263),v(0.091,0.091,0.086),moon,ball,true)
		for _, side in {-1,1} do
			carve("Ear",cf(1.372+side*0.087,3.099,side*0.11)*turn(0,0,-0.228),v(0.136,0.42,0.14),jet,ball,true)
		end
		carve("Blanket",cf(-0.125,1.76,0),v(1.125,0.677,0.99),mantle)
		carve("Saddle",cf(-0.12,2.074,0),v(1.044,0.217,0.964),rgb(90,52,40))
		carve("Thigh",cf(0.065,2.042,0.484)*turn(0,0,0.918),v(0.335,0.85,0.272),iron,ball)
		carve("Boot",cf(0.247,1.522,0.514)*turn(0,0,-0.204),v(0.236,0.723,0.23),jet)
		carve("Stirrup",cf(0.269,1.192,0.53),v(0.434,0.144,0.231),brass)
		carve("Rider",cf(-0.066,2.598,0)*turn(0,0,-0.16),v(0.753,1.236,0.72),ink,ball)
		carve("Hood",cf(0.058,3.459,0),v(0.722,0.871,0.711),mantle,ball)
		carve("Visor",cf(0.293,3.405,0.029),v(0.427,0.598,0.589),ink,ball)
		carve("Mantle",cf(-0.476,2.697,0)*turn(0,0,-0.724),v(0.802,1.659,0.91),mantle,ball)
		carve("Cloak",cf(-0.853,2.494,0)*turn(0,0,-1.067),v(0.66,2.11,0.746),mantle,ball)
		carve("Sleeve",cf(0.303,2.747,0.32)*turn(0,0,1.096),v(0.274,0.963,0.323),iron,ball)
		carve("Clasp",cf(0.008,2.937,0.4),v(0.198,0.204,0.14),gilt,ball)
		carve("Glove",cf(0.731,2.53,0.303),v(0.28,0.289,0.245),jet,ball)
		local rein = bone("Rein",brass)
		local legs = {}
		for i,phase in {0,0.25,0.5,0.75} do
			local fore, near = i%2==0, i<=2
			local tone = if near then ink else jet
			table.insert(legs,{
				hip=v(if fore then 0.775 else -0.747,1.58,if near then 0.247 else -0.247),
				bend=if fore then 1 else -1, phase=phase,
				upper=bone("Upper",tone), shin=bone("Shin",tone), cannon=bone("Cannon",tone),
				hoof=piece("Hoof",cf(),v(0.281,0.189,0.22),jet),
			})
		end

		-- Four-beat walk. Lift each hoof twice. Planted feet hold world
		-- positions while the body catches up. Fold knee and hock in
		-- opposite directions, with rigid segments through every frame.
		local start = if home then -1.29 else -3.93
		local finish = if home then 1.59 elseif lit then -1.29 else -1.965
		local shoulder = cf(0.79,1.72,0)
		ride = function(t: number)
			local u = ease((t-0.024)/0.946)
			local phase = 2.185*u
			local x = start + (finish-start)*u
			local weight = math.sin(u*math.pi)
			local heave = 0.036*weight*math.sin(phase*4*math.pi)
			local base = cf(x,heave,0)
			local poll = base*shoulder*turn(0,0,0.097*weight*math.sin(phase*2*math.pi))*shoulder:Inverse()
			for _, bit in still do bit.p.CFrame = base*bit.at end
			for _, bit in head do bit.p.CFrame = poll*bit.at end
			shadow.CFrame = cf(x,0.009,0)
			span(rein,base*v(0.733,2.529,0.321),poll*v(1.738,2.477,0.248),0.059)
			for _, leg in legs do
				local first = ease((phase-leg.phase)/0.435)
				local second = ease((phase-leg.phase-1)/0.435)
				local lift = math.sin((first+second)*math.pi)^2
				local station = start + (leg.phase-0.375)*1.12 + (finish-start)*(first+second)/2
				local foot = v(station+leg.hip.X,0.0945+0.254*lift,leg.hip.Z)
				local hip = base*leg.hip
				local axis = (hip-foot).Unit
				local bend = v(axis.Y,-axis.X,0)*leg.bend
				local angle = 0.10+0.36*lift
				local knee = foot + (axis*math.cos(angle)+bend*math.sin(angle))*0.533
				local delta = knee-hip
				local normal = v(-delta.Y,delta.X,0).Unit*leg.bend
				local elbow = (hip+knee)/2 - normal*math.sqrt(math.max(0,0.541^2-delta:Dot(delta)/4))
				span(leg.upper,hip,elbow,0.302)
				span(leg.shin,elbow,knee,0.178)
				span(leg.cannon,knee,foot,0.136)
				leg.hoof.CFrame = cf(foot)
			end
		end
	end
	local function pose(beat: number)
		local t = beat/beats
		wisp.CFrame = cf(-6.52+1.54*ease(t),4.54,-8.6)*turn(0,0,-0.034)
		local swing = pivot*turn(0,0,0.242*math.cos(3.62*math.pi*t)*(1-t)^2)
		for _, part in lantern do part.part.CFrame = swing*part.offset end
		if ride then ride(t) end
	end

	local reduced = Gui.ReducedMotionEnabled
	pose(if reduced then beats else 0)
	view.Parent = parent
	if reduced then return true end
	local age, last = 0, 0
	local tick: RBXScriptConnection? = nil
	local function stop()
		if tick then tick:Disconnect(); tick = nil end
	end
	tick = Run.Heartbeat:Connect(function(dt)
		if not view.Parent or not parent.Parent then stop(); return end
		local still = Gui.ReducedMotionEnabled
		if not still and onPage and not onPage() then return end
		age = math.min(age+dt,beats/15)
		local beat = if still then beats else math.min(beats,math.floor(age*15+0.00001))
		if beat == last then return end
		last = beat
		pose(beat)
		if beat == beats then stop() end
	end)
	return true
end
return Vision
