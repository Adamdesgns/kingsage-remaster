--!strict
-- Run the real settlement, owner replication and table builders against Lune
-- instances. Stub only the game services, player record and event dispatch.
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
local players = { PlayerAdded = { Connect = noop }, PlayerRemoving = { Connect = noop }, GetPlayers = function() return {} end }
local services: any = { ReplicatedStorage = container, ServerStorage = r.Instance.new("Folder"), Players = players }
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
for _, name in { "WorldStyle", "SaltmarshRoad", "SettlementBuilder", "MerlinWayfarer", "CaptainElin", "WarTable" } do
	local file = "roblox/src/server/" .. name .. ".luau"
	modules[name] = luau.load(fs.readFile(file), { debugName = file, environment = env })()
end

local home = { id = "home", name = "Keep", kingdomId = "ours", x = 19, y = 33, isCapital = true, buildings = {}, stateVersion = 1 }
local other = { id = "away", name = "Coast", kingdomId = "theirs", x = 18, y = 44 }
local snapshot = { world = { villages = { other, home } } }
local function refresh()
	modules.SettlementBuilder.onState(player, snapshot, "ours")
	stateChanged(player)
end

local function check()
	local detail = assert(gui:FindFirstChild("SettlementDetail_home", true))
	assert(detail:GetAttribute("OwnerUserId") == player.UserId and detail:GetAttribute("VisibilityLayer") == "OwnerDetail")
	assert(not gui:FindFirstChild("SettlementDetail_away", true))
	assert(not world:FindFirstChild("Merlin", true) and not world:FindFirstChild("MeetMerlin", true), "Fog shell revealed Merlin")
	local merlin = assert(detail:FindFirstChild("Merlin"), "Missing Merlin in owner detail")
	local prompt = assert(merlin:FindFirstChild("MeetMerlin", true))
	local anchor = merlin.PrimaryPart
	assert(prompt.Parent == anchor and anchor.Name == "Mantle")
	assert(prompt.ObjectText == "Merlin")
	assert(prompt.KeyboardKeyCode == r.Enum.KeyCode.E and prompt.GamepadKeyCode == r.Enum.KeyCode.ButtonX)
	assert(prompt.ClickablePrompt and prompt.HoldDuration == 0 and not prompt.RequiresLineOfSight)
	local at, reach = anchor.CFrame.Position, prompt.MaxActivationDistance
	local tableModel = assert(detail:FindFirstChild("WarTable"))
	local street = assert(detail:FindFirstChild("StreetMain"))
	local paving = street.CFrame.Y + street.Size.Y / 2
	local fromGate = v(street.CFrame.X, paving + 3, at.Z)
	assert((at - fromGate).Magnitude < reach - 1 and at.Z < detail.GateSpawn.CFrame.Z and at.Z > tableModel.TableTop.CFrame.Z)
	-- Follow the real centre lane and both wheel ruts from the first
	-- arrival and a later gate respawn. A 16 stud/s walk is a test speed.
	local arrival = modules.Config.WALL_HALF - 40
	for _, lane in { -2, 0, 2 } do
		local here = fromGate + v(lane, 0, 0)
		local span = 2 * math.sqrt(math.max(0, reach^2 - (at-here).Magnitude^2))
		assert(span >= 14, string.format("Merlin is reachable for only %.2f studs on lane %d",span,lane))
		assert(here.Z + span/2 < street.CFrame.Z + arrival and street.CFrame.Z + arrival < detail.GateSpawn.CFrame.Z)
		if lane == 0 then assert(span / 16 > 1, "Less than a second to meet Merlin") end
	end
	assert(reach == 11.5 and prompt.ActionText == "Learn magic")
	local prompts, merlins = 0, 0
	for _, item in gui:GetDescendants() do
		if item.Name == "Merlin" then merlins += 1 end
		if not item:IsA("ProximityPrompt") then continue end
		if item.Name == "MeetMerlin" then
			prompts += 1
		else
			local holder = item.Parent
			local otherAnchor = if holder:IsA("Model") then holder.PrimaryPart else holder
			assert((at - otherAnchor.CFrame.Position).Magnitude > reach + item.MaxActivationDistance, "Prompt overlap with " .. item.Name)
		end
	end
	assert(merlins == 1 and prompts == 1)
	local parts, lights = 0, 0
	for _, item in merlin:GetDescendants() do
		if item:IsA("PointLight") then
			assert(not item.Shadows and item.Parent == merlin.Amber)
			lights += 1
		elseif item:IsA("BasePart") then
			parts += 1
			assert(item.Anchored and not item.CanCollide and not item.CanTouch and not item.CanQuery)
			local x = item.CFrame.X - street.CFrame.X
			assert(x >= 4 and x < 10, "Merlin should leave clear lanes for the player and villagers")
		else
			assert(item == prompt, "Unexpected Merlin child " .. item.Name)
		end
	end
	assert(parts == merlin:GetAttribute("VisualPartCount") and parts <= merlin:GetAttribute("VisualPartBudget") and parts <= 32)
	assert(lights == 1 and merlin.Amber.Material == r.Enum.Material.Neon and merlin:FindFirstChild("BeardLock"))
	local staff = merlin.RowanStaff
	assert(math.abs(staff.CFrame.Y - staff.Size.Y / 2 - paving) < 0.01)
	local grip = staff.CFrame:PointToObjectSpace(merlin.Grip.CFrame.Position)
	assert(math.abs(grip.X) + math.abs(grip.Z) < 0.01 and math.abs(grip.Y) < staff.Size.Y / 2)
	local cover, hand = merlin.LeatherCover, merlin.BookHand
	local offset = cover.CFrame:PointToObjectSpace(hand.CFrame.Position)
	assert(math.abs(offset.X) <= cover.Size.X / 2 and offset.Y < -cover.Size.Y / 2)
	assert(offset.Y + hand.Size.Y / 2 > -cover.Size.Y / 2, "Book has no support")
	assert(offset.Z + hand.Size.Z / 2 > cover.Size.Z / 2, "Hand disappears into the cover")
	assert(merlin.HoodFold.Shape == r.Enum.PartType.Ball and merlin:FindFirstChild("Brow"))
	return parts
end

for level = 0, 20 do
	for _, building in modules.Buildings.ORDER do home.buildings[building] = level end
	home.stateVersion += 1
	refresh()
	refresh()
	print(string.format("PASS  Merlin at level %d, %d parts, one private prompt, gate approach and staff grip", level, check()))
end
home.kingdomId = "theirs"
refresh()
assert(not gui:FindFirstChild("MeetMerlin", true), "Previous owner kept Merlin")
print("PASS  Merlin leaves with revoked owner detail")

-- The public story has one entrance on the existing blade. Even a
-- traveller without private detail can read it from the road on foot.
local landmarks = r.Instance.new("Folder")
assert(modules.SaltmarshRoad.build({
	{ id = "village-1-capital", x = 19, y = 33 }, { id = "village-freehold-3", x = 18, y = 44 },
}, landmarks))
local crossing = landmarks.SaltmarshCauseway
local blade = crossing.FerrymansChair.OarBlade
local approach = crossing.StoneCrossing.CFrame:PointToWorldSpace(v(0, 3, -39))
local prompts = 0
for _, item in landmarks:GetDescendants() do
	assert(item:GetAttribute("OwnerUserId") == nil and item:GetAttribute("Level") == nil)
	if item:IsA("ProximityPrompt") then
		prompts += 1
		assert(item.Name == "ReadOar" and item.Parent == blade and item.ClickablePrompt and item.HoldDuration == 0)
		assert((approach - blade.CFrame.Position).Magnitude < item.MaxActivationDistance)
	end
end
assert(prompts == 1 and not landmarks:FindFirstChild("Merlin", true))
assert(not gui:FindFirstChild("ReadOar", true))
print("PASS  one reachable ReadOar on the public blade without Merlin, private levels or competing prompts")
