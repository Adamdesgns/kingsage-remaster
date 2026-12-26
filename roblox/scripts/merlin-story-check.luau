--!strict
-- Drive the real story prompts and the actual client button closures using
-- game-core's current memory. No live world, Studio or rendering in this test.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local rb, process, serde = require("@lune/roblox"), require("@lune/process"), require("@lune/serde")
local source = fs.readFile("roblox/src/client/init.client.luau")
local function section(first: string, after: string): string
	local start = assert(source:find(first, 1, true), first)
	local stop = assert(source:find(after, start, true), after)
	return source:sub(start, stop - 1)
end
local result = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { MERLIN_MEMORY } from './packages/game-core/src/merlin.ts'; console.log(JSON.stringify(MERLIN_MEMORY))" })
assert(result.ok, result.stderr)
local memory = serde.decode("json", result.stdout)
local signalData = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { MERLIN_BEACON } from './packages/game-core/src/merlin.ts'; console.log(JSON.stringify(MERLIN_BEACON))" })
assert(signalData.ok, signalData.stderr)
local beacon = serde.decode("json", signalData.stdout)
local Briefing = require("../src/shared/MarchBriefing")
-- Build fictional outbound columns only. The actual relief selector must
-- recommend the same party as the book on each side of the exact tie.
for i, moment in beacon.moments do
	local at = 13 - i
	local pending = { kingdom = { id = "arthur" }, marches = {} }
	for _, id in { "oak", "ash" } do
		table.insert(pending.marches, {
			id = id, kingdomId = "arthur", kind = "attack", status = "outbound",
			fromVillageId = "beacon", targetVillageId = id, army = { axe = moment[id].count },
			departedAt = if id == "oak" then "1" else "-3", arrivesAt = "60",
		})
	end
	local report = { status = "approaching", targetVillageId = "beacon", earliestArrival = "25", latestArrival = "30" }
	local best = assert(Briefing.relief(pending, report, at, tonumber))
	assert(best.id == moment.best and best.seconds * 1000 == moment[best.id].returnMs)
	assert(moment.remainingMs == (25 - at) * 1000 and moment.latestMs == (30 - at) * 1000)
end
print("PASS  beacon and real watch relief agree before, on and after the boundary")
local Winter = require("../src/client/WinterMemory")
local forecast = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { WINTER_MEMORY } from './packages/game-core/src/frontier-winter.ts'; console.log(JSON.stringify(WINTER_MEMORY))" })
assert(forecast.ok, forecast.stderr)
assert(serde.encode("json", Winter.ink) == serde.encode("json", serde.decode("json", forecast.stdout)),
	"The printed roads have drifted from the generated atlas")
local Pennant = require("../src/client/PennantMemory")
local tilt = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { PENNANT_MEMORY } from './packages/game-core/src/tourney-rehearsal.ts'; console.log(JSON.stringify(PENNANT_MEMORY))" })
assert(tilt.ok, tilt.stderr)
assert(serde.encode("json", Pennant.ink) == serde.encode("json", serde.decode("json", tilt.stdout)),
	"The three marks must produce the offline referee's scores")
local Baker = require("../src/client/BakerMemory")
local bread = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { BAKER_MEMORY } from './packages/game-core/src/frontier-convoy.ts'; console.log(JSON.stringify(BAKER_MEMORY))" })
assert(bread.ok, bread.stderr)
assert(serde.encode("json", Baker.ink) == serde.encode("json", serde.decode("json", bread.stdout)),
	"The baker must see the convoy's stock at the bell and at delivery")
local Seal = require("../src/client/SealMemory")
local claim = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { MERLIN_SEAL } from './packages/game-core/src/merlin.ts'; console.log(JSON.stringify(MERLIN_SEAL))" })
assert(claim.ok, claim.stderr)
assert(serde.encode("json", Seal.ink) == serde.encode("json", serde.decode("json", claim.stdout)),
	"The two claims must match the game-core hold, recovery and capture rules")
local Guest = require("../src/client/GuestMemory")
local guest = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { GUEST_MEMORY } from './packages/game-core/src/round-table-rehearsal.ts'; console.log(JSON.stringify(GUEST_MEMORY))" })
assert(guest.ok, guest.stderr)
assert(serde.encode("json", Guest.ink) == serde.encode("json", serde.decode("json", guest.stdout)),
	"The invitation must follow the repair and permission rehearsal")
local Saddle = require("../src/client/SaddleMemory")
local market = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { EMPTY_SADDLE_MEMORY } from './packages/game-core/src/horse-market-rehearsal.ts'; console.log(JSON.stringify(EMPTY_SADDLE_MEMORY))" })
assert(market.ok, market.stderr)
assert(serde.encode("json", Saddle.ink) == serde.encode("json", serde.decode("json", market.stdout)),
	"Stable clocks and choices must match the isolated horse offer")
do
	local s = Saddle.begin()
	assert(not s.choose("farSight") and not s.choose("weigh") and not s.choose("fullPair"))
	assert(s.choose("sendPair") and not s.choose("reserve") and not s.choose("weigh"))
	assert(s.page().travelling and s.page().home == 0 and s.page().ally == 0)
	assert(s.choose("farSight") and not s.choose("farSight"))
	assert(s.page().ally == 2 and not s.choose("weigh") and not s.choose("resetSaddle"))
	assert(s.choose("rewindSaddle") and s.choose("reserve") and s.page().home == 2)
	assert(s.choose("weigh") and not s.choose("rewindSaddle") and s.choose("fullPair"))
	assert(s.choose("resetSaddle") and s.choose("reserve") and not s.choose("weigh"))
end
print("PASS  both stables agree with the simulated delivery and lost controls cannot duplicate the pair")
local Supper = require("../src/client/SupperMemory")
local restored = process.exec("node", { "--experimental-strip-types", "scripts/check-standing-practice.mjs", "--json" })
assert(restored.ok, restored.stderr)
assert(serde.encode("json", Supper.ink) == serde.encode("json", serde.decode("json", restored.stdout)),
	"The sealed orders must match both Elin's drills and restored outcomes")
do
	-- Only rendered actions may change this night. All earlier controls
	-- must disappear once the seal is impressed, even if tapped twice.
	local story = Supper.begin()
	local function choose(id) assert(story.choose(id), id) end
	local function reject(id)
		local before = serde.encode("json", story.page())
		assert(not story.choose(id) and before == serde.encode("json", story.page()), id)
	end
	for _, id in { "sealPost", "firstLight", "readAshes", "nextNight", "rewindMeal" } do reject(id) end
	choose("holdKeep")
	reject("guardGate")
	choose("sealPost")
	for _, id in { "sealPost", "changePost", "guardGate", "readAshes", "nextNight", "rewindMeal" } do reject(id) end
	choose("firstLight")
	reject("nextNight")
	choose("readAshes")
	reject("nextNight")
	reject("firstLight")
	reject("readAshes")
end
print("PASS  sealed orders survive the missed bell with exactly the same evidence and no late changes")
local Lake = require("../src/client/LakeMemory")
local crossing = process.exec("node", { "--experimental-strip-types", "--input-type=module", "-e",
	"import { LAKE_MEMORY } from './packages/game-core/src/frontier-repair.ts'; console.log(JSON.stringify(LAKE_MEMORY))" })
assert(crossing.ok, crossing.stderr)
assert(serde.encode("json", Lake.ink) == serde.encode("json", serde.decode("json", crossing.stdout)),
	"The two banks must agree with the same private repair receipts")
do
	local story = Lake.begin()
	local function pick(id) assert(story.choose(id), id) return story.page() end
	local function refuses(id)
		local line = story.page().line
		assert(not story.choose(id) and line == story.page().line, "accepted " .. id)
	end
	for _, id in {"wall", "bridge", "later", "rewindLake", "resetLake", "book", "nonsense"} do refuses(id) end
	local clue = pick("waterSight")
	assert(clue.north == "5:11" and clue.south == "5:11" and clue.canPick)
	refuses("waterSight")
	local first = pick("wall")
	assert(first.mended and not first.dryCrossing and not first.repaired and first.line:find("late"))
	refuses("later")
	refuses("bridge")
	pick("rewindLake")
	local both = pick("bridge")
	assert(not both.mended and both.repaired and both.north == "2:11" and both.south == "2:11")
	local morning = pick("later")
	assert(not morning.canPick and not morning.mended and not morning.repaired)
	refuses("later")
	refuses("bridge")
	clue = pick("waterSight")
	assert(clue.north == "2:11" and clue.south == "5:11" and clue.canPick)
	local wrong = pick("bridge")
	assert(wrong.line:find("flour") and wrong.north == "2:11")
	refuses("resetLake")
	pick("rewindLake")
	local right = pick("wall")
	assert(right.mended and right.dryCrossing and not right.repaired and right.line:find("bread"))
	assert(right.north == "2:11" and right.south == "5:11")
	refuses("later")
	pick("resetLake")
	assert(story.page().line == Lake.begin().page().line)
	print("PASS  two water levels, acts, route consequences and illegal choices")
end
local BeaconMemory = require("../src/client/BeaconMemory")
local Story = require("../src/client/MerlinStory")
local function inscriptionOnly(value: any)
	local text = assert(Story.begin(value, true))
	local page = text.page()
	assert(page.line:find("fine coat") and #page.actions == 1 and page.actions[1].id == "leave")
	assert(not text.choose("secondSight") and not text.choose("road") and not page.vision)
end
inscriptionOnly(nil)
for _, broken in { {}, { version = 99 }, false, "stale" } do
	assert(not Story.begin(broken, false))
	inscriptionOnly(broken)
end
for _, problem in { -1, 0/0, math.huge, 0.1, "25000", memory.road.arrivalMs + 1 } do
	local changed = table.clone(memory)
	changed.road = table.clone(memory.road)
	changed.road.spottedMs = problem
	assert(not Story.begin(changed, false))
	inscriptionOnly(changed)
end
local changed = table.clone(memory)
changed.ferryMs = memory.road.arrivalMs
assert(not Story.begin(changed, false), "Tied arrival cannot clear the deadline")
inscriptionOnly(changed)
changed.ferryMs = memory.woods.arrivalMs
local tie = assert(Story.begin(changed, false))
assert(not tie.choose("next") and tie.choose("woods") and not tie.choose("next"))
assert(tie.page().line:find("bell", 1, true))
assert(tie.choose("compare") and tie.choose("next"))
assert(not tie.choose("again") and not tie.choose("leave"))
print("PASS  version, malformed timelines, strict ties and illegal transitions")

-- Compare both entrances with a changed fixture so hard-coded seconds
-- and a night-two vision using total travel time both fail.
for _, carving in { true, false } do
	local supplied = {
		version = 1, ferryMs = 29000, chainMs = 12000,
		road = { arrivalMs = 24000, spottedMs = 8000 },
		woods = { arrivalMs = 32000, spottedMs = 22000 },
	}
	local story = assert(Story.begin(supplied, carving))
	if carving then
		assert(not story.choose("road") and not story.choose("again") and not story.page().vision)
		assert(story.choose("secondSight"))
	end
	supplied.road.arrivalMs = 999999
	assert(not story.choose("secondSight") and not story.page().vision)
	local function result(action, ferry, used)
		assert(story.choose(action))
		local view = assert(story.page().vision)
		assert(view.ferry == ferry and view.used == used)
	end
	result("woods", true, 32000)
	result("compare", true, 24000)
	assert(story.choose("next") and not story.page().vision)
	result("road", false, 16000)
	result("compare", false, 10000)
	assert(story.choose("next") and not story.page().vision)
	assert(story.choose("again") and not story.page().vision and story.page().road == 24000)
end
print("PASS  two entrances share one pinned clock, rewind, chosen-time visions and reset")

local function signal(): any
	local event: any = { listeners = {} }
	function event:Connect(callback)
		local connection = { Disconnect = function() self.listeners[callback] = nil end }
		self.listeners[callback] = true
		return connection
	end
	function event:fire(...)
		for fn in table.clone(self.listeners) do fn(...) end
	end
	return event
end
local objects = {}
local function create(class: string, name: string?, parent: any?): any
	local item: any = { ClassName = class, Name = name or class, Parent = parent, Destroying = signal(), AncestryChanged = signal(), Activated = signal() }
	-- A plain table accepts a missing caption and silently deletes Text.
	-- Exercise the first assignment on every real book label and button.
	if class == "TextLabel" or class == "TextButton" then
		setmetatable(item, { __newindex = function(self, key, value)
			if key == "Text" then assert(type(value) == "string", "invalid Text for " .. self.Name) end
			rawset(self, key, value)
		end })
	end
	if class=="ProximityPrompt" then item.Triggered,item.PromptButtonHoldBegan=signal(),signal() end
	function item:IsA(kind) return self.ClassName == kind or (kind == "BasePart" and self.ClassName == "Part") end
	function item:GetAttribute(key) return self[key] end
	function item:SetAttribute(key, value) self[key] = value end
	function item:GetDescendants()
		local nodes = {}
		for _, node in objects do
			if node:IsDescendantOf(self) then table.insert(nodes, node) end
		end
		return nodes
	end
	function item:IsDescendantOf(node)
		return self.Parent ~= nil and (self.Parent == node or self.Parent:IsDescendantOf(node))
	end
	function item:FindFirstAncestor(wanted)
		local node = self.Parent
		while node and node.Name ~= wanted do node = node.Parent end
		return node
	end
	function item:FindFirstChild(wanted, deep)
		for _, node in objects do
			if node.Name == wanted and (node.Parent == self or (deep and node:IsDescendantOf(self))) then return node end
		end
		return nil
	end
	function item:Destroy()
		self.Destroying:fire()
		self.Parent = nil
	end
	table.insert(objects, item)
	return item
end
local gui, root = create("ScreenGui"), create("Model")
local merlin = create("ProximityPrompt", "MeetMerlin", create("Part", "Mantle", root))
local world = create("Workspace")
local chair = create("Model", "FerrymansChair", world)
local oar = create("ProximityPrompt", "ReadOar", create("Part", "Blade", chair))
root.Parent = world
local avatar = { CharacterRemoving = signal(), UserId = 12 }
avatar.Character = create("Model", "Character", world)
local feet = create("Part", "HumanoidRootPart", avatar.Character)
local function stand(distance)
	feet.Position = rb.Vector3.new(0, 3, distance)
end
stand(4)
merlin.Parent.Position, oar.Parent.Position = rb.Vector3.new(0, 3, 0), rb.Vector3.new(0, 3, 0)
merlin.MaxActivationDistance, oar.MaxActivationDistance = 11.5, 15
local input = { InputBegan = signal(), GetLastInputType = function() return rb.Enum.UserInputType.Gamepad1 end }
local selection: any = { GetGuiInset = function() return rb.Vector2.new(0, 36), rb.Vector2.new(0, 12) end }
local promptEvent, shown, warning, resize = signal(), signal(), signal(), signal()
local services = { GuiService = selection, UserInputService = input, ProximityPromptService = { PromptTriggered = promptEvent, PromptShown = shown } }
local camera = { ViewportSize = rb.Vector2.new(360, 780), GetPropertyChangedSignal = function() return resize end }
local replaced = signal()
function world:GetPropertyChangedSignal(key)
	assert(key == "CurrentCamera")
	return replaced
end
world.CurrentCamera = camera
local battleCall = { Visible = false, GetPropertyChangedSignal = function() return warning end }
local latest: any = { status = "online", snapshot = { merlinMemory = memory } }
local info = {}
local trials, drills = 0, 0
local mapFault = false
local supperFault, lakeFault, stableFault = false, false, true
local function loadArt(name)
	return luau.load(fs.readFile("roblox/src/client/" .. name .. ".luau"), { environment = {
		Instance = { new = create }, Color3 = rb.Color3, ColorSequence = rb.ColorSequence,
		Vector2 = rb.Vector2, Enum = rb.Enum, UDim = rb.UDim, UDim2 = rb.UDim2,
	} })()
end
local actualBaker, actualBell = loadArt("BakerScene"), loadArt("BakerBell")
local flourArtFault = false
local actualPennant, actualSeal = loadArt("PennantScene"), loadArt("SealScene")
local actualSupper, actualStable = loadArt("SupperScene"), loadArt("StableScene")
local actualLake, actualMap = loadArt("LakeScene"), loadArt("WinterMap")
local visionFault, chairFault = false, false
local function loadCarving(name)
	return luau.load(fs.readFile("roblox/src/client/"..name..".luau"), {
	environment = {
		game = { GetService = function(_, name)
			if name == "GuiService" then return { ReducedMotionEnabled = true } end
			if name == "TweenService" then return {} end
			assert(name == "RunService") return {}
		end },
		Instance = { new = create }, Color3 = rb.Color3, Vector3 = rb.Vector3, CFrame = rb.CFrame,
		Enum = rb.Enum, UDim2 = rb.UDim2, UDim = rb.UDim, Vector2 = rb.Vector2,
		ColorSequence = rb.ColorSequence, ColorSequenceKeypoint = rb.ColorSequenceKeypoint,
	},
})()
end
local darkVision = false
local beaconArt, beaconFault = loadCarving("BeaconScene"), nil :: string?
local crossing, chairArt = loadCarving("CrossingVision"),loadCarving("ChairVision")
local env: any = {
	game = { GetService = function(_, key) return assert(services[key], key) end },
	workspace = world, script = { Parent = { WaitForChild = function(_, key) return key end, FindFirstChild = function(_, key) return key end } },
	require = function(key)
		if key == "ChairVision" then
			return { mount = function(parent, page, width, onPage)
				assert(page.chair and not page.vision and width >= 176)
				if chairFault then error("Missing optional chair") end
				parent.chairWidth = width
				parent.onPage = onPage
				return chairArt.mount(parent, page, width, onPage)
			end }
		end
		if key == "CrossingVision" then
			if visionFault then error("Missing optional projection") end
			return crossing
		end
		if key == "BakerMemory" then return Baker end
		if key == "BakerBell" then return actualBell end
		if key == "BakerScene" then
			if flourArtFault then error("Scene unavailable") end
			return actualBaker
		end
		if key == "SealMemory" then return Seal end
		if key == "SealScene" then return actualSeal end
		if key == "PennantMemory" then return Pennant end
		if key == "PennantScene" then return actualPennant end
		if key == "GuestMemory" then return Guest end
		if key == "SaddleMemory" then return Saddle end
		if key == "StableScene" then
			if stableFault then error("Missing stable scene") end
			return actualStable
		end
		if key == "SupperMemory" then return Supper end
		if key == "SupperScene" then
			if supperFault then error("Missing illustration") end
			return actualSupper
		end
		if key == "LakeMemory" then return Lake end
		if key == "LakeScene" then
			if lakeFault then error("Missing visiting artist") end
			return actualLake
		end
		if key == "WinterMemory" then return Winter end
		if key == "WinterMap" then
			if mapFault then error("Missing optional map") end
			return actualMap
		end
		if key == "AfterlightVision" then return { mount = function(parent,page,width,onPage)
			assert(page.afterlight and width >= 268)
			parent.stage, parent.check = page.afterlight, onPage
			if darkVision then error("missing lamps") end
			return true
		end } end
		if key == "BeaconMemory" then return BeaconMemory end
		if key == "BeaconScene" then return { mount = function(parent, lit)
			parent.lit = lit
			local points = beaconArt.mount(parent, lit)
			if beaconFault == "partial" then error("Failed after creating the scene") end
			if beaconFault == "missing" then points.ash = nil end
			if beaconFault == "overlap" then points.ash = points.oak end
			if beaconFault == "nan" then points.oak = rb.Vector2.new(0/0,69) end
			if beaconFault == "outside" then points.oak = rb.Vector2.new(-100,200) end
			return points
		end } end
		assert(key == "MerlinStory") return Story
	end,
	Instance = { new = create }, Color3 = rb.Color3, Vector2 = rb.Vector2, Enum = rb.Enum,
	UDim = rb.UDim, UDim2 = rb.UDim2, Buildings = require("../src/shared/Buildings"), latest = latest, player = avatar, gui = gui, localDetails = { home = root },
	battleCall = battleCall, toast = function(line) table.insert(info, line) end,
}
local expires, now = {}, 0
env.GuiService = selection
env.os = { clock = function() return now end }
env.task = { delay = function(duration, callback)
	assert(duration == 1.5)
	table.insert(expires, callback)
end }
local holdings = { home = root }
local charged = 0
env.queueCommand = {InvokeServer=function() charged+=1 end}
env.myVillage = function(id) return holdings[id] end
env.openTableView = function(info)
	assert(info.onFootLesson, "physical lesson must not commandeer the camera")
	assert(info.villageId == "home" and info.centerX == 805 and info.centerZ == 604)
	env.inTableView = true
end
local flights = 0
env.openTableTraining = function(id, defense, flight)
	assert(id == "home" and env.inTableView and not env.MerlinCouncil.isOpen())
	env.practiceOpen, env.practiceSiege = true, { trial = {} }
	if flight then flights += 1 elseif defense then drills += 1 else trials += 1 end
end
env.exitTableView = function() env.inTableView, env.practiceOpen = false, false end
env.MerlinCouncil = luau.load(fs.readFile("roblox/src/client/MerlinCouncil.luau"), { environment = env })()
env.settlementsFolder = world
env.refreshSmithy = function() end
env.refreshShell = function() end
local bridge = table.concat({
	[[
local herald = { close = function() end }
local inTableView, practiceOpen, practiceSiege = false, false, { trial = {} }
local enter, launch, leave = openTableView, openTableTraining, exitTableView
local function openTableView(info) enter(info) inTableView = true end
local function openTableTraining(id, defense, flight) launch(id, defense, flight) practiceOpen = true end
local function exitTableView() leave() inTableView, practiceOpen = false, false end
]],
	section("local function ownerDetailRoot(", "local function watchShell("),
	section("local function openBattle(): any", "local function openTableTraining("),
	section("invitation.ready = function()", "battleCall.Activated:Connect("),
	"return function() interruptStory() refreshLocalPromptAvailability() end, function()",
	section("if MerlinCouncil.isOpen() or (practiceOpen", "local now = nowServerSeconds()"),
	"end, installPrivateDetail, returnToElin, takeDawn, function(attach,RunService,Buildings)",
	"local actingSnapshot = latest.snapshot local function viewingMarsh() return true end",
	section('attach("RowanWatch"', 'attach("TomaWatch"'),
	"end, hookLocalPrompt",
}, "\n")
local refresh, quarterTick, installDetail, returnAtDawn, greet, mountRowan, hookDoor = luau.load(bridge, { environment = env })()
local function find(name: string): any return gui:FindFirstChild(name, true) end
local function node(name: string): any return assert(find(name), "Missing " .. name) end
local function press(name: string)
	local obj = node(name)
	assert(obj.ClassName == "TextButton" and obj.Size.Y.Offset + obj.Size.Y.Scale * obj.Parent.Size.Y.Offset >= 44)
	obj.Activated:fire()
end
local function speak() promptEvent:fire(merlin, avatar) end
local function closed()
	assert(not find("MerlinCouncil") and not env.MerlinCouncil.isOpen())
	assert(next(resize.listeners) == nil and next(replaced.listeners) == nil and next(input.InputBegan.listeners) == nil)
end
root.VisibilityLayer, root.OwnerUserId, root.VillageId = "OwnerDetail", 99, "home"
if process.args[1]=="--rowan" then
	return require("./rowan-rounds")({
		holdings=holdings, charged=function() return charged end, env=env, create=create, signal=signal, mount=mountRowan, hook=hookDoor, root=root, feet=feet, merlin=merlin,
		refresh=refresh, node=node, find=find, press=press, camera=camera, selection=selection, closed=closed,
	})
end
merlin.Enabled, oar.Enabled = true, true
shown:fire(oar)
speak()
closed()
root.OwnerUserId = avatar.UserId
promptEvent:fire(merlin, {})
local falseOar = create("ProximityPrompt", "ReadOar", root)
falseOar.Enabled = true
promptEvent:fire(falseOar, avatar)
closed()
latest.snapshot.merlinMemory = nil
speak()
assert(#info == 1 and merlin.Enabled)
closed()
promptEvent:fire(oar, avatar)
assert(not oar.Enabled and node("Line").Text:find("fine coat") and not find("road") and not find("MagicLesson"))
assert(not find("secondSight") and node("leave").Text == "Set the oar back")
press("leave")
assert(oar.Enabled)
closed()
print("PASS  owner check, no phantom prompt, missing snapshot field and chair first")

-- The market lesson opens at the local rack even when the private
-- Merlin snapshot field is missing. Drive real hook and activation paths.
do
	local published = create("Model", "SettlementDetail_hill")
	published.OwnerUserId, published.VillageId, published.PrivatePlayerGuiSource = avatar.UserId, "hill", true
	local copy = create("Model", "SettlementDetail_hill")
	copy.Foreign, copy.VillageId = false, "hill"
	local market = create("Model", "B_market", copy)
	market.Building, market.VillageId = "market", "hill"
	local lip = create("Part", "BellLip", market)
	lip.Position, lip.MarketRow = rb.Vector3.new(0, 3, 0), true
	local breadParts = {}
	for _, suffix in { "", "Cut1", "Cut2" } do
		local crust = create("Part", "RackLoafTwo" .. suffix, market)
		crust.MarketRow, crust.LocalTransparencyModifier = true, 0
		table.insert(breadParts, crust)
	end
	local function served(value)
		for _, part in breadParts do assert(part.LocalTransparencyModifier == value, "loaf and scoring disagree") end
	end
	function published:Clone() return copy end
	holdings.hill = copy
	latest.snapshot.watchReports = { { status="approaching" } }
	installDetail(published)
	local bell = assert(lip:FindFirstChild("ReadBell"), "no prompt on installed market")
	assert(not published:FindFirstChild("ReadBell", true) and not bell.Enabled)
	local function ring() promptEvent:fire(bell, avatar) end
	ring()
	closed()
	latest.snapshot.watchReports = nil
	refresh()
	assert(bell.Enabled)
	local fake = create("ProximityPrompt", "ReadBell", lip)
	fake.Enabled, fake.MaxActivationDistance = true, 6
	promptEvent:fire(fake, avatar)
	closed()
	fake:Destroy()
	stand(6.01)
	ring()
	closed()
	stand(6)
	ring()
	assert(not bell.Enabled and node("book").Text == "Leave" and not find("MagicLesson") and not find("RoadTales"), "rack did not open alone")
	assert(node("Prompt").LayoutOrder < node("FlourRoad").LayoutOrder and node("Foot").Text:find("No supplies"))
	local function targetBounds(name, viewport)
		local target = node(name)
		local caption = assert(target:FindFirstChild("Action"))
		local y, height = target.Position.Y.Offset, target.Size.Y.Offset
		local top = caption.Position.Y.Offset
		local width = math.min(viewport - 20, 464) - 32
		local w = width * target.Size.X.Scale
		local left = width * target.Position.X.Scale - w * target.AnchorPoint.X
		assert(left >= 0 and left+w <= width and w >= 44 and height >= 44)
		assert(y >= 0 and y+height <= node("Valley").Size.Y.Offset)
		assert(top >= 0 and top + caption.Size.Y.Offset <= height,
			name .. " has a visible label outside its tap target")
		assert(caption.Size.X.Scale == 1 and caption.Position.X.Offset == 0)
		return left, left+w
	end
	press("farSight")
	for _, width in {320,568} do
		local _, right = targetBounds("SendCart",width)
		assert(right < targetBounds("WaitPlanks",width), "route hit areas overlap")
	end
	local stale = node("WaitPlanks")
	press("SendCart")
	stale.Activated:fire()
	assert(node("Prompt").Text:find("5:11"))
	for _, width in {320,568} do targetBounds("PullRope",width) end
	press("PullRope")
	served(1)
	assert(bell.ObjectText == "One loaf at the bell" and node("Line").Text:find("knife"))
	for _, width in {320,568} do targetBounds("CheckMill",width) end
	press("CheckMill")
	served(1)
	assert(not find("OtherWagon"))
	press("rewindBell")
	press("WaitPlanks")
	press("ringBell")
	served(0)
	press("openStores")
	assert(node("OtherWagon").Position.X.Scale > node("Bell").Position.X.Scale)
	assert(node("Arrival").Position.X.Scale < node("Bell").Position.X.Scale)
	assert(node("Line").Text:find("1:00 sooner") and bell.ObjectText == "Two loaves at the bell")
	press("book")
	closed()
	ring()
	assert(find("WaitPlanks") and not find("farSight"), "replayed the introduction after the bell")
	press("sendNow")
	local late = node("PullRope")
	latest.snapshot.watchReports = { {status="approaching"} }
	refresh()
	assert(not bell.Enabled)
	late.Activated:fire()
	served(0)
	closed()
	latest.snapshot.watchReports = nil
	refresh()
	-- A return to this one local rack can compare the last bell even
	-- if the player stepped outside the memory to see the bread.
	for i = 1, 10 do
		local early = i % 2 == 1
		ring()
		assert(node("SendCart").BackgroundTransparency == 1)
		press(if early then "SendCart" else "WaitPlanks")
		press("PullRope")
		assert(node("CheckMill").BackgroundTransparency == 1)
		press("CheckMill")
		assert(find("OtherWagon") and node("Line").Text:find("1:00 sooner"))
		served(if early then 1 else 0)
		press("CloseStory")
		closed()
		if i <= 2 then
			promptEvent:fire(oar, avatar)
			local quote = node("FerrymanRemembers").Text
			assert(quote:find(if early then "ford" else "bridge"))
			assert(node("Line").Text:find("fine coat") and not find("MagicLesson"))
			assert(oar:GetAttribute("FlourAtBell") == nil and oar.Parent:GetAttribute("FlourAtBell") == nil)
			press("leave")
			closed()
		end
	end
	-- Even with no illustration, no optional memory and no network
	-- service, the fixed controls still work and yield to ownership loss.
	flourArtFault = true
	ring()
	assert(not find("FlourRoad") and find("waitBridge"))
	press("sendNow")
	local abandoned = node("ringBell")
	holdings.hill = nil
	abandoned.Activated:fire() -- before the next periodic check
	closed()
	quarterTick()
	ring()
	closed()
	served(0)
	promptEvent:fire(oar, avatar)
	assert(not find("FerrymanRemembers") and node("Line").Text:find("fine coat"))
	press("leave")
	closed()
	holdings.hill, flourArtFault = copy, false
	ring()
	stand(6.01)
	quarterTick()
	closed()
	copy:Destroy()
	env.localDetails.hill, holdings.hill = nil, nil
	stand(4)
	print("PASS  owner rack, ten repeats, label hits, private ferry echo, missing art, no army, interrupt and revoke")
end

latest.snapshot.merlinMemory = memory
root.VillageId, root.CenterX, root.CenterZ = "home", 805, 604
local captain = create("Model", "CaptainElin", root)
local drill = create("ProximityPrompt", "TrainDefense", create("Part", "Hinge", captain))
drill.Parent.Position, drill.MaxActivationDistance = rb.Vector3.new(0, 3, 0), 10
local duplicate = create("ProximityPrompt", "TrainDefense", root)
drill.Enabled, duplicate.Enabled = true, true
promptEvent:fire(duplicate, avatar)
root.OwnerUserId = 99
promptEvent:fire(drill, avatar)
root.OwnerUserId = avatar.UserId
latest.snapshot.watchReports = {{ status = "approaching" }}
assert(not battleCall.Visible)
speak()
closed()
promptEvent:fire(oar, avatar)
closed()
promptEvent:fire(drill, avatar)
latest.snapshot.watchReports = nil
assert(drills == 0)
promptEvent:fire(drill, avatar)
assert(drills == 1 and env.practiceOpen and not env.MerlinCouncil.isOpen())
avatar.CharacterRemoving:fire()
assert(not env.practiceOpen and not env.inTableView)
refresh()
do
	local toma = create("Model","ScoutToma",root)
	local body = create("Part","Torso",toma)
	local choice = create("ProximityPrompt","FlyKestrel",body)
	body.Position,choice.MaxActivationDistance = rb.Vector3.new(0,3,0),5
	choice.Enabled = false
	refresh()
	assert(not choice.Enabled, "refresh must not enable a second prompt")
	choice.Enabled = true
	local elsewhere = create("ProximityPrompt","FlyKestrel",captain)
	elsewhere.Enabled = true
	promptEvent:fire(elsewhere, avatar)
	latest.snapshot.watchReports = {{status="approaching"}}
	promptEvent:fire(choice, avatar)
	latest.snapshot.watchReports = nil
	assert(flights == 0)
	stand(3)
	promptEvent:fire(choice, avatar)
	assert(flights == 1 and env.practiceOpen)
	stand(15)
	quarterTick()
	assert(not env.practiceOpen and not env.inTableView)
	stand(4)
	choice.Enabled = true
	env.localDetails.home = nil
	promptEvent:fire(choice, avatar)
	assert(flights == 1)
	env.localDetails.home = root
	toma:Destroy()
	elsewhere:Destroy()
	refresh()
	print("PASS  Toma invitation respects prior prompts, real warnings, distance and current owner")
end
print("PASS  Captain Elin checks model, current owner and warning before practice and exits on respawn")
do
	local function atGate()
		refresh()
		promptEvent:fire(drill, avatar)
		assert(env.practiceOpen)
		returnAtDawn(drill)
		assert(not env.inTableView and not env.practiceOpen)
	end
	-- The binding lasts only for this real local copy of the prompt.
	atGate()
	assert(greet(drill) and not greet(drill))
	atGate()
	assert(not greet(duplicate) and not greet(drill))
	atGate()
	now += 1.51
	assert(not greet(drill))
	atGate()
	for i = 1, #expires - 1 do expires[i]() end
	assert(greet(drill), "old dawn stole the next nod")
	atGate()
	expires[#expires]()
	assert(not greet(drill))
	atGate()
	latest.snapshot.watchReports = {{status = "approaching"}}
	refresh()
	latest.snapshot.watchReports = nil
	refresh()
	assert(not greet(drill))
	atGate()
	root.OwnerUserId = 99
	assert(not greet(drill))
	root.OwnerUserId = avatar.UserId
	atGate()
	stand(11)
	assert(not greet(drill))
	stand(4)
	selection.ReducedMotionEnabled = true
	atGate()
	selection.ReducedMotionEnabled = false
	assert(not greet(drill))
	atGate()
	avatar.CharacterRemoving:fire()
	assert(not greet(drill))
end
print("PASS  returning at dawn is local, brief and cancelled by a warning, lost ground, owner, motion or respawn")
speak()
local train = node("MagicLesson")
assert(train.Parent.Size.Y.Offset >= 44 and train.Size.Y.Scale == 1 and train.Size.X.Scale == 1)
press("MagicLesson")
closed()
assert(trials == 1 and env.practiceOpen)
assert(not battleCall.Visible)
latest.snapshot.watchReports = { { status = "approaching" } }
refresh()
assert(not env.practiceOpen and not env.inTableView, "a hidden warning must interrupt the spell")
latest.snapshot.watchReports = nil
refresh()
train.Activated:fire()
assert(trials == 1, "late tap reopened training")
speak()
root.OwnerUserId = 99
press("MagicLesson")
closed()
assert(trials == 1, "transferred keep opened magic training")
root.OwnerUserId = avatar.UserId
local former = env.localDetails.home
env.localDetails.home = create("Model","Replacement",world)
speak()
closed()
env.localDetails.home = former
for _, key in {"PrivatePlayerGuiSource","Foreign"} do
	root[key] = true
	speak()
	closed()
	root[key] = nil
end
print("PASS  the owned wizard alone can open training, a real warning interrupts, stale and transferred prompts cannot reopen")
-- Running need not fire a second time if the player was already walking
-- when a prompt opened. Simulate displacement without a speed change.
for _, place in { merlin, oar } do
	stand(place.MaxActivationDistance)
	promptEvent:fire(place, avatar)
	quarterTick()
	assert(find("MerlinCouncil"), "closed at exact range")
	stand(place.MaxActivationDistance + 0.01)
	quarterTick()
	assert(not find("MerlinCouncil"), "kept reading out of range at " .. place.Name)
	promptEvent:fire(place, avatar)
	closed()
end
stand(4)
speak()
stand(20)
press("MagicLesson")
closed()
assert(not env.practiceOpen and trials == 1, "walked away before training began")
for _, place in { merlin, drill } do
	stand(4)
	promptEvent:fire(place, avatar)
	if place == merlin then press("MagicLesson") end
	stand(place.MaxActivationDistance)
	quarterTick()
	assert(env.practiceOpen and env.inTableView)
	stand(20)
	quarterTick()
	assert(not env.practiceOpen and not env.inTableView, "lesson stayed open out of range")
end
stand(4)
speak()
feet.Parent = nil
quarterTick()
closed()
feet.Parent = avatar.Character
refresh()
speak()
root.VillageId = "captured"
quarterTick()
closed()
root.VillageId = "home"
refresh()
print("PASS  book, oar and both lessons yield to distance, lost character and late taps without a new Running event")
speak()
assert(not find("LastLight"), "old snapshot should keep the original story only")
press("CloseStory")
latest.snapshot.merlinBeacon = {version = 1, moments = {false,false,false}}
speak()
assert(not find("LastLight"), "malformed beacon must never replace Arthur's story")
press("CloseStory")
latest.snapshot.merlinBeacon = beacon
mapFault = true
speak()
assert(not find("WinterRoad") and find("LastLight") and find("MagicLesson"))
press("CloseStory")
mapFault, lakeFault, supperFault = false, true, true
speak()
assert(not find("LakeDebt") and find("WinterRoad") and node("WinterRoad").Size.X.Scale == 0.5)
press("CloseStory")
lakeFault = false
speak()
assert(not find("ColdSupper") and node("LakeDebt").Position.X.Scale == 0.5 and node("WinterRoad").Size.X.Scale == 0.5)
press("CloseStory")
supperFault = false
speak()
assert(not find("EmptySaddle") and node("ColdSupper").Size.X.Scale == 0.5 and node("BridgeGuest").Position.Y.Offset == 54)
press("CloseStory")
stableFault = false
speak()
-- Read the same sort keys and fixed heights as the real UIListLayout.
-- A fresh scroll starts at the top after every choice, including compares.
local function storyFirst()
	local body, title = node("Story"), node("Heading")
	local lead = 0
	for _, child in body:GetDescendants() do
		if child.Parent == body and child.Visible ~= false and child.LayoutOrder
			and child.LayoutOrder <= title.LayoutOrder and child ~= title then
			lead += child.Size.Y.Offset + node("UIListLayout").Padding.Offset
		end
	end
	assert(lead == 0, ("A new page hides the story under %d pixels of other content"):format(lead))
	local art = find("Crossing") or find("ChairRelief")
	if art then
		assert(art.LayoutOrder > node("Line").LayoutOrder)
		assert(art.LayoutOrder > node("Prompt").LayoutOrder)
	end
	if find("RoadTales") then
		for _, name in { "Line", "Prompt", "Compare", "Crossing", "ChairRelief" } do
			assert(not find(name) or node(name).LayoutOrder < node("MoreStories").LayoutOrder)
		end
		assert(node("MoreStories").LayoutOrder < node("RoadTales").LayoutOrder)
	end
end
storyFirst()
local spells = node("PlayAsMerlin")
assert(spells.Parent == node("Leaf") and spells.Visible and spells.Size.Y.Offset >= 44)
assert(node("LastLight").Position.X.Scale == 0.5 and node("MagicLesson").Size.X.Scale == 0.5)
local staleLesson = node("MagicLesson")
press("woods")
storyFirst()
staleLesson.Activated:fire()
assert(not env.practiceOpen and selection.SelectedObject == node("compare"))
local previous = node("Line").Text
local function roadButton(id) return assert(node("Leaf"):FindFirstChild(id)) end
local function mapButton(id) return assert(node("WinterMap"):FindFirstChild(id)) end
for _, width in { 268, 292, 338, 432 } do
	for row, ids in { { "WinterRoad", "LakeDebt" }, { "ColdSupper", "EmptySaddle" }, { "BridgeGuest", "SilverPennant" }, { "CountSeal", "BakerBell" } } do
		local right = -6
		for _, id in ids do
			local link = node(id)
			local x = link.Position.X.Scale * width + link.Position.X.Offset
			local w = link.Size.X.Scale * width + link.Size.X.Offset
			local y, h = link.Position.Y.Offset, link.Size.Y.Offset
			assert(x >= right + 5.9 and w >= 130 and h >= 44)
			assert(y == (row - 1) * 54 and y + h <= link.Parent.Size.Y.Offset)
			right = x + w
		end
		assert(math.abs(right - width) < 0.01)
	end
end
do
	local function store(amount)
		local n = 0
		for _, child in node("Mill"):GetDescendants() do
			if child.Name == "Sack" then n += 1 end
		end
		assert(n == amount and (find("Wagon") ~= nil) == (amount == 1))
		local width = 268
		local mill = node("Mill")
		local left = width * mill.Position.X.Scale - mill.Size.X.Offset / 2
		if find("Wagon") then
			local cart = node("Wagon")
			local right = width * cart.Position.X.Scale + cart.Size.X.Offset / 2
			assert(right < left and right - cart.Size.X.Offset > 0, "cart obscures the mill or leaves the scene")
		end
		assert(left + mill.Size.X.Offset <= width)
		assert(node("Time").Position.Y.Offset + 13 <= node("FlourRoad").Size.Y.Offset)
	end
	press("BakerBell")
	assert(node("Heading").Text == "The Baker’s Bell" and not find("sendNow"))
	store(1)
	assert(not find("Plank") and not find("Arrival"))
	local mark = node("Bell").Position.X.Scale
	press("farSight")
	local old = node("waitBridge")
	for _, choice in { "sendNow", "waitBridge" } do
		local early = choice == "sendNow"
		press(choice)
		store(1)
		assert(find("Plank") and node("Prompt").Text:find(if early then "5:11" else "4:11"))
		assert(node("Bell").Position.X.Scale == mark)
		assert((node("Arrival").Position.X.Scale > mark) == early)
		press("ringBell")
		store(if early then 1 else 2)
		assert(node("Prompt").Text:find(if early then "After the bell" else "Before the bell"))
		press("openStores")
		store(2)
		assert(node("Prompt").Text:find(if early then "At the bell 1" else "At the bell 2"))
		press("rewindBell")
		old.Activated:fire()
		store(1)
		assert(find("sendNow") and not find("Plank"))
	end
	press("book")
	assert(node("Line").Text == previous and not find("FlourRoad"))
	print("PASS  Far Sight, two promised deliveries, bell stock, one credit and rewind")
end
do
	local link = node("CountSeal")
	assert(link.Size.X.Scale == 0.5 and link.Size.Y.Offset == 48 and link.Position.Y.Offset == 162)
	assert(link.Position.Y.Offset + link.Size.Y.Offset == link.Parent.Size.Y.Offset)
	local function holder(name, amount)
		assert(node("Holder").Text == string.format("%s   ·   %d / %d", name, amount, Seal.ink.maximum))
		assert(math.abs(node("Strength").Size.X.Scale - amount / Seal.ink.maximum) < 0.00001)
		assert(node("Holder").Position.Y.Offset + node("Holder").Size.Y.Offset <= node("Hold").Position.Y.Offset)
		assert(node("Hold").Position.Y.Offset + node("Hold").Size.Y.Offset <= node("SealKeep").Size.Y.Offset)
	end
	press("CountSeal")
	assert(node("Heading").Text == "The Count’s Seal" and not find("rideSoon"))
	holder("Warden", 1000)
	local banner = node("Standard").BackgroundColor3
	press("readSeal")
	holder("Warden", 500)
	local stale = node("waitHour")
	press("rideSoon")
	holder("Arthur", 300)
	assert(node("Standard").BackgroundColor3 ~= banner and not find("waitHour"))
	assert(node("Line").Text:find("hands Arthur the keys"))
	press("rewindSeal")
	stale.Activated:fire()
	holder("Warden", 500)
	press("waitHour")
	holder("Warden", 10)
	assert(node("Standard").BackgroundColor3 == banner and node("Line").Text:find("500 of 510"))
	assert(node("Prompt").Text:find("1%% an hour"))
	press("book")
	assert(node("Line").Text == previous and not find("SealKeep"))
	press("CountSeal")
	holder("Warden", 1000)
	press("book")
	print("PASS  two Counts, one seal per battle, one minute or one hour, rewind, fresh hold and stale taps")
end
do
	press("SilverPennant")
	assert(node("Heading").Text == "The Silver Pennant" and not find("early"))
	press("slow")
	for i, id in { "early", "silver", "late" } do
		assert(node("FirstRide").Text == "Red 1s   Silver 2s   Gold 3s", "stale choice after rewind")
		local old = node("silver")
		press(id)
		old.Activated:fire()
		local choice = "Lance lowered at " .. i .. "s"
		assert(node("FirstRide").Text == choice)
		assert(node("Prompt").Text:find(if i == 2 then "Arthur 1" else "Arthur 0"))
		assert(node("Prompt").Text:find("Elin 1") and find("Ribbon"))
		assert(not find("watch"))
		press("recover")
		assert(not find("Ribbon") and node("Prompt").Text:find("7s"))
		press("watch")
		assert(find("Spectator") and not find("recover"))
		assert(node("FirstRide").Text == choice, "spectator view lost the chosen mark")
		press("returnPass")
		press("rewindPass")
		assert(not find("Ribbon") and find("Mark"))
	end
	press("book")
	assert(node("Line").Text == previous)
	print("PASS  Slow Time, three cues, recovery, spectator, rewind and the previous story")
end
do
	press("BridgeGuest")
	assert(node("Heading").Text == "The Guest at the Bridge")
	assert(not find("GuestCard") and not find("rhys") and not find("Maker"))
	press("trace")
	assert(find("Maker") and find("Mark") and find("Gate") and find("Oar"))
	for _, id in { "elin", "merlin", "rhys", "book" } do
		local choice = node(id)
		assert(choice.Size.X.Scale * 268 + choice.Size.X.Offset >= 44 and choice.Size.Y.Offset >= 44)
	end
	local stale = node("rhys")
	press("elin")
	stale.Activated:fire()
	assert(not find("welcome") and not find("GuestCard"))
	press("reconsider")
	press("merlin")
	assert(not find("welcome"))
	press("reconsider")
	press("rhys")
	press("welcome")
	assert(find("GuestCard") and not find("GuestName"))
	press("sign")
	assert(node("GuestName").Text == "Rhys")
	local oldSign = node("hideName")
	press("hideName")
	oldSign.Activated:fire()
	assert(not find("GuestName") and find("GuestCard"))
	press("closeHall")
	assert(not find("GuestCard") and not find("GuestName"))
	press("again")
	press("trace")
	press("rhys")
	press("welcome")
	press("closeHall")
	press("book")
	assert(node("Line").Text == previous)
	print("PASS  the bridge guest, two wrong invitations, optional signature, withdrawal and the empty chair")
end
do
	local function countHorses(name)
		local group = node("StableScene"):FindFirstChild(name)
		if not group then return 0 end
		local n = 0
		for _, child in group:GetDescendants() do
			if child.Name == "Horse" then n += 1 end
		end
		return n
	end
	local function herd(rowan, road, elin)
		assert(countHorses("Rowan") == rowan and countHorses("RoadPair") == road and countHorses("Elin") == elin,
			"the picture and the two stable receipts disagree")
	end
	press("EmptySaddle")
	herd(2, 0, 0)
	assert(node("Heading").Text == "The Empty Saddle" and node("Foot").Text:find("No real trade"))
	assert(node("StableYard"):FindFirstChild("StableScene"))
	local stalePair = node("sendPair")
	press("reserve")
	herd(2, 0, 0)
	assert(node("Line").Text:find("No payment") and not find("weigh"))
	press("rewindSaddle")
	stalePair.Activated:fire()
	press("sendPair")
	herd(0, 2, 0)
	assert(node("Line").Text:find("10s") and node("Line").Text:find("40s"))
	assert(node("StableCount").Text == "Two on the road" and not find("reserve"))
	local staleRoad = node("farSight")
	press("farSight")
	herd(0, 0, 2)
	assert(node("StableCount").Text:find("Rowan 0") and node("StableCount").Text:find("Elin 2"))
	assert(node("Line").Text:find("10s left"))
	press("weigh")
	staleRoad.Activated:fire()
	assert(node("firstHorse").Text == "2h 30m" and node("fullPair").Text == "5h")
	press("firstHorse")
	assert(node("Line").Text:find("One horse") and not find("resetSaddle"))
	press("weigh")
	press("fullPair")
	assert(node("Line").Text:find("5h") and node("StableCount").Text:find("At bell"))
	press("resetSaddle")
	herd(2, 0, 0)
	press("book")
	assert(node("Line").Text == previous)
	print("PASS  Empty Saddle, both futures, the delivery clock, rewind, herd recovery and return")
end
do
	press("ColdSupper")
	assert(node("Heading").Text == "The King Who Waited" and find("Steam") and not find("Seal"))
	press("guardGate")
	assert(node("Prompt").Text:find("17 at the gate"))
	local old = node("sealPost")
	press("changePost")
	old.Activated:fire()
	local function night(post, held, left, step)
		local previousChoice = node(post)
		press(post)
		assert(node("Prompt").Text:find(if post == "guardGate" then "10 at the keep" else "16 at the keep"))
		local change = node("changePost")
		press("sealPost")
		change.Activated:fire()
		previousChoice.Activated:fire()
		assert(find("Seal") and not find("Steam") and not find("changePost") and not find("guardGate"))
		assert(find(if post == "guardGate" then "GateImpression" else "KeepImpression"))
		local dawn = node("firstLight")
		press("firstLight")
		assert(find(if held then "Banner" else "FallenBanner") and not find("Flame"))
		assert(node("Line").Text:find(if held then left .. " defenders" else "fort fell"))
		assert(not find("nextNight"))
		press("readAshes")
		dawn.Activated:fire()
		assert(node("Line").Text:find("Step " .. step) and (find("nextNight") ~= nil) == held)
	end
	night("holdKeep", false, 0, 5)
	press("rewindMeal")
	night("guardGate", true, 36, 5)
	press("nextNight")
	assert(node("Watch").Text:find("Second night") and not find("Seal"))
	night("guardGate", false, 0, 12)
	press("rewindMeal")
	night("holdKeep", true, 13, 12)
	press("nextNight")
	assert(node("Watch").Text:find("First night") and not find("Seal"))
	press("book")
	assert(node("Line").Text == previous)
end
print("PASS  both supper nights, all four defenses, stale seals, missed bell, dawn, ashes and reset")
local function ride(name, clock)
	assert(node("Journeys"):FindFirstChild(name).Text:find(clock), name .. " does not take " .. clock)
end
local function site(id)
	local control = assert(node("LakeScene"):FindFirstChild(id), id)
	assert(control.ClassName == "TextButton")
	return control
end
press("LakeDebt")
assert(node("Heading").Text == "The Lake’s Debt" and not find("Journeys") and not find("WinterRoad"))
local spell = node("waterSight")
press("waterSight")
ride("North", "5:11")
ride("South", "5:11")
local wall = site("wall")
wall.Activated:fire()
assert(node("Line").Text:find("late") and not find("later") and not find("bridge"))
press("rewindLake")
wall.Activated:fire()
spell.Activated:fire()
roadButton("bridge").Activated:fire()
ride("North", "2:11")
ride("South", "2:11")
press("later")
assert(not find("Journeys") and node("Prompt").Text:find("north rider"))
press("waterSight")
assert(node("Line").Text:find("over 4 seconds"))
ride("North", "2:11")
ride("South", "5:11")
site("bridge").Activated:fire()
assert(node("Line").Text:find("flour") and not find("resetLake"))
press("rewindLake")
roadButton("wall").Activated:fire()
ride("South", "5:11")
assert(node("Line").Text:find("bread"))
press("resetLake")
assert(not find("Journeys") and node("Prompt").Text:find("both riders"))
press("book")
assert(node("Line").Text == previous)
print("PASS  The Lake’s Debt, spell, both banks, wrong turns, scene and footer, replay, return to book")
press("WinterRoad")
assert(not find("MagicLesson") and not find("LastLight"))
press("ReturnToBook")
assert(node("Line").Text == previous)
press("WinterRoad")
assert(roadButton("west").Text:find("4:27") and roadButton("center").Text:find("2:11") and roadButton("east").Text:find("4:54"))
local dry = mapButton("west")
dry.Activated:fire()
assert(node("Line").Text:find("2:16 quicker") and not find("rain"))
press("retryRoad")
roadButton("center").Activated:fire()
assert(mapButton("center"):FindFirstChild("Selected"))
press("rain")
dry.Activated:fire()
assert(node("FloodedStones") and mapButton("center"):IsA("TextButton"))
assert(roadButton("center").Text:find("5:11") and node("FirstRide").Text:find("2:11"))
local oldCenter = roadButton("center")
mapButton("center").Activated:fire()
assert(node("Prompt").Text:find("31s late"))
press("retryRoad")
oldCenter.Activated:fire()
roadButton("east").Activated:fire()
assert(node("Prompt").Text:find("14s late"))
press("retryRoad")
mapButton("west").Activated:fire()
assert(node("Line").Text:find("Let Rhys through") and node("Prompt").Text:find("13 seconds"))
press("restartRoad")
assert(not find("FloodedStones") and roadButton("center").Text:find("2:11"))
mapButton("east").Activated:fire()
press("book")
assert(node("Line").Text == previous)
press("WinterRoad")
local closedChoice = mapButton("center")
latest.snapshot.watchReports = {{status = "approaching"}}
refresh()
closedChoice.Activated:fire()
closed()
latest.snapshot.watchReports = nil
refresh()
print("PASS  Winter Road uses the actual forecast, preserves both riders and drops stale map taps after warning")
for _, danger in {
	{ "battleSessions", { status = "open" } },
	{ "marches", { status = "awaiting_battle" } },
	{ "watchReports", { status = "approaching" } },
} do
	speak()
	local lateInput
	if danger[1] == "battleSessions" then
		press("ColdSupper")
		press("guardGate")
		press("sealPost")
		lateInput = node("firstLight")
	else
		press("LakeDebt")
		press("waterSight")
		lateInput = site("bridge")
	end
	latest.snapshot[danger[1]] = { danger[2] }
	assert(not battleCall.Visible)
	refresh()
	assert(not merlin.Enabled and not drill.Enabled and not oar.Enabled, "A blocked invitation stayed visible")
	-- The same public oar can stream back after the snapshot. Its
	-- visibility must still yield locally without touching other actions.
	oar.Enabled = true
	shown:fire(oar)
	assert(not oar.Enabled and not find("MerlinCouncil"))
	lateInput.Activated:fire()
	closed()
	speak()
	closed()
	promptEvent:fire(oar, avatar)
	closed()
	latest.snapshot[danger[1]] = nil
	refresh()
	assert(merlin.Enabled and drill.Enabled and oar.Enabled, "A cleared warning kept training unavailable")
end
print("PASS  all three urgent snapshots interrupt stories and block late inputs before a banner paints")
speak()
press("woods")
assert(node("Line").Text == previous)
press("LastLight")
assert(node("Line").Text:find("Oak calls 7") and node("Prompt").Text:find("13s to 18s"))
local staleAsh, oldTarget = node("ash"), node("Cast_ash")
local oakTarget = node("Cast_oak")
assert(oakTarget.Position.X.Offset < oldTarget.Position.X.Offset)
assert(oakTarget.Size.X.Offset >= 44 and oldTarget.Size.X.Offset >= 44)
-- Reuse the real projected target centres. On the short screen the
-- illustration ends the scroll, so the furthest scroll exposes both names.
local function lastLightLayout(lit: boolean)
	local original = camera.ViewportSize
	local leaf, hill = node("Leaf"), node("Pendragon")
	for _, dim in { {320,568}, {568,320}, {320,568} } do
		camera.ViewportSize = rb.Vector2.new(dim[1],dim[2])
		resize:fire()
		assert(leaf == node("Leaf") and hill == node("Pendragon") and hill.Visible ~= false)
		local frame, body = node("MerlinCouncil"), node("Story")
		local width = frame.Size.X.Offset + leaf.Size.X.Offset
		local height = frame.Size.Y.Offset + leaf.Size.Y.Offset
		local short = dim[2] == 320
		if short or lit then
			assert(node("Line").LayoutOrder < node("Prompt").LayoutOrder)
			assert(node("Prompt").LayoutOrder < hill.LayoutOrder, "Towers hid the question or verdict")
		end
		if short then
			assert(not node("Heading").Visible and node("Speaker").Text:find("LAST LIGHT"))
			assert(hill.LayoutOrder > node("RaceHome").LayoutOrder)
		end
		local right = 0
		for _, id in (if lit then {"retry","earlier","book"} else {"oak","ash","earlier"}) do
			local action = node(id)
			local x = action.Position.X.Scale*width + action.Position.X.Offset
			local w = action.Size.X.Scale*width + action.Size.X.Offset
			assert(action.Parent == leaf and w >= 44 and action.Size.Y.Offset >= 44 and x >= right and x+w <= width+.01)
			right = x+w
		end
		if lit then continue end
		local top = math.max(0, hill.Size.Y.Offset - (height + body.Size.Y.Offset))
		local span = width + hill.Size.X.Offset
		right = 0
		for _, id in {"oak","ash"} do
			local target = node("Cast_"..id)
			local text = assert(target:FindFirstChild("TowerName"))
			local x = target.Position.X.Scale*span + target.Position.X.Offset
			local y = target.Position.Y.Offset
			local w,h = target.Size.X.Offset, target.Size.Y.Offset
			local nameY = y + h*text.Position.Y.Scale + text.Position.Y.Offset
			assert(target.Parent == hill and x >= right and x+w <= span and w >= 44 and h >= 44)
			assert(y >= top and y+h <= hill.Size.Y.Offset and nameY >= top and nameY+text.Size.Y.Offset <= y+h)
			assert(text.Text == string.upper(id))
			right = x+w
		end
	end
	camera.ViewportSize = original
	resize:fire()
end
lastLightLayout(false)
local function race()
	local track = node("Ash"):FindFirstChild("Track", true)
	return track:FindFirstChild("Elapsed").Size.X.Scale - track:FindFirstChild("Deadline").Position.X.Scale
end
assert(race() > 0 and node("BeatBell").Text:find("13s"))
press("Cast_ash")
assert(not find("Cast_ash") and not find("Cast_oak"), "Casting twice would overwrite the result")
assert(node("Line").Text:find("2s before") and node("Pendragon").lit == "ash")
lastLightLayout(true)
press("earlier")
staleAsh.Activated:fire()
oldTarget.Activated:fire()
assert(race() == 0 and node("BeatBell").Text:find("14s"))
assert(node("Pendragon").lit == nil and node("Bell").Text:find("1s earlier"))
press("ash")
assert(node("Line").Text:find("might be too late"))
press("retry")
press("Cast_oak")
assert(node("Line").Text:find("4s to spare") and node("Pendragon").lit == "oak")
press("earlier")
assert(race() < 0 and node("BeatBell").Text:find("15s"))
press("oak")
assert(node("Line").Text:find("smaller party"))
press("retry")
press("ash")
assert(node("Line").Text:find("All 12 home with 2s") and not find("earlier"))
do
	local oldCast = node("afterlight")
	assert(node("retry").LayoutOrder < node("BeatBell").LayoutOrder and node("BeatBell").LayoutOrder < node("RaceHome").LayoutOrder)
	assert(node("retry") and node("resetBell") and node("book"))
	press("afterlight")
	assert(node("Speaker").Text:find("AFTERLIGHT") and node("Bell").Text:find("unanswered"))
	assert(node("Line").Text:find("No answer") and node("Foot").Text:find("Practice only"))
	assert(not find("RaceHome") and not find("Cast_ash") and not find("Pendragon"))
	local body, panel = node("Story"), node("AfterlightPanel")
	assert(panel.stage == "silence" and node("Prompt").LayoutOrder < panel.LayoutOrder)
	body.AbsoluteSize, body.AbsolutePosition = rb.Vector2.new(268,150), rb.Vector2.new(0,50)
	panel.AbsoluteSize, panel.AbsolutePosition = rb.Vector2.new(268,136), rb.Vector2.new(0,180)
	assert(not panel.check())
	panel.AbsolutePosition = rb.Vector2.new(0,60)
	assert(panel.check())
	panel.Visible = false
	assert(not panel.check())
	panel.Visible = true
	local old = node("assumeLoss")
	press("assumeTurn")
	assert(not panel.check() and node("Prompt").Text:find("silence"))
	press("tracks")
	old.Activated:fire()
	oldCast.Activated:fire()
	assert(node("Line").Text:find("11s") and node("AfterlightPanel").stage == "turn")
	press("countHome")
	assert(node("Prompt").Text:find("still riding"))
	press("readHome")
	assert(node("Line").Text:find("2s to spare"))
	press("otherNight")
	assert(node("Line").Text:find("riding out") and node("Prompt").Text:find("13s"))
	darkVision = true
	press("chooseAsh")
	assert(not find("AfterlightPanel") and node("Line").Text:find("could beat Ash"))
	press("retrySpark")
	assert(not find("AfterlightPanel"))
	darkVision = false
	press("chooseOak")
	assert(node("AfterlightPanel").stage == "oak" and node("Prompt").Text:find("lamp hooks"))
	local original, art = camera.ViewportSize, node("AfterlightPanel")
	for _, size in {{320,568},{568,320},{320,568}} do
		camera.ViewportSize = rb.Vector2.new(size[1],size[2])
		resize:fire()
		local window = node("MerlinCouncil").Size.Y.Offset + node("Leaf").Size.Y.Offset + node("Story").Size.Y.Offset
		assert(art == node("AfterlightPanel") and art.Visible and art.LayoutOrder > node("Prompt").LayoutOrder)
		assert(art.Size.Y.Offset == math.min(136,window), "The final scroll cropped the lamp hooks")
		assert(art.Size.Y.Offset >= 105)
	end
	camera.ViewportSize = original
	resize:fire()
	press("againLight")
	assert(node("afterlight") and node("retry") and not find("AfterlightPanel"))
end
press("resetBell")
press("oak")
assert(node("Line").Text:find("7 home with 2s"))
press("book")
assert(node("Line").Text == previous, "beacon erased a Saltmarsh choice")
press("LastLight")
local interrupted = node("Cast_oak")
latest.snapshot.watchReports = {{ status = "approaching" }}
refresh()
interrupted.Activated:fire()
closed()
latest.snapshot.watchReports = nil
refresh()
do
	local function firstSpark()
		refresh()
		speak()
		press("LastLight")
	end
	firstSpark()
	stand(15)
	press("Cast_ash") -- release before the quarter-second range check
	closed()
	stand(4)
	for _, hazard in {"distance","watch","owner","offline"} do
		firstSpark()
		press("earlier")
		press("earlier")
		press("ash")
		press("afterlight")
		local suspended = node("tracks")
		if hazard == "distance" then stand(15)
		elseif hazard == "watch" then latest.snapshot.watchReports = {{ status = "approaching" }}
		elseif hazard == "owner" then root.OwnerUserId = 99
		else latest.status = "reconnecting" end
		suspended.Activated:fire()
		closed()
		stand(4)
		latest.snapshot.watchReports = nil
		latest.status, root.OwnerUserId = "online", avatar.UserId
		refresh()
		suspended.Activated:fire()
		closed()
	end
	firstSpark()
	assert(node("Bell").Text:find("0s earlier") and not find("AfterlightPanel"))
	press("CloseStory")
	closed()
end
print("PASS  Afterlight, dark lamp, stale answers, missing art, two futures, immediate danger and range checks")
-- Release a held choice before the next interruption poll. A stale
-- release from this page must also leave a new conversation alone.
do
	local beforeTrials, beforeDrills = trials, drills
	for _, case in {
		{"road", "distance"}, {"SilverPennant", "owner"}, {"BridgeGuest", "watch"},
		{"SilverPennant", "distance", "slow"}, {"BridgeGuest", "offline", "trace"}, {"MagicLesson", "watch"},
	} do
		refresh()
		speak()
		if case[3] then press(case[1]) end
		local held = node(case[3] or case[1])
		if case[2] == "distance" then stand(merlin.MaxActivationDistance + 0.01)
		elseif case[2] == "watch" then latest.snapshot.watchReports = {{ status = "approaching" }}
		elseif case[2] == "owner" then root.OwnerUserId = 99
		else latest.status = "reconnecting" end
		held.Activated:fire()
		closed()
		stand(4)
		latest.snapshot.watchReports = nil
		latest.status, root.OwnerUserId = "online", avatar.UserId
		refresh()
		speak()
		local fresh = node("road")
		held.Activated:fire()
		assert(node("road") == fresh and not env.practiceOpen)
		press("CloseStory")
		closed()
	end
	assert(trials == beforeTrials and drills == beforeDrills)
end
print("PASS  six late book releases, fresh pages preserved and no practice started")
-- Missing art, a failed render and unsafe target coordinates must all
-- leave the independent footer, clock, rewind and original story usable.
do
	local controller = env.MerlinCouncil
	local findModule = env.script.Parent.FindFirstChild
	for _, fault in {"absent","partial","missing","overlap","nan","outside"} do
		beaconFault = fault
		env.script.Parent.FindFirstChild = function(self,key)
			if key == "BeaconScene" and fault == "absent" then return nil end
			return findModule(self,key)
		end
		local council = luau.load(fs.readFile("roblox/src/client/MerlinCouncil.luau"), {environment = env})()
		env.MerlinCouncil = council
		assert(council.open(gui,merlin,memory,nil,beacon))
		press("LastLight")
		assert(not find("Cast_oak") and not find("Cast_ash") and not find("Pendragon") and not find("TheMarches"),fault)
		assert(not node("Foot").Text:find("Tap a tower") and node("RaceHome"))
		press("ash")
		assert(node("Line").Text:find("2s before"))
		press("earlier")
		press("oak")
		assert(node("Line").Text:find("4s to spare"))
		press("book")
		assert(node("road"))
		press("CloseStory")
		assert(not council.isOpen() and merlin.Enabled)
		closed()
	end
	env.MerlinCouncil, env.script.Parent.FindFirstChild, beaconFault = controller, findModule, nil
end
print("PASS  Last Light landscape and portrait, complete tower targets, malformed or missing scene, footer and return")
print("PASS  two beacons, one-bell tie, rewind, alternate landings, reset, real watch and preserved story")
speak()
local opening = node("Line").Text
local initial = node("woods")
assert(node("Foot").Text:find("No troops") and selection.SelectedObject == node("road"))
assert(node("Road"):FindFirstChild("Duration").Text == "25s")
assert(node("Woods"):FindFirstChild("Duration").Text == "34s")
refresh()
assert(not merlin.Enabled and node("Line").Text == opening)
press("woods")
storyFirst()
assert(node("Line").Text:find("4s late") and not find("next"))
press("compare")
storyFirst()
assert(node("Line").Text:find("5s to spare"))
press("next")
storyFirst()
initial.Activated:fire()
assert(node("Heading").Text:find("iron chain") and not find("next"))
assert(node("Road"):FindFirstChild("Duration").Text == "18.75s")
assert(node("Woods"):FindFirstChild("Duration").Text == "12s")
press("road")
storyFirst()
assert(node("Line").Text:find("3.75s late") and not find("next"))
press("compare")
storyFirst()
assert(node("Line").Text:find("3s to spare"))
press("compare")
assert(not find("next"))
press("compare")
press("next")
storyFirst()
assert(node("Line").Text:find("thirteenth chair") and not find("Compare"))
assert(node("ChairRelief").chairWidth == node("MerlinCouncil").Size.X.Offset - 32)
assert(node("ChairVision") and node("KingsHand") and node("RhysCup"))
do
	local relief,body = node("ChairRelief"),node("Story")
	body.AbsoluteSize,body.AbsolutePosition = rb.Vector2.new(288,240),rb.Vector2.new(0,50)
	relief.AbsoluteSize,relief.AbsolutePosition = rb.Vector2.new(280,124),rb.Vector2.new(0,240)
	assert(not relief.onPage())
	relief.AbsolutePosition = rb.Vector2.new(0,180)
	assert(relief.onPage())
end
assert(node("Prompt").Text:find("19, 33") and node("MagicLesson").Text == "Ring Fort")
for _, dim in { {320, 568}, {568, 320}, {1024, 768} } do
	camera.ViewportSize = rb.Vector2.new(dim[1], dim[2])
	resize:fire()
	local relief = node("ChairRelief")
	local aspect = (node("MerlinCouncil").Size.X.Offset - 32) / relief.Size.Y.Offset
	assert(aspect >= 1.65 and aspect <= 3.4 and relief.Visible == (dim[2] > 400))
end
press("again")
assert(node("Line").Text == opening and not find("ChairRelief"))
press("road")
press("next")
press("woods")
chairFault = true
press("next")
assert(not find("ChairRelief") and node("Line").Text:find("thirteenth chair") and node("MagicLesson"))
chairFault = false
press("leave")
assert(merlin.Enabled and selection.SelectedObject == nil)
closed()
print("PASS  both nights, four outcomes, replay, single-change comparison and stale tap")

speak()
for _, dim in { {320, 568}, {568, 320}, {390, 844}, {1024, 768} } do
	camera.ViewportSize = rb.Vector2.new(dim[1], dim[2])
	resize:fire()
	local frame = node("MerlinCouncil")
	storyFirst()
	local leafWidth = frame.Size.X.Offset + node("Leaf").Size.X.Offset
	local group, close = node("PlayAsMerlin"), node("CloseStory")
	local width = leafWidth * group.Size.X.Scale + group.Size.X.Offset
	assert(group.Position.X.Offset >= node("Speaker").Size.X.Offset + 6)
	assert(group.Position.X.Offset + width <= leafWidth + close.Position.X.Offset - 6)
	assert(group.Size.Y.Offset < node("Story").Position.Y.Offset)
	for _, id in { "MagicLesson", "LastLight" } do
		local link = node(id)
		assert(link.Parent == group and link.Size.X.Scale * width + link.Size.X.Offset >= 44)
	end
	assert(frame.Size.X.Offset <= dim[1] - 20 and frame.Position.X.Offset >= 10)
	assert(frame.Size.Y.Offset + frame.Position.Y.Offset <= dim[2] - 20 and frame.Position.Y.Offset >= 46)
	assert(node("Story").Size.Y.Offset + node("Leaf").Size.Y.Offset + frame.Size.Y.Offset > 100)
	assert(node("road").Text:find("25s") and node("woods").Text:find("34s"))
	assert(node("Prompt").LayoutOrder < node("Line").LayoutOrder)
end
print("PASS  story and verdict before optional art and side tales, fixed Ring Fort and Last Light on four displays")
-- Studio can replace the camera as well as rotate it in place. The
-- reader keeps the current page, its two choices and a reachable exit.
do
	local originalSize = camera.ViewportSize
	local frame, leaf, close, road = node("MerlinCouncil"), node("Leaf"), node("CloseStory"), node("road")
	local viewport = signal()
	local nextCamera = { ViewportSize = rb.Vector2.new(320,568), GetPropertyChangedSignal = function(_, key)
		assert(key == "ViewportSize")
		return viewport
	end }
	local function onScreen(view)
		assert(frame == node("MerlinCouncil") and close == node("CloseStory") and road == node("road"))
		local side = frame.Position.X.Offset + leaf.Position.X.Offset + frame.Size.X.Offset + leaf.Size.X.Offset
		local bottom = frame.Position.Y.Offset + leaf.Position.Y.Offset + frame.Size.Y.Offset + leaf.Size.Y.Offset
		local x = side + close.Position.X.Offset
		local y = bottom + road.Position.Y.Offset
		assert(x >= 0 and x + close.Size.X.Offset <= view.X, "Close is outside the active viewport")
		assert(y >= 36 and y + road.Size.Y.Offset <= view.Y - 12, "Choices are outside the active viewport")
	end
	world.CurrentCamera = nextCamera
	replaced:fire()
	onScreen(nextCamera.ViewportSize)
	assert(next(resize.listeners) == nil)
	camera.ViewportSize = rb.Vector2.new(568,320)
	resize:fire()
	onScreen(nextCamera.ViewportSize)
	nextCamera.ViewportSize = camera.ViewportSize
	viewport:fire()
	onScreen(nextCamera.ViewportSize)
	nextCamera.ViewportSize = rb.Vector2.new(320,568)
	viewport:fire()
	world.CurrentCamera = nil
	replaced:fire()
	assert(next(viewport.listeners) == nil)
	world.CurrentCamera = camera
	replaced:fire()
	onScreen(camera.ViewportSize)
	press("CloseStory")
	closed()
	assert(merlin.Enabled)
	camera.ViewportSize = originalSize
end
print("PASS  new camera, old viewport ignored, both phone directions, transient gap, one-tap close")
speak()
local stale = node("CloseStory")
battleCall.Visible = true
warning:fire()
speak()
closed()
assert(not merlin.Enabled and not drill.Enabled and not oar.Enabled)
battleCall.Visible = false
warning:fire()
assert(merlin.Enabled and drill.Enabled and oar.Enabled)
speak()
stale.Activated:fire()
assert(find("MerlinCouncil"))
latest.status = "reconnecting"
refresh()
assert(not merlin.Enabled)
closed()
latest.status = "online"
refresh()
speak()
press("CloseStory")
closed()
speak()
input.InputBegan:fire({ KeyCode = rb.Enum.KeyCode.ButtonB }, false)
closed()
speak()
avatar.CharacterRemoving:fire()
closed()

-- At the public bridge Rhys speaks first, even when the exercise is
-- unavailable. A visitor needs no private wizard or training access.
do
	local beforeTrials, beforeDrills = trials, drills
	local function readOar()
		promptEvent:fire(oar, avatar)
		assert(node("Line").Text:find("fine coat") and node("Prompt").Text:find("Rhys"))
		assert(node("leave").Text == "Set the oar back" and not find("road") and not find("Compare"))
		assert(not find("MagicLesson") and not find("LastLight") and not find("RoadTales"))
	end
	root.OwnerUserId = 99
	local bad = table.clone(memory)
	bad.chainMs = 0
	latest.snapshot.merlinMemory = bad
	readOar()
	assert(not find("secondSight"))
	press("leave")
	closed()
	latest.snapshot.merlinMemory = memory
	readOar()
	stand(oar.MaxActivationDistance + 0.01)
	press("secondSight")
	closed()
	stand(4)
	refresh()
	readOar()
	local missed = node("secondSight")
	press("leave")
	missed.Activated:fire()
	closed()
	readOar()
	assert(node("secondSight").Text == "Cast Second Sight" and node("MerlinCouncil").Size.Y.Offset == 298)
	press("secondSight")
	assert(node("Speaker").Text == "SECOND SIGHT" and node("Foot").Text:find("Merlin"))
	assert(node("CloseStory").Text == "Set the oar back" and node("MerlinCouncil").Size.Y.Offset == 524)
	assert(not find("MagicLesson") and not find("RoadTales") and not find("LastLight"))
	assert(node("road").Text:find("25s") and node("woods").Text:find("34s"))
	local staleRoad = node("road")
	press("woods")
	assert(node("CrossingVision") and node("Ferry") and node("Guard").CFrame.X < 0)
	visionFault = true
	assert(node("Line").Text:find("4s late") and node("compare").Text:find("Road") and not find("next"))
	press("compare")
	assert(node("Line").Text:find("5s to spare") and not find("Crossing"))
	visionFault = false
	press("next")
	staleRoad.Activated:fire()
	assert(node("Heading").Text:find("iron chain") and node("road").Text:find("18.75s") and node("woods").Text:find("12s"))
	press("road")
	assert(node("Chain") and not find("Ferry") and node("Guard").CFrame.X < 0)
	assert(node("Line").Text:find("3.75s late") and node("compare").Text:find("Woods"))
	press("compare")
	assert(node("Line").Text:find("3s to spare") and node("Guard").CFrame.X > 1)
	press("next")
	storyFirst()
	assert(node("Heading").Text == "The thirteenth chair" and not node("Prompt").Text:find("19, 33"))
	assert(node("ChairRelief").chairWidth and not find("MagicLesson") and not find("RoadTales"))
	assert(node("leave").Text == "Set the oar back" and node("again").Text == "Cast again")
	press("again")
	assert(node("Heading").Text:find("last ferry") and not find("secondSight"))
	press("road")
	for _, dim in { {320,568}, {568,320} } do
		camera.ViewportSize = rb.Vector2.new(dim[1],dim[2])
		resize:fire()
		assert(node("Crossing").Visible == (dim[2] > 400), "storyboard hid the small landscape controls")
		assert(node("MerlinCouncil").Size.Y.Offset <= dim[2] - 68 and node("Story").AutomaticCanvasSize == rb.Enum.AutomaticSize.Y)
		assert(node("CloseStory").Size.Y.Offset >= 44 and node("next").Size.Y.Offset >= 44)
	end
	press("CloseStory")
	assert(oar.Enabled)
	closed()
	for _, cause in { "watch", "distance", "reconnect", "respawn" } do
		readOar()
		press("secondSight")
		press("road")
		local late = node("next")
		if cause == "watch" then latest.snapshot.watchReports = { { status = "approaching" } }; refresh()
		elseif cause == "distance" then stand(16); quarterTick()
		elseif cause == "reconnect" then latest.status = "reconnecting"; refresh()
		else avatar.CharacterRemoving:fire() end
		late.Activated:fire()
		closed()
		latest.status, latest.snapshot.watchReports = "online", nil
		stand(4)
		refresh()
	end
	assert(trials == beforeTrials and drills == beforeDrills and not env.inTableView and not env.practiceOpen)
	root.OwnerUserId = avatar.UserId
	print("PASS  public Second Sight, Rhys first, malformed clock, rewind, replay, leave, close and live interruptions")
end
promptEvent:fire(oar, avatar)
assert(find("MerlinCouncil"))
press("secondSight")
chair.Parent = nil
oar.AncestryChanged:fire()
closed()
chair.Parent = world
promptEvent:fire(oar, avatar)
assert(find("MerlinCouncil"))
oar:Destroy()
closed()
print("PASS  portrait/landscape bounds, reconnect, warning, stale close, gamepad, respawn and stream-out")
