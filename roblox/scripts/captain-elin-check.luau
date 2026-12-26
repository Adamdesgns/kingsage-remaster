--!strict
-- Exercise the real private settlement, War Table and NPC publication path.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local v = r.Vector3.new
local modules: any = {
	Buildings = require("../src/shared/Buildings"), Config = require("../src/shared/Config"),
	MarketRowSpec = require("../src/shared/MarketRowSpec"), MarchPath = require("../src/shared/MarchPath"),
}
local villagers = require("../src/shared/VillagerSpec")
local function noop() end
local changed: any
modules.WorldSession = { StateChanged = { Event = { Connect = function(_, fn) changed = fn end } } }
local container: any = { MerlinWayfarer = "MerlinWayfarer", CaptainElin = "CaptainElin" }
function container:WaitForChild(key) return if key == "WorldShared" then self else key end
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local services = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"), Players = players }
local world, gui = r.Instance.new("Folder"), r.Instance.new("PlayerGui")
local player = { Parent = players, UserId = 102, Name = "Guard", FindFirstChildOfClass = function(_, key)
	return if key == "PlayerGui" then gui else nil
end }
local env = {
	CFrame = r.CFrame, Vector3 = r.Vector3, Vector2 = r.Vector2, UDim2 = r.UDim2, Color3 = r.Color3, Enum = r.Enum,
	Instance = r.Instance, workspace = world, game = { GetService = function(_, key) return services[key] end },
	script = { Parent = container }, require = function(key) return assert(modules[key], key) end, print = noop,
	task = { spawn = noop, defer = function(fn, ...) fn(...) end },
}
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "home", name = "Court", kingdomId = "ours", x = 19, y = 33, isCapital = true, buildings = {}, stateVersion = 1 }
local away = { id = "away", name = "Hill", kingdomId = "theirs", x = 17, y = 45 }
local snapshot = { world = { villages = { away, home } } }
local function refresh()
	modules.SettlementBuilder.onState(player, snapshot, "ours")
	changed(player)
end

-- Conservative extents, including tilted pieces and the shield rim.
local function bounds(part)
	local at, half = part.CFrame, part.Size * 0.5
	local radius = at.XVector:Abs() * half.X + at.YVector:Abs() * half.Y + at.ZVector:Abs() * half.Z
	return at.Position - radius, at.Position + radius
end

-- The scorched pair in Afterlight hangs above the street-side course.
-- Collision, the public shell and the original detail budget stay fixed.
local function checkHooks(detail, center)
	local rail = assert(detail:FindFirstChild("LampRail"), "missing Afterlight rail")
	local tower, cost = nil, 0
	for _, part in detail:GetChildren() do
		if part.Name == "GateTower" and part.CFrame.X > center.X then tower = part end
		if part.Name == "Merlon" then cost += 1 end
		if not part:GetAttribute("LampHook") then continue end
		cost += 1
		local a, b = bounds(part)
		assert(part.Anchored and part:GetAttribute("Decorative") and not part.CanCollide
			and not part.CanTouch and not part.CanQuery and not part.CastShadow)
		assert(a.X - center.X > 11 and a.Y > 5.45 and b.Y < 9 and #part:GetChildren() == 0)
	end
	assert(cost == 129, "owner hook and merlon budget changed")
	assert(tower and not world:FindFirstChild("LampRail", true))
	local near = bounds(tower)
	local _, back = bounds(rail)
	assert(back.Z >= near.Z and back.Z - near.Z < .1)
	local function joined(part, other)
		local a, b = bounds(part)
		local lo, hi = bounds(other)
		assert(a.X <= hi.X and a.Y <= hi.Y and a.Z <= hi.Z and b.X >= lo.X and b.Y >= lo.Y and b.Z >= lo.Z, part.Name)
	end
	joined(detail.OakArm, rail)
	joined(detail.AshArm, rail)
	joined(detail.WholeHook, detail.OakArm)
	joined(detail.HookBend, detail.WholeHook)
	joined(detail.PolishedTip, detail.HookBend)
	joined(detail.BurnedHook, detail.AshArm)
	joined(detail.Scorch, rail)
	assert(detail.BurnedHook.Size.Y < detail.WholeHook.Size.Y * .6)
	assert(detail.BurnedHook.CFrame.X > detail.WholeHook.CFrame.X + 2)
	assert(detail.BurnedHook.Color ~= detail.WholeHook.Color)
	-- Sightlines from the lane. Decorative parts cannot be raycast in
	-- Roblox, so also test their visible boxes between the eye and each iron.
	local eye = center + v(0, 4.5, modules.Config.WALL_HALF - 26)
	local targets = { detail.WholeHook, detail.BurnedHook, detail.PolishedTip }
	return function(part, a, b)
		if b.Z < eye.Z or b.Y < eye.Y or b.X < eye.X or part.Transparency == 1 then return end
		for _, target in targets do
			local stop = target.CFrame.Position
			if part == target or a.Z > stop.Z or a.Y > stop.Y or a.X > stop.X then continue end
			-- The three sightlines run in the positive direction on every axis.
			local enter, leave = (a-eye)/(stop-eye), (b-eye)/(stop-eye)
			assert(math.max(0, enter.X, enter.Y, enter.Z) > math.min(1, leave.X, leave.Y, leave.Z),
				part.Name .. " obscures " .. target.Name .. " from the gate court")
		end
	end
end

local function check()
	local detail = assert(gui:FindFirstChild("SettlementDetail_home", true))
	assert(detail:GetAttribute("OwnerUserId") == player.UserId and detail:GetAttribute("VisibilityLayer") == "OwnerDetail")
	assert(not gui:FindFirstChild("SettlementDetail_away", true))
	assert(not world:FindFirstChild("CaptainElin", true) and not world:FindFirstChild("TrainDefense", true))
	local elin = assert(detail:FindFirstChild("CaptainElin"), "War Table failed to publish Elin")
	local prompt = assert(elin:FindFirstChild("TrainDefense", true))
	assert(prompt.Parent == elin.PrimaryPart and prompt.Parent == elin.Breastplate)
	assert(prompt.ObjectText == "Captain Elin" and prompt.ActionText == "Defend Ring Fort")
	assert(prompt.KeyboardKeyCode == r.Enum.KeyCode.E and prompt.GamepadKeyCode == r.Enum.KeyCode.ButtonX)
	assert(prompt.ClickablePrompt and prompt.HoldDuration == 0 and not prompt.RequiresLineOfSight)
	local anchor, reach = elin.PrimaryPart.CFrame.Position, prompt.MaxActivationDistance
	local street = detail.StreetMain
	local paving = street.CFrame.Y + street.Size.Y / 2
	local center = v(street.CFrame.X, 0, street.CFrame.Z)
	local sightline = checkHooks(detail, center)
	local lane = v(center.X, paving + 3, anchor.Z)
	local arrival = center + v(0, 6, modules.Config.WALL_HALF - 40)
	assert((lane - anchor).Magnitude + 1 < reach, "A straight walk down the road missed Elin")
	assert((arrival - anchor).Magnitude > reach and (arrival - anchor).Magnitude < reach + 6)
	assert(anchor.Z < arrival.Z and arrival.Z < detail.GateSpawn.CFrame.Z)
	assert(elin.Breastplate.CFrame.ZVector:Dot((arrival - anchor).Unit) > 0.9, "Elin turned away from arrivals")
	assert(detail:FindFirstChild("MeetMerlin", true) and detail:FindFirstChild("TablePrompt", true))

	local lo, hi = v(math.huge, math.huge, math.huge), v(-math.huge, -math.huge, -math.huge)
	local parts, boots, prompts, captains = 0, 0, 0, 0
	for _, item in elin:GetDescendants() do
		if item == prompt then continue end
		assert(item:IsA("BasePart") and item.Anchored and not item.CanCollide and not item.CanTouch and not item.CanQuery)
		local a, b = bounds(item)
		lo, hi = lo:Min(a), hi:Max(b)
		parts += 1
		if item.Name == "Boot" then
			boots += 1
			assert(math.abs(a.Y - paving) < 0.01, "Boot off the paving")
		end
	end
	assert(boots == 2 and parts == elin:GetAttribute("VisualPartCount") and parts <= elin:GetAttribute("VisualPartBudget") and parts <= 26)
	assert(lo.X > center.X - 10 and hi.X < center.X - 4, "Elin obstructs the main lane")
	assert(lo.Y >= paving - 0.01 and hi.Y < paving + 6.5)
	assert(elin.ShieldRim.Shape == r.Enum.PartType.Cylinder and elin.ShieldBoss and elin.Braid)
	local pin = elin.HingePin.CFrame.Position
	for _, leaf in { elin.HingeLeaf, elin.BentHinge } do
		local offset = leaf.CFrame:PointToObjectSpace(pin)
		assert(math.abs(math.abs(offset.X) - leaf.Size.X / 2) < 0.01 and math.abs(offset.Y) + math.abs(offset.Z) < 0.01, "Hinge separated")
	end
	assert(elin.HingeLeaf.CFrame.XVector:Dot(elin.BentHinge.CFrame.XVector) < 0.8, "The hinge must stay bent")
	local grip = elin.Glove.CFrame:PointToObjectSpace(elin.HingeLeaf.CFrame.Position):Abs()
	assert(grip.X < elin.Glove.Size.X / 2 and grip.Y < elin.Glove.Size.Y / 2 and grip.Z < elin.Glove.Size.Z / 2)

	for _, item in detail:GetDescendants() do
		if item.Name == "CaptainElin" then captains += 1 end
		if item:IsA("ProximityPrompt") then
			if item.Name == "TrainDefense" then
				prompts += 1
			else
				local owner = if item.Parent:IsA("Model") then item.Parent.PrimaryPart else item.Parent
				assert((anchor - owner.CFrame.Position).Magnitude > reach + item.MaxActivationDistance, "Prompt competes with " .. item.Name)
			end
		elseif item:IsA("BasePart") and item.Parent ~= elin then
			local a, b = bounds(item)
			sightline(item, a, b)
			assert(b.Y <= paving + 0.01 or a.Y > hi.Y or b.X < lo.X or a.X > hi.X or b.Z < lo.Z or a.Z > hi.Z,
				"Elin intersects " .. item.Name)
		end
	end
	assert(prompts == 1 and captains == 1)
	-- Each villager and carried load must clear Elin even at the closest
	-- point on a market crossing. All four walkers share the same loop.
	local route = villagers.route(1)
	local foot = v(anchor.X, 0, anchor.Z) - center
	for i, point in route do
		local following = route[i % #route + 1]
		local a, b = v(point.x, 0, point.z), v(following.x, 0, following.z)
		local d = b - a
		local near = a + d * math.clamp((foot - a):Dot(d) / d:Dot(d), 0, 1)
		assert((foot - near).Magnitude > 6, "Villager crossing too close to Elin")
	end
end

-- Exercise every real level, including the 21–30 states above the visual
-- growth cap. Read each maximum from the economy instead of copying a list.
local caps, maximum = {}, 0
local economy = fs.readFile("packages/game-core/src/economy.ts")
for _, id in modules.Buildings.ORDER do
	local cap = assert(tonumber(economy:match('id: "' .. id .. '"[^\n]-maxLevel: (%d+)')), id)
	caps[id] = cap
	maximum = math.max(maximum, cap)
end
for level = 0, maximum do
	for _, id in modules.Buildings.ORDER do home.buildings[id] = math.min(level, caps[id]) end
	home.stateVersion += 1
	refresh()
	changed(player)
	check()
end
print(string.format("PASS  Elin, levels 0–%d, one owner prompt, walk-up, paving, hinge, lanes and structure clearance", maximum))
home.kingdomId = "theirs"
refresh()
assert(not gui:FindFirstChild("CaptainElin", true) and not gui:FindFirstChild("TrainDefense", true))
assert(not gui:FindFirstChild("LampRail", true))
print("PASS  the two Afterlight hooks fit the gate, clear the lane and retire with Elin and the defense prompt")
