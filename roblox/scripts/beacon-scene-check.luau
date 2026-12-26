--!strict
-- Exercise the actual glass, camera and stonework in Lune. Project the
-- landmarks mathematically, without pretending that this is rendered footage.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local r = require("@lune/roblox")
local tweens = {}
local gui = { ReducedMotionEnabled = false }
local tweenService = { Create = function(_, item, duration, goal)
	return { Play = function()
		assert(duration > 0 and duration < 1, "Expected a short, finite spell")
		table.insert(tweens, { item = item, goal = goal })
	end }
end }
local scene = luau.load(fs.readFile("roblox/src/client/BeaconScene.luau"), { environment = {
	game = { GetService = function(_, name)
		if name == "GuiService" then return gui end
		assert(name == "TweenService")
		return tweenService
	end },
	Instance = r.Instance, CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2,
	UDim = r.UDim, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	ColorSequence = r.ColorSequence, ColorSequenceKeypoint = r.ColorSequenceKeypoint,
	TweenInfo = { new = function(seconds, _, _, repeatCount)
		assert((repeatCount or 0) == 0)
		return seconds
	end },
} })()

local function check(width: number)
	local parent = r.Instance.new("Frame")
	parent.Size = r.UDim2.fromOffset(width, 136)
	local border = r.Instance.new("UIStroke")
	border.Parent = parent
	local maxParts = 0
	local idle
	-- A player may change motion settings without leaving the chapter.
	for _, cast in {
		{ id = "unlit" }, { id = "oak" }, { id = "oak", still = true },
		{ id = "ash", still = true }, { id = "ash" }, { id = "unknown" }, { id = "unlit" },
	} do
		local trial = cast.id
		gui.ReducedMotionEnabled = cast.still == true
		table.clear(tweens)
		local lit = if trial == "unlit" then nil else trial
		local points = scene.mount(parent, lit)
		assert(#parent:GetChildren() == 2 and border.Parent == parent, "Remount changed unrelated UI or leaked a view")
		local sky = parent.PendragonBeacon
		local view = sky.TheMarches
		assert(sky.ClipsDescendants and sky:FindFirstChild("Moon") and sky:FindFirstChildOfClass("UIGradient"))
		assert(view.BackgroundTransparency == 1 and view.Size == r.UDim2.fromScale(1, 1))
		local camera = view:FindFirstChildOfClass("Camera")
		local xml = r.serializeModel({ view }, true)
		-- Lune can serialize this reference even where it has no property getter.
		assert(camera and xml:match('<Ref name="CurrentCamera">([^<]+)</Ref>') == xml:match('<Item class="Camera" referent="([^"]+)"'))
		local focal = 68 / math.tan(math.rad(camera.FieldOfView / 2))
		local function project(point)
			local p = camera.CFrame:PointToObjectSpace(point)
			assert(p.Z < 0, "Camera faces away from the tower")
			return width / 2 - p.X * focal / p.Z, 68 + p.Y * focal / p.Z
		end
		local function inFrame(pose, size)
			for _, x in { -0.5, 0.5 } do
				for _, y in { -0.5, 0.5 } do
					for _, z in { -0.5, 0.5 } do
						local u, w = project(pose:PointToWorldSpace(r.Vector3.new(x * size.X, y * size.Y, z * size.Z)))
						assert(u >= 0 and u < width and w >= 0 and w < 136, "Landmark clipped")
					end
				end
			end
		end
		local parts, flames, effects = 0, 0, 0
		for _, item in view:GetDescendants() do
			if item == camera then continue end
			assert(item:IsA("BasePart") and item.Parent == view and item.Anchored)
			assert(not item.CanCollide and not item.CanTouch and not item.CanQuery)
			parts += 1
			if item.Name:find("Spark") or item.Name:find("Glow") then effects += 1 end
			if item.Name:find("Flame") then
				flames += 1
				assert(item.Name == trial .. "Flame" and item.Material == r.Enum.Material.Neon)
				inFrame(item.CFrame, item.Size)
			end
		end
		assert(parts <= 88, "Beacon diorama exceeded its mobile geometry budget")
		maxParts = math.max(maxParts, parts)
		assert(view:FindFirstChild("Fir") and view:FindFirstChild("Rampart") and view:FindFirstChild("DistantRidge"))
		for _, landmark in { view.Mast, view.Pennant, view.oakRim, view.ashRim, view.Gate, view.Crown } do
			inFrame(landmark.CFrame, landmark.Size)
		end
		local oak, oy = project(view.oakRim.CFrame.Position)
		local ash, ay = project(view.ashRim.CFrame.Position)
		local center = project(view.Crown.CFrame.Position)
		assert(oak < center - 50 and ash > center + 50 and math.abs(center - width / 2) < 0.5)
		assert(math.abs(oy - ay) < 0.5 and oy > 45 and oy < 90)
		for _, name in { "oak", "ash" } do
			local u, w = project(view[name .. "Rim"].CFrame.Position)
			local aim = points[name]
			assert(math.abs(aim.X + width / 2 - u) < 0.1 and math.abs(aim.Y - w) < 0.1)
			assert(u >= 32 and u + 32 < width and w >= 32 and w + 62 <= 136, "Tap zone clipped")
		end
		local active = trial == "oak" or trial == "ash"
		local expected = if active and not gui.ReducedMotionEnabled then 4 else 0
		assert(#tweens == expected and effects == expected, "Flare must follow the current motion setting")
		assert(flames == (if active then 4 else 0), "A lit beacon must keep its four static flames")
		for _, name in { "oak", "ash" } do
			assert((view[name .. "Rim"].Material == r.Enum.Material.Neon) == (name == trial))
		end
		for _, tween in tweens do
			assert(tween.item.Parent == view and tween.goal.Transparency == 1)
			if tween.item.Name == trial .. "Glow" then
				assert(tween.goal.Size.X > tween.item.Size.X)
				inFrame(tween.item.CFrame, tween.goal.Size)
			else
				assert(tween.item.Name == trial .. "Spark" and tween.goal.CFrame.Y > tween.item.CFrame.Y)
				inFrame(tween.goal.CFrame, tween.item.Size)
			end
		end
		if not active then
			idle = idle or xml
			assert(xml == idle, "Unlit scene retained a previous cast")
		end
	end
	print(string.format("PASS  Pendragon %dx136, both beacons projected, reduced and regular casts, clean reset, %d parts at peak", width, maxParts))
end

-- Narrow and wide phones with 52px total frame margins, plus the widest card.
for _, width in { 320 - 52, 390 - 52, 430 } do check(width) end
