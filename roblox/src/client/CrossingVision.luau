--!strict
-- The road to Rhys's boat, as a little ivory and gilt scene in the book.
-- The only clock is a short replay of the public values on this page.
local Vision = {}
local Run = game:GetService("RunService")
local v, cf, turn, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local brass, amber, iron = rgb(215, 152, 62), rgb(255, 214, 133), rgb(39, 45, 61)
local timber, oak, red = rgb(85, 57, 45), rgb(162, 106, 68), rgb(147, 52, 42)
local grass, chalk = rgb(83, 113, 84), rgb(224, 207, 163)

function Vision.mount(parent: Frame, page: any, width: number, onPage: (() -> boolean)?): boolean
	local result = page.vision
	if type(result) ~= "table" or type(result.ferry) ~= "boolean" then return false end
	local scale, limit, used = page.scale, page.limit, result.used
	for _, ms in { scale, limit, used } do
		if type(ms) ~= "number" or not (ms > 0 and ms <= 3600000 and ms % 1 == 0) then return false end
	end
	if not scale or not limit or not used or limit > scale or used > scale
		or (used ~= page.road and used ~= page.woods) or width < 176 then return false end
	local ferry, early = result.ferry, used < limit
	local view = Instance.new("ViewportFrame")
	view.Name = "CrossingVision"
	view.Size = UDim2.fromScale(1, 1)
	view.LightDirection = v(-0.4, -1, -0.65).Unit
	view.Ambient, view.LightColor = rgb(139, 149, 179), rgb(255, 229, 189)
	view.BackgroundColor3, view.BorderSizePixel = rgb(17, 25, 38), 0
	view.ZIndex, view.Active = parent.ZIndex + 1, false
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	camera.CFrame = CFrame.lookAt(v(0, 15, 20.6), v(0, 0.78, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	local count = 0
	local function part(name: string, frame: CFrame, size: Vector3, color: Color3, glow: boolean?): Part
		count += 1
		assert(count <= 56)
		local piece = Instance.new("Part")
		piece.Name, piece.Size, piece.Color, piece.CFrame = name, size, color, frame
		piece.Anchored, piece.CanQuery, piece.CanCollide, piece.CanTouch = true, false, false, false
		piece.CastShadow = false
		piece.Material = if glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
		piece.Parent = view
		return piece
	end
	part("Rim", cf(0,-0.47,0), v(16.2,0.24,7.4), brass)
	part("River", cf(0,-0.15,0), v(16,0.4,7.2), rgb(48,109,128))
	part("Bank", cf(-4,0.14,0), v(8,0.38,7.2), grass)
	part("Road", cf(-4,0.36,0), v(8,0.08,2.75), chalk)
	for i, x in { -7.1, -5.6, -4.3, -6.4 } do
		local z = if i == 4 then 2.43 else -2.4
		part("Trunk", cf(x,0.82,z), v(0.24,1.02,0.24), timber)
		part("Alder", cf(x,1.77 + (i%2)*0.38,z), v(1.15,1.9,1.22),
			if i%2 == 0 then rgb(83,139,111) else rgb(47,89,82)).Shape = Enum.PartType.Ball
	end
	for i = 1, 4 do
		part("Current", cf(1.6*i,0.072,if i%2 == 0 then -2.8 else 2.8), v(1,0.04,0.13), rgb(149,199,197))
	end
	local moving: { { p: Part, rest: CFrame } } = {}
	local function moves(piece: Part)
		table.insert(moving, {p = piece, rest = piece.CFrame})
	end
	if ferry then
		part("Pier", cf(-1.4,0.42,0), v(3.2,0.16,2.9), oak)
		moves(part("Ferry", cf(1.84,0.30,0), v(3.16,0.42,2.92), red))
		moves(part("Deck", cf(1.84,0.52,0), v(3.16,0.1,2.92), oak))
		for side = -1, 1, 2 do
			part("PierPost", cf(-0.28,0.87,side*1.49), v(0.3,1.16,0.3), timber)
			moves(part("Rail", cf(1.84,0.7,side*1.45), v(3.36,0.35,0.17), timber))
		end
		moves(part("Oar", cf(3.07,0.82,0)*turn(0,-0.15,0), v(0.13,0.14,4.05), brass))
	else
		part("Causeway", cf(3.92,0.23,0), v(7.94,0.34,3.06), chalk)
		for side = -1, 1, 2 do
			part("Bollard", cf(0.56,1.29,side*1.68), v(0.62,2.52,0.62), timber)
			part("Fire", cf(0.56,2.74,side*1.68), v(0.48,0.46,0.48), amber, true)
		end
		for i = -3, 3 do
			local link = part("Chain", cf(0.56,0.23 + (i*i)*0.019,i*0.44)
				* turn(i*0.09,0,0), v(0.27,0.26,0.55), if i%2 == 0 then iron else brass)
			moves(link)
		end
	end
	local guards = {}
	for i = 1, 12 do
		local stone = part("Guard", cf(), v(0.38,0.78,0.38), amber, true)
		stone.Shape = Enum.PartType.Ball
		table.insert(guards, stone)
	end
	-- Four ranks of three. Arriving exactly on the bell is late in both
	-- memories. Even the front rank remains on shore after a missed ferry.
	local function show(fraction: number)
		local ms = fraction * scale
		local arrival = math.clamp(ms / used, 0, 1)
		local away = math.clamp((ms - limit) / (scale * 0.13), 0, 1)
		away = away * away * (3 - 2 * away)
		local carried = if ferry then 3.95 * away else 0
		local offset = if ferry then v(carried,0,0) else v(0,1.57*away,0)
		for _, item in moving do item.p.CFrame = item.rest + offset end
		local goal = if not early then -1.26 elseif ferry then 1.84 else 5.13
		local x = -6.98 + (goal + 6.98) * arrival + (if early then carried else 0)
		for i, token in guards do
			local px = x + (math.floor((i-1)/3)-1.5) * 0.58
			local top = if not ferry then 0.4 elseif px < -2.97 then 0.4 elseif px <= 0.22 then 0.5 else 0.57
			token.CFrame = cf(px, top + 0.39, ((i-1)%3 - 1)*0.71)
		end
	end
	local finish = 1.13
	local gui = game:GetService("GuiService")
	local reduced = gui.ReducedMotionEnabled == true
	show(if reduced then finish else 0)
	view.Parent = parent
	if reduced then return true end
	local age, since = 0, 0
	local tick: RBXScriptConnection? = nil
	local function stop()
		if tick then tick:Disconnect(); tick = nil end
	end
	tick = Run.Heartbeat:Connect(function(dt)
		if not view.Parent or not parent.Parent then stop(); return end
		if gui.ReducedMotionEnabled then show(finish); stop(); return end
		if onPage and not onPage() then return end
		age += dt
		since += dt
		if since < 1/24 and age < 3.1 then return end
		since = 0
		show(math.min(age/3.1, 1) * finish)
		if age >= 3.1 then stop() end
	end)
	-- The next frame releases the only live callback when the leaf closes.
	return true
end
return Vision
