--!strict
-- The player's window onto the realm: HUD (resources, queues and marches with
-- display-only countdowns from server timestamps), toasts, the war table's
-- overhead command view with its Village and War tabs, and honest failure
-- states (holding scene, reconnect banner, outdated-version gate). Nothing
-- here is authoritative.
--
-- Fog rule (spec §4): foreign villages arrive from the world server with their
-- resources, buildings and army zeroed. NOTHING in this file may display those
-- zeroed fields as if they were observations — a neighbour's real strength is
-- only ever read out of a scout report the player earned.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- The expanded Roblox PlayerList is the large avatar card that covered the
-- settlement in the first visual run. This game already presents identity and
-- realm state in its own HUD, so disable that one CoreGui surface only. CoreGui
-- may not be registered on the first client tick, hence the bounded retry.
task.spawn(function()
	for attempt = 1, 8 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then
			return
		end
		task.wait(math.min(0.1 * (2 ^ (attempt - 1)), 1))
	end
end)

local shared = ReplicatedStorage:WaitForChild("WorldShared")
local Buildings = require(shared:WaitForChild("Buildings"))
local BattleConfig = require(shared:WaitForChild("BattleConfig"))
local TimeUtil = require(shared:WaitForChild("TimeUtil"))
-- Sibling module: with init.client.luau, Rojo makes this folder the LocalScript
-- and everything beside it a child of that script.
local BattleScene = require(script:WaitForChild("BattleScene"))
local FieldTap = require(script:WaitForChild("FieldTap"))
local PracticeSiege = require(script:WaitForChild("PracticeSiege"))
local Celebration = require(script:WaitForChild("Celebration"))
local PrivateDelivery = require(script:WaitForChild("PrivateDelivery"))
local Paddock = require(script:WaitForChild("Paddock"))
local SmithyWork = require(script:WaitForChild("SmithyWork"))
local Villagers = require(script:WaitForChild("Villagers"))
local MarchBriefing = require(shared:WaitForChild("MarchBriefing"))
local Herald = require(script:WaitForChild("Herald"))
local MarchColumns = require(script:WaitForChild("MarchColumns"))
local MarchMap = require(script:WaitForChild("MarchMap"))
local MerlinCouncil = require(script:WaitForChild("MerlinCouncil"))
local MerlinStory = require(script:WaitForChild("MerlinStory"))
local OrderFeedback = require(shared:WaitForChild("OrderFeedback"))

local remotes = ReplicatedStorage:WaitForChild("WorldRemotes")
local stateSync = remotes:WaitForChild("StateSync") :: RemoteEvent
local enterTable = remotes:WaitForChild("EnterTable") :: RemoteEvent
local queueCommand = remotes:WaitForChild("QueueCommand") :: RemoteFunction
local toastRemote = remotes:WaitForChild("Toast") :: RemoteEvent

-- latest world data
local latest: { snapshot: any?, status: string, clockOffset: number, outdated: boolean, sessionError: string? } = {
	snapshot = nil,
	status = "connecting",
	clockOffset = 0,
	outdated = false,
	sessionError = nil,
}

-- Secure owner-detail renderer ------------------------------------------------
-- Declared before prompt hooks so rebuilt private detail respects table mode.
local inTableView = false
--
-- Workspace contains only fixed, fog-safe village shells. The server places a
-- detailed source model under this player's private PlayerGui only; this client
-- clones that source locally into Workspace. Other clients never receive the
-- model, its Level attributes, geometry, or prompts.
type ShellPartState = {
	localTransparency: number,
	canCollide: boolean,
	canTouch: boolean,
	canQuery: boolean,
	castShadow: boolean,
}

local shellPartState: { [BasePart]: ShellPartState } = {}
local shellSurfaceState: { [SurfaceGui]: boolean } = {}
local localDetails: { [string]: Model } = {}
local watchedShells: { [Model]: boolean } = {}
local settlementsFolder: Folder? = nil
local localCommandFeedback: ((any) -> ())? = nil
local requestOpenLocalTable: ((any) -> ())? = nil

-- Countdowns use Roblox's synced server clock plus the world-server offset,
-- NEVER the device clock (a wrong phone clock must not bend timers).
local function nowServerSeconds(): number
	return workspace:GetServerTimeNow() + latest.clockOffset
end

local function refreshSmithy()
	local online = latest.status == "online" and not latest.outdated
	SmithyWork.update(if online then latest.snapshot else nil, localDetails, player.UserId, nowServerSeconds)
end

local function setShellVisible(shell: Model, visible: boolean)
	for _, descendant in shell:GetDescendants() do
		if descendant:IsA("BasePart") then
			local original = shellPartState[descendant]
			if not original then
				original = {
					localTransparency = descendant.LocalTransparencyModifier,
					canCollide = descendant.CanCollide,
					canTouch = descendant.CanTouch,
					canQuery = descendant.CanQuery,
					castShadow = descendant.CastShadow,
				}
				shellPartState[descendant] = original
			end
			if visible then
				descendant.LocalTransparencyModifier = original.localTransparency
				descendant.CanCollide = original.canCollide
				descendant.CanTouch = original.canTouch
				descendant.CanQuery = original.canQuery
				descendant.CastShadow = original.castShadow
			else
				descendant.LocalTransparencyModifier = 1
				descendant.CanCollide = false
				descendant.CanTouch = false
				descendant.CanQuery = false
				descendant.CastShadow = false
			end
		elseif descendant:IsA("SurfaceGui") then
			if shellSurfaceState[descendant] == nil then
				shellSurfaceState[descendant] = descendant.Enabled
			end
			descendant.Enabled = visible and shellSurfaceState[descendant] == true
		end
	end
end

local function refreshShell(villageId: string)
	local folder = settlementsFolder
	if not folder then
		return
	end
	local visible = localDetails[villageId] == nil
	for _, child in folder:GetChildren() do
		if child:IsA("Model")
			and child:GetAttribute("VisibilityLayer") == "Shell"
			and tostring(child:GetAttribute("VillageId")) == villageId then
			setShellVisible(child, visible)
		end
	end
end

local myVillage: (string?) -> any

local function ownerDetailRoot(instance: Instance): Model?
	local cursor: Instance? = instance
	while cursor do
		if cursor:IsA("Model")
			and cursor:GetAttribute("VisibilityLayer") == "OwnerDetail"
			and tonumber(cursor:GetAttribute("OwnerUserId")) == player.UserId then
			return cursor
		end
		cursor = cursor.Parent
	end
	return nil
end

-- Owner copies can arrive before the HUD and the first valid snapshot.
-- Keep story prompts unavailable until the real warning checks are bound.
local invitation = { rounds = false, endRounds = nil :: (() -> ())?, ready = function(): boolean return false end, stitch = nil :: ((Model, any?) -> boolean)?, oar = nil :: ProximityPrompt?,
	bell = nil :: ProximityPrompt?, dawn = nil :: { prompt: ProximityPrompt, expires: number }? }

-- A hold and its scheduled order both expire when walking controls
-- lose authority, even if the very same door is available on return.
local doorRevision = 0
local function offerAtDoor(prompt: ProximityPrompt)
	local structure = prompt.Parent
	local lot = structure and structure.Parent
	local id = lot and lot:GetAttribute("VillageId")
	local building = lot and lot:GetAttribute("Building")
	local root = ownerDetailRoot(prompt)
	-- Owner detail can arrive before the first snapshot or village lookup.
	local village = latest.snapshot and root and type(id) == "string" and id == root:GetAttribute("VillageId")
		and myVillage and myVillage(id)
	local level = lot and lot:GetAttribute("Level")
	if not village or not village.buildings or type(building) ~= "string" or village.buildings[building] ~= level then
		prompt.Enabled = false
		prompt:SetAttribute("OfferLevel", nil)
		return
	end
	local target, count, _, quote = Buildings.buildOffer(latest.snapshot,village,building)
	prompt:SetAttribute("OfferLevel", target)
	if not target then prompt.Enabled = false; return end
	prompt.ActionText = (if count > 0 then "Queue Lv " elseif level == 0 then "Build Lv " else "Upgrade to Lv ") .. target
	local cost = quote and quote.cost
	if Buildings.storageGap(latest.snapshot,village,cost) then prompt.ActionText ..= " · Over storage limit" end
	prompt.ObjectText = Buildings.displayName(building) .. (if cost then
		string.format(" · %d wood · %d stone · %d iron",cost.wood,cost.stone,cost.iron) else "")
end

local function hookLocalPrompt(prompt: ProximityPrompt)
	prompt.Enabled = latest.status == "online" and not latest.outdated and not inTableView and not invitation.rounds
	-- The same local story listener handles owner and streamed public prompts.
	if prompt.Name == "MeetMerlin" or prompt.Name == "TrainDefense" or prompt.Name == "ReadBell" then
		prompt.Enabled = invitation.ready() and not invitation.rounds
		return
	end
	local heldLevel: number? = nil
	local heldRevision: number? = nil
	if prompt.Name == "InteractPrompt" then offerAtDoor(prompt) end
	if prompt.Name == "InteractPrompt" or prompt.Name == "RecruitPrompt" then
		prompt.PromptButtonHoldBegan:Connect(function()
			heldRevision = doorRevision
			heldLevel = prompt:GetAttribute("OfferLevel")
		end)
	end
	local function currentOwner(): Model?
		if invitation.rounds or not prompt.Enabled or latest.status ~= "online" or latest.outdated or inTableView then return nil end
		local root = ownerDetailRoot(prompt)
		if not root then return nil end
		local id = root:GetAttribute("VillageId")
		if typeof(id) ~= "string" or localDetails[id] ~= root or not myVillage(id) then return nil end
		return root
	end
	prompt.Triggered:Connect(function()
		local root = currentOwner()
		if not root then return end
		if prompt.Name == "TablePrompt" then
			local open = requestOpenLocalTable
			if open then
				open({
					centerX = tonumber(root:GetAttribute("CenterX")) or 0,
					centerZ = tonumber(root:GetAttribute("CenterZ")) or 0,
					boundsHalf = tonumber(root:GetAttribute("BoundsHalf")) or 75,
					villageId = tostring(root:GetAttribute("VillageId")),
				})
			end
			return
		end

		if latest.sessionError or (heldRevision and heldRevision ~= doorRevision) then return end
		local revision = doorRevision
		local structure = prompt.Parent
		local buildingModel = structure and structure.Parent
		if not buildingModel or not buildingModel:IsA("Model") then
			return
		end
		local villageId = buildingModel:GetAttribute("VillageId")
		local building = buildingModel:GetAttribute("Building")
		if typeof(villageId) ~= "string" or villageId ~= root:GetAttribute("VillageId") or typeof(building) ~= "string" then
			return
		end
		local request: any
		if prompt.Name == "InteractPrompt" then
			local level = prompt:GetAttribute("OfferLevel")
			if not level or (heldLevel and heldLevel ~= level) then return end
			request = { kind = "build", villageId = villageId, building = building, expectedLevel = level }
		elseif prompt.Name == "RecruitPrompt" then
			request = {
				kind = "recruit",
				villageId = villageId,
				troop = Buildings.RECRUIT_PRESET.troop,
				quantity = Buildings.RECRUIT_PRESET.quantity,
			}
		else
			return
		end
		task.spawn(function()
			if revision ~= doorRevision or latest.sessionError or currentOwner() ~= root then return end
			if request.kind == "build" and (request.expectedLevel ~= prompt:GetAttribute("OfferLevel")
				or request.expectedLevel ~= Buildings.buildOffer(latest.snapshot, myVillage(villageId), building)) then return end
			local ok, result = pcall(function()
				return queueCommand:InvokeServer(request)
			end)
			local feedback = localCommandFeedback
			if feedback then
				feedback(if ok then result else { ok = false, message = OrderFeedback.UNCERTAIN })
			end
		end)
	end)
end

local function refreshLocalPromptAvailability()
	local enabled = latest.status == "online" and not latest.outdated and not inTableView and not invitation.rounds
	if not enabled or latest.sessionError then doorRevision += 1 end
	local offered = invitation.ready() and not invitation.rounds
	if not offered then invitation.dawn = nil end
	for _, detail in localDetails do
		for _, descendant in detail:GetDescendants() do
			if descendant:IsA("ProximityPrompt") then
				if descendant.Name == "FlyKestrel" or descendant.Name == "AskRowan" then
					-- Their own watchers check approach, reach and competing prompts.
					if not offered then descendant.Enabled = false end
					continue
				end
				local story = descendant.Name == "MeetMerlin" or descendant.Name == "TrainDefense" or descendant.Name == "ReadBell"
				descendant.Enabled = (if story then offered else enabled) and not MerlinCouncil.holds(descendant)
				if descendant.Name == "InteractPrompt" then offerAtDoor(descendant) end
			end
		end
	end
	-- This is a client-local change to the one visible oar. Never scan
	-- the wilderness or change another player's copy or a world order.
	local oar = invitation.oar
	if oar and oar.Parent and oar:FindFirstAncestor("FerrymansChair") then
		oar.Enabled = offered and not MerlinCouncil.holds(oar)
	end
end

local function installPrivateDetail(source: Model)
	if tonumber(source:GetAttribute("OwnerUserId")) ~= player.UserId then
		return
	end
	local villageIdValue = source:GetAttribute("VillageId")
	if typeof(villageIdValue) ~= "string" then
		return
	end
	local villageId = villageIdValue
	local clone = source:Clone()
	clone:SetAttribute("OwnerUserId", player.UserId)
	clone:SetAttribute("VisibilityLayer", "OwnerDetail")
	clone:SetAttribute("PrivatePlayerGuiSource", nil)
	local nonAuthoritativeSpawn = clone:FindFirstChild("GateSpawn")
	if nonAuthoritativeSpawn then
		nonAuthoritativeSpawn:Destroy()
	end
	MerlinCouncil.installBell(clone)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			hookLocalPrompt(descendant)
		end
	end
	local old = localDetails[villageId]
	if old then
		old:Destroy()
	end
	localDetails[villageId] = clone
	local folder = settlementsFolder
	if folder then
		clone.Parent = folder
		refreshSmithy()
		refreshShell(villageId)
	else
		clone:Destroy()
		localDetails[villageId] = nil
	end
end

local function watchShell(shell: Model)
	if watchedShells[shell] then
		return
	end
	watchedShells[shell] = true
	local villageId = tostring(shell:GetAttribute("VillageId"))
	refreshShell(villageId)
	shell.DescendantAdded:Connect(function()
		-- Streaming can restore descendants into an existing hidden shell;
		-- apply the current owner-view state before they can flash or collide.
		setShellVisible(shell, localDetails[villageId] == nil)
	end)
	shell.DescendantRemoving:Connect(function(descendant: Instance)
		if descendant:IsA("BasePart") then shellPartState[descendant] = nil end
		if descendant:IsA("SurfaceGui") then shellSurfaceState[descendant] = nil end
	end)
	shell.AncestryChanged:Connect(function()
		if not shell:IsDescendantOf(workspace) then
			watchedShells[shell] = nil
		end
	end)
end

local bindDelivery: ((Folder) -> ())? = nil
local function bindPrivateFolder(privateFolder: Folder)
	if not bindDelivery then
		bindDelivery = PrivateDelivery.new(player.UserId, playerGui, installPrivateDetail, function(villageId: string)
			local existing = localDetails[villageId]
			if existing then existing:Destroy() end
			localDetails[villageId] = nil
			refreshSmithy()
			refreshShell(villageId)
		end)
	end
	local bind = bindDelivery
	if bind then bind(privateFolder) end
end

task.spawn(function()
	local folder = workspace:WaitForChild("Settlements")
	if not folder:IsA("Folder") then
		return
	end
	settlementsFolder = folder
	folder.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Model") and child:GetAttribute("VisibilityLayer") == "Shell" then
			watchShell(child)
		end
	end)
	for _, child in folder:GetChildren() do
		if child:IsA("Model") and child:GetAttribute("VisibilityLayer") == "Shell" then
			watchShell(child)
		end
	end

	playerGui.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Folder") and child.Name == "SettlementDetailsPrivate" then
			bindPrivateFolder(child)
		end
	end)
	for _, child in playerGui:GetChildren() do
		if child:IsA("Folder") and child.Name == "SettlementDetailsPrivate" then
			bindPrivateFolder(child)
		end
	end
end)

local function myKingdomId(): string?
	local snapshot = latest.snapshot
	return snapshot and snapshot.kingdom and tostring(snapshot.kingdom.id) or nil
end

local function myCapital(): any
	local snapshot = latest.snapshot
	if not snapshot or not snapshot.world or not snapshot.kingdom then
		return nil
	end
	local fallback = nil
	for _, village in snapshot.world.villages do
		if village.kingdomId == snapshot.kingdom.id then
			if village.isCapital then
				return village
			end
			fallback = fallback or village
		end
	end
	return fallback
end

myVillage = function(villageId: string?): any
	local snapshot = latest.snapshot
	if villageId and snapshot and snapshot.world then
		for _, village in snapshot.world.villages do
			if village.id == villageId and village.kingdomId == myKingdomId() then
				return village
			end
		end
		-- An open table must never silently rebind to a foreign or different
		-- village after conquest. Its private model will be revoked separately.
		return nil
	end
	return myCapital()
end

local function villageById(villageId: string?): any
	local snapshot = latest.snapshot
	if not villageId or not snapshot or not snapshot.world then
		return nil
	end
	for _, village in snapshot.world.villages do
		if village.id == villageId then
			return village
		end
	end
	return nil
end

local function battleById(battleId: string?): any
	if not battleId then
		return nil
	end
	for _, battle in ((latest.snapshot and latest.snapshot.battleSessions) or {}) do
		if tostring(battle.id) == battleId then
			return battle
		end
	end
	return nil
end

local function villageLabel(villageId: string?): string
	local village = villageById(villageId)
	return village and tostring(village.name) or "an unknown place"
end

local function kingdomFor(kingdomId: string?): any
	local snapshot = latest.snapshot
	local kingdoms = snapshot and snapshot.world and snapshot.world.kingdoms
	if typeof(kingdoms) == "table" then
		for _, kingdom in kingdoms do
			if kingdom.id == kingdomId then
				return kingdom
			end
		end
	end
	return nil
end

local function kingdomNameFor(kingdomId: string?): string
	local snapshot = latest.snapshot
	local kingdoms = snapshot and snapshot.world and snapshot.world.kingdoms
	if typeof(kingdoms) == "table" then
		for _, kingdom in kingdoms do
			if kingdom.id == kingdomId then
				return tostring(kingdom.name)
			end
		end
	end
	return "an unknown realm"
end

local tileDistance = MarchBriefing.tileDistance

local function clockText(seconds: number): string
	local whole = math.max(math.floor(seconds), 0)
	if whole >= 3600 then
		return string.format("%d:%02d:%02d", whole // 3600, (whole % 3600) // 60, whole % 60)
	end
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local function ageText(iso: string?, now: number?): string
	local at = TimeUtil.isoToEpoch(iso)
	if not at then
		return "time unknown"
	end
	local elapsed = (now or nowServerSeconds()) - at
	if elapsed < 0 then
		return "time unknown"
	end
	if elapsed < 1 then
		return "just now"
	end
	if elapsed < 60 then
		return string.format("%ds ago", math.floor(elapsed))
	end
	if elapsed < 3600 then
		return string.format("%d min ago", math.floor(elapsed / 60))
	end
	return string.format("%d h ago", math.floor(elapsed / 3600))
end

-- ===== root gui =====
local gui = Instance.new("ScreenGui")
gui.Name = "WorldHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
-- Global ordering lets the opaque ZIndex-2 table cover its own ZIndex-1 controls.
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local function makeLabel(parent: Instance, name: string): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = parent
	return label
end

-- The world stays visually quiet until the player needs to act. These HUD
-- colours are intentionally warmer than the war-table chrome: charcoal keeps
-- the world visible while aged gold marks useful, live information.
local HUD_CHARCOAL = Color3.fromRGB(22, 21, 19)
local HUD_CHARCOAL_SOFT = Color3.fromRGB(34, 32, 28)
local HUD_GOLD = Color3.fromRGB(184, 146, 76)
local HUD_CREAM = Color3.fromRGB(236, 228, 210)
local HUD_MUTED = Color3.fromRGB(170, 161, 143)

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, transparency: number?)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Transparency = transparency or 0
	stroke.Thickness = 1
	stroke.Parent = parent
end

local function compactAmount(value: number): string
	local amount = math.max(math.floor(value), 0)
	if amount >= 1000000 then
		return string.format("%.1fM", amount / 1000000)
	end
	if amount >= 10000 then
		return string.format("%.1fK", amount / 1000)
	end
	return tostring(amount)
end

type ResourceChip = {
	frame: Frame,
	title: TextLabel,
	value: TextLabel,
	rate: TextLabel,
	fill: Frame,
}

local RESOURCE_ACCENTS: { [string]: Color3 } = {
	wood = Color3.fromRGB(171, 117, 68),
	stone = Color3.fromRGB(157, 158, 151),
	iron = Color3.fromRGB(178, 142, 81),
}

-- Three short resource cards are the only persistent block at top-centre.
-- Amount, hourly production and the capacity line remain visible without the
-- 52px two-storey bar that obscured building prompts at a 916x599 viewport.
local resourceBar = Instance.new("Frame")
resourceBar.Name = "Resources"
resourceBar.Size = UDim2.new(0, 318, 0, 36)
resourceBar.Position = UDim2.new(0.5, -159, 0, 8)
resourceBar.BackgroundTransparency = 1
resourceBar.ZIndex = 3
resourceBar.Parent = gui

local resourceList = Instance.new("UIListLayout")
resourceList.FillDirection = Enum.FillDirection.Horizontal
resourceList.HorizontalAlignment = Enum.HorizontalAlignment.Center
resourceList.Padding = UDim.new(0, 6)
resourceList.SortOrder = Enum.SortOrder.LayoutOrder
resourceList.Parent = resourceBar

local resourceChips: { [string]: ResourceChip } = {}
local function createResourceChip(resourceName: string, titleText: string, order: number)
	local accent = RESOURCE_ACCENTS[resourceName] or HUD_GOLD
	local chip = Instance.new("Frame")
	chip.Name = titleText
	chip.Size = UDim2.new(1 / 3, -4, 1, 0)
	chip.BackgroundColor3 = HUD_CHARCOAL
	chip.BackgroundTransparency = 0.08
	chip.BorderSizePixel = 0
	chip.LayoutOrder = order
	chip.ZIndex = 3
	chip.Parent = resourceBar
	addCorner(chip, 6)
	addStroke(chip, accent, 0.42)

	local title = makeLabel(chip, "Title")
	title.Size = UDim2.new(0.42, 0, 0, 13)
	title.Position = UDim2.new(0, 7, 0, 1)
	title.Text = titleText
	title.TextColor3 = HUD_MUTED
	title.TextScaled = false
	title.TextSize = 9
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.ZIndex = 4

	local rate = makeLabel(chip, "Rate")
	rate.Size = UDim2.new(0.5, -7, 0, 13)
	rate.Position = UDim2.new(0.5, 0, 0, 1)
	rate.Text = "+0/h"
	rate.TextColor3 = accent
	rate.TextScaled = false
	rate.TextSize = 9
	rate.TextXAlignment = Enum.TextXAlignment.Right
	rate.ZIndex = 4

	local value = makeLabel(chip, "Value")
	value.Size = UDim2.new(1, -14, 0, 18)
	value.Position = UDim2.new(0, 7, 0, 13)
	value.Text = "0"
	value.TextColor3 = HUD_CREAM
	value.TextScaled = false
	value.TextSize = 12
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.ZIndex = 4

	local track = Instance.new("Frame")
	track.Name = "CapacityTrack"
	track.Size = UDim2.new(1, -14, 0, 2)
	track.Position = UDim2.new(0, 7, 1, -4)
	track.BackgroundColor3 = Color3.fromRGB(67, 62, 53)
	track.BorderSizePixel = 0
	track.ZIndex = 4
	track.Parent = chip
	addCorner(track, 2)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = accent
	fill.BorderSizePixel = 0
	fill.ZIndex = 5
	fill.Parent = track
	addCorner(fill, 2)

	resourceChips[resourceName] = { frame = chip, title = title, value = value, rate = rate, fill = fill }
end

createResourceChip("wood", "WOOD", 1)
createResourceChip("stone", "STONE", 2)
createResourceChip("iron", "IRON", 3)

-- The place name follows the target treatment: a small bottom-centre caption,
-- not a full-width realm bar competing with prompts and the play space.
local locationLabel = Instance.new("TextLabel")
locationLabel.Name = "Location"
locationLabel.Size = UDim2.new(0, 300, 0, 24)
locationLabel.Position = UDim2.new(0.5, -150, 1, -32)
locationLabel.BackgroundColor3 = HUD_CHARCOAL
locationLabel.BackgroundTransparency = 1
locationLabel.BorderSizePixel = 0
locationLabel.TextColor3 = HUD_CREAM
locationLabel.TextTransparency = 1
locationLabel.Font = Enum.Font.GothamBold
locationLabel.TextScaled = false
locationLabel.TextSize = 11
locationLabel.TextTruncate = Enum.TextTruncate.AtEnd
locationLabel.TextXAlignment = Enum.TextXAlignment.Center
locationLabel.TextStrokeColor3 = HUD_CHARCOAL
locationLabel.TextStrokeTransparency = 1
locationLabel.Text = ""
locationLabel.Visible = false
locationLabel.ZIndex = 3
locationLabel.Parent = gui

local locationShown = false
local locationTween: Tween? = nil
local function setLocationVisible(visible: boolean)
	if locationShown == visible and locationLabel.Visible == visible then
		return
	end
	locationShown = visible
	if locationTween then
		locationTween:Cancel()
	end
	if visible then
		locationLabel.Visible = true
		locationTween = TweenService:Create(locationLabel, TweenInfo.new(0.22), {
			TextTransparency = 0,
			TextStrokeTransparency = 0.25,
		})
		locationTween:Play()
	else
		local tween = TweenService:Create(locationLabel, TweenInfo.new(0.18), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		})
		locationTween = tween
		tween:Play()
		task.delay(0.2, function()
			if locationTween == tween and not locationShown then
				locationLabel.Visible = false
			end
		end)
	end
end

-- A single private badge still works after the last village and table fall.
local inBattleView = false
local herald = Herald.new(gui, function()
	return latest.status == "online" and not latest.outdated and not inTableView
		and not inBattleView and not MerlinCouncil.isOpen()
end, clockText, ageText)
local queuePanel = herald.badge
local applyHudLayout: () -> () = function() end

-- live countdown rows for the 1 Hz ticker (plain tables; no per-frame
-- instance walks). The Herald ticks separately from the table.
type CountdownRow = {
	container: GuiObject?,
	label: TextLabel,
	timerLabel: TextLabel?,
	baseText: string,
	startedAt: number?,
	completesAt: number?,
	lastShown: number?,
	progressFill: Frame?,
	refresh: ((number) -> ())?,
}
local panelRows: { CountdownRow } = {}

-- toasts
-- Sibling ordering keeps a table's children together. Notices therefore
-- have to sit above the panel itself, below the holding and update screens.
local toastFrame = Instance.new("Frame")
toastFrame.Name = "Toasts"
toastFrame.Size = UDim2.new(0, 420, 0, 200)
toastFrame.Position = UDim2.new(0.5, -210, 1, -264)
toastFrame.BackgroundTransparency = 1
toastFrame.ZIndex = 4
toastFrame.Parent = gui
local toastList = Instance.new("UIListLayout")
toastList.SortOrder = Enum.SortOrder.LayoutOrder
toastList.VerticalAlignment = Enum.VerticalAlignment.Bottom
toastList.Padding = UDim.new(0, 4)
toastList.Parent = toastFrame

local function toast(message: string, good: boolean?)
	-- A scout and a job can finish in the same poll as a warning. A pair
	-- of routine updates must never push the warning off a small screen.
	local oldest: TextButton?, routine: TextButton?, ordinary: TextButton? = nil, nil, nil
	local count = 0
	for _, child in toastFrame:GetChildren() do
		if not child:IsA("TextButton") then continue end
		if child.Text == message and (child.Name == "Receipt") == (good == true) then return end
		count += 1
		oldest = oldest or child
		if child.Name == "Receipt" then routine = routine or child end
		if not child.Text:match("^Watch! ") then ordinary = ordinary or child end
	end
	if count >= 2 then
		local replace = routine or (not good and (ordinary or (message:match("^Watch! ") and oldest)))
		if not replace then return end
		replace:Destroy()
	end
	-- The notice absorbs a tap over the underlying order and dismisses
	-- itself. A player can clear it immediately without sending anything.
	local label = Instance.new("TextButton")
	label.Name = if good then "Receipt" else "Attention"
	label.AutoButtonColor = false
	label.Selectable = false
	label.Size = UDim2.new(1, 0, 0, 44)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = if good then Color3.fromRGB(25, 60, 42) else Color3.fromRGB(78, 34, 26)
	label.BackgroundTransparency = 0.04
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamMedium
	label.TextWrapped = true
	label.TextSize = 15
	label.Text = message
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 10), UDim.new(0, 10)
	pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	pad.Parent = label
	label.Parent = toastFrame
	label.Activated:Connect(function() label:Destroy() end)
	task.delay(if good then 3.5 else 5, function()
		if not label.Parent then return end
		local tween = TweenService:Create(label, TweenInfo.new(0.25), { BackgroundTransparency = 1, TextTransparency = 1 })
		tween.Completed:Once(function() if label.Parent then label:Destroy() end end)
		tween:Play()
	end)
end
localCommandFeedback = function(result: any)
	toast(tostring(result and result.message or OrderFeedback.UNCERTAIN), result and result.ok == true)
end
toastRemote.OnClientEvent:Connect(function(result: { ok: boolean, message: string })
	toast(tostring(result.message), result.ok)
end)

-- status banner
local banner = Instance.new("TextLabel")
banner.Name = "StatusBanner"
banner.ZIndex = 4
banner.Size = UDim2.new(1, 0, 0, 30)
banner.Position = UDim2.new(0, 0, 0, 46)
banner.BackgroundColor3 = Color3.fromRGB(120, 70, 20)
banner.BackgroundTransparency = 0.15
banner.TextColor3 = Color3.new(1, 1, 1)
banner.Font = Enum.Font.GothamBold
banner.TextScaled = true
banner.Text = "Reconnecting to the realm…"
banner.Visible = false
banner.Parent = gui

-- holding scene (before first snapshot; also carries final session refusals)
local holding = Instance.new("Frame")
holding.Name = "Holding"
holding.Size = UDim2.fromScale(1, 1)
holding.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
holding.ZIndex = 5
holding.Parent = gui
local holdingLabel = makeLabel(holding, "Text")
holdingLabel.Size = UDim2.new(0.8, 0, 0, 60)
holdingLabel.Position = UDim2.new(0.1, 0, 0.45, 0)
holdingLabel.ZIndex = 6
holdingLabel.Text = "The realm is waking…"
task.spawn(function()
	while holding.Parent do
		local tween = TweenService:Create(holdingLabel, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { TextTransparency = 0.55 })
		tween:Play()
		tween.Completed:Wait()
	end
end)

-- outdated-version gate (no dismiss)
local outdatedModal = Instance.new("TextLabel")
outdatedModal.Name = "Outdated"
outdatedModal.Size = UDim2.fromScale(1, 1)
outdatedModal.BackgroundColor3 = Color3.fromRGB(8, 8, 12)
outdatedModal.BackgroundTransparency = 0.05
outdatedModal.TextColor3 = Color3.new(1, 1, 1)
outdatedModal.Font = Enum.Font.GothamBold
outdatedModal.TextScaled = false
outdatedModal.TextSize = 28
outdatedModal.TextWrapped = true
outdatedModal.Text = "The kingdom has been updated — rejoin to get the new version."
outdatedModal.Visible = false
outdatedModal.ZIndex = 10
outdatedModal.Parent = gui

-- ===== war table overhead view =====
local camera = workspace.CurrentCamera
type TableView = { centerX: number, centerZ: number, boundsHalf: number, villageId: string?, onFootLesson: boolean? }
local tableInfo: TableView? = nil
local tablePanel: Frame? = nil
local activeTab: string = "village"
local buildTablePanel: () -> () = function() end
local buildBattlePanel: () -> () = function() end
local practiceOpen = false
local practiceReady: () -> boolean
local practiceSiege = PracticeSiege.new(function(request, finished, current)
	local function active(): boolean
		if not current() then return false end
		if practiceReady() then return true end
		finished({ ok = false, message = "Practice interrupted. Check the realm before trying again." })
		return false
	end
	task.spawn(function()
		if not active() then return end
		local ok, result = pcall(function()
			return queueCommand:InvokeServer(request)
		end)
		if not active() then return end
		finished(if ok then result else { ok = false, message = "The realm did not answer. Your routes are saved; try again." })
	end)
end, function()
	if inTableView and activeTab == "war" and practiceOpen then
		buildTablePanel()
	end
end)

local function refreshLocationVisibility()
	setLocationVisible(
		latest.snapshot ~= nil
			and latest.status == "online"
			and not latest.outdated
			and not holding.Visible
			and not inTableView
			and not inBattleView
	)
end

local function refreshHudModeVisibility()
	local narrow = camera.ViewportSize.X < 700
	local call = gui:FindFirstChild("BattleCall")
	local urgent = call and call:IsA("GuiObject") and call.Visible
	resourceBar.Visible = not urgent and not inBattleView and (not inTableView or not narrow)
	queuePanel.Visible = not urgent and not inTableView and not inBattleView
	refreshLocationVisibility()
	applyHudLayout()
end

-- ScreenGui ignores Roblox's inset so it can own the whole screen; the HUD
-- therefore measures that inset itself. Resources and the single order badge
-- share one row with a 44px touch target for orders. The location caption sits at the safe
-- bottom edge, leaving prompts and the player's sightline completely clear.
applyHudLayout = function()
	local viewport = camera.ViewportSize
	if viewport.X <= 1 or viewport.Y <= 1 then
		return
	end
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local safeTop = math.max(math.floor(topLeftInset.Y) + 6, 6)
	local safeLeft = math.max(math.floor(topLeftInset.X) + 6, 6)
	local safeRight = math.max(math.floor(bottomRightInset.X) + 6, 6)
	local safeBottom = math.max(math.floor(bottomRightInset.Y) + 6, 6)
	local gap = 4
	local rowHeight = 36
	local availableWidth = math.max(math.floor(viewport.X) - safeLeft - safeRight, 1)

	-- Keep the resource cluster visually centred while reserving a fixed right
	-- edge for the order badge. On very small windows the resources compress
	-- before either element is allowed to overlap.
	local queueWidth = math.min(240, math.max(84, math.floor(availableWidth * 0.26)))
	queueWidth = math.min(queueWidth, math.max(1, availableWidth - gap - 72))
	local resourceWidth = math.min(318, math.max(168, math.floor(availableWidth * 0.4)))
	resourceWidth = math.min(resourceWidth, math.max(1, availableWidth - queueWidth - gap))
	local queueX = safeLeft + availableWidth - queueWidth
	local resourceX = safeLeft + math.floor((availableWidth - resourceWidth) / 2)
	if resourceX + resourceWidth > queueX - gap then
		resourceX = queueX - gap - resourceWidth
	end
	if resourceX < safeLeft then
		resourceX = safeLeft
		resourceWidth = math.max(1, queueX - gap - safeLeft)
	end
	resourceBar.Size = UDim2.fromOffset(resourceWidth, rowHeight)
	resourceBar.Position = UDim2.fromOffset(resourceX, safeTop)
	resourceList.Padding = UDim.new(0, if resourceWidth < 210 then 2 else 4)

	local microResources = resourceWidth < 210
	local showRates = resourceWidth >= 150
	for _, chip in resourceChips do
		chip.title.Text = if microResources then string.sub(chip.frame.Name, 1, 1) else chip.frame.Name
		chip.title.Size = if microResources then UDim2.new(0, 14, 0, 13) else UDim2.new(0.42, 0, 0, 13)
		chip.title.Position = UDim2.new(0, if microResources then 5 else 7, 0, 1)
		chip.title.TextSize = if microResources then 8 else 9
		chip.rate.Visible = showRates
		chip.rate.Size = if microResources then UDim2.new(1, -22, 0, 13) else UDim2.new(0.5, -7, 0, 13)
		chip.rate.Position = if microResources then UDim2.new(0, 17, 0, 1) else UDim2.new(0.5, 0, 0, 1)
		chip.rate.TextSize = if microResources then 8 else 9
		chip.value.Position = UDim2.new(0, if microResources then 5 else 7, 0, 13)
		chip.value.Size = UDim2.new(1, if microResources then -10 else -14, 0, 18)
		chip.value.TextSize = if microResources then 11 else 12
	end

	queuePanel.Size = UDim2.fromOffset(queueWidth, 44)
	queuePanel.Position = UDim2.fromOffset(queueX, safeTop - 4)
	local locationWidth = math.min(300, math.max(160, math.floor(availableWidth * 0.48)), availableWidth)
	locationLabel.Size = UDim2.fromOffset(locationWidth, 24)
	locationLabel.Position = UDim2.fromOffset(
		safeLeft + math.floor((availableWidth - locationWidth) / 2),
		math.max(safeTop + rowHeight + gap, math.floor(viewport.Y) - safeBottom - 24)
	)
	locationLabel.TextSize = if availableWidth < 480 then 10 else 11

	local alertTop = safeTop + rowHeight + gap
	banner.Size = UDim2.fromOffset(availableWidth, 30)
	banner.Position = UDim2.fromOffset(safeLeft, alertTop)
	-- One slot replaces the stores during a call. Keep the ledger and
	-- the table tabs out of the entire button, including its lower line.
	local battleCallNode = gui:FindFirstChild("BattleCall")
	local nextTop = alertTop + (if banner.Visible then 40 else 6)
	if battleCallNode and battleCallNode:IsA("GuiObject") then
		local width = math.min(400, availableWidth)
		local height = if battleCallNode:GetAttribute("RollOpen") then 92 else 52
		battleCallNode.Size = UDim2.fromOffset(width, height)
		battleCallNode.Position = UDim2.fromOffset(safeLeft + math.floor((availableWidth - width) / 2), safeTop)
		if battleCallNode.Visible then nextTop = safeTop + height + 6 end
	end
	herald.layout(safeLeft + availableWidth, nextTop, availableWidth,
		math.floor(viewport.Y) - safeBottom)
	local toastWidth = math.min(420, availableWidth)
	local noticeX = safeLeft + math.floor((availableWidth - toastWidth) / 2)
	-- In landscape the short body can be entirely covered by two
	-- notices. The table starts two pixels farther in than this HUD.
	local space = availableWidth - 348
	local beside = inTableView and not practiceOpen and space >= 144
	if beside then
		toastWidth = math.min(space, toastWidth)
		noticeX = safeLeft + 348
	end
	local onStreet = battleCallNode and battleCallNode.Visible and not inTableView
	local bottom = math.floor(viewport.Y) - safeBottom - (if beside then 4 elseif onStreet then 24 else 64)
	toastFrame.Size = UDim2.fromOffset(toastWidth, 200)
	toastFrame.Position = UDim2.fromOffset(noticeX, math.max(0, bottom - 200))
end

local function refreshViewport()
	refreshHudModeVisibility()
	if inTableView then
		-- Rotation changes the mapping between a finger and the fort.
		-- Preserve the last complete route, not a stroke across two sizes.
		if practiceOpen and practiceSiege:isDrawing() then practiceSiege:cancelDrawing() end
		buildTablePanel()
	elseif inBattleView then
		buildBattlePanel()
	end
end
local resizeListener = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshViewport)
banner:GetPropertyChangedSignal("Visible"):Connect(applyHudLayout)
task.defer(applyHudLayout)

-- The attack plan being composed at the table. Module-level so it survives the
-- panel rebuild that happens on every heartbeat; it is display state only, and
-- the Roblox server rebuilds the plan from the shared axes before sending it.
local attackPlan: { [string]: string } = Buildings.defaultAttackPlan()

-- Only the selection survives a fresh snapshot. A changed force, order or
-- destination must always earn a new confirmation.
local orders = {
	target = nil :: string?, route = "road", size = 1, scrollTop = false,
	army = nil :: { [string]: number }?, armedAt = 0,
	reviewOwner = nil :: string?, reviewReport = nil :: string?, reviewEta = 0, reviewGuard = 0,
	reviewDepartures = {} :: { [string]: boolean },
}
local rideWithNobles = false

local function disarmAttack()
	orders.army = nil
	orders.reviewDepartures = {}
end

local function selectTarget(id: string?)
	disarmAttack()
	orders.target = id
	orders.scrollTop = true
	activeTab = "war"
	buildTablePanel()
end

-- Defined down in the battle-view section; declared here so a battle report
-- card can offer to replay itself.
local enterBattle: (battle: any) -> boolean

local restoreFieldCall: (() -> ())? = nil
local function exitTableView()
	if not inTableView then
		return
	end
	inTableView = false
	disarmAttack()
	orders.target = nil
	refreshLocalPromptAvailability()
	practiceOpen = false
	practiceSiege:hide()
	if not (tableInfo and tableInfo.onFootLesson) then camera.CameraType = Enum.CameraType.Custom end
	tableInfo = nil
	activeTab = "village"
	if tablePanel then
		tablePanel:Destroy()
		tablePanel = nil
	end
	table.clear(panelRows)
	if restoreFieldCall then restoreFieldCall() end
	refreshHudModeVisibility()
end

-- An order waiting for a scheduler turn cannot outlive a disconnect,
-- even when the realm recovers before that turn starts.
local connectionRevision = 0
local function invokeQueue(request: { [string]: any }, accepted: (() -> ())?)
	local revision = connectionRevision
	local issuedFrom = tablePanel
	task.spawn(function()
		if revision ~= connectionRevision or latest.status ~= "online" or latest.outdated then
			toast("Connection changed. Review the order again.", false)
			return
		end
		if request.kind == "build" and (not issuedFrom or issuedFrom ~= tablePanel or not inTableView
			or activeTab ~= "village" or latest.sessionError or request.expectedLevel ~=
				Buildings.buildOffer(latest.snapshot, myVillage(request.villageId), request.building)) then return end
		local ok, result = pcall(function()
			return queueCommand:InvokeServer(request)
		end)
		if ok and typeof(result) == "table" and typeof(result.message) == "string" then
			toast(result.message, result.ok == true)
			if accepted and result.ok == true and revision == connectionRevision and latest.status == "online"
				and not latest.outdated and not latest.sessionError then accepted() end
		else
			toast(OrderFeedback.UNCERTAIN, false)
		end
	end)
end

-- ---- war-table row helpers (shared by both tabs) ----

local function sectionHeader(parent: Instance, order: number, text: string): TextLabel
	local header = makeLabel(parent, "Header")
	header.Size = UDim2.new(1, -8, 0, 26)
	header.AutomaticSize = Enum.AutomaticSize.Y
	header.TextScaled = false
	header.TextSize = 16
	header.TextWrapped = true
	header.LayoutOrder = order
	header.TextXAlignment = Enum.TextXAlignment.Left
	header.TextTransparency = 0
	header.Text = "  " .. text
	return header
end

local function noteRow(parent: Instance, order: number, text: string, height: number?): TextLabel
	local note = makeLabel(parent, "Note")
	note.Size = UDim2.new(1, -8, 0, height or 26)
	note.AutomaticSize = Enum.AutomaticSize.Y
	note.LayoutOrder = order
	note.TextXAlignment = Enum.TextXAlignment.Left
	note.TextTransparency = 0.15
	note.TextScaled = false
	note.TextSize = 14
	note.TextWrapped = true
	note.Text = "  " .. text
	return note
end

-- Text owns its full line; controls sit below it. The old 60/35 split gave
-- costs less than 200px even on desktop and painted long labels over buttons.
local function stackedCard(parent: Instance, order: number, color: Color3): Frame
	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, -8, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = color
	card.BackgroundTransparency = 0.05
	card.LayoutOrder = order
	card.Parent = parent
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.Parent = card
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = card
	return card
end

local function wrappedLabel(parent: Instance, name: string, text: string): TextLabel
	local label = makeLabel(parent, name)
	label.Size = UDim2.new(1, 0, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextScaled = false
	label.TextSize = 14
	label.TextWrapped = true
	label.Text = text
	return label
end

local function actionRow(parent: Instance, order: number, text: string, buttonText: string, color: Color3, onClick: () -> ()): Frame
	local row = stackedCard(parent, order, Color3.fromRGB(38, 38, 52))
	if text ~= "" then
		wrappedLabel(row, "Name", text).LayoutOrder = 1
	end

	local button = Instance.new("TextButton")
	button.Size = UDim2.new(1, 0, 0, 44)
	button.LayoutOrder = 2
	button.BackgroundColor3 = color
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Font = Enum.Font.GothamBold
	button.TextScaled = false
	button.TextSize = 14
	button.TextWrapped = true
	button.Text = buttonText
	button.Parent = row
	button.Activated:Connect(onClick)
	return row
end

type RowAction = { label: string, color: Color3, onClick: () -> () }

-- The target name can wrap freely without taking space from Scout / Attack.
local function dualActionRow(parent: Instance, order: number, text: string, left: RowAction, right: RowAction): Frame
	local row = stackedCard(parent, order, Color3.fromRGB(38, 38, 52))
	wrappedLabel(row, "Name", text).LayoutOrder = 1
	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.Size = UDim2.new(1, 0, 0, 44)
	actions.BackgroundTransparency = 1
	actions.LayoutOrder = 2
	actions.Parent = row

	for index, action in { left, right } do
		local button = Instance.new("TextButton")
		button.Size = UDim2.new(0.5, -3, 1, 0)
		button.Position = UDim2.new((index - 1) * 0.5, (index - 1) * 3, 0, 0)
		button.BackgroundColor3 = action.color
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBold
		button.TextScaled = false
		button.TextSize = 14
		button.TextWrapped = true
		button.Text = action.label
		button.Parent = actions
		button.Activated:Connect(action.onClick)
	end
	return row
end

-- A read-only row whose text ticks down to a server timestamp.
local function countdownRow(parent: Instance, order: number, text: string, completesAt: number?): TextLabel
	local label = makeLabel(parent, "Countdown")
	label.Size = UDim2.new(1, -8, 0, 28)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.LayoutOrder = order
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextScaled = false
	label.TextSize = 14
	label.TextWrapped = true
	label.Text = "  " .. text
	table.insert(panelRows, { label = label, baseText = text, completesAt = completesAt, lastShown = nil })
	return label
end

-- One batch size for every recruit row, cycled by a single header button.
-- File scope on purpose: the panel rebuilds every heartbeat and the player's
-- chosen batch must survive the rebuild.
local RECRUIT_BATCHES = { 1, 5, 25 }
local recruitBatchIndex = 1

local function recruitCostText(entry: any, quantity: number): string
	local conversion = entry.conversion
	if conversion then
		return string.format("%s × %d · Horses × %d",
			Buildings.troopName(tostring(conversion.from)),
			math.floor(tonumber(conversion.soldiersPerUnit) or 0) * quantity,
			math.floor(tonumber(conversion.horsesPerUnit) or 0) * quantity)
	end
	local cost = entry.cost or {}
	return string.format("Wood %d · Stone %d · Iron %d",
		math.floor(tonumber(cost.wood) or 0) * quantity,
		math.floor(tonumber(cost.stone) or 0) * quantity,
		math.floor(tonumber(cost.iron) or 0) * quantity)
end

-- What stands in the way of recruiting `entry` from this village, or nil.
-- The LEVELS come from the village's own (unfogged) snapshot and the
-- REQUIREMENTS come from the server's troopCatalog - no Luau mirror of
-- economy.ts anywhere; the world server still has the final word.
local function recruitProblem(entry: any, village: any): string?
	local levels = village.buildings or {}
	local barracksNeed = math.floor(tonumber(entry.barracksLevel) or 1)
	if math.floor(tonumber(levels.barracks) or 0) < barracksNeed then
		return string.format("Needs %s Lv %d", Buildings.displayName("barracks"), barracksNeed)
	end
	for building, required in pairs(entry.requires or {}) do
		local need = math.floor(tonumber(required) or 0)
		if math.floor(tonumber(levels[building]) or 0) < need then
			return string.format("Needs %s Lv %d", Buildings.displayName(tostring(building)), need)
		end
	end
	return nil
end

local function buildVillageTab(scroll: ScrollingFrame, village: any, villageId: string)
	-- The herd, shown whenever there is a Stable.
	--
	-- [Adam] "the stables is to add horses to the troops to create cavalry."
	-- Horses are the only thing in the settlement that money cannot hurry, so
	-- the count is worth a line of its own rather than being buried in a
	-- recruitment refusal.
	local horses = math.floor(tonumber(village.horses) or 0)
	local horsesMax = math.floor(tonumber(village.horsesMax) or 0)
	if horsesMax > 0 then
		sectionHeader(scroll, 0, string.format("HORSES  ·  %d / %d", horses, horsesMax))
		noteRow(scroll, 0, if horses >= horsesMax
			then "The stable is full. Training cavalry makes room for new horses."
			else "Bred at the Stable, never bought. A Crusader is a Berserker plus a horse; a Black Knight is a Templar plus a horse.", 44)
	end

	local snapshot = latest.snapshot
	sectionHeader(scroll, -5, "CONSTRUCTION")
	local warehouseRow: Frame? = nil
	local expanding, planned = nil, nil
	for _, job in snapshot.constructionJobs or {} do
		if job.villageId == villageId then
			if job.building == "warehouse" then expanding = job.targetLevel end
			countdownRow(scroll, -4, string.format("Paid · %s Lv %d", Buildings.displayName(job.building), job.targetLevel),
				TimeUtil.isoToEpoch(job.completesAt))
		end
	end
	local first = nil
	for _, job in snapshot.waitingConstructionJobs or {} do
		if job.villageId ~= villageId or not job.cost then continue end
		if not first or job.position < first.position then first = job end
		if job.building == "warehouse" and (not planned or job.position < planned.position) then planned = job end
	end
	if first then
		local short = {}
		for _, key in { "wood", "stone", "iron" } do
			local stock = village.resources and village.resources[key]
			if stock and stock < first.cost[key] then table.insert(short, (first.cost[key]-stock) .. " " .. key) end
		end
		local balance = if #short > 0 then "\nStill need " .. table.concat(short, ", ") .. "." else ""
		noteRow(scroll, -3, string.format("Waiting · %s Lv %d\n%s%s", Buildings.displayName(first.building),
			first.targetLevel, recruitCostText(first, 1), balance))
		local gap = Buildings.storageGap(snapshot,village,first.cost)
		if gap then
			local advice = "Rowan · " .. gap .. "\n"
			local _, _, _, quote = Buildings.buildOffer(snapshot,village,"warehouse")
			if expanding then
				noteRow(scroll,-2,advice .. string.format("Check the limit again when Warehouse Lv %d finishes.",expanding))
			elseif first.building == "warehouse" or (planned and Buildings.storageGap(snapshot,village,planned.cost)) then
				noteRow(scroll,-2,advice .. "Production alone cannot cover the warehouse bill. Check returning supplies.")
			elseif planned then
				noteRow(scroll,-2,advice .. string.format("Warehouse Lv %d can go first once the crew and supplies are free.",planned.targetLevel))
			elseif quote and quote.cost and not Buildings.storageGap(snapshot,village,quote.cost) then
				actionRow(scroll,-2,advice .. "Check the price of more storage.", "Review Warehouse",
					Color3.fromRGB(62,77,109),function()
						local row = warehouseRow
						if not row or not tablePanel or row.Parent ~= scroll or scroll.Parent ~= tablePanel
							or not inTableView or activeTab ~= "village" or not myVillage(villageId) then return end
						local y = scroll.CanvasPosition.Y + row.AbsolutePosition.Y - scroll.AbsolutePosition.Y - 8
						local limit = math.max(0,scroll.AbsoluteCanvasSize.Y-scroll.AbsoluteSize.Y)
						scroll.CanvasPosition = Vector2.new(0,math.clamp(y,0,limit))
					end)
			else
				noteRow(scroll,-2,advice .. "Production alone cannot fill this order. Check storage and returning supplies.")
			end
		end
	end
	noteRow(scroll, -1, "Materials are charged when work starts. Waiting orders reserve no supplies.")
	for index, building in Buildings.ORDER do
		local target, count, highest, quote = Buildings.buildOffer(snapshot,village,building)
		local level = tonumber(village.buildings and village.buildings[building]) or 0
		local title = string.format("%s  Lv %d", Buildings.displayName(building), level)
		if count > 0 then
			title ..= string.format(" → Lv %d · %d %s", highest, count, if count == 1 then "order" else "orders")
		end
		if not target then
			noteRow(scroll, index, title .. "\n" .. (if quote then quote.problem else "Check the latest orders."))
			continue
		end
		if quote then
			title ..= "\n" .. recruitCostText(quote, 1)
			local gap = Buildings.storageGap(snapshot,village,quote.cost)
			if gap then title ..= "\n" .. gap end
		end
		local verb = if count > 0 then "Queue" elseif level > 0 then "Upgrade to" else "Build"
		local row = actionRow(scroll, index, title, verb .. " Lv " .. target, Color3.fromRGB(72, 112, 72), function()
			if not tablePanel or scroll.Parent ~= tablePanel or not inTableView or activeTab ~= "village"
				or latest.sessionError or (tableInfo and tableInfo.villageId and tableInfo.villageId ~= villageId) then return end
			if target ~= Buildings.buildOffer(latest.snapshot, myVillage(villageId), building) then return end
			invokeQueue({ kind = "build", villageId = villageId, building = building, expectedLevel = target })
		end)
		if building == "warehouse" then warehouseRow = row end
	end

	-- --- recruitment: the FULL roster, costed by the server's own catalog.
	-- The three hardcoded presets this replaces left 8 of 11 troops
	-- unrecruitable from the game (audit matrix E).
	local order = #Buildings.ORDER + 1
	local function nextRow(): number
		order += 1
		return order
	end
	local catalog = (latest.snapshot and latest.snapshot.troopCatalog) or {}
	sectionHeader(scroll, nextRow(), "RECRUIT AT THE BARRACKS")
	if #catalog == 0 then
		noteRow(scroll, nextRow(), "The realm has not answered with its muster rolls yet.")
	else
		local batch = RECRUIT_BATCHES[recruitBatchIndex]
		actionRow(scroll, nextRow(), string.format("Batch size: x%d", batch), "Change",
			Color3.fromRGB(56, 56, 72), function()
				recruitBatchIndex = (recruitBatchIndex % #RECRUIT_BATCHES) + 1
				buildTablePanel()
			end)
		for _, entry in ipairs(catalog) do
			local troop = tostring(entry.troop)
			local have = math.floor(tonumber(village.army and village.army[troop]) or 0)
			-- Counts are the conquest piece: one at a time is the only honest
			-- button, whatever the batch says (Buildings.CONQUEST_ONLY).
			local quantity = if Buildings.CONQUEST_ONLY[troop] then 1 else batch
			local problem = recruitProblem(entry, village)
			local label = string.format(
				"%s · %d here\n%s\n%d population in this order",
				Buildings.troopName(troop), have,
				recruitCostText(entry, quantity),
				math.floor(tonumber(entry.population) or 0) * quantity
			)
			if problem then
				noteRow(scroll, nextRow(), string.format("%s — %s", Buildings.troopName(troop), problem))
			else
				actionRow(scroll, nextRow(), label, string.format("x%d", quantity),
					Color3.fromRGB(72, 92, 72), function()
						invokeQueue({ kind = "recruit", villageId = villageId, troop = troop, quantity = quantity })
					end)
			end
		end
	end

	-- --- smithy research: the server path existed with no interface at all
	-- (audit: DISCONNECTED). Visible once a Smithy stands.
	local smithyLevel = math.floor(tonumber(village.buildings and village.buildings.smithy) or 0)
	if smithyLevel > 0 and #catalog > 0 then
		sectionHeader(scroll, nextRow(), "SMITHY RESEARCH")
		noteRow(scroll, nextRow(), "Kingdom-wide: every settlement's troops fight at the researched level.")
		for _, entry in ipairs(catalog) do
			local troop = tostring(entry.troop)
			local level = math.floor(tonumber(entry.researchLevel) or 1)
			local nextStep = entry.nextResearch
			if nextStep then
				local cost = nextStep.cost or {}
				actionRow(scroll, nextRow(), string.format(
					"%s Lv %d\nWood %d · Stone %d · Iron %d",
					Buildings.troopName(troop), level,
					math.floor(tonumber(cost.wood) or 0),
					math.floor(tonumber(cost.stone) or 0),
					math.floor(tonumber(cost.iron) or 0)
				), string.format("Study %d", level + 1),
					Color3.fromRGB(72, 72, 100), function()
						invokeQueue({ kind = "research", villageId = villageId, troop = troop })
					end)
			else
				noteRow(scroll, nextRow(), string.format("%s — mastered (Lv %d)", Buildings.troopName(troop), level))
			end
		end
	end
end

-- Every troop the report actually saw, in the canonical order. Zero counts are
-- omitted: "no axemen observed" and "0 axemen" are not the same claim.
local function armySummary(army: any, emptyText: string?): string
	local nothing = emptyText or "no troops at home"
	if typeof(army) ~= "table" then
		return nothing
	end
	local parts: { string } = {}
	for _, troop in Buildings.TROOP_ORDER do
		local count = math.floor(tonumber(army[troop]) or 0)
		if count > 0 then
			table.insert(parts, string.format("%d %s", count, Buildings.troopName(troop, count)))
		end
	end
	if #parts == 0 then
		return nothing
	end
	return table.concat(parts, ", ")
end

-- Everything in this village that would march on an attack. Counted by the
-- SAME shared function CommandService builds the dispatched army from, so the
-- number on the button cannot drift from the army that actually leaves.
-- Returns (fighting troops, noblemen available).
local function musterCount(village: any): (number, number)
	local _, fighting = Buildings.musterFrom(village and village.army, false)
	local _, _, nobles = Buildings.musterFrom(village and village.army, true)
	return fighting, nobles
end

local function reportFor(targetVillageId: string): any
	for _, report in ((latest.snapshot and latest.snapshot.scoutReports) or {}) do
		if report.targetVillageId == targetVillageId then return report end
	end
	return nil
end

-- An empty report slot is also part of what the player saw at the gate.
local function gateReport(march: any): string
	local report = reportFor(tostring(march.targetVillageId))
	return if report then tostring(report.id) else ""
end

local function battleVerdict(battle: any, myKingdom: string?): string
	local outcome = battle and battle.outcome
	if not outcome then
		return "In progress"
	end
	local iAttacked = tostring(battle.attackerKingdomId) == myKingdom
	local iWon = (outcome.winner == "attacker") == iAttacked
	if tostring(battle.status) == "retreated" then
		return if iAttacked then "Withdrew" else "They withdrew"
	end
	return if iWon then "Victory" else "Defeat"
end

-- ===== world map =====
--
-- [Adam, 2026-08-23] "I would be fine seeing a map of the world."
--
-- The world is ~11,000 studs across and Roblox streams out anything past about
-- a thousand, so a neighbour 2,300 studs away is not merely far - it is never
-- drawn at all. Walking to look at the world was never going to work. A map is
-- the honest answer: it shows what is out there without pretending you can see
-- it from your gate.
local MAP_CANVAS = 300

local function hexColour(value: any, fallback: Color3): Color3
	local text = tostring(value or "")
	local ok, colour = pcall(function()
		return Color3.fromHex(text)
	end)
	return if ok and text ~= "" then colour else fallback
end

local function buildMapTab(scroll: ScrollingFrame, village: any, villageId: string)
	local snapshot = latest.snapshot
	local kingdomId = myKingdomId()
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local villages = (snapshot and snapshot.world and snapshot.world.villages) or {}
	local width = tonumber(snapshot and snapshot.world and snapshot.world.width) or 50
	local height = tonumber(snapshot and snapshot.world and snapshot.world.height) or 50

	sectionHeader(scroll, nextOrder(), string.format("THE WORLD  ·  %d x %d tiles", width, height))

	local holder = Instance.new("Frame")
	holder.Name = "MapCanvas"
	holder.LayoutOrder = nextOrder()
	holder.Size = UDim2.new(1, -8, 0, MAP_CANVAS)
	holder.BackgroundColor3 = Color3.fromRGB(24, 30, 24)
	holder.BorderSizePixel = 0
	holder.Parent = scroll
	local square = Instance.new("UIAspectRatioConstraint")
	square.AspectRatio = 1
	square.DominantAxis = Enum.DominantAxis.Width
	square.Parent = holder

	-- A faint grid, so distance on the map reads as distance rather than as
	-- decoration. One line every ten tiles.
	for step = 1, 4 do
		local fraction = step / 5
		for _, horizontal in { true, false } do
			local line = Instance.new("Frame")
			line.BackgroundColor3 = Color3.fromRGB(40, 50, 40)
			line.BorderSizePixel = 0
			line.ZIndex = 2
			if horizontal then
				line.Size = UDim2.new(1, 0, 0, 1)
				line.Position = UDim2.new(0, 0, fraction, 0)
			else
				line.Size = UDim2.new(0, 1, 1, 0)
				line.Position = UDim2.new(fraction, 0, 0, 0)
			end
			line.Parent = holder
		end
	end

	local home = village
	for _, other in villages do
		local kingdom = kingdomFor(tostring(other.kingdomId))
		local isMine = tostring(other.kingdomId) == kingdomId
		local isFreehold = kingdom and tostring(kingdom.seatKind) == "freehold"

		local dot = Instance.new("Frame")
		dot.Name = tostring(other.id)
		dot.AnchorPoint = Vector2.new(0.5, 0.5)
		dot.Size = if isMine then UDim2.new(0, 14, 0, 14) else UDim2.new(0, 10, 0, 10)
		dot.Position = UDim2.new((tonumber(other.x) or 0) / width, 0, (tonumber(other.y) or 0) / height, 0)
		dot.BackgroundColor3 = if isMine then Color3.fromRGB(240, 200, 90)
			elseif isFreehold then Color3.fromRGB(150, 150, 140)
			else hexColour(kingdom and kingdom.color, Color3.fromRGB(190, 90, 80))
		dot.BorderSizePixel = 0
		dot.ZIndex = 3
		dot.Parent = holder
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = dot
		if not isMine then
			local hit = Instance.new("TextButton")
			hit.Name = "PlanAt_" .. tostring(other.id)
			hit.Text = ""
			hit.Size = UDim2.fromOffset(34, 34)
			hit.AnchorPoint = Vector2.new(0.5, 0.5)
			hit.Position = dot.Position
			hit.BackgroundTransparency = 1
			hit.ZIndex = 5
			hit.Parent = holder
			hit.Activated:Connect(function() selectTarget(tostring(other.id)) end)
		end
	end
	MarchMap.draw(holder, snapshot, nowServerSeconds)
	noteRow(scroll, nextOrder(),
		"Gold is yours. Grey is a Freehold. Tap a foreign village to scout or plan a march.\n› Outbound   » Returning   ·   Up to 6 columns", 64)

	-- The same settlements as a list, because a dot cannot tell you how far or
	-- who holds it.
	sectionHeader(scroll, nextOrder(), "SETTLEMENTS")
	local listed: { any } = {}
	for _, other in villages do
		if tostring(other.id) ~= tostring(villageId) then
			table.insert(listed, other)
		end
	end
	table.sort(listed, function(left, right)
		return tileDistance(home, left) < tileDistance(home, right)
	end)
	for _, other in listed do
		local kingdom = kingdomFor(tostring(other.kingdomId))
		local isFreehold = kingdom and tostring(kingdom.seatKind) == "freehold"
		local label = string.format("%s  ·  %d tiles", tostring(other.name), math.floor(tileDistance(home, other) + 0.5))
		if other.kingdomId == kingdomId then
			noteRow(scroll, nextOrder(), label .. "  ·  Yours")
		else
			local row = actionRow(scroll, nextOrder(), label .. "\n" .. (if isFreehold then "Freehold" else kingdomNameFor(tostring(other.kingdomId))),
				"Inspect", Color3.fromRGB(62, 82, 106), function() selectTarget(tostring(other.id)) end)
			row.Size = UDim2.new(1, -8, 0, 48)
			local name = row:FindFirstChild("Name") :: TextLabel
			name.TextWrapped = true
		end
	end
end

-- Both the War tab and the warning banner show sightings from the same
-- private snapshot. A warning suggests help but never issues an order.
local function watchText(report: any, now: number): string
	return string.format("%s  ·  from %s  ·  %s", villageLabel(report.targetVillageId),
		report.direction, MarchBriefing.window(report, now, TimeUtil.isoToEpoch))
end

-- A warning and the ordinary march list are separate decisions. Bind the
-- second tap to the visible offer, even when a heartbeat replaces the row.
local armedRecallId: string? = nil
local armedRecallAt = 0
local armedRecallContext: string? = nil
local nextRecallChange = math.huge

local function recallContext(report: any, key: string): string
	if not report then return "march|" .. key end
	return table.concat({ "watch", report.targetVillageId, report.direction or "", report.earliestArrival or "", report.latestArrival or "", key }, "|")
end

-- The server orders sightings by arrival. A column already at the walls
-- can wait there for minutes while another holding still has time for aid.
local function watchOffer(now: number): (any, any)
	local snapshot = latest.snapshot
	local first, approaching = nil, nil
	for _, report in (snapshot and snapshot.watchReports or {}) do
		if snapshot.world and not myVillage(report.targetVillageId) then continue end
		first = first or report
		if not approaching and report.status == "approaching" then
			local latestArrival = TimeUtil.isoToEpoch(report.latestArrival)
			if latestArrival and latestArrival > now then approaching = report end
		end
		local force = MarchBriefing.relief(snapshot, report, now, TimeUtil.isoToEpoch)
		if force then return report, force end
	end
	-- Even without a column to recall, a countdown is more urgent than
	-- a force already waiting at the walls.
	return approaching or first, nil
end

local function recallArmed(id: string, context: string): boolean
	return armedRecallId == id and armedRecallContext == context and os.clock() - armedRecallAt < 6
end

local function recall(id: string, context: string, confirming: boolean, key: string)
	if latest.status ~= "online" or latest.outdated then return end
	if confirming then
		if not recallArmed(id, context) then
			-- A tap can arrive between expiry and the next display tick.
			if armedRecallId == id and armedRecallContext == context then
				armedRecallId, armedRecallContext = nil, nil
			end
			if inTableView then
				toast("Confirmation expired. Review the march again.", false)
				buildTablePanel()
			end
			return
		end
		armedRecallId, armedRecallContext = nil, nil
		invokeQueue({ kind = "marchCancel", marchId = id, expectedRecallKey = key })
	else
		armedRecallId, armedRecallContext, armedRecallAt = id, context, os.clock()
	end
	if inTableView then buildTablePanel() end
end

local function scoutPowerText(report: any): string
	local power = tonumber(report.observedRealmOfPower)
	local maximum = tonumber(report.observedRealmOfPowerMax)
	if not power or not maximum or maximum <= 0 then
		return "Realm of Power: not recorded in this report"
	end
	return string.format("Realm of Power: %d / %d (observed)", math.floor(power), math.floor(maximum))
end

-- A whole march can fit inside a minute. Let report ages follow the shared
-- clock without rebuilding buttons or deciding whether intel is still valid.
local function stampReport(label: TextLabel, prefix: string, date: string?, suffix: string?)
	local previous: string? = nil
	local function paint(now: number?)
		local age = ageText(date, now)
		if age ~= previous then
			previous = age
			label.Text = prefix .. age .. (suffix or "")
		end
	end
	paint(nil)
	table.insert(panelRows, { label = label, baseText = prefix, refresh = paint })
end

-- A battle of mine that is still being fought.
local function openBattle(): any
	for _, battle in ((latest.snapshot and latest.snapshot.battleSessions) or {}) do
		if tostring(battle.status) == "open" then
			return battle
		end
	end
	return nil
end

-- An army of mine standing at a wall with no battle joined yet.
local function waitingMarch(): any
	for _, march in ((latest.snapshot and latest.snapshot.marches) or {}) do
		if tostring(march.status) == "awaiting_battle" and not march.battleId then
			return march
		end
	end
	return nil
end

-- An incoming snapshot can reach a table button before the banner repaints.
-- Training and the story must defer to the same orders as the banner.
local function dangerPending(): boolean
	local watch = latest.snapshot and latest.snapshot.watchReports
	return (watch and watch[1] ~= nil) or openBattle() ~= nil or waitingMarch() ~= nil
end

-- An echo at the ferry needs the exact same local market publication.
-- Never write a private choice to the streamed oar or the shared world.
local function ownsStoryPrompt(prompt: ProximityPrompt): boolean
	local detail = ownerDetailRoot(prompt)
	if not detail or detail:GetAttribute("PrivatePlayerGuiSource") or detail:GetAttribute("Foreign") then return false end
	local id = detail:GetAttribute("VillageId")
	if type(id) ~= "string" or localDetails[id] ~= detail or not myVillage(id) then return false end
	return prompt.Name ~= "ReadBell" or MerlinCouncil.atBell(detail, prompt)
end

-- Running only fires on speed changes. A player already walking when a
-- prompt is activated can pass its radius without sending another event.
local function inStoryRange(prompt: ProximityPrompt): boolean
	local anchor, character = prompt.Parent, player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not anchor or not anchor:IsA("BasePart") or not anchor:IsDescendantOf(workspace)
		or not root or not root:IsA("BasePart") then return false end
	if prompt.Name == "ReadOar" then
		if not prompt:FindFirstAncestor("FerrymansChair") then return false end
	elseif not ownsStoryPrompt(prompt) then
		return false
	end
	-- Swinging bronze must not move the six-stud interaction boundary.
	local rest = if prompt.Name == "ReadBell" then MerlinCouncil.bellCenter(prompt) else nil
	return ((rest or anchor.Position) - root.Position).Magnitude <= prompt.MaxActivationDistance
end

-- The player can leave a physical lesson between interruption polls,
-- even while a practice request waits for a scheduler turn or a reply.
practiceReady = function(): boolean
	local origin = practiceSiege.originPrompt
	if origin and not inStoryRange(origin) then
		exitTableView()
		return false
	end
	return inTableView and activeTab == "war" and practiceOpen and latest.status == "online"
		and not latest.outdated and not latest.sessionError and latest.snapshot ~= nil and tableInfo ~= nil
		and myVillage(tableInfo.villageId) ~= nil and not dangerPending()
end

-- An optional greeting on the very same owner's copy. Leaving the table
-- is complete even when the actor, the prompt or the motion is unavailable.
local function returnToElin(prompt: ProximityPrompt)
	if not inTableView or not practiceOpen or practiceSiege.originPrompt ~= prompt or prompt.Name ~= "TrainDefense" then return end
	exitTableView()
	if not invitation.ready() or not prompt.Enabled or not inStoryRange(prompt)
		or GuiService.ReducedMotionEnabled or not prompt:FindFirstAncestor("CaptainElin") then return end
	local cue = { prompt = prompt, expires = os.clock() + 1.5 }
	invitation.dawn = cue
	task.delay(1.5, function()
		if invitation.dawn == cue then invitation.dawn = nil end
	end)
end

local function takeDawn(prompt: ProximityPrompt): boolean
	local cue = invitation.dawn
	invitation.dawn = nil
	return cue ~= nil and cue.prompt == prompt and os.clock() < cue.expires and invitation.ready()
		and not GuiService.ReducedMotionEnabled and prompt.Enabled and inStoryRange(prompt)
end

local function openTableTraining(villageId: string, defend: boolean, flight: boolean?)
	if not inTableView or activeTab ~= "war" or practiceOpen or latest.status ~= "online" or latest.outdated
		or not latest.snapshot or dangerPending() then return end
	local detail = localDetails[villageId]
	local model = detail and detail:FindFirstChild("Merlin")
	local opened = if flight then practiceSiege:beginFlight()
		elseif defend then practiceSiege:beginDefense()
		else practiceSiege:beginTrial(if model and model:IsA("Model") then model else nil)
	if opened then
		disarmAttack()
		orders.scrollTop = true
		practiceOpen = true
		activeTab = "war"
		buildTablePanel()
	end
end

local function buildWarTab(scroll: ScrollingFrame, village: any, villageId: string)
	local snapshot = latest.snapshot
	local kingdomId = myKingdomId()
	nextRecallChange = math.huge
	if not kingdomId then return end
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	-- Place warnings first so a defending player doesn't have to find them
	-- under scout reports. Recall is available even while away from the table.
	local reports = snapshot.watchReports or {}
	if #reports > 0 then
		sectionHeader(scroll, nextOrder(), "WATCH FIRES  ·  " .. tostring(#reports))
		for _, report in reports do
			local label = noteRow(scroll, nextOrder(), "", 40)
			label.TextColor3 = Color3.fromRGB(255, 188, 129)
			local function paint(now: number)
				label.Text = "  " .. watchText(report, now)
			end
			paint(nowServerSeconds())
			table.insert(panelRows, { label = label, baseText = "", refresh = paint })
			local force = MarchBriefing.relief(snapshot, report, nowServerSeconds(), TimeUtil.isoToEpoch)
			if force then
				nextRecallChange = math.min(nextRecallChange, force.recheckAt)
				local context = recallContext(report, force.key)
				local armed = recallArmed(force.id, context)
				local row = actionRow(scroll, nextOrder(), string.format("%d bound for %s", force.count,
					villageLabel(force.destination)), if armed then "Turn back?" else "Recall",
					Color3.fromRGB(125, 67, 40), function()
						if scroll.Parent ~= tablePanel or not inTableView or activeTab ~= "war" then return end
						for _, current in latest.snapshot.watchReports or {} do
							if recallContext(current, force.key) ~= context then continue end
							local stillReady = MarchBriefing.relief(latest.snapshot, current, nowServerSeconds(), TimeUtil.isoToEpoch)
							if stillReady and stillReady.id == force.id and stillReady.key == force.key then
								recall(force.id, context, armed, force.key)
								return
							end
						end
						armedRecallId, armedRecallContext = nil, nil
						toast("The timing changed. Check your marches.", false)
						buildTablePanel()
					end)
				row.Size = UDim2.new(1, -8, 0, 48)
				local name = row:FindFirstChild("Name") :: TextLabel
				name.TextWrapped = true
			end
		end
	end

	if not dangerPending() then
		local function ready(): boolean
			local current = latest.snapshot
			if not inTableView or activeTab ~= "war" or practiceOpen or latest.outdated or not tableInfo
				or latest.status ~= "online" or not current or dangerPending()
				or scroll.Parent ~= tablePanel then return false end
			local bound = myVillage(tableInfo.villageId)
			return bound ~= nil and tostring(bound.id) == villageId
		end
		sectionHeader(scroll, nextOrder(), "TRAIN AT THE WAR TABLE")
		actionRow(scroll, nextOrder(), "Draw three routes on a scouted training fort. No troops or resources spent.", "Practice siege", Color3.fromRGB(91, 67, 39), function()
			if not ready() then return end
			disarmAttack()
			practiceOpen = true
			buildTablePanel()
		end)
		actionRow(scroll, nextOrder(), "The Gate That Stood. Guide Arthur’s riders with magic.", "Play as Merlin", Color3.fromRGB(64, 63, 120), function()
			if ready() then openTableTraining(villageId, false) end
		end)
		actionRow(scroll, nextOrder(), "Follow the kestrel. Avoid tower fire with the practice Vanguard.", "Fly with Toma", Color3.fromRGB(54, 84, 62), function()
			if ready() then openTableTraining(villageId, false, true) end
		end)
		actionRow(scroll, nextOrder(), "Try two defenses with Captain Elin. No city orders.", "Train defense", Color3.fromRGB(43, 78, 70), function()
			if ready() then openTableTraining(villageId, true) end
		end)
	end

	local scoutsOnHand = math.floor(tonumber(village.army and village.army.scout) or 0)
	-- A scout rides immediately. A queued tap on a retired row must not
	-- send a real spy to a new ruler or survive a reconnect.
	local scoutRoads = MarchBriefing.departures(snapshot.marches, kingdomId, villageId, "scout")
	local function scoutNote(id: string): string
		local road = scoutRoads[id]
		if not road or road.travelling == 0 then return "" end
		return if road.travelling == 1 then "\nScout party on the road" else "\n" .. road.travelling .. " scout parties on the road"
	end
	local scoutRevision = connectionRevision
	local function scout(id: string, ownerId: string)
		if scroll.Parent ~= tablePanel or not inTableView or activeTab ~= "war" or practiceOpen
			or latest.status ~= "online" or latest.outdated or latest.sessionError
			or connectionRevision ~= scoutRevision then return end
		local home, target = myVillage(villageId), villageById(id)
		if not home or not target or target.kingdomId ~= ownerId or target.kingdomId == myKingdomId() then
			toast("The map changed. Review the target before scouting.", false)
			return
		end
		local available = math.floor(tonumber(home.army and home.army.scout) or 0)
		if available < Buildings.SCOUT_PARTY then
			for _, march in latest.snapshot.marches or {} do
				if march.kind == "scout" and (march.status == "returning" or march.status == "outbound")
					and march.fromVillageId == villageId
					and march.kingdomId == myKingdomId() then
					toast("Spies are away. Check On the March for their return.", false)
					return
				end
			end
			toast("Train spies at the Barracks with a Stable standing.", false)
			return
		end
		if available ~= scoutsOnHand then
			toast("Spy count changed. Review the road before sending another party.", false)
			buildTablePanel()
			return
		end
		local known = if scoutRoads[id] then scoutRoads[id].seen else {}
		local current = MarchBriefing.departures(latest.snapshot.marches, kingdomId, villageId, "scout")
		if MarchBriefing.unseen(known, current[id]) then
			toast("Scout movements changed. Review your orders first.", false)
			buildTablePanel()
			return
		end
		invokeQueue({ kind = "scout", villageId = villageId, targetVillageId = id, quantity = Buildings.SCOUT_PARTY,
			expectedOwner = ownerId, expectedScouts = scoutsOnHand, expectedDepartures = known })
	end

	local targets: { any } = {}
	local selected: any = nil
	for _, candidate in snapshot.world.villages do
		if candidate.kingdomId ~= kingdomId then
			table.insert(targets, candidate)
			if candidate.id == orders.target then selected = candidate end
		end
	end
	table.sort(targets, function(left, right)
		return tileDistance(village, left) < tileDistance(village, right)
	end)

	local total, noblesOnHand = musterCount(village)
	local conquering = rideWithNobles and noblesOnHand > 0
	if selected then
		local targetId = tostring(selected.id)
		local distance = tileDistance(village, selected)
		local report = reportFor(targetId)
		sectionHeader(scroll, nextOrder(), string.upper(tostring(selected.name)) .. "  ·  " .. math.round(distance) .. " TILES")
		local targetOwner = tostring(selected.kingdomId)
		local owner = kingdomNameFor(targetOwner)
		dualActionRow(scroll, nextOrder(), owner .. "  ·  Spies at home " .. scoutsOnHand .. scoutNote(targetId), {
			label = "Scout", color = Color3.fromRGB(62, 92, 138), onClick = function() scout(targetId, targetOwner) end,
		}, {
			label = "Back", color = Color3.fromRGB(68, 64, 58), onClick = function() selectTarget(nil) end,
		})
		if report then
			local seen = report.targetKingdomName
			local identified = typeof(seen) == "string" and seen ~= ""
			local caption = if identified then "Scout saw " .. seen else "Scouted"
			local observation = "\n" .. armySummary(report.observedArmy, "empty garrison")
			if identified and kingdomFor(tostring(selected.kingdomId)) and owner ~= seen then
				observation ..= "\nMap shows " .. owner
			end
			local intel = noteRow(scroll, nextOrder(), "", 32)
			stampReport(intel, "  " .. caption .. "  ·  ", report.createdAt, observation)
			local divisor = Buildings.MUSTER_DIVISORS[orders.size]
			local army, fighters, counts = Buildings.musterFrom(village.army, conquering, divisor)
			local forecast = MarchBriefing.estimate(snapshot.attackTravel, army, distance)
			local sizeNames = { "All", "Half", "Quarter" }
			actionRow(scroll, nextOrder(), string.format("%d march  ·  %d guard", fighters, total - fighters),
				sizeNames[orders.size] .. "  ›", Color3.fromRGB(98, 80, 46), function()
					disarmAttack()
					orders.size = orders.size % #Buildings.MUSTER_DIVISORS + 1
					buildTablePanel()
				end)
			local roster = noteRow(scroll, nextOrder(), if fighters == 0 then
				(if total > 0 then "No fighters in this group. Choose a larger force." else "Train fighters at your Barracks first.")
				else armySummary(army) .. (if divisor > 1 then " · Each fighter type rounds down." else ""), 36)
			roster.AutomaticSize = Enum.AutomaticSize.Y

			local eta = if not forecast then 0 elseif orders.route == "road" then forecast.road else forecast.woods
			local reportId = tostring(report.id)
			local road = MarchBriefing.departures(snapshot.marches, kingdomId, villageId, "attack")[targetId]
			if road and road.travelling > 0 then
				noteRow(scroll, nextOrder(), "Another force is on this route. Check On the March before sending more.", 44)
			end
			if fighters < 1 or not forecast or (orders.army and
				(Buildings.armyKey(orders.army) ~= Buildings.armyKey(army) or os.clock() - orders.armedAt >= 8
				or orders.reviewOwner ~= targetOwner or orders.reviewReport ~= reportId
				or orders.reviewEta ~= eta or orders.reviewGuard ~= total - fighters
				or MarchBriefing.unseen(orders.reviewDepartures, road))) then
				disarmAttack()
			end
			if fighters > 0 and forecast then
				sectionHeader(scroll, nextOrder(), "ROUTE  ·  " .. Buildings.troopName(forecast.slowest) .. " set the pace")
				for _, route in { "road", "woods" } do
					local chosen = orders.route == route
					local description = if route == "road" then "Road · Seen earlier" else "Woods · More cover"
					local duration = if route == "road" then forecast.road else forecast.woods
					local row = actionRow(scroll, nextOrder(), description,
						(if chosen then "✓  " else "") .. clockText(duration),
						if chosen then Color3.fromRGB(65, 110, 78) else Color3.fromRGB(53, 58, 68), function()
							disarmAttack()
							orders.route = route
							buildTablePanel()
						end)
					row.Size = UDim2.new(1, -8, 0, 46)
				end
				local reviewedArmy = orders.army
				local armed = reviewedArmy ~= nil
				local label = if conquering then string.format("Conquer · %d Count%s", counts, if counts == 1 then "" else "s") else "Raid · Spies stay"
				local send = actionRow(scroll, nextOrder(), label, if armed then "Send now" else "Review",
					if armed then Color3.fromRGB(165, 58, 42) else Color3.fromRGB(112, 80, 47), function()
						if not inTableView or activeTab ~= "war" or practiceOpen or scroll.Parent ~= tablePanel
							or orders.target ~= targetId then return end
						if latest.status ~= "online" or latest.outdated or not myVillage(villageId) then
							disarmAttack()
							return
						end
						if armed and (orders.army ~= reviewedArmy or os.clock() - orders.armedAt >= 8) then return end
						if not armed then
							orders.army, orders.armedAt = army, os.clock()
							orders.reviewOwner, orders.reviewReport = targetOwner, reportId
							orders.reviewEta, orders.reviewGuard = eta, total - fighters
							orders.reviewDepartures = if road then road.seen else {}
							buildTablePanel()
							task.delay(8.05, function()
								if inTableView and orders.army == army then
									disarmAttack()
									buildTablePanel()
								end
							end)
							return
						end
						local expected, seen = reviewedArmy, orders.reviewDepartures
						disarmAttack()
						invokeQueue({
							kind = "attack", villageId = villageId, targetVillageId = targetId, plan = table.clone(attackPlan),
							withNobles = conquering, musterDivisor = divisor, route = orders.route, expectedArmy = expected,
							expectedOwner = targetOwner, expectedReport = report.id, expectedGuard = total - fighters,
							expectedTravelSeconds = eta, expectedDepartures = seen,
						})
						buildTablePanel()
					end)
				send.Size = UDim2.new(1, -8, 0, 46)
				if armed then
					local summary = string.format("Confirm %d fighters%s via %s to %s. ETA %s. %d fighters remain.",
						fighters, if counts == 1 then " + 1 Count" elseif counts > 1 then " + " .. counts .. " Counts" else "", orders.route,
						tostring(selected.name), clockText(eta), total - fighters)
					local review = noteRow(scroll, nextOrder(), summary, 46)
					review.AutomaticSize = Enum.AutomaticSize.Y
					review.TextColor3 = HUD_GOLD
					-- Facts the commander can already see. Merlin has no
					-- access to the target's current army or resources.
					local counsel = MerlinStory.counsel(orders.route, total - fighters,
						forecast.woods - forecast.road, report.targetKingdomName,
						if kingdomFor(targetOwner) then owner else "")
					local advice = noteRow(scroll, nextOrder(), "Merlin   /   " .. counsel, 44)
					advice.AutomaticSize = Enum.AutomaticSize.Y
				end
			elseif fighters > 0 then
				noteRow(scroll, nextOrder(), "Travel times unavailable. Check the world server version.", 44)
			end
		else
			disarmAttack()
			noteRow(scroll, nextOrder(), "Scout this settlement before ordering an attack.", 40)
		end
	else
		disarmAttack()
		orders.target = nil
		sectionHeader(scroll, nextOrder(), string.format("DESTINATIONS  ·  %d spies", scoutsOnHand))
		if #targets == 0 then noteRow(scroll, nextOrder(), "No foreign settlements in this world yet.") end
		for _, target in targets do
			local targetId, targetOwner = tostring(target.id), tostring(target.kingdomId)
			local scouted = reportFor(targetId) ~= nil
			local text = string.format("%s\n%d tiles  ·  %s", tostring(target.name), math.round(tileDistance(village, target)),
				if scouted then "Scouted" else "Unknown") .. scoutNote(targetId)
			local row = dualActionRow(scroll, nextOrder(), text, {
				label = "Scout", color = Color3.fromRGB(62, 92, 138), onClick = function() scout(targetId, targetOwner) end,
			}, {
				label = if scouted then "Plan" else "Inspect",
				color = if scouted then Color3.fromRGB(134, 88, 51) else Color3.fromRGB(66, 65, 75),
				onClick = function() selectTarget(targetId) end,
			})
			row.Size = UDim2.new(1, -8, 0, 50)
		end
	end
	if scoutsOnHand < Buildings.SCOUT_PARTY then
		noteRow(scroll, nextOrder(), "Spies train at the Barracks once a Stable is standing.", 38)
		actionRow(scroll, nextOrder(), Buildings.SCOUT_PRESET.label, "Recruit", Color3.fromRGB(60, 50, 80), function()
			invokeQueue({
				kind = "recruit", villageId = villageId, troop = Buildings.SCOUT_PRESET.troop,
				quantity = Buildings.SCOUT_PRESET.quantity,
			})
		end)
	end

	-- --- noblemen: the only way a village ever changes hands ---
	sectionHeader(scroll, nextOrder(), string.format("NOBLEMEN  ·  %d on hand", noblesOnHand))
	if noblesOnHand < 1 then
		noteRow(scroll, nextOrder(),
			"Train a Count at the Academy. To press a claim, he must survive with more than half his escort.", 56)
		actionRow(scroll, nextOrder(), Buildings.NOBLE_PRESET.label, "Recruit", Color3.fromRGB(85, 70, 30), function()
			invokeQueue({
				kind = "recruit",
				villageId = villageId,
				troop = Buildings.NOBLE_PRESET.troop,
				quantity = Buildings.NOBLE_PRESET.quantity,
			})
		end)
	else
		noteRow(scroll, nextOrder(), if rideWithNobles
			then "Counts RIDE. One Count acts per attack and can never break more than HALF a settlement's hold, so conquest always takes at least two attacks — and the hold grows back 1% an hour if you stop."
			else "Counts stay home. Turn this on to attempt a conquest rather than a raid.", 56)
		actionRow(scroll, nextOrder(),
			if rideWithNobles then "Conquest: noblemen ride" else "Raid: noblemen stay home",
			if rideWithNobles then "Stand down" else "Ride",
			if rideWithNobles then Color3.fromRGB(152, 112, 42) else Color3.fromRGB(50, 50, 60), function()
				rideWithNobles = not rideWithNobles
				-- The armed target was armed for a DIFFERENT order.
				disarmAttack()
				buildTablePanel()
			end)
	end

	-- --- attack plan ---
	sectionHeader(scroll, nextOrder(), "ATTACK PLAN")
	noteRow(scroll, nextOrder(), "Your plan stands even if you go offline. Route sets travel time. Approach sets battle tactics.", 56)
	for _, axis in Buildings.ATTACK_PLAN_AXES do
		local current = attackPlan[axis.key] or axis.options[1]
		actionRow(scroll, nextOrder(), string.format("%s: %s", axis.label, current), "Change",
			Color3.fromRGB(45, 45, 60), function()
				local nextIndex = 1
				for index, option in axis.options do
					if option == current then
						nextIndex = (index % #axis.options) + 1
						break
					end
				end
				disarmAttack()
				attackPlan[axis.key] = axis.options[nextIndex]
				buildTablePanel()
			end)
	end

	-- --- on the march ---
	local marches = (snapshot and snapshot.marches) or {}
	sectionHeader(scroll, nextOrder(), "ON THE MARCH")
	local moving = 0
	for _, march in marches do
		if march.kingdomId and march.kingdomId ~= kingdomId then continue end
		local status = tostring(march.status)
		if status == "outbound" or status == "returning" then
			moving += 1
			local what = if tostring(march.kind) == "scout" then "Scouts" elseif march.route == "woods" then "Woods" elseif march.route == "road" then "Road" else "Army"
			local where = villageLabel(tostring(march.targetVillageId))
			local heading = if status == "returning"
				then string.format("%s returning from %s", what, where)
				else string.format("%s → %s", what, where)
			if status == "returning" then
				local home = villageById(march.fromVillageId)
				if home and home.kingdomId ~= kingdomId then
					heading = string.format("%s approaching the gate · %s has fallen", what, home.name)
				elseif march.kind == "attack" and typeof(march.returnFromFraction) == "number" then
					-- The target was never reached. A later diversion carries
					-- a new road and clears the original turnaround fraction.
					heading = what .. " · Recalled before " .. where .. " · returning"
					if home then heading ..= " to " .. tostring(home.name) end
				elseif home then
					heading ..= " to " .. tostring(home.name)
				end
				if kingdomId and march.kingdomId == kingdomId and typeof(march.army) == "table" then
					heading ..= "\nOn the road · " .. armySummary(march.army, "no troops")
				end
			end
			local arrival = TimeUtil.isoToEpoch(march.arrivesAt)
			countdownRow(scroll, nextOrder(), heading, arrival)
			if status == "outbound" and arrival and arrival > nowServerSeconds() then
				nextRecallChange = math.min(nextRecallChange, arrival)
				-- Recall is two taps (arm, confirm) - the cost of a stray tap
				-- is a doubled road, which is real on a 900-second Count march.
				local marchId = tostring(march.id)
				local key = MarchBriefing.recallKey(march)
				local context = recallContext(nil, key)
				local armed = recallArmed(marchId, context)
				actionRow(scroll, nextOrder(),
					if armed then "Turn back now?" else "",
					if armed then "RECALL - sure?" else "Recall",
					if armed then Color3.fromRGB(120, 60, 40) else Color3.fromRGB(70, 55, 45), function()
						if scroll.Parent ~= tablePanel or not inTableView or activeTab ~= "war" then return end
						for _, current in latest.snapshot.marches or {} do
							local arrival = TimeUtil.isoToEpoch(current.arrivesAt)
							if tostring(current.id) == marchId and current.status == "outbound"
								and current.kingdomId == myKingdomId() and arrival and arrival > nowServerSeconds()
								and MarchBriefing.recallKey(current) == key then
								recall(marchId, context, armed, key)
								return
							end
						end
						armedRecallId, armedRecallContext = nil, nil
						buildTablePanel()
					end)
			end
		elseif status == "awaiting_battle" then
			moving += 1
			local where = villageLabel(tostring(march.targetVillageId))
			local seen = gateReport(march)
			actionRow(scroll, nextOrder(), string.format("Army at the walls of %s", where), "Take field",
				Color3.fromRGB(105, 45, 35), function()
					if scroll.Parent ~= tablePanel or not inTableView or activeTab ~= "war" or practiceOpen then return end
					local current = latest.snapshot and latest.snapshot.marches
					if not current or not table.find(current, march) or march.status ~= "awaiting_battle" then return end
					if march.battleId then
						local joined = battleById(tostring(march.battleId))
						if joined then enterBattle(joined) end
						return
					end
					invokeQueue({ kind = "battleOpen", marchId = tostring(march.id), plan = attackPlan, expectedReport = seen })
				end)
		end
	end
	if moving == 0 then
		noteRow(scroll, nextOrder(), "Nobody is on the road.")
	end

	-- --- scout reports ---
	sectionHeader(scroll, nextOrder(), "SCOUT REPORTS")
	local reports = (snapshot and snapshot.scoutReports) or {}
	local sorted: { any } = {}
	for _, report in reports do
		table.insert(sorted, report)
	end
	table.sort(sorted, function(left, right)
		return tostring(left.createdAt) > tostring(right.createdAt)
	end)
	if #sorted == 0 then
		noteRow(scroll, nextOrder(), "None yet. Send scouts at a neighbour to learn what they hold.")
	end
	for index, report in sorted do
		if index > 5 then
			break
		end
		local card = stackedCard(scroll, nextOrder(), Color3.fromRGB(26, 30, 26))
		card.BackgroundTransparency = 0.15

		local body = wrappedLabel(card, "Body", "")
		local observed = report.observedBuildings or {}
		local seen = report.targetKingdomName
		local caption = if typeof(seen) == "string" and seen ~= "" then "Scout saw " .. seen else "Ruler unknown"
		local current = report.targetVillageId and villageById(report.targetVillageId)
		local realm = current and kingdomFor(current.kingdomId)
		if realm and realm.name and realm.name ~= "" and realm.name ~= seen then
			caption ..= "\nCurrent map: " .. realm.name
		end
		local details = string.format(
			"%s\n%s\n%s\nWood %d · Stone %d · Iron %d\nRampart Lv %d · Headquarters Lv %d\n%s\nseen ",
			tostring(report.targetVillageName),
			caption,
			armySummary(report.observedArmy),
			math.floor(tonumber(report.observedResources and report.observedResources.wood) or 0),
			math.floor(tonumber(report.observedResources and report.observedResources.stone) or 0),
			math.floor(tonumber(report.observedResources and report.observedResources.iron) or 0),
			math.floor(tonumber(observed.wall) or 0),
			math.floor(tonumber(observed.hq) or 0),
			scoutPowerText(report)
		)
		stampReport(body, details, report.createdAt)
	end

	-- --- battle reports ---
	-- The snapshot carries every battle this kingdom was in, as attacker OR
	-- defender, so a raid on your own walls reads here too.
	sectionHeader(scroll, nextOrder(), "BATTLE REPORTS")
	local battles: { any } = {}
	for _, battle in ((snapshot and snapshot.battleSessions) or {}) do
		if battle.outcome and kingdomId and (battle.attackerKingdomId == kingdomId or battle.defenderKingdomId == kingdomId) then
			table.insert(battles, battle)
		end
	end
	table.sort(battles, function(left, right)
		return tostring(left.resolvedAt or left.openedAt) > tostring(right.resolvedAt or right.openedAt)
	end)
	if #battles == 0 then
		noteRow(scroll, nextOrder(), "No battles fought yet.")
	end
	for index, battle in battles do
		if index > 4 then
			break
		end
		local outcome = battle.outcome
		local iAttacked = tostring(battle.attackerKingdomId) == kingdomId
		local mine = if iAttacked then outcome.attackerCasualties else outcome.defenderCasualties
		local theirs = if iAttacked then outcome.defenderCasualties else outcome.attackerCasualties
		local loot = outcome.loot or { wood = 0, stone = 0, iron = 0 }
		local lootTotal = math.floor((tonumber(loot.wood) or 0) + (tonumber(loot.stone) or 0) + (tonumber(loot.iron) or 0))
		local yieldedCount = 0
		for _, troop in Buildings.TROOP_ORDER do
			yieldedCount += math.floor(tonumber(outcome.yielded and outcome.yielded[troop]) or 0)
		end

		local card = stackedCard(scroll, nextOrder(), if battleVerdict(battle, kingdomId) == "Victory"
			then Color3.fromRGB(26, 34, 26)
			else Color3.fromRGB(38, 26, 26))
		card.BackgroundTransparency = 0.15

		-- The same scene, from the same seed, as the one that played live.
		local watch = Instance.new("TextButton")
		watch.Size = UDim2.new(1, 0, 0, 44)
		watch.LayoutOrder = 2
		watch.BackgroundColor3 = Color3.fromRGB(50, 50, 62)
		watch.TextColor3 = Color3.new(1, 1, 1)
		watch.Font = Enum.Font.GothamBold
		watch.TextScaled = false
		watch.TextSize = 14
		watch.Text = "Watch it play out"
		watch.Parent = card
		watch.Activated:Connect(function()
			enterBattle(battle)
		end)

		local body = wrappedLabel(card, "Body", "")
		body.LayoutOrder = 1
		local lines = {
			string.format("%s — %s %s", battleVerdict(battle, kingdomId),
				if iAttacked then "attack on" else "defence of", villageLabel(tostring(battle.defenderVillageId))),
			"Your losses: " .. armySummary(mine, "none"),
			"Their losses: " .. armySummary(theirs, "none"),
		}
		if battle.status == "resolved" and typeof(outcome.orderBonus) == "number" and typeof(battle.acceptedOrders) == "number" then
			local count = battle.acceptedOrders
			table.insert(lines, string.format("%d %s · +%d%% attack", count,
				if count == 1 then "order" else "orders", math.round(outcome.orderBonus * 100)))
		end
		if lootTotal > 0 then
			table.insert(lines, string.format("%d resources %s", lootTotal, if iAttacked then "taken" else "lost"))
		end
		if yieldedCount > 0 then
			table.insert(lines, string.format("%d %s surrendered and now serve %s",
				yieldedCount, if yieldedCount == 1 then "soldier" else "soldiers", if iAttacked then "you" else "them"))
		end
		local returnDue: number? = nil
		local returnHome = nil
		local settlement = battle.settlement
		if settlement and settlement.claim then
			local claim = settlement.claim
			if claim.kind == "captured" then
				table.insert(lines, string.format("Ownership changed · New hold %d / %d at capture", claim.newHold, claim.maximum))
				local city = villageById(battle.defenderVillageId)
				local realm = city and kingdomFor(city.kingdomId)
				if realm and realm.name and realm.name ~= "" and city.kingdomId ~= battle.attackerKingdomId then
					table.insert(lines, "Map now: " .. realm.name)
				end
			elseif claim.kind == "shaken" then
				table.insert(lines, string.format("Hold after battle · %d → %d / %d", claim.before, claim.remaining, claim.maximum))
			elseif claim.kind == "held" then
				table.insert(lines, "Ownership held")
				if claim.reason == "no_escort" then
					table.insert(lines, "A Count needs an escort to claim land.")
				elseif claim.reason == "escort_lost" then
					table.insert(lines, "Too few guards survived to press a claim.")
				end
			end
			if claim.countsSpent == 1 then table.insert(lines, "One Count used") end
			local wall = settlement.wallLevelsLost
			if wall and wall > 0 then
				table.insert(lines, string.format("%d wall %s lost", wall, if wall == 1 then "level" else "levels"))
			end
			if iAttacked and settlement.returning > 0 then
				table.insert(lines, string.format("%d sent home", settlement.returning))
				for _, march in marches do
					if march.id == battle.marchId and march.status == "returning" then
						returnDue = TimeUtil.isoToEpoch(march.arrivesAt)
						returnHome = villageById(march.fromVillageId)
						break
					end
				end
			end
		end
		local base = table.concat(lines, "\n")
		if returnDue then
			local due = returnDue
			local fallen = returnHome and returnHome.kingdomId ~= kingdomId
			if fallen then base ..= "\n" .. returnHome.name .. " has fallen" end
			local function paintReturn(now: number)
				local left = math.ceil(due - now)
				local detail = if left <= 0 then " · Awaiting news"
					elseif fallen then string.format(" · %ds to the gate", left)
					elseif returnHome then string.format(" · %ds to return to %s", left, returnHome.name)
					else string.format(" · %ds to return", left)
				body.Text = base .. detail .. "\nBattle · " .. ageText(battle.resolvedAt, now)
			end
			paintReturn(nowServerSeconds())
			table.insert(panelRows, { label = body, baseText = base, refresh = paintReturn })
		else
			stampReport(body, base .. "\nBattle · ", battle.resolvedAt)
		end
	end

	-- --- the herald: the realm's notifications, finally shown to the player
	-- who earned them. Every "X reached level N" / "No claim" line was
	-- written to the database and never rendered anywhere (audit matrix M).
	sectionHeader(scroll, nextOrder(), "THE HERALD")
	local notices = (snapshot and snapshot.notifications) or {}
	if #notices == 0 then
		noteRow(scroll, nextOrder(), "Nothing to report. The realm will speak when something happens.")
	end
	for index, notice in ipairs(notices) do
		if index > 8 then
			break
		end
		noteRow(scroll, nextOrder(), string.format("%s  ·  %s", tostring(notice.message), ageText(notice.createdAt)), 34)
	end
end

-- Only the table takes the camera. A street lesson keeps Roblox's
-- walking view until the player deliberately selects a table page.
local function frameTable(info: TableView)
	local center = Vector3.new(info.centerX, 0, info.centerZ)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 150, 70), center)
end

function buildTablePanel()
	-- A world heartbeat must not destroy a finger stroke in progress. Practice
	-- has no live-world state; the next completed gesture can safely rebuild it.
	if practiceOpen and practiceSiege:isDrawing() then
		if not myVillage(tableInfo and tableInfo.villageId) then exitTableView() end
		return
	end
	-- The panel is rebuilt on every heartbeat so it can never show stale
	-- state. Carry the scroll position across, or a player reading a scout
	-- report gets yanked to the top every 10 seconds.
	local keptScroll: Vector2? = nil
	local contentView = if practiceOpen and activeTab == "war" then "practice" else activeTab
	if tablePanel then
		local previous = tablePanel:FindFirstChild("Body")
		if previous and previous:IsA("ScrollingFrame") and tablePanel:GetAttribute("ContentView") == contentView then
			keptScroll = previous.CanvasPosition
		end
		tablePanel:Destroy()
		tablePanel = nil
	end
	table.clear(panelRows)
	local village = myVillage(tableInfo and tableInfo.villageId)
	if not village then
		if inTableView then
			exitTableView()
		end
		return
	end
	local villageId = tostring(village.id)
	if tableInfo and tableInfo.onFootLesson and not practiceOpen then
		tableInfo.onFootLesson = nil
		frameTable(tableInfo)
	end

	local viewport = camera.ViewportSize
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local safeLeft = math.max(math.floor(topLeftInset.X) + 8, 8)
	local safeRight = math.max(math.floor(bottomRightInset.X) + 8, 8)
	local safeBottom = math.max(math.floor(bottomRightInset.Y) + 8, 8)
	local panelTop = if resourceBar.Visible
		then resourceBar.Position.Y.Offset + resourceBar.Size.Y.Offset + 8
		else math.max(math.floor(topLeftInset.Y) + 8, 8)
	if latest.status == "online" and not latest.outdated and not latest.sessionError and (openBattle() or waitingMarch()) then
		panelTop = math.max(panelTop, math.max(math.floor(topLeftInset.Y) + 6, 6) + 58)
	end
	local usableWidth = math.max(1, math.floor(viewport.X) - safeLeft - safeRight)
	local panelWidth = math.min(340, usableWidth)
	local panelHeight = math.max(128, math.floor(viewport.Y) - panelTop - safeBottom)
	-- If a square would be taller than the scroll window, put it beside
	-- the controls. Reserve 268px for controls when possible. A 224px
	-- minimum board keeps the flags inside and the tower labels apart.
	local gap, boardEdge = 8, 0
	if contentView == "practice" and panelHeight - 108 < panelWidth - 12 then
		local controls = math.clamp(usableWidth - 224 - gap, 232, 268)
		local fit = math.min(328, panelHeight, usableWidth - controls - gap)
		if fit >= 224 then
			boardEdge = fit
			panelWidth = math.min(panelWidth, usableWidth - boardEdge - gap)
		end
	end
	local panel = Instance.new("Frame")
	panel.Name = "TablePanel"
	panel:SetAttribute("ContentView", contentView)
	panel.Size = UDim2.fromOffset(panelWidth, panelHeight)
	panel.Position = UDim2.fromOffset(safeLeft + (if boardEdge > 0 then boardEdge + gap else 0), panelTop)
	panel.BackgroundColor3 = Color3.fromRGB(18, 18, 26)
	panel.BackgroundTransparency = 0.02
	panel.ZIndex = 2
	panel.Parent = gui
	addCorner(panel, 6)
	addStroke(panel, HUD_GOLD, 0.45)
	tablePanel = panel

	-- tab bar
	local tabs = Instance.new("Frame")
	tabs.Name = "Tabs"
	tabs.Size = UDim2.new(1, 0, 0, 52)
	tabs.BackgroundTransparency = 1
	tabs.Parent = panel
	-- Preserve a reader's place on a new sighting. Only a deliberate tap
	-- on this panel's marked tab should take them up to Watch Fires.
	local function watchHere(): boolean
		local reports = latest.snapshot and latest.snapshot.watchReports
		return activeTab == "war" and not practiceOpen and reports ~= nil and reports[1] ~= nil
	end
	local showWatch = watchHere()
	local function makeTab(name: string, label: string, xScale: number)
		local button = Instance.new("TextButton")
		button.Name = name
		button.Size = UDim2.new(1 / 3, -6, 1, -8)
		button.Position = UDim2.new(xScale, 4, 0, 4)
		button.BackgroundColor3 = if activeTab == name then Color3.fromRGB(55, 65, 90) else Color3.fromRGB(28, 28, 36)
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBold
		button.TextScaled = false
		button.TextSize = 14
		button.Text = label
		button.Parent = tabs
		button.Activated:Connect(function()
			if not inTableView or tablePanel ~= panel then return end
			if activeTab ~= name or practiceOpen or (name == "war" and showWatch and watchHere()) then
				practiceOpen = false
				practiceSiege:hide()
				disarmAttack()
				orders.scrollTop = true
				activeTab = name
				buildTablePanel()
			end
		end)
	end
	makeTab("village", "Village", 0)
	makeTab("war", if showWatch then "↑ Watch" elseif dangerPending() then "War  !" else "War", 1 / 3)
	makeTab("map", "Map", 2 / 3)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Body"
	scroll.Size = UDim2.new(1, 0, 1, -108)
	scroll.Position = UDim2.new(0, 0, 0, 56)
	scroll.CanvasSize = UDim2.new()
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.BackgroundTransparency = 1
	scroll.ScrollBarThickness = 6
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = scroll

	if activeTab == "war" and practiceOpen then
		local board: Frame? = nil
		if boardEdge > 0 then
			local host = Instance.new("Frame")
			host.Name = "PracticeBoard"
			host.BackgroundTransparency = 1
			host.Size = UDim2.fromOffset(boardEdge, boardEdge)
			host.Position = UDim2.fromOffset(-boardEdge - gap, 0)
			host.Parent = panel
			board = host
		end
		local stitch = invitation.stitch
		local home = localDetails[villageId]
		local flight = practiceSiege.trial and practiceSiege.trial.flight
		local hang = nil
		if stitch and home and flight and flight.reading and flight.reading.clear and stitch(home,nil) then
			local record = practiceSiege.result
			hang = function()
				if not practiceOpen or tablePanel ~= panel or not record or practiceSiege.result ~= record
					or home ~= localDetails[villageId] or not practiceReady() then return end
				local ok, sewn = pcall(stitch,home,record.validated.routes.vanguard)
				exitTableView()
				if not ok or not sewn then toast("The practice map is gone. Your army is safe.", false) end
			end
		end
		practiceSiege:build(scroll, function()
			practiceOpen = false
			practiceSiege:hide()
			buildTablePanel()
		end, board, returnToElin, function()
			if not practiceReady() then
				exitTableView()
				return false
			end
			return true
		end, hang)
	elseif activeTab == "war" then
		buildWarTab(scroll, village, villageId)
	elseif activeTab == "map" then
		buildMapTab(scroll, village, villageId)
	else
		buildVillageTab(scroll, village, villageId)
	end
	-- A walk opens at the top. Returning to the report restores the place
	-- the reader left, even if the shorter walk itself cannot scroll that far.
	if contentView == "practice" and practiceSiege.reportOffset then
		keptScroll, practiceSiege.reportOffset = practiceSiege.reportOffset, nil
	end
	if orders.scrollTop then
		orders.scrollTop = false
	elseif keptScroll then
		-- after the rows exist, so the canvas is tall enough to accept it
		task.defer(function()
			if scroll.Parent then
				scroll.CanvasPosition = keptScroll :: Vector2
			end
		end)
	end

	local leave = Instance.new("TextButton")
	leave.Size = UDim2.new(1, -8, 0, 44)
	leave.Position = UDim2.new(0, 4, 1, -48)
	leave.BackgroundColor3 = Color3.fromRGB(70, 40, 30)
	leave.TextColor3 = Color3.new(1, 1, 1)
	leave.Font = Enum.Font.GothamBold
	leave.TextScaled = false
	leave.TextSize = 14
	leave.Text = if tableInfo and tableInfo.onFootLesson then "Leave lesson" else "Step away from the table"
	leave.Parent = panel
	leave.Activated:Connect(exitTableView)
end

local function openTableView(info: TableView)
	if inTableView then
		return
	end
	MerlinCouncil.close()
	inTableView = true
	if restoreFieldCall then restoreFieldCall() end
	refreshLocalPromptAvailability()
	refreshHudModeVisibility()
	tableInfo = table.clone(info)
	activeTab = "village"
	if info.onFootLesson then return end
	frameTable(info)
	buildTablePanel()
end
requestOpenLocalTable = openTableView
enterTable.OnClientEvent:Connect(openTableView)

-- QA/demo hook, used only by demo.project.json's self-driving tour: setting a
-- "DemoTab" attribute on this ScreenGui switches the war-table tab, because
-- one script cannot fire another script's Button.Activated. Nothing in the
-- real game ever sets it, and it carries NO authority — it only chooses which
-- local rows are drawn from state the player already has.
gui:GetAttributeChangedSignal("DemoTab"):Connect(function()
	local wanted = gui:GetAttribute("DemoTab")
	if inTableView and (wanted == "village" or wanted == "war" or wanted == "map") and activeTab ~= wanted then
		practiceOpen = false
		practiceSiege:hide()
		activeTab = tostring(wanted)
		buildTablePanel()
	end
end)

-- walking (any movement) exits the table; hook the CURRENT character too —
-- by the time this script runs the first character usually already exists.
local function hookCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Running:Connect(function(speed)
			if speed > 1 then
				MerlinCouncil.close()
				if inTableView then exitTableView() end
			end
		end)
	end
end
player.CharacterAdded:Connect(hookCharacter)
if player.Character then
	task.spawn(hookCharacter, player.Character)
end

-- ===== battle view (slice B) =====
-- The scene is a rendering of maths that already happened on the world server.
-- Nothing below can change an outcome: orders are sent to the realm and only
-- count once IT accepts them, and the bodies on the field are drawn from the
-- battle row, never the other way round.

local battleViewId: string? = nil
local battlePanel: Frame? = nil
local shownFieldOrders: number? = nil
local selectedSquad: string = BattleConfig.SQUADS[1].id
local orderInput: (() -> ())? = nil
-- Attend-on-foot (slice 1): presentation only. The view NEVER gates a lever —
-- cap and orders are identical on foot and overhead (red-team rule 3).
local onFoot = false
local preBattleCFrame: CFrame? = nil

local function battleAtMs(battle: any): number
	local opened = TimeUtil.isoToEpoch(battle and battle.openedAt)
	if not opened then
		return 0
	end
	return math.clamp(math.floor((nowServerSeconds() - opened) * 1000), 0, 600000)
end

local function exitBattle()
	if not inBattleView then
		return
	end
	inBattleView = false
	battleViewId = nil
	if orderInput then
		orderInput()
		orderInput = nil
	end
	if battlePanel then
		battlePanel:Destroy()
		battlePanel = nil
	end
	shownFieldOrders = nil
	-- Walking the field moved the real character; put them back where they
	-- stood before the battle so leaving is the existing exit path, not a
	-- stranding on a battlefield that is about to be torn down.
	if preBattleCFrame then
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.CFrame = preBattleCFrame
		end
		preBattleCFrame = nil
	end
	onFoot = false
	BattleScene.stop()
	camera.CameraType = Enum.CameraType.Custom
	refreshHudModeVisibility()
	if restoreFieldCall then restoreFieldCall() end
end

-- WALK THE FIELD <-> OVERHEAD. One tap each way; overhead is always the entry
-- default (the red team: the shoulder camera is the worst view to learn squad
-- orders in, so the first battle - every battle - opens overhead).
local function setOnFoot(wanted: boolean)
	if not inBattleView then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if wanted and root and root:IsA("BasePart") then
		onFoot = true
		preBattleCFrame = preBattleCFrame or root.CFrame
		-- Face the fight: stand at the attacker baseline looking at the wall.
		root.CFrame = CFrame.lookAt(BattleScene.footAnchor(), BattleScene.center())
		camera.CameraType = Enum.CameraType.Custom
	else
		onFoot = false
		local center = BattleScene.center()
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 118, 128), center)
	end
	buildBattlePanel()
end

-- Where on the field did they tap? The ray is intersected with the ground
-- plane rather than raycast, so an order never misses because a soldier was
-- standing in the way.
local function fieldPointFrom(screenPosition: Vector2): Vector3?
	local ray = camera:ViewportPointToRay(screenPosition.X, screenPosition.Y)
	if math.abs(ray.Direction.Y) < 0.001 then
		return nil
	end
	local distance = -ray.Origin.Y / ray.Direction.Y
	if distance <= 0 then
		return nil
	end
	return ray.Origin + ray.Direction * distance
end

-- The participant, squad, battle and view must agree at both ends of
-- the gesture. A defender watching the field has no attacker controls.
local function canDirectField(): boolean
	local battle = battleById(battleViewId)
	local kingdom = myKingdomId()
	return inBattleView and battle ~= nil and battle.status == "open" and kingdom ~= nil
		and battle.attackerKingdomId == kingdom and latest.status == "online"
		and not latest.outdated and not latest.sessionError
end

local function beginFieldTap(position: Vector2): (() -> ())?
	if not canDirectField() or not gui.Enabled or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox()
		or workspace.CurrentCamera ~= camera then return nil end
	local orders = shownFieldOrders
	if orders == nil or battleById(battleViewId).acceptedOrders ~= orders then return nil end
	local point = fieldPointFrom(position)
	if not point then return nil end
	local view, subject, seat = camera, player.Character, orderInput
	local frame, fov, size = view.CFrame, view.FieldOfView, view.ViewportSize
	local squad, id, foot, revision = selectedSquad, battleViewId, onFoot, connectionRevision
	return function()
		if not canDirectField() or not gui.Enabled or GuiService.MenuIsOpen or UserInputService:GetFocusedTextBox()
			or orderInput ~= seat or battleViewId ~= id or selectedSquad ~= squad or onFoot ~= foot
			or shownFieldOrders ~= orders or battleById(id).acceptedOrders ~= orders
			or revision ~= connectionRevision or subject ~= player.Character or workspace.CurrentCamera ~= view
			or view.ViewportSize ~= size or view.FieldOfView ~= fov
			or (view.CFrame.Position - frame.Position).Magnitude > 2.5 or view.CFrame.LookVector:Dot(frame.LookVector) < 0.9999 then return end
		local center = BattleScene.center()
		local x, y = BattleConfig.toOrderSpace(point.X, point.Z, center.X, center.Z)
		-- Converting a point must not move a soldier. Wait for a positive
		-- receipt and ignore it if the scene has since closed or reopened.
		invokeQueue({
			kind = "battleOrder", battleId = id, squad = squad, expectedOrders = orders,
			x = x, y = y, atMs = battleAtMs(battleById(id)),
		}, function()
			if orderInput == seat and battleViewId == id and canDirectField() then
				BattleScene.orderSquad(squad, point)
			end
		end)
	end
end

function enterBattle(battle: any): boolean
	local viewer = myKingdomId()
	if not viewer or not battle or (viewer ~= battle.attackerKingdomId and viewer ~= battle.defenderKingdomId) then
		return false
	end
	local village = villageById(tostring(battle and battle.defenderVillageId))
	if not battle or not village then
		toast("That battlefield is not on your map yet.", false)
		return false
	end
	MerlinCouncil.close()
	exitTableView()
	if not BattleScene.start(battle, village) then
		return false
	end
	inBattleView = true
	-- Table entry bypasses the ribbon's own activation handler.
	if restoreFieldCall then restoreFieldCall() end
	refreshLocalPromptAvailability()
	refreshHudModeVisibility()
	battleViewId = tostring(battle.id)
	selectedSquad = BattleConfig.SQUADS[1].id
	onFoot = false
	preBattleCFrame = nil

	local center = BattleScene.center()
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 118, 128), center)

	orderInput = FieldTap.bind(UserInputService, beginFieldTap)

	buildBattlePanel()
	return true
end

function buildBattlePanel()
	shownFieldOrders = nil
	if battlePanel then
		battlePanel:Destroy()
		battlePanel = nil
	end
	if not inBattleView then
		return
	end
	local battle = battleById(battleViewId)
	local kingdomId = myKingdomId()
	local connected = latest.status == "online" and not latest.outdated and not latest.sessionError
	local observed = BattleScene.observeOrders(battle, if connected then kingdomId else nil)
	if not battle then
		return
	end
	local live = tostring(battle.status) == "open"
	local iAttack = tostring(battle.attackerKingdomId) == kingdomId
	local viewport = camera.ViewportSize
	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local safeTop = math.max(math.floor(topLeftInset.Y) + 8, 8)
	local safeLeft = math.max(math.floor(topLeftInset.X) + 8, 8)
	local safeRight = math.max(math.floor(bottomRightInset.X) + 8, 8)
	local safeBottom = math.max(math.floor(bottomRightInset.Y) + 8, 8)
	local panelWidth = math.max(1, math.floor(viewport.X) - safeLeft - safeRight)
	-- Keep the entire upper field available for aiming. Small phones
	-- get separate squad and action rows, observers only the exit strip.
	local directs = live and iAttack
	local compact = panelWidth < 560
	local height = if not directs then 56 elseif compact then 156 else 106
	local panelTop = math.max(safeTop, math.floor(viewport.Y) - safeBottom - height)
	local panel = Instance.new("Frame")
	panel.Name, panel.Active = "BattlePanel", true
	panel.Size = UDim2.fromOffset(panelWidth, height)
	panel.Position = UDim2.fromOffset(safeLeft, panelTop)
	panel.BackgroundColor3 = Color3.fromRGB(26, 25, 29)
	panel.BackgroundTransparency = 0.05
	panel.Parent = gui
	battlePanel = panel

	local leaveWidth = if compact then 84 else 142
	local heading = makeLabel(panel, "Heading")
	heading.Size, heading.Position = UDim2.new(1, -leaveWidth-26, 0, 23), UDim2.fromOffset(9, 5)
	heading.TextXAlignment, heading.TextScaled = Enum.TextXAlignment.Left, false
	heading.TextSize, heading.TextTruncate = if compact then 14 else 16, Enum.TextTruncate.AtEnd
	heading.TextColor3 = Color3.fromRGB(250, 222, 158)
	local orders = observed or math.floor(tonumber(battle.acceptedOrders) or 0)
	shownFieldOrders = if directs then orders else nil
	local left = math.max(0, BattleConfig.ORDER_CAP - orders)
	local village = villageLabel(tostring(battle.defenderVillageId))
	if directs then
		heading.Text = string.format("%d orders left   ·   +%d%%", left, math.min(orders * 2, 12))
		if not compact then heading.Text ..= "   /   " .. village end
	elseif live then
		heading.Text = "Defending " .. village
	else
		heading.Text = battleVerdict(battle, kingdomId) .. "   /   " .. village
	end
	local hint = makeLabel(panel, "Hint")
	hint.Size, hint.Position = UDim2.new(1, -leaveWidth-26, 0, 22), UDim2.fromOffset(9, 27)
	hint.TextXAlignment, hint.TextScaled = Enum.TextXAlignment.Left, false
	hint.TextSize, hint.TextTruncate = 13, Enum.TextTruncate.AtEnd
	hint.Text = if directs and left == 0 then "All orders carried"
		elseif directs then BattleScene.squadLabel(selectedSquad) .. "   /   Tap ground"
		elseif live and observed and observed > 0 then string.format("Attacker: %d %s", observed, if observed == 1 then "order" else "orders")
		elseif live then "Your garrison is fighting"
		else "Battle replay"
	if live and not compact then hint.Text ..= "   ·   " .. BattleScene.renderedCount() .. " on the field" end

	local slot = 0
	local function barButton(text: string, color: Color3, onClick: () -> ())
		local lower = compact and slot >= 3
		local count = if compact then (if lower and onFoot then 4 else 3) else (if onFoot then 7 else 6)
		local column = if lower then slot - 3 else slot
		slot += 1
		local pitch = (panelWidth - 8) / count
		local button = Instance.new("TextButton")
		button.Size = UDim2.fromOffset(math.floor(pitch) - 6, 44)
		button.Position = UDim2.fromOffset(7 + math.floor(column * pitch), if lower then 106 else 56)
		button.BackgroundColor3, button.BorderSizePixel = color, 0
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Font = Enum.Font.GothamBold
		button.TextScaled, button.TextWrapped = true, true
		local size = Instance.new("UITextSizeConstraint")
		size.MaxTextSize, size.MinTextSize, size.Parent = 15, 11, button
		button.Text = text
		button.Parent = panel
		button.Activated:Connect(function()
			if battlePanel ~= panel or battleViewId ~= battle.id or not canDirectField() then return end
			onClick()
		end)
	end

	if directs then
		for _, squad in BattleConfig.SQUADS do
			local chosen = squad.id == selectedSquad
			barButton(squad.label, if chosen then squad.color else Color3.fromRGB(40, 40, 48), function()
				selectedSquad = squad.id
				buildBattlePanel()
			end)
		end
		-- One tap between the command view and your own boots. Presentation
		-- only: the same taps give the same orders from either view.
		barButton(if onFoot then "Overhead" else "Walk the field", Color3.fromRGB(45, 62, 48), function()
			setOnFoot(not onFoot)
		end)
		if onFoot then
			-- RALLY: the strongest order in the game because it costs you your
			-- body's position, not because of any hidden multiplier — it is a
			-- carried order at standard weight whose point follows you.
			barButton("Rally", Color3.fromRGB(120, 92, 40), function()
				if not onFoot then return end
				local squad, seat = selectedSquad, orderInput
				invokeQueue({
					kind = "battleRally", expectedOrders = orders,
					battleId = tostring(battle.id),
					squad = squad,
					atMs = battleAtMs(battle),
				}, function()
					if orderInput == seat and battleViewId == battle.id and canDirectField() then
						BattleScene.rallySquad(squad)
					end
				end)
			end)
		end
		barButton("Charge", Color3.fromRGB(115, 60, 40), function()
			invokeQueue({ kind = "battleResolve", battleId = tostring(battle.id) })
		end)
		barButton("Fall back", Color3.fromRGB(60, 50, 45), function()
			invokeQueue({ kind = "battleRetreat", battleId = tostring(battle.id), expectedOrders = orders })
		end)
	end

	local leave = Instance.new("TextButton")
	leave.Size = UDim2.fromOffset(leaveWidth, 44)
	leave.Position = UDim2.new(1, -leaveWidth - 6, 0, 6)
	leave.BackgroundColor3, leave.BorderSizePixel = Color3.fromRGB(53, 55, 68), 0
	leave.TextColor3 = Color3.new(1, 1, 1)
	leave.Font, leave.TextSize = Enum.Font.GothamBold, 13
	leave.Text = if not live then "Close replay" elseif compact then "Exit view" else "Exit view · Fight goes on"
	leave.TextWrapped, leave.Parent = true, panel
	leave.Activated:Connect(function()
		if battlePanel == panel then exitBattle() end
	end)
end

-- The one banner that pulls you into a fight. Always visible, because on a
-- phone a battle you have to go looking for is a battle you miss.
local battleCall = Instance.new("TextButton")
battleCall.Name = "BattleCall"
battleCall.Size = UDim2.new(0, 400, 0, 52)
battleCall.ZIndex = 4
battleCall.Position = UDim2.new(0.5, -180, 0, 46)
battleCall.BackgroundColor3 = Color3.fromRGB(105, 45, 35)
battleCall.BackgroundTransparency = 0.1
battleCall.TextColor3 = Color3.new(1, 1, 1)
battleCall.Font = Enum.Font.GothamBold
battleCall.TextScaled = true
battleCall.Text = ""
battleCall.Visible = false
battleCall.Parent = gui
battleCall:GetPropertyChangedSignal("Visible"):Connect(refreshHudModeVisibility)
battleCall:GetAttributeChangedSignal("RollOpen"):Connect(applyHudLayout)
applyHudLayout()

battleCall:GetPropertyChangedSignal("Visible"):Connect(function()
	if battleCall.Visible then herald.close() end
end)
player.CharacterRemoving:Connect(herald.close)
local watchRecallId: string? = nil
local watchCall = { context = nil :: string?, confirming = false, roll = nil :: string?, face = nil :: any }
local shownAction: string? = nil
-- One permanent button can offer a different order between down and up.
-- One strong slot per control keeps a held touch alive until release. A
-- second finger replaces it, and the older release cannot consume its tap.
local presses: { [any]: { action: string?, revision: number, touch: InputObject? } } = {}
local function pointer(input: InputObject?): any
	if not input then return nil end
	local kind, key = input.UserInputType, input.KeyCode
	if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 or key == Enum.KeyCode.ButtonA then return kind end
	if kind == Enum.UserInputType.Keyboard and (key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter
		or key == Enum.KeyCode.Space) then return key end
	return nil
end
local function rememberPress(input: InputObject)
	local key = pointer(input)
	if key then
		presses[key] = { action = shownAction, revision = connectionRevision,
			touch = if key == Enum.UserInputType.Touch then input else nil }
	end
end
battleCall.InputBegan:Connect(rememberPress)
-- Focused activation can arrive without a pointer touching the button.
UserInputService.InputBegan:Connect(function(input)
	if battleCall.Visible and GuiService.SelectedObject == battleCall
		and (input.UserInputType == Enum.UserInputType.Keyboard or input.KeyCode == Enum.KeyCode.ButtonA) then
		rememberPress(input)
	end
end)

local function refreshBattleCall()
	local previous, wasRecall = shownAction, watchCall.context
	watchRecallId, watchCall.context, watchCall.confirming = nil, nil, false

	local function show(action: string?, text: string?, copy: any?)
		-- A held input cannot survive even a temporary replacement.
		-- Only the seconds can change without retiring that press.
		if action ~= previous then
			table.clear(presses)
			watchCall.roll = nil
		end
		shownAction = action
		if not text then battleCall.Visible = false end
		if battleCall.Text ~= (text or "") then battleCall.Text = text or "" end
		local face = watchCall.face
		if face and not pcall(face.show, copy) then
			watchCall.face = nil
			pcall(face.close)
			battleCall.TextTransparency = 0
		end
		if text then battleCall.Visible = true end
	end
	if inBattleView or latest.status ~= "online" or latest.outdated or latest.sessionError then
		if latest.status ~= "online" or latest.outdated or latest.sessionError then connectionRevision += 1 end
		disarmAttack()
		armedRecallId, armedRecallContext = nil, nil
		show(nil, nil, nil)
		return
	end
	local battle, march = openBattle(), waitingMarch()
	if (inTableView and wasRecall and wasRecall == armedRecallContext) or (not inTableView and (battle or march)) then
		armedRecallId, armedRecallContext = nil, nil
	end
	if battle then
		local name = villageLabel(tostring(battle.defenderVillageId))
		show("field:" .. tostring(battle.id), "⚔  Take the field at " .. name,
			{ mode = "battle", target = name, detail = "Fighting now", verb = "Enter field" })
		return
	end
	if march then
		local name = villageLabel(tostring(march.targetVillageId))
		show("open:" .. tostring(march.id) .. "/" .. gateReport(march), "⚔  Your army waits at " .. name,
			{ mode = "battle", target = name, detail = "Your army waits", verb = "Start battle" })
		return
	end
	if inTableView then show(nil, nil, nil); return end
	local now = nowServerSeconds()
	local report, force = watchOffer(now)
	if not force then armedRecallId, armedRecallContext = nil, nil end
	if not report or type(report.targetVillageId) ~= "string" or type(report.status) ~= "string" then
		show(nil, nil, nil); return
	end
	local name = villageLabel(report.targetVillageId)
	local action = recallContext(report, report.status)
	local text = "Watch! " .. watchText(report, now)
	local copy: any = {
		mode = if report.status == "at_walls" then "walls" else "watch",
		target = name, direction = report.direction, window = MarchBriefing.window(report, now, TimeUtil.isoToEpoch),
		verb = "See troops",
	}
	if force then
		local context = recallContext(report, force.key)
		watchRecallId, watchCall.context = force.id, context
		watchCall.confirming = recallArmed(force.id, context)
		action = context .. "|" .. force.id .. "|" .. tostring(watchCall.confirming)
		copy.mode = "recall"
		if watchCall.confirming then
			text = string.format("Recall %d to %s? ~%ds home · Confirm", force.count, name, force.seconds)
			copy.verb, copy.hint = "Confirm " .. force.count, "~" .. force.seconds .. "s home"
		else
			armedRecallId, armedRecallContext = nil, nil
			copy.verb = "Recall " .. force.count
			text ..= "  ·  " .. copy.verb
		end
	elseif watchCall.roll == action and previous == action then
		local village = latest.snapshot.world and myKingdomId() and myVillage(report.targetVillageId)
		local summary = if village and type(village.army) == "table" then armySummary(village.army) else "Roster unavailable"
		copy.verb, copy.roster = "Close list", summary
		text ..= "\nAt home   " .. summary
	end
	show(action, text, copy)
end

-- The quarter-second ticker runs only during a watch. With a lone battle
-- there might otherwise be no way back in until the next full heartbeat.
restoreFieldCall = function()
	table.clear(presses)
	watchCall.roll = nil
	armedRecallId, armedRecallContext = nil, nil
	refreshBattleCall()
	refreshLocalPromptAvailability()
end

-- One listener also handles the chair streaming out and back in. Stories
-- always yield to real orders, sightings, respawns and connection failures.
invitation.ready = function(): boolean
	return latest.status == "online" and not latest.outdated and not latest.sessionError and latest.snapshot ~= nil
		and not inTableView and not inBattleView and not battleCall.Visible and not dangerPending()
end
local function interruptStory()
	if invitation.endRounds and invitation.rounds and not invitation.ready() then invitation.endRounds() end
	local origin = MerlinCouncil.currentPrompt() or (practiceOpen and practiceSiege.originPrompt)
	local urgent = battleCall.Visible or dangerPending() or (origin and not inStoryRange(origin))
	if latest.status ~= "online" or latest.outdated or latest.sessionError or urgent then
		MerlinCouncil.close()
		if inTableView and practiceOpen and (practiceSiege.trial or urgent) then
			exitTableView()
		end
	end
end
battleCall:GetPropertyChangedSignal("Visible"):Connect(function()
	interruptStory()
	-- A cleared warning can repaint after the snapshot enabled recovery.
	refreshLocalPromptAvailability()
end)
game:GetService("ProximityPromptService").PromptShown:Connect(function(prompt: ProximityPrompt)
	if prompt.Name == "ReadOar" and prompt:FindFirstAncestor("FerrymansChair") then
		invitation.oar = prompt
		if not invitation.ready() or invitation.rounds then prompt.Enabled = false end
	end
end)
player.CharacterRemoving:Connect(function()
	if invitation.endRounds then invitation.endRounds() end
	invitation.dawn = nil
	MerlinCouncil.close()
	if inTableView and practiceOpen then exitTableView() end
	if inBattleView then
		preBattleCFrame = nil
		exitBattle()
	end
end)
local function answerInvitation(prompt: ProximityPrompt, who: Player)
	if invitation.rounds or who ~= player or not prompt.Enabled or MerlinCouncil.isOpen() then return end
	local defend, flight = prompt.Name == "TrainDefense", prompt.Name == "FlyKestrel"
	if flight then
		local home = ownerDetailRoot(prompt)
		local scout = home and home:FindFirstChild("ScoutToma")
		if not scout or prompt.Parent ~= scout:FindFirstChild("Torso") then return end
	elseif defend or prompt.Name == "MeetMerlin" or prompt.Name == "ReadBell" then
		if not ownerDetailRoot(prompt) or (defend and not prompt:FindFirstAncestor("CaptainElin")) then return end
	elseif prompt.Name == "ReadOar" then
		if not prompt:FindFirstAncestor("FerrymansChair") then return end
	else
		return
	end
	if not invitation.ready() or not inStoryRange(prompt) then return end
	invitation.dawn = nil
	local function train()
		if not invitation.ready() or not inStoryRange(prompt) then return end
		local home = ownerDetailRoot(prompt)
		if not home or not home:IsDescendantOf(workspace) or inTableView or inBattleView or battleCall.Visible
			or latest.status ~= "online" or latest.outdated or not latest.snapshot then return end
		local id = tostring(home:GetAttribute("VillageId"))
		if not myVillage(id) or dangerPending() then return end
		openTableView({
			centerX = tonumber(home:GetAttribute("CenterX")) or 0,
			centerZ = tonumber(home:GetAttribute("CenterZ")) or 0,
			boundsHalf = tonumber(home:GetAttribute("BoundsHalf")) or 75,
			villageId = id,
			onFootLesson = true,
		})
		if inTableView then
			activeTab = "war"
			openTableTraining(id, defend, flight)
			if practiceOpen then
				practiceSiege.originPrompt = prompt
			else
				exitTableView()
			end
		end
	end
	if defend or flight then
		train()
		return
	end
	herald.close()
	local function stillHere()
		return invitation.ready() and inStoryRange(prompt)
	end
	if prompt.Name == "ReadBell" then
		if MerlinCouncil.open(gui, prompt, nil, nil, nil, { atRack = stillHere }) then
			invitation.bell = prompt
		else
			toast("The baker’s memory is missing.", false)
		end
		return
	end
	local bell = invitation.bell
	local echo = nil
	if prompt.Name == "ReadOar" and bell then
		if bell:IsDescendantOf(workspace) and ownsStoryPrompt(bell) then
			echo = { atBell = bell:GetAttribute("FlourAtBell") }
		else
			invitation.bell = nil
		end
	end
	if not MerlinCouncil.open(gui, prompt, latest.snapshot.merlinMemory, train, latest.snapshot.merlinBeacon, echo, stillHere) then
		toast("Merlin’s pages are missing. Try again after the realm updates.", false)
	end
end
game:GetService("ProximityPromptService").PromptTriggered:Connect(answerInvitation)

battleCall.Activated:Connect(function(input)
	if not battleCall.Visible or inBattleView or latest.status ~= "online" or latest.outdated or latest.sessionError then return end
	local key = pointer(input)
	local press = key and presses[key]
	if press and press.touch and press.touch ~= input then return end
	if key then presses[key] = nil end
	local battle = openBattle()
	local march = waitingMarch()
	if (key and (not press or press.action ~= shownAction or press.revision ~= connectionRevision))
		or (battle and shownAction ~= "field:" .. tostring(battle.id))
		or (not battle and march and shownAction ~= "open:" .. tostring(march.id) .. "/" .. gateReport(march)) then
		armedRecallId, armedRecallContext = nil, nil
		refreshBattleCall()
		return
	end
	if battle then
		if enterBattle(battle) then refreshBattleCall() end
		return
	end
	if march then
		-- Opening the battle is a real command; the scene starts when the
		-- realm confirms it and the next snapshot carries the battle row.
		invokeQueue({ kind = "battleOpen", marchId = tostring(march.id), plan = attackPlan, expectedReport = gateReport(march) })
		return
	end
	local report, force = watchOffer(nowServerSeconds())
	if not report or inTableView then return end
	local context = if force then recallContext(report, force.key) else nil
	if force and context and force.id == watchRecallId and context == watchCall.context then
		recall(force.id, context, watchCall.confirming, force.key)
	elseif not force and type(report.targetVillageId) == "string" and type(report.status) == "string"
		and shownAction == recallContext(report, report.status) then
		-- Reading this village's roster is local. Never interpret a
		-- changed offer as permission to move the selected column.
		watchCall.roll = if watchCall.roll == shownAction then nil else shownAction
	else
		armedRecallId, armedRecallContext = nil, nil
	end
	refreshBattleCall()
end)

-- QA/demo hook, twin of DemoTab and used only by the self-driving tour: one
-- script cannot fire another script's Button.Activated, so the tour asks for
-- the battle view by attribute. "enter" takes the field on whatever battle is
-- open, "leave" steps off it. Nothing in the real game sets it, and it carries
-- no authority — it presses a button a player could press.
gui:GetAttributeChangedSignal("DemoBattle"):Connect(function()
	local wanted = gui:GetAttribute("DemoBattle")
	if wanted == "enter" and not inBattleView then
		local battle = openBattle()
		if battle then
			enterBattle(battle)
		end
	elseif wanted == "leave" then
		exitBattle()
	end
end)

-- ===== HUD refresh =====
-- Report ids already seen, so a freshly arrived report toasts exactly once.
-- Seeded silently from the first snapshot: rejoining must not replay history.
local seenReports: { [string]: boolean } = {}
local seenBattles: { [string]: boolean } = {}
local seededReports = false
local seenWatches: { [string]: boolean } = {}

-- Every village id this kingdom held as of the last snapshot. A village that
-- appears here for the first time AFTER the join seed just changed hands, and
-- that is the only signal the celebration needs — the world server has already
-- settled the conquest, so the client is reacting to a fact, not deciding one.
local ownedVillages: { [string]: boolean } = {}
local seededOwnership = false

local function announceNewReports(snapshot: any)
	-- Another warning can occupy the banner even on the street.
	-- Only remember current alerts. Several columns in one time window can
	-- share a single toast, while their individual reports stay on the table.
	local current: { [string]: boolean } = {}
	local now = nowServerSeconds()
	local shown = if inTableView or inBattleView or openBattle() or waitingMarch() then nil else watchOffer(now)
	local shownKey = shown and (shown.targetVillageId .. "/" .. shown.earliestArrival)
	for _, report in (snapshot.watchReports or {}) do
		if snapshot.world and not myVillage(report.targetVillageId) then continue end
		local key = report.targetVillageId .. "/" .. report.earliestArrival
		if key ~= shownKey and not current[key] and not seenWatches[key] then
			toast("Watch! " .. watchText(report, now), false)
		end
		current[key] = true
	end
	seenWatches = current
	local reports = snapshot and snapshot.scoutReports
	if typeof(reports) == "table" then
		for _, report in reports do
			local id = tostring(report.id)
			if not seenReports[id] then
				seenReports[id] = true
				if seededReports then
					toast(string.format("Scout report ready for %s.", tostring(report.targetVillageName)), true)
				end
			end
		end
	end

	-- A battle can finish while you are anywhere in the world — including one
	-- fought at your own walls by someone else's army, or one the server
	-- resolved for you because you were not there.
	local kingdomId = myKingdomId()
	local battles = snapshot and snapshot.battleSessions
	if typeof(battles) == "table" then
		for _, battle in battles do
			local id = tostring(battle.id)
			if battle.outcome and not seenBattles[id] then
				seenBattles[id] = true
				if seededReports then
					local verdict = battleVerdict(battle, kingdomId)
					toast(string.format("%s at %s.", verdict, villageLabel(tostring(battle.defenderVillageId))),
						verdict == "Victory")
				end
			end
		end
	end
	seededReports = true

	-- A village that is newly mine changed hands in my favour. Never fires on
	-- the join seed: the first snapshot is simply what I already own, and a
	-- rejoin must not replay every conquest I have ever made.
	local villages = snapshot and snapshot.world and snapshot.world.villages
	if kingdomId and typeof(villages) == "table" then
		local nowOwned: { [string]: boolean } = {}
		local taken: string? = nil
		for _, village in villages do
			if tostring(village.kingdomId) == kingdomId then
				local id = tostring(village.id)
				nowOwned[id] = true
				if seededOwnership and not ownedVillages[id] then
					taken = tostring(village.name)
				end
			end
		end
		ownedVillages = nowOwned
		seededOwnership = true
		if taken then
			Celebration.play(taken)
		end
	end
end

local function economyForVillage(snapshot: any, villageId: string?): any
	if not villageId then
		return nil
	end
	for _, economy in (snapshot.villageEconomy or {}) do
		if tostring(economy.villageId) == villageId then
			return economy
		end
	end
	return nil
end

local function updateResourceChip(resourceName: string, amountValue: any, productionValue: any, capacityValue: any)
	local chip = resourceChips[resourceName]
	if not chip then
		return
	end
	local amount = math.max(tonumber(amountValue) or 0, 0)
	local production = math.max(tonumber(productionValue) or 0, 0)
	local capacity = math.max(tonumber(capacityValue) or 0, 0)
	chip.rate.Text = string.format("+%s/h", compactAmount(production))
	chip.value.Text = compactAmount(amount)
	if capacity > 0 then
		chip.fill.Size = UDim2.new(math.clamp(amount / capacity, 0, 1), 0, 1, 0)
	else
		chip.fill.Size = UDim2.new(0, 0, 1, 0)
	end
end

-- The door quotes the village underfoot. Use that same village's private
-- stocks and production inside its bounds, including during Rowan's walk.
local function storesHere(): string?
	if inTableView then return tableInfo and tableInfo.villageId end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or not settlementsFolder then return nil end
	local pos = root.Position
	for id, home in localDetails do
		if home.Parent ~= settlementsFolder or home:GetAttribute("VillageId") ~= id
			or home:GetAttribute("VisibilityLayer") ~= "OwnerDetail" or home:GetAttribute("Foreign") ~= false
			or home:GetAttribute("PrivatePlayerGuiSource") or home:GetAttribute("OwnerUserId") ~= player.UserId then continue end
		local x, z, half = home:GetAttribute("CenterX"), home:GetAttribute("CenterZ"), home:GetAttribute("BoundsHalf")
		if type(x) == "number" and type(z) == "number" and type(half) == "number"
			and math.max(math.abs(pos.X-x),math.abs(pos.Z-z)) <= half then return id end
	end
	return nil
end

local shownStores: string? = nil
local function refreshWalkingStores(force: boolean?)
	local snapshot = latest.snapshot
	local here = storesHere()
	if not force and shownStores == here then return end
	shownStores = here
	local resourceVillage = myVillage(here)
	if not resourceVillage and not inTableView then resourceVillage = myCapital() end
	if snapshot and resourceVillage then
		local economy = economyForVillage(snapshot, tostring(resourceVillage.id))
		local production = (economy and economy.productionPerHour) or resourceVillage.productionPerHour or {}
		local capacity = (economy and economy.storageCapacity) or resourceVillage.storageCapacity
		local resources = resourceVillage.resources or {}
		updateResourceChip("wood", resources.wood, production.wood, capacity)
		updateResourceChip("stone", resources.stone, production.stone, capacity)
		updateResourceChip("iron", resources.iron, production.iron, capacity)
	end
	if snapshot and not resourceVillage then
		locationLabel.Text = if inTableView then "Settlement unavailable" else "No settlement held"
		for _, key in { "wood", "stone", "iron" } do updateResourceChip(key, 0, 0, 0) end
	end
	if snapshot and resourceVillage then
		local worldName = tostring((snapshot.world and snapshot.world.name) or "The Realm")
		local place = tostring(resourceVillage.name or "Settlement")
		locationLabel.Text = string.upper(string.format("—  %s · %s  —", worldName, place))
	end
end

local function refreshHud()
	local snapshot = latest.snapshot
	refreshWalkingStores(true)
	refreshLocationVisibility()

	if not snapshot then return end
	refreshBattleCall()
	if inBattleView then
		local liveBattle = battleById(battleViewId)
		if liveBattle then
			BattleScene.update(liveBattle)
			buildBattlePanel()
		end
	end

	local entries, hasCity = Herald.orders(snapshot, Buildings, TimeUtil.isoToEpoch)
	herald.update(snapshot, entries, hasCity, nowServerSeconds(), latest.status == "online")
	-- The war table must refresh even when no job or march exists.
	if inTableView then
		buildTablePanel()
	end

	applyHudLayout()
end

-- countdown ticker: display only; writes a label only when its second changes
local function tick(rows: { CountdownRow }, now: number, indent: string)
	-- Rebuild only when a recall offer changes, never for each countdown
	-- second. The new controls must earn their own confirmation.
	if inTableView and activeTab == "war" and not practiceOpen and tablePanel then
		local expired = armedRecallId and armedRecallContext and not recallArmed(armedRecallId, armedRecallContext)
		if expired then armedRecallId, armedRecallContext = nil, nil end
		if expired or now >= nextRecallChange then buildTablePanel() end
	end
	for _, row in rows do
		if row.refresh then
			local second = math.floor(now)
			if row.lastShown ~= second then
				row.lastShown = second
				row.refresh(now)
			end
		end
		local completesAt = row.completesAt
		if completesAt then
			local delta = completesAt - now
			local remaining = if delta > 0 then math.ceil(delta) else 0
			if remaining ~= row.lastShown then
				row.lastShown = remaining
				local timerLabel = row.timerLabel
				if timerLabel then
					timerLabel.Text = if remaining > 0 then clockText(remaining) else "Completing…"
				else
					row.label.Text = string.format(
						"%s%s — %s",
						indent,
						row.baseText,
						if remaining > 0 then clockText(remaining) else "Completing…"
					)
				end
			end
			local progressFill = row.progressFill
			local startedAt = row.startedAt
			if progressFill and startedAt and completesAt > startedAt then
				local progress = math.clamp((now - startedAt) / (completesAt - startedAt), 0, 1)
				progressFill.Size = UDim2.new(progress, 0, 1, 0)
			end
		end
	end
end

task.spawn(function()
	while true do
		task.wait(0.25)
		if MerlinCouncil.isOpen() or (practiceOpen and practiceSiege.originPrompt) then interruptStory() end
		local now = nowServerSeconds()
		if latest.snapshot then refreshWalkingStores() end
		herald.tick(now)
		tick(panelRows, now, "  ")
		if latest.snapshot and latest.snapshot.watchReports and latest.snapshot.watchReports[1] then
			refreshBattleCall()
		end
	end
end)

-- Reconnect the overhead view when Roblox replaces the camera. An
-- unfinished gesture still refers to the old camera and cannot carry over.
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local nextCamera = workspace.CurrentCamera
	if not nextCamera or nextCamera == camera then return end
	resizeListener:Disconnect()
	camera = nextCamera
	resizeListener = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshViewport)
	if inBattleView and not onFoot then
		local center = BattleScene.center()
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 118, 128), center)
	elseif inTableView and tableInfo and not tableInfo.onFootLesson then
		frameTable(tableInfo)
	end
	refreshViewport()
end)

-- Check live orders on receipt, never by scanning march lists each frame.
local clearForLens = false
local actingSnapshot: any = nil
stateSync.OnClientEvent:Connect(function(payload: { snapshot: any?, status: string, clockOffset: number, outdated: boolean?, sessionError: string? })
	clearForLens = false
	actingSnapshot = nil
	latest.snapshot = payload.snapshot or latest.snapshot
	latest.status = tostring(payload.status)
	latest.clockOffset = tonumber(payload.clockOffset) or latest.clockOffset
	latest.outdated = payload.outdated == true
	latest.sessionError = payload.sessionError
	interruptStory()
	-- Client-local prompts are not reached by the server's Workspace scan, so
	-- mirror the same online/offline gate on every private owner detail.
	refreshLocalPromptAvailability()

	outdatedModal.Visible = latest.outdated
	holding.Visible = latest.snapshot == nil
	holdingLabel.Text = latest.sessionError or "The realm is waking…"
	banner.Visible = latest.snapshot ~= nil and latest.status ~= "online"

	refreshSmithy()
	-- An offline banner may keep the last report readable. Only a current
	-- owner snapshot can put moving troops, villagers or horses in the world.
	local current = if latest.status == "online" and not latest.outdated then payload.snapshot else nil
	actingSnapshot = if latest.sessionError then nil else current
	clearForLens = current ~= nil and not latest.sessionError and not dangerPending()
	MarchColumns.update(current, nowServerSeconds)
	Paddock.update(current)
	Villagers.update(current, nowServerSeconds())
	if latest.snapshot then
		announceNewReports(latest.snapshot)
		refreshHud()
	end
end)

-- Cosmetic modules mount independently, after the first state listener.
-- A missing module or effect must never prevent spawning or giving orders.
do
	local function ownsHere(id: string): boolean
		return latest.status == "online" and not latest.outdated and myVillage(id) ~= nil
	end
	local function attach(name: string, start: (any) -> (() -> ()))
		task.defer(function()
			local ok, err = pcall(function()
				local module = script:FindFirstChild(name) or script:WaitForChild(name, 8)
				if not module or not script.Parent then return end
				local stop = start(require(module))
				script.Destroying:Connect(stop)
			end)
			if not ok then warn("[World] skipped " .. name .. ": " .. tostring(err)) end
		end)
	end
	attach("WatchRibbon", function(module)
		local face = module.new(battleCall)
		watchCall.face = face
		refreshBattleCall()
		return function()
			watchCall.face = nil
			face.close()
		end
	end)
	attach("EmberSky", function(sky)
		return sky.start(game:GetService("Lighting"), RunService, workspace, localDetails, player.UserId, ownsHere)
	end)
	attach("Heraldry", function(heraldry)
		return heraldry.start(RunService, workspace, localDetails, player.UserId, ownsHere)
	end)
	local function viewingMarsh(): boolean
		return gui.Enabled and not holding.Visible and not inTableView and not inBattleView
			and latest.status == "online" and not latest.outdated
	end
	attach("MerlinActing", function(module)
		return module.start(RunService, workspace, localDetails, player, function()
			return if viewingMarsh() then actingSnapshot else nil
		end)
	end)
	attach("ElinActing", function(module)
		local keeper = script:FindFirstChild("MerlinActing") or script:WaitForChild("MerlinActing", 8)
		if not keeper then return function() end end
		return module.start(RunService, workspace, localDetails, player, function()
			return if viewingMarsh() and not MerlinCouncil.isOpen() then actingSnapshot else nil
		end, require(keeper).warning, takeDawn)
	end)
	attach("TimberWork", function(module)
		local keeper = script:FindFirstChild("MerlinActing") or script:WaitForChild("MerlinActing", 8)
		if not keeper then return function() end end
		return module.start(RunService, workspace, localDetails, player, function()
			return actingSnapshot, not viewingMarsh() or MerlinCouncil.isOpen()
		end, require(keeper).warning, nowServerSeconds, TimeUtil.isoToEpoch)
	end)
	attach("RowanWatch", function(module)
		local ledger = gui:FindFirstChild("Herald")
		local stop,leave = module.start(RunService,workspace,localDetails,player,gui,Buildings,function()
			return actingSnapshot, viewingMarsh() and invitation.ready() and not MerlinCouncil.isOpen()
				and not (ledger and ledger:IsA("GuiObject") and ledger.Visible)
		end,function(active)
			-- A guided walk can never complete a started hold at a real door.
			invitation.rounds = active
			doorRevision += 1
			refreshLocalPromptAvailability()
		end,function(prompt)
			if prompt.Name == "MeetMerlin" then answerInvitation(prompt,player) end
		end)
		invitation.endRounds = leave
		return stop
	end)
	attach("TomaWatch", function(module)
		local keeper = script:FindFirstChild("MerlinActing") or script:WaitForChild("MerlinActing", 8)
		if not keeper then return function() end end
		local stop, stitch = module.start(RunService, workspace, localDetails, player, function()
			return actingSnapshot, invitation.ready() and not invitation.rounds and not MerlinCouncil.isOpen(),
				not viewingMarsh() or MerlinCouncil.isOpen()
		end, require(keeper).warning)
		invitation.stitch = stitch
		return stop
	end)
	attach("SaltmarshCurrent", function(module)
		local ledger = gui:FindFirstChild("Herald")
		return module.start(RunService, workspace, viewingMarsh, function()
			return clearForLens and not battleCall.Visible and not MerlinCouncil.isOpen()
				and not GuiService.MenuIsOpen and not UserInputService:GetFocusedTextBox()
				and not (ledger and ledger:IsA("GuiObject") and ledger.Visible)
		end)
	end)
	for _, effect in { "MarshGulls", "MooredPunt" } do
		attach(effect, function(module)
			return module.start(RunService, workspace, function()
				return viewingMarsh() and not GuiService.ReducedMotionEnabled
			end)
		end)
	end
	local function mountWalkView(lens: any)
		local ledger = gui:FindFirstChild("Herald")
		return lens.start(player, workspace, RunService, locationLabel, function()
			return clearForLens and gui.Enabled and not holding.Visible and not battleCall.Visible
				and not inTableView and not inBattleView and not MerlinCouncil.isOpen()
				and not (ledger and ledger:IsA("GuiObject") and ledger.Visible)
		end)
	end
	attach("SaltmarshLens", mountWalkView)
	attach("ShoulderView", mountWalkView)
end

print("[World] client loaded")
