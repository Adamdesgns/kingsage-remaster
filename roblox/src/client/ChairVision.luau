--!strict
-- The last page is a small painted carving. Keep its single performance
-- inside the book. No world actors, player camera, quest state or orders.
local Vision = {}
local Run = game:GetService("RunService")
local Gui = game:GetService("GuiService")
local v, cf, turn, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local ivory, gold, sun = rgb(246,214,162), rgb(214,145,50), rgb(255,211,102)
local walnut, oak, trim = rgb(73,39,35), rgb(155,89,53), rgb(107,58,42)
local leather, ink, iron = rgb(59,34,30), rgb(28,30,42), rgb(84,89,111)
local crimson, garnet, lapis = rgb(175,45,51), rgb(107,32,46), rgb(32,56,94)
local teal, reed, wool = rgb(35,107,115), rgb(202,158,93), rgb(104,154,153)
local ball, cylinder = Enum.PartType.Ball, Enum.PartType.Cylinder
local function ease(t: number)
	t = math.clamp(t,0,1)
	return t*t*(3-2*t)
end

function Vision.mount(parent: Frame, page: any, width: number, onPage: (() -> boolean)?): boolean
	if type(page) ~= "table" or page.chair ~= true or not (width >= 176) then return false end
	local view = Instance.new("ViewportFrame")
	view.Name, view.Active, view.ZIndex = "ChairVision", false, parent.ZIndex + 1
	view.Size = UDim2.fromScale(1,1)
	view.Ambient, view.LightColor = rgb(142,148,177), rgb(255,223,169)
	view.LightDirection = v(-0.64,-1,-0.42).Unit
	view.BackgroundColor3, view.BorderSizePixel = ink, 0
	local camera = Instance.new("Camera")
	camera.FieldOfView = 23
	camera.CFrame = CFrame.lookAt(v(0,8.8,18.1),v(0,1.45,3))
	camera.Parent, view.CurrentCamera = view, camera

	local count = 0
	local function piece(name: string, at: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?): Part
		count += 1
		assert(count <= 96, "chair carving exceeded its budget")
		local p = Instance.new("Part")
		p.Name, p.Size, p.Color, p.CFrame = name, size, color, at
		p.Anchored, p.CastShadow = true, false
		p.CanCollide, p.CanTouch, p.CanQuery = false, false, false
		p.Material = if color == sun then Enum.Material.Neon else Enum.Material.SmoothPlastic
		p.Shape = shape or Enum.PartType.Block
		p.Parent = view
		return p
	end
	local function round(name: string, base: CFrame, y: number, height: number, diameter: number, color: Color3)
		return piece(name,base*cf(0,y,0)*turn(0,0,math.pi/2),v(height,diameter,diameter),color,cylinder)
	end
	local function span(p: Part, a: Vector3, b: Vector3, diameter: number)
		p.Size = v((b-a).Magnitude,diameter,diameter)
		p.CFrame = CFrame.lookAt((a+b)/2,b) * turn(0,math.pi/2,0)
	end
	local function rod(name: string, a: Vector3, b: Vector3, width: number, color: Color3)
		local p = piece(name,cf(),v(1,1,1),color,cylinder)
		span(p,a,b,width)
		return p
	end
	-- Dawn across the stones. Twelve pale cups, with the ferryman's
	-- gold one on our side. Nothing is added to the account or the map.
	piece("Flagstones",cf(0,-0.14,1),v(32,0.28,18),rgb(59,63,86))
	piece("Runner",cf(0,0.01,3),v(3.29,0.02,11),lapis)
	for _, sign in {-1,1} do
		piece("Selvedge",cf(sign*1.55,0.023,3),v(0.075,0.01,11),gold)
		piece("Pillar",cf(sign*4.72,3.8,-1.3),v(1.18,7.6,1.18),iron)
		piece("Banner",cf(sign*4.72,3.4,-0.65),v(0.86,5.6,0.14),garnet)
		piece("Knot",cf(sign*4.72,1.52,-0.55)*turn(0,0,math.pi/4),v(0.44,0.44,0.13),gold)
		piece("Panel",cf(sign*8,3.5,-3.2),v(13,7,0.4),lapis)
	end
	piece("Dawn",cf(0,3.5,-3.5),v(3.3,7,0.1),rgb(255,175,96))
	round("Foot",cf(),0.75,1.5,2.24,walnut)
	round("Rim",cf(),1.42,0.22,7.02,gold)
	round("RoundTable",cf(),1.58,0.22,7.12,oak)
	round("Inlay",cf(),1.697,0.02,3.8,trim)
	for i=0,12 do
		local place = turn(0,2*math.pi*i/13,0)*cf(0,0,2.99)
		round(if i==0 then "RhysCup" else "GuardCup",place,1.89,0.4,0.34,if i==0 then sun else ivory)
	end
	for _, x in {-0.73,0.73} do
		round("Candle",cf(x,0,0),2.09,0.8,0.19,ivory)
		piece("Flame",cf(x,2.62,0),v(0.15,0.34,0.15),sun,ball)
	end

	local chair: {{p: Part, at: CFrame}} = {}
	local function join(name: string, at: CFrame, size: Vector3, color: Color3, shape: Enum.PartType?)
		local p = piece(name,at,size,color,shape)
		table.insert(chair,{p=p,at=at})
	end
	for _, side in {-1,1} do
		join("FrontLeg",cf(side*0.62,0.595,-0.49),v(0.18,1.15,0.18),trim)
		join("Post",cf(side*0.62,1.43,0.51),v(0.2,2.82,0.2),walnut)
		join("Finial",cf(side*0.62,2.86,0.51),v(0.285,0.31,0.285),gold,ball)
	end
	join("Seat",cf(0,1.19,0),v(1.56,0.23,1.31),oak)
	join("Back",cf(0,2.15,0.51),v(1.11,1.13,0.16),trim)
	join("TopRail",cf(0,2.73,0.51),v(1.47,0.18,0.23),oak)
	for i=0,3 do
		join("Ray",cf(0,2.17,0.612)*turn(0,0,i*math.pi/4),v(0.074,0.86,0.038),gold)
	end
	join("Sun",cf(0,2.17,0.651)*turn(0,math.pi/2,0),v(0.075,0.51,0.51),sun,cylinder)

	-- Two painted figures. A crown at one side, a wet oar at the other.
	local king = cf(2.24,0,4.33)*turn(0,-0.88,0)
	local boatman = cf(-2.44,0,4.45)*turn(0,0.91,0)
	local brow: {{p: Part, at: CFrame}} = {}
	for _, royal in {true,false} do
		local base = if royal then king else boatman
		local dye = if royal then crimson else teal
		local height = if royal then 3.52 else 3.40
		for _, side in {-1,1} do
			piece("Boot",base*cf(0.245*side,0.345,0.05),v(0.36,0.69,0.56),leather)
		end
		round("Tunic",base,1.62,2.24,1.09,dye)
		round("Belt",base,1.92,0.14,1.12,if royal then gold else leather)
		piece("Mantle",base*cf(0,2.72,0),v(1.58,0.61,1.32),if royal then garnet else wool,ball)
		piece("Cape",base*cf(0,1.68,-0.57)*turn(0.11,0,0),v(1.21,2.58,0.25),if royal then garnet else teal)
		piece("Clasp",base*cf(0,2.68,0.64),v(0.24,0.24,0.11),gold,ball)
		local function head(p: Part)
			if not royal then table.insert(brow,{p=p,at=p.CFrame}) end
		end
		head(piece("Face",base*cf(0,height,0.06),v(1.04,1.17,1.08),ivory,ball))
		head(piece("Beard",base*cf(0,height-0.36,0.31)*turn(-0.25,0,0),
			v(0.85,0.82,0.73),if royal then leather else reed,ball))
		for _, side in {-1,1} do
			head(piece("Eye",base*cf(side*0.205,height+0.076,0.55),v(0.096,0.106,0.086),ink,ball))
		end
		head(piece("Nose",base*cf(0,height-0.024,0.605),v(0.143,0.232,0.136),reed))
		if royal then
			round("Circlet",base,3.915,0.285,1.12,gold)
			for k=0,5 do
				piece("Point",base*turn(0,k*math.pi/3,0)*cf(0,4.083,0.504)*turn(0,0,math.pi/4),
					v(0.28,0.28,0.108),gold)
			end
			piece("Jewel",base*cf(0,3.91,0.564),v(0.186,0.215,0.114),crimson,ball)
		else
			head(round("CapBand",base,3.745,0.2,1.175,lapis))
			head(piece("Cap",base*cf(-0.08,3.87,0),v(1.15,0.56,1.03),teal,ball))
		end
	end
	local grip = v(-3.175,1.98,4.96)
	local oar = cf(grip)*turn(0,0,0.13)
	rod("Ash", oar:PointToWorldSpace(v(0,-1.995,0)), oar:PointToWorldSpace(v(0,1.72,0)), 0.158, oak)
	piece("Blade",oar*cf(0,1.91,0),v(0.606,1.42,0.21),oak)
	piece("OarSun",oar*cf(0,1.96,0.126)*turn(0,math.pi/2,0),v(0.065,0.324,0.324),sun,cylinder)
	rod("Sailcloth",boatman:PointToWorldSpace(v(-0.43,2.74,0)),grip,0.35,teal)
	piece("OarsmanGrip",cf(grip),v(0.38,0.38,0.38),ivory,ball)
	local function rest(base: CFrame, side: number, dye: Color3)
		local shoulder = base:PointToWorldSpace(v(side*0.56,2.64,0))
		local palm = base:PointToWorldSpace(v(side*0.72,1.8,0.24))
		rod("Sleeve",shoulder,palm,0.385,dye)
		piece("Palm",cf(palm),v(0.363,0.42,0.38),ivory,ball)
	end
	rest(boatman,1,teal)
	rest(king,1,crimson)
	local shoulder = king:PointToWorldSpace(v(-0.51,2.67,0.11))
	local upper = piece("Upper",cf(),v(1,1,1),crimson,cylinder)
	local lower = piece("Cuff",cf(),v(1,1,1),garnet,cylinder)
	local hand = piece("KingsHand",cf(),v(0.422,0.382,0.425),ivory,ball)
	local hinge = boatman*cf(0,2.93,0)
	local function pose(t: number)
		local draw = ease((t-0.16)/1.19)
		local base = cf(0,0,3.31+1.34*draw)
		for _, bit in chair do bit.p.CFrame = base*bit.at end
		local palm = base:PointToWorldSpace(v(0.641,2.857,0.55))
		hand.CFrame = cf(palm)
		-- Bend the elbow down and toward the audience. Both bones keep
		-- their length while the fingers hold the same carved finial.
		local delta = palm - shoulder
		local bend = v(0,-1,0.13)
		local normal = (bend - delta.Unit*delta.Unit:Dot(bend)).Unit
		local elbow = (shoulder+palm)/2 + normal*math.sqrt(math.max(0,0.94^2-delta.Magnitude^2/4))
		span(upper,shoulder,elbow,0.41)
		span(lower,elbow,palm,0.317)
		local dip = ease((t-1.16)/0.43)-ease((t-1.68)/0.55)
		local nod = hinge*turn(0.275*dip,0,0)*hinge:Inverse()
		for _, bit in brow do bit.p.CFrame = nod*bit.at end
	end
	local duration = 2.24
	local still = Gui.ReducedMotionEnabled
	pose(if still then duration else 0)
	view.Parent = parent
	if still then return true end
	local age, last = 0, 0
	local tick: RBXScriptConnection? = nil
	local function stop()
		if tick then tick:Disconnect(); tick = nil end
	end
	tick = Run.Heartbeat:Connect(function(dt)
		if not view.Parent or not parent.Parent then stop(); return end
		if onPage and not onPage() and not Gui.ReducedMotionEnabled then return end
		age = if Gui.ReducedMotionEnabled then duration else math.min(age+dt,duration)
		local beat = math.floor(age * 24 + 0.00001)
		if beat == last and age < duration then return end
		last = beat
		pose(if age < duration then beat/24 else duration)
		if age >= duration then stop() end
	end)
	return true
end
return Vision
