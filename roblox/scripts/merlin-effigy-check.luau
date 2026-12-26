--!strict
-- Real owner geometry, ViewportFrame, parts, and camera. Lune has no rendered
-- views or TweenService, so project landmarks and inspect the tween targets.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local r = require("@lune/roblox")
local new, cf, v = r.Instance.new, r.CFrame.new, r.Vector3.new

local tweens, modules = {}, {}
local services = {
	Lighting = {},
	GuiService = { ReducedMotionEnabled = false },
	TweenService = { Create = function(_, item, info, goal)
		return { Play = function()
			table.insert(tweens, { item = item, info = info, goal = goal })
		end }
	end },
}
local env = {
	game = { GetService = function(_, name) return assert(services[name], name) end },
	script = { Parent = { WaitForChild = function(_, name) return name end } },
	require = function(name) return assert(modules[name], name) end,
	CFrame = r.CFrame, Vector3 = r.Vector3, Color3 = r.Color3, Enum = r.Enum, UDim2 = r.UDim2,
	Instance = r.Instance,
	TweenInfo = { new = function(duration, style, direction, repeats, reverses)
		assert((repeats or 0) == 0 and not reverses and duration > 0 and duration < 1, "Pulse must settle once")
		return { duration = duration, style = style, direction = direction }
	end },
}
local function loadModule(path)
	return luau.load(fs.readFile(path), { debugName = path, environment = env })()
end
modules.WorldStyle = loadModule("roblox/src/server/WorldStyle.luau")
local wayfarer = loadModule("roblox/src/server/MerlinWayfarer.luau")
local effigy = loadModule("roblox/src/client/MerlinEffigy.luau")
local frame = new("Frame")
frame.Size = r.UDim2.fromOffset(78, 86)
frame.ZIndex = 7
local border = new("UIStroke")
border.Parent = frame
effigy.mount(frame, nil, true)
effigy.mount(frame, new("Model"), true)
assert(#frame:GetChildren() == 1 and #tweens == 0)

local function checkView(view, source, casting)
	assert(view:IsA("ViewportFrame") and view.Size == r.UDim2.fromScale(1, 1))
	assert(view.BackgroundTransparency == 1 and view.ZIndex == frame.ZIndex)
	assert(view.LightDirection.Z < -0.5 and view.LightColor.R > view.LightColor.B)
	local camera = assert(view:FindFirstChildOfClass("Camera"))
	-- Lune writes CurrentCamera but cannot read the property back directly.
	local xml = r.serializeModel({ view }, true)
	local ref = assert(xml:match('<Ref name="CurrentCamera">([^<]+)</Ref>'))
	assert(ref == xml:match('<Item class="Camera" referent="([^"]+)"'), "Wrong local camera")
	local parts = 0
	for _, item in view:GetDescendants() do
		if item == camera then continue end
		assert(item:IsA("BasePart") and item.Parent == view, "Non-geometry in portrait: " .. item.Name)
		assert(item.Anchored and not item.CanQuery and not item.CanCollide and not item.CanTouch)
		assert(item.Transparency < 1 and item.LocalTransparencyModifier < 1 and not item:IsDescendantOf(source))
		parts += 1
	end
	assert(parts == source:GetAttribute("VisualPartCount") + (if casting then 1 else 0))
	assert(view.Amber ~= source.Amber and view.Amber.Material == r.Enum.Material.Neon)
	assert(view:FindFirstChild("RowanStaff") and view:FindFirstChild("Grip"))
	assert(not view:FindFirstChild("Hidden") and not view:FindFirstChild("Private"))
	-- Actual perspective projection at target aspect ratio. Both eyes, the
	-- book and the entire expanded pulse must stay inside the portrait.
	local focal = 43 / math.tan(math.rad(camera.FieldOfView / 2))
	for _, item in view:GetChildren() do
		if not table.find({ "Eye", "Face", "Amber", "LeatherCover", "Grip", "AmberPulse" }, item.Name) then continue end
		local point = camera.CFrame:PointToObjectSpace(item.CFrame.Position)
		local depth = -point.Z
		local width = item.Size.X * (if item.Name == "AmberPulse" then 2.3 else 1)
		local x, y = 39 + focal * point.X / depth, 43 - focal * point.Y / depth
		local radius = focal * width * 0.5 / depth
		assert(depth > 0 and x - radius > 0 and x + radius < 78 and y - radius > 0 and y + radius < 86, item.Name .. " clipped")
		if item.Name == "Face" then assert(radius * 2 >= 18 and point.Z > -10.5) end
	end
end

for _, origin in { cf(), cf(-810, 15, 725) * r.CFrame.Angles(0, math.rad(133), 0) } do
	local detail = new("Model")
	wayfarer.build(detail, origin)
	local source = detail.Merlin
	for _, item in source:GetChildren() do
		-- Lune omits the non-replicated default used by the engine.
		if item:IsA("BasePart") then item.LocalTransparencyModifier = 0 end
	end
	local hidden = new("Part")
	hidden.Name, hidden.Transparency, hidden.Parent = "Hidden", 1, source
	local private = new("Part")
	private.Name, private.LocalTransparencyModifier, private.Parent = "Private", 1, source
	local scriptChild = new("LocalScript")
	scriptChild.Parent = source.Face
	local before = r.serializeModel({ detail }, true)
	effigy.mount(frame, source, false)
	local idle = assert(frame:FindFirstChild("MerlinPortrait"))
	checkView(idle, source, false)
	assert(#tweens == 0 and not idle:FindFirstChild("AmberPulse"))
	local rest = idle.Ambient
	-- The preference can change between casts without reloading the module.
	services.GuiService.ReducedMotionEnabled = true
	effigy.mount(frame, source, true)
	local still = assert(frame:FindFirstChild("MerlinPortrait"))
	assert(#tweens == 0 and not still:FindFirstChild("AmberPulse"), "Pulse during reduced motion")
	assert(still.Ambient == rest and still:FindFirstChild("Face"))
	checkView(still, source, false)
	services.GuiService.ReducedMotionEnabled = false
	effigy.mount(frame, source, true)
	local cast = assert(frame:FindFirstChild("MerlinPortrait"))
	assert(cast ~= idle and cast ~= still and #frame:GetChildren() == 2 and border.Parent == frame)
	checkView(cast, source, true)
	assert(#tweens == 2 and cast.Ambient.R > rest.R and cast.Ambient.B < rest.B)
	local halo = cast.AmberPulse
	assert(halo.CFrame == cast.Amber.CFrame and halo.Color == cast.Amber.Color)
	assert(tweens[1].item == halo and tweens[1].goal.Size.X > halo.Size.X * 2 and tweens[1].goal.Transparency == 1)
	assert(tweens[2].item == cast and tweens[2].goal.Ambient == rest)
	assert(r.serializeModel({ detail }, true) == before, "Portrait changed the owner model")
	assert(source:FindFirstChild("MeetMerlin", true) and source.Amber.FocalLight and scriptChild.Parent == source.Face)
	effigy.mount(frame, nil, false)
	assert(#frame:GetChildren() == 1 and border.Parent == frame)
	table.clear(tweens)
	print("PASS  private Merlin portrait, projected face and staff, reduced and regular casts, remount and removal")
end
