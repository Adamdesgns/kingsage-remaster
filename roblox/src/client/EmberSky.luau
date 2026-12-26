--!strict
-- The sun over Emberfall. A shared visual phase survives late joins and
-- skipped frames. It never supplies a deadline, visibility rule or buff.
local EmberSky = {}
local rgb = Color3.fromRGB
local DAY = 36 * 60
local SHADES = 48
-- Seconds, sun hour, brightness, outdoor fill, tint, haze, rays, hearths,
-- air toward the sun, air facing away, glare. Keep the far hills cool
-- against the sunlit road at dusk. Leave density and offset to WorldStyle.
-- Spend most of a short play session in readable light. The two midnight
-- stops meet exactly, including on the slowest phone.
local keys: { { any } } = {
	{    0,  0.0, 1.65, rgb(100,116,148), rgb(211,226,255), 1.55, 0.00, 1.00,
		rgb(149,171,210), rgb(93,109,147), 0.04 },
	{  166,  4.9, 1.76, rgb(109,122,155), rgb(221,230,255), 1.92, 0.00, 0.90,
		rgb(166,185,216), rgb(105,122,158), 0.08 },
	{  286,  6.4, 2.10, rgb(126,123,145), rgb(255,234,220), 2.08, 0.07, 0.55,
		rgb(199,209,228), rgb(133,137,170), 0.31 },
	{  516,  8.1, 2.50, rgb(118,125,142), rgb(255,248,233), 1.55, 0.05, 0.00,
		rgb(200,207,211), rgb(126,143,160), 0.24 },
	{  963, 12.7, 2.76, rgb(112,119,138), rgb(255,252,244), 1.14, 0.03, 0.00,
		rgb(202,212,220), rgb(119,139,161), 0.17 },
	{ 1320, 15.6, 2.60, rgb(112,116,132), rgb(255,250,240), 1.60, 0.06, 0.00,
		rgb(206,202,190), rgb(122,130,148), 0.28 },
	{ 1570, 17.4, 2.35, rgb(124,116,132), rgb(255,232,205), 1.72, 0.07, 0.20,
		rgb(239,195,164), rgb(134,125,157), 0.38 },
	{ 1695, 18.3, 2.04, rgb(118,115,151), rgb(248,226,231), 1.82, 0.03, 0.84,
		rgb(218,182,195), rgb(122,115,154), 0.21 },
	{ 1840, 19.8, 1.75, rgb(104,119,154), rgb(216,227,255), 1.62, 0.00, 1.00,
		rgb(161,178,219), rgb(98,109,149), 0.08 },
	{  DAY, 24.0, 1.65, rgb(100,116,148), rgb(211,226,255), 1.55, 0.00, 1.00,
		rgb(149,171,210), rgb(93,109,147), 0.04 },
}

function EmberSky.sample(seconds: number)
	local phase = seconds % DAY
	local index = 2
	while phase > keys[index][1] do index += 1 end
	local a, b = keys[index - 1], keys[index]
	local t = (phase - a[1]) / (b[1] - a[1])
	local eased = t * t * (3 - 2 * t)
	local function mix(i: number): number
		return a[i] + (b[i] - a[i]) * eased
	end
	return {
		hour = a[2] + (b[2] - a[2]) * t, brightness = mix(3),
		fill = a[4]:Lerp(b[4], eased), tint = a[5]:Lerp(b[5], eased),
		haze = mix(6), rays = mix(7), hearths = mix(8),
		air = a[9]:Lerp(b[9], eased), decay = a[10]:Lerp(b[10], eased), glare = mix(11),
	}
end

-- Only the nearest private clone, never the player's transport folder, a
-- replicated shell, or someone else's settlement. Rescan on replacement only.
local function nearest(details: { [string]: Model }, userId: number, at: Vector3, owns: (string) -> boolean): Model?
	local best: Model? = nil
	local limit = 350 ^ 2
	for id, detail in details do
		if not detail.Parent or detail:GetAttribute("OwnerUserId") ~= userId
			or detail:GetAttribute("VillageId") ~= id or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail"
			or detail:GetAttribute("Foreign") ~= false or detail:GetAttribute("PrivatePlayerGuiSource") then continue end
		local x, z = detail:GetAttribute("CenterX"), detail:GetAttribute("CenterZ")
		if type(x) ~= "number" or type(z) ~= "number" then continue end
		local square = (x - at.X)^2 + (z - at.Z)^2
		if square < limit and owns(id) then best, limit = detail, square end
	end
	return best
end

local function street(detail: Model?)
	local panes, wisps = {}, {}
	local lantern: BasePart? = nil
	if detail then
		for _, part in detail:GetDescendants() do
			if not part:IsA("BasePart") then continue end
			if part.Name == "GateLantern" then
				lantern = part
			elseif (part.Name == "Window" or part.Name == "SideWindow" or part.Name == "LaneLantern") and #panes < 64 then
				local threshold = part:GetAttribute("HearthAt")
				if type(threshold) ~= "number" then continue end
				table.insert(panes, { pane = part, at = threshold, original = part.Color, material = part.Material })
			elseif part.Name == "Chimney" and #wisps < 3 then
				local anchor = Instance.new("Attachment")
				anchor.Name = "HearthFlue"
				anchor.Position = Vector3.new(0, part.Size.Y / 2, 0)
				local smoke = Instance.new("Smoke")
				smoke.Name = "HearthSmoke"
				smoke.Color = rgb(166, 166, 159)
				smoke.Opacity, smoke.Size, smoke.RiseVelocity = 0.11, 3.4, 4
				smoke.Parent = anchor
				anchor.Parent = part
				table.insert(wisps, anchor)
			end
		end
	end
	local shade = -1
	local function paint(amount: number)
		local band = math.round(amount * SHADES)
		if band == shade then return end
		shade = band
		-- A passing traveler and a resident must see the same lamps.
		-- Use the cached shade, not the first instant each client saw it.
		local level = band / SHADES
		for _, entry in panes do
			local pane = entry.pane
			if not pane.Parent then continue end
			local flame = math.clamp((level - entry.at) * 3, 0, 1)
			pane.Color = entry.original:Lerp(rgb(255, 175, 87), flame)
			pane.Material = if flame > 0.42 then Enum.Material.Neon else entry.material
		end
	end
	local original = if lantern then lantern.Color else nil
	local metal = if lantern then lantern.Material else nil
	-- Fade the light already hung over the road with its glass. Never
	-- create another light or enable one disabled in the authored model.
	local child = if lantern then lantern:FindFirstChild("FocalLight") else nil
	local pool = if child and child:IsA("PointLight") and child.Enabled then child else nil
	local peak = if pool then pool.Brightness else 0
	local last = -1
	local function light(amount: number, restore: boolean?)
		if amount == last and not restore then return end
		last = amount
		paint(amount)
		if lantern and lantern.Parent == detail and original and metal then
			lantern.Color = original:Lerp(rgb(255, 187, 93), amount)
			lantern.Material = if amount > 0.55 then Enum.Material.Neon else metal
			if pool and pool.Parent == lantern then
				local strength = if restore then 1 else amount
				pool.Brightness = peak * strength
				pool.Enabled = strength > 0
			end
		end
	end
	local function clear()
		light(0, true)
		for _, anchor in wisps do anchor:Destroy() end
	end
	return light, clear
end

function EmberSky.start(lighting: Lighting, run: RunService, world: Workspace, details: { [string]: Model }, userId: number, owns: (string) -> boolean)
	local current: Model? = nil
	local paint, clear = street(nil)
	local atmosphere: Atmosphere? = nil
	local function update()
		local key = EmberSky.sample(world:GetServerTimeNow())
		lighting.ClockTime = key.hour
		lighting.OutdoorAmbient = key.fill
		lighting.Brightness = key.brightness
		-- These effects are optional. WorldStyle may be arriving late.
		local grade = lighting:FindFirstChild("Grade")
		local air = lighting:FindFirstChild("Atmosphere")
		local rays = lighting:FindFirstChild("SunRays")
		if grade and grade:IsA("ColorCorrectionEffect") then grade.TintColor = key.tint end
		-- Follow the first atmosphere, including when it returns from a
		-- cutaway. A different scene can supply its own under the same name.
		if air and air:IsA("Atmosphere") and (not atmosphere or atmosphere == air) then
			atmosphere = air
			air.Haze, air.Glare = key.haze, key.glare
			air.Color, air.Decay = key.air, key.decay
		end
		if rays and rays:IsA("SunRaysEffect") then rays.Intensity = key.rays end
		local camera = world.CurrentCamera
		local here = if camera then nearest(details, userId, camera.CFrame.Position, owns) else nil
		if here ~= current then
			clear()
			current = here
			paint, clear = street(here)
		end
		paint(key.hearths)
	end
	local elapsed = 0.5
	local connection: RBXScriptConnection?
	local function stop()
		if connection then connection:Disconnect(); connection = nil end
		clear()
	end
	connection = run.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.5 then return end
		elapsed = 0
		local ok, err = pcall(update)
		if not ok then
			stop()
			warn("[World] sky paused: " .. tostring(err))
		end
	end)
	return stop
end
return EmberSky
