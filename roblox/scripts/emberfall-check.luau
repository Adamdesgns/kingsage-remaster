--!strict
-- Build the real town and causeway off-device. Check lamps, mist and paths
-- using a fake clock. This cannot establish Studio or device performance.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local r = require("@lune/roblox")
local v = r.Vector3.new
local modules: any = {
	Buildings = require("../src/shared/Buildings"),
	Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"),
	MarchPath = require("../src/shared/MarchPath"),
}
local function noop() end
local stateChanged: any
modules.WorldSession = { StateChanged = { Event = { Connect = function(_, callback) stateChanged = callback end } } }
local container: any = { MerlinWayfarer = "MerlinWayfarer", CaptainElin = "CaptainElin" }
function container:WaitForChild(name) return if name == "WorldShared" then self else name end
function container:FindFirstChild(name) return if modules[name] then name else nil end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"), Players = players }
local lighting = r.Instance.new("Lighting")
services.Lighting = lighting
local gui = r.Instance.new("PlayerGui")
local player = { Parent = players, UserId = 100, Name = "Home", FindFirstChildOfClass = function(_, key)
	return if key == "PlayerGui" then gui else nil
end }
local world = r.Instance.new("Folder")
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = world, game = { GetService = function(_, key) return services[key] end },
	script = { Parent = container }, require = function(key) return assert(modules[key], key) end,
	task = { spawn = noop, defer = function(callback, ...) callback(...) end },
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SaltmarshBanks", "SaltmarshHills", "SaltmarshWoodland", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "village-1-capital", name = "Emberfall", kingdomId = "ours", x = 19, y = 33,
	isCapital = true, buildings = {}, stateVersion = 1 }
local other = { id = "village-freehold-3", name = "Dun", kingdomId = "theirs", x = 18, y = 44 }
for _, building in modules.Buildings.ORDER do home.buildings[building] = 14 end
modules.SettlementBuilder.onState(player, { world = { villages = { home, other } } }, "ours")
stateChanged(player)
local publication = assert(gui:FindFirstChild("SettlementDetail_" .. home.id, true))
local detail = publication:Clone()
assert(detail:GetAttribute("PublishedDescendants") == #detail:GetDescendants() and detail:GetAttribute("Publication") >= 1)
detail:SetAttribute("PrivatePlayerGuiSource", nil)
detail.Parent = world
local street = detail.StreetMain.CFrame
local clock = 0
local position = { CurrentCamera = { CFrame = street }, GetServerTimeNow = function() return clock end }
local callback
local signal = { Heartbeat = { Connect = function(_, listener)
	assert(not callback)
	callback = listener
	return { Disconnect = function() callback = nil end }
end } }
local sky = luau.load(fs.readFile("roblox/src/client/EmberSky.luau"), { environment = env })()
local previous, hours = sky.sample(0), 0
local function smoothColor(a, b)
	return math.max(math.abs(a.R - b.R), math.abs(a.G - b.G), math.abs(a.B - b.B)) < 1 / 255
end
for second = 1, 2160 do
	local data = sky.sample(second)
	local delta = (data.hour - previous.hour) % 24
	assert(delta > 0 and delta < 0.045 and math.abs(data.fill.R - previous.fill.R) < 0.01, "Sun jump")
	assert(data.brightness >= 1.64 and math.abs(previous.hearths - data.hearths) < 0.01)
	assert(smoothColor(data.air, previous.air) and smoothColor(data.decay, previous.decay))
	assert(math.abs(data.glare - previous.glare) < 0.003 and data.glare >= 0 and data.glare < 0.4)
	local later = sky.sample(2160 * 666 + second)
	assert(data.hour == later.hour)
	assert(data.air == later.air and data.decay == later.decay and data.glare == later.glare)
	hours += delta
	previous = data
end
assert(math.abs(hours - 24) < 0.001)
print("PASS  2160 sky samples including midnight, time skip and late join")

local function count(root, name, material)
	local n = 0
	for _, item in root:GetDescendants() do
		if item.Name == name and (not material or item.Material == material) then n += 1 end
	end
	return n
end
local function lit(root)
	return count(root, "Window", r.Enum.Material.Neon) + count(root, "SideWindow", r.Enum.Material.Neon)
end

local details = { [home.id] = detail }
local online = true
local pool = detail.GateLantern.FocalLight
local original = pool.Brightness
local source = publication.GateLantern.FocalLight
assert(pool.Enabled and not pool.Shadows and original > 0 and source.Brightness == original)
local stop = sky.start(lighting, signal, position, details, player.UserId, function(id)
	return online and id == home.id
end)
local function at(t)
	clock = t
	callback(0.51)
	assert(callback, "lighting faulted")
	assert(math.abs(lighting.ClockTime - sky.sample(t).hour) < 0.001)
end
at(1320)
assert(lit(detail) == 0 and count(detail,"HearthFlue") == 3)
assert(not pool.Enabled and pool.Brightness == 0, "Unlit gate glass still casts a pool of light at midday")
assert(source.Enabled and source.Brightness == original)
local freshGlass = count(detail, "Window", r.Enum.Material.Glass)
callback(0.001)
assert(count(detail, "HearthFlue") == 3)
-- Deliver the actual base effects after the first tick.
modules.WorldStyle.applyLighting()
local grade, air, rays = lighting.Grade, lighting.Atmosphere, lighting.SunRays
local base, decay, glare = air.Color, air.Decay, air.Glare
local density, offset = air.Density, air.Offset
at(286)
assert(air.Color.B > air.Color.R and air.Decay.B > air.Decay.R, "Dawn lacks cool mist")
local dawn = air.Color
at(963)
assert(air.Color ~= dawn and air.Glare < glare and not pool.Enabled)
at(1320)
assert(air.Color == base and air.Decay == decay and air.Glare == glare, "Afternoon lost the base art direction")
at(1570)
assert(air.Color.R - air.Color.B > 0.16 and air.Decay.B > air.Decay.R and air.Glare > glare,
	"Low sun needs warm air and a cooler opposite skyline")
at(1620)
local early = lit(detail)
assert(pool.Enabled and pool.Brightness > 0 and pool.Brightness < original)
local duskPool = pool.Brightness
at(1840)
local night = lit(detail)
assert(early > 0 and night > early and night <= 64)
assert(pool.Enabled and pool.Brightness == original and not pool.Shadows)
assert(air.Color.B - air.Color.R > 0.14 and air.Glare < glare / 2 and air.Decay ~= decay)
assert(air.Density == density and air.Offset == offset)
assert(grade.TintColor.B > grade.TintColor.R and math.abs(air.Haze - 1.62) < 0.001 and rays.Intensity == 0)
assert(detail.GateLantern.Material == r.Enum.Material.Neon)
assert(count(detail, "LaneLantern", r.Enum.Material.Neon) == 2)
assert(detail:GetAttribute("StreetscapePartCount") == 80)
local hall = detail.B_hq
assert(hall.HQShield.CFrame.Position.Y - hall.HQShield.Size.Y / 2 > hall.HallBeam.CFrame.Position.Y)
assert(hall.HQCanopy.CFrame.Position.Y - hall.HQCanopy.Size.Y / 2 > hall.EntryHeader.CFrame.Position.Y + 1)
for _, banner in hall:GetChildren() do
	if banner.Name ~= "HQBanner" then continue end
	for _, pane in hall:GetChildren() do
		if pane.Name == "Window" then
			assert(math.abs(banner.CFrame.Position.X - pane.CFrame.Position.X) > (banner.Size.X + pane.Size.X) / 2)
		end
	end
end
print("PASS  raised hall shield, clear panes, lit lane and 80-part street")
assert(count(gui, "HearthFlue") == 0 and lit(gui) == 0)
print(string.format("PASS  real level 14 town, %d panes lit at sunset, %d by night, unmodified source",early,night))
at(2160 * 666 + 1620)
assert(pool.Brightness == duskPool)
print("PASS  late base effects, dawn mist, noon, amber sun and blue night with one fading gate light")
-- A replacement scene may use the same name and class.
local otherAir = r.Instance.new("Atmosphere")
air.Parent = nil
otherAir.Name, otherAir.Parent = "Atmosphere", lighting
local otherColor, otherHaze = otherAir.Color, otherAir.Haze
at(1570)
assert(otherAir.Color == otherColor and otherAir.Haze == otherHaze, "A different scene lost its atmosphere")
otherAir:Destroy()
air.Parent = lighting
at(286)
assert(air.Color == dawn)
-- The first lane lamp crosses its threshold inside one cached shade.
-- Compare a continuous walk with entering the same street on that tick.
at(1612)
at(1613)
local walked = count(detail, "LaneLantern", r.Enum.Material.Neon)
at(963)
assert(count(detail,"LaneLantern",r.Enum.Material.Glass)==2)
assert(count(detail,"Window",r.Enum.Material.Glass) == freshGlass and lit(detail) == 0)
position.CurrentCamera.CFrame = street * r.CFrame.new(360,0,0)
at(0)
assert(count(detail,"HearthFlue")==0 and lit(detail)==0)
assert(pool.Enabled and pool.Brightness == original, "Departure left the original light disabled")
position.CurrentCamera.CFrame = street
at(1613)
local entered = count(detail, "LaneLantern", r.Enum.Material.Neon)
assert(walked == entered and entered == 1, string.format("Same evening, %d lamps walking and %d arriving", walked, entered))
print("PASS  one lane lamp on the same dusk tick, walking or arriving, and no writes to a replacement atmosphere")
at(0)
assert(lit(detail) == night)
local new = publication:Clone()
new.Parent = world
new:SetAttribute("PrivatePlayerGuiSource", nil)
details[home.id] = new
at(0)
assert(lit(detail) == 0 and lit(new) == night and count(world,"HearthFlue")==3)
for _, attr in { {"OwnerUserId", 199}, {"VisibilityLayer","Shell"}, {"VillageId", "other"}, {"PrivatePlayerGuiSource",true} } do
	local old = new:GetAttribute(attr[1])
	new:SetAttribute(attr[1], attr[2])
	at(0)
	assert(lit(new) == 0 and count(world,"HearthFlue") == 0)
	new:SetAttribute(attr[1], old)
	at(0)
	assert(lit(new) == night)
end
at(963)
local muted = new.GateLantern.FocalLight
assert(not muted.Enabled)
online = false
at(0)
assert(lit(new)==0 and count(world,"HearthFlue")==0)
assert(muted.Enabled and muted.Brightness == original)
muted.Enabled = false
online = true
at(0)
assert(lit(new)==night)
assert(not muted.Enabled and muted.Brightness == original)
stop()
assert(not callback and count(world,"HearthFlue") == 0 and lit(new)==0)
assert(not muted.Enabled and source.Enabled and source.Brightness == original)
print("PASS  hearth removal, replacement, ownership, range and teardown")

assert(world.Wilderness:FindFirstChild("SaltmarshBanks"),"Missing banks")
assert(world.Wilderness:FindFirstChild("SaltmarshHills"), "Missing hills")
assert(world.Wilderness:FindFirstChild("SaltmarshWoodland"),"Missing hill woodland")
local trunks, crowns, shaded, profiles = 0, 0, 0, {}
for _, part in world.Wilderness:GetChildren() do
	if part.Name == "TreeTrunk" then
		trunks += 1
		local p = part.CFrame.Position
		local relative = world.Wilderness.SaltmarshCauseway.StoneCrossing.CFrame:PointToObjectSpace(p)
		assert(math.abs(relative.X) >= 175 or math.abs(relative.Z) >= 165)
		assert(math.abs(p.Y - part.Size.X/2 + 1.05) < 0.01, "Tree floating above wilderness")
		assert(math.abs(part.CFrame.RightVector.Y) > 0.9999)
		for _, settlement in { home, other } do
			local x, z = math.abs(p.X - settlement.x * modules.Config.TILE_STUDS), p.Z - settlement.y * modules.Config.TILE_STUDS
			assert(math.max(x,math.abs(z)) >= modules.Config.WALL_HALF + 40, "Tree in a town")
			assert(x >= 116 or z < 0 or z >= modules.Config.WALL_HALF + 175, "Trunk on the battlefield")
		end
	elseif part.Name == "TreeCanopy" then
		assert(part.Shape == r.Enum.PartType.Ball and not part.CanCollide and not part.CanQuery)
		crowns += 1
		if part.CastShadow then shaded += 1 end
		profiles[math.round(part.Size.X/part.Size.Y * 100)] = true
	end
end
local shapes = 0
for _ in profiles do shapes += 1 end
assert(trunks > 15 and trunks * 3 == crowns and shaded > 0 and shaded <= trunks and shapes >= 6)
print(string.format("PASS  %d trees clear of towns and battlefields, %d crowns, %d shadows",trunks,crowns,shaded))

-- The triangular profile's ridge (+Z end) must coincide with a real ridge
-- beam, including annexes rotated away from world axes. At the other end,
-- the eave must meet a sloped panel. Part counts alone missed inverted ends.
local gables = 0
for _, building in new:GetChildren() do
	if not building:IsA("Model") then continue end
	local roofs, ridges = {}, {}
	for _, p in building:GetChildren() do
		if p.Name == "Ridge" then table.insert(ridges,p) end
		if p.Name == "Roof" then table.insert(roofs,p) end
	end
	for _, wedge in building:GetChildren() do
		if wedge.Name ~= "GableFill" then continue end
		local peak = wedge.CFrame:PointToWorldSpace(v(0,wedge.Size.Y/2,wedge.Size.Z/2))
		local foot = wedge.CFrame:PointToWorldSpace(v(0,-wedge.Size.Y/2,-wedge.Size.Z/2))
		local ridge, eave = false, false
		for _, beam in ridges do
			local p = beam.CFrame:PointToObjectSpace(peak)
			if math.abs(p.X)<0.02 and math.abs(p.Y)<0.02 and math.abs(p.Z)<beam.Size.Z/2 then ridge=true end
		end
		for _, panel in roofs do
			local p = panel.CFrame:PointToObjectSpace(foot)
			if math.abs(p.Y)<0.02 and math.abs(math.abs(p.X)-panel.Size.X/2)<0.02 and math.abs(p.Z)<panel.Size.Z/2 then eave=true end
		end
		assert(ridge and eave, "Gable misses ridge or eave: " .. building.Name)
		gables += 1
	end
end
assert(gables >= 13*4)
print(string.format("PASS  %d triangular gables meet both slopes and ridge", gables))

local chain = new.LanternChain
local lamp = new.GateLantern
local crown = false
for _, part in new:GetChildren() do
	if part.Name == "GateArchSegment" then
		local hook = part.CFrame:PointToObjectSpace(chain.CFrame.Position + v(0,chain.Size.Y/2,0))
		if math.abs(hook.X) <= part.Size.X/2 and math.abs(hook.Y) <= part.Size.Y/2 and math.abs(hook.Z)<=part.Size.Z/2 then
			crown = true
		end
	end
	if part.Name == "GateTower" or part.Name == "GateSkirt" or part.Name == "GateStringCourse" then
		assert(math.abs(part.CFrame.X - street.X) - part.Size.X / 2 >= 11)
	end
end
local gap = chain.CFrame.Y-chain.Size.Y/2 - (lamp.CFrame.Y+lamp.Size.Y/2)
assert(crown and gap >= 0 and gap < 0.1 and count(new,"LanternRim")==2)
assert(math.abs(chain.CFrame.Z-lamp.CFrame.Z)<0.01 and math.abs(chain.CFrame.X-lamp.CFrame.X)<0.01)
assert(lamp.CFrame.Y-lamp.Size.Y/2>12 and not lamp.CanCollide and not chain.CanCollide)
assert(new.GateWalkCap.CFrame.Y+new.GateWalkCap.Size.Y/2 >= new.GateBanner.CFrame.Y + new.GateBanner.Size.Y/2)
for _, shell in world.Settlements:GetChildren() do
	if shell:GetAttribute("VisibilityLayer") == "Shell" then
		assert(not shell:FindFirstChild("GateLantern") and shell:GetAttribute("VisualPartCount") <= 120)
		local post = shell.BannerPost
		assert(math.abs(post.CFrame.X-shell.GateWalk.CFrame.X)-post.Size.X/2>11)
	end
end
print("PASS  keystone, chain, lamp and public gate lane")
