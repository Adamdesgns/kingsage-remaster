--!strict
-- Execute the real init.client practice entry, transport and panel lifecycle
-- in one lexical scope. UI/service stubs prove wiring, not Studio rendering.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local client = fs.readFile("roblox/src/client/init.client.luau")
local Buildings = luau.load(fs.readFile("roblox/src/shared/Buildings.luau"))()
local Config = luau.load(fs.readFile("roblox/src/shared/PracticeSiegeConfig.luau"))()
local checks = 0

local function check(name: string, condition: boolean)
	assert(condition, name)
	checks += 1
	print("PASS  " .. name)
end

local function between(source: string, first: string, after: string): string
	local start = assert(string.find(source, first, 1, true), first .. " missing")
	local finish = assert(string.find(source, after, start + #first, true), after .. " missing")
	return string.sub(source, start, finish - 1)
end

local function signal(): any
	local listeners = {}
	return {
		Connect = function(_self, callback)
			listeners[callback] = true
			return { Disconnect = function() listeners[callback] = nil end }
		end,
		Fire = function(_self, ...)
			for callback in table.clone(listeners) do callback(...) end
		end,
	}
end

local function pixels(value: any, parent: any)
	if not value then return roblox.Vector2.zero end
	return roblox.Vector2.new(value.X.Scale * parent.X + value.X.Offset, value.Y.Scale * parent.Y + value.Y.Offset)
end

local function instance(class: string): any
	local props = { ClassName = class, ZIndex = 1, children = {}, attributes = {}, Activated = signal(), Triggered = signal(), PromptButtonHoldBegan = signal(),
		CanvasPosition = { X = 0, Y = 0 }, ScrollingEnabled = true, InputBegan = signal() }
	local object = {}
	local changed = {}
	function object:GetPropertyChangedSignal(name)
		changed[name] = changed[name] or signal()
		return changed[name]
	end
	function object:IsA(name) return name == class or name == "GuiObject" end
	function object:SetAttribute(key, value) props.attributes[key] = value end
	function object:GetAttribute(key) return props.attributes[key] end
	function object:FindFirstChild(name)
		for _, child in props.children do if child.Name == name then return child end end
		return nil
	end
	function object:GetChildren() return table.clone(props.children) end
	function object:GetDescendants()
		local result = {}
		for _, child in props.children do
			table.insert(result, child)
			for _, nested in child:GetDescendants() do table.insert(result, nested) end
		end
		return result
	end
	function object:Destroy()
		props.Destroyed = true
		for _, child in table.clone(props.children) do child:Destroy() end
		self.Parent = nil
	end
	return setmetatable(object, {
		__index = function(_, key)
			if key == "AbsoluteSize" then
				return pixels(props.Size, if props.Parent then props.Parent.AbsoluteSize else roblox.Vector2.zero)
			end
			return props[key]
		end,
		__newindex = function(self, key, value)
			if key == "Parent" then
				if props.Parent then
					local old = table.find(props.Parent.children, self)
					if old then table.remove(props.Parent.children, old) end
				end
				if value then table.insert(value.children, self) end
			end
			props[key] = value
		end,
	})
end

local function findText(root: any, text: string): any?
	for _, child in root.children do
		if child.Text == text then return child end
		local nested = findText(child, text)
		if nested then return nested end
	end
	return nil
end

local enum = setmetatable({}, { __index = function(self, key)
	local values = setmetatable({}, { __index = function(_, item) return item end })
	rawset(self, key, values)
	return values
end })
local function dim(scale, offset) return { Scale = scale or 0, Offset = offset or 0 } end
local function dim2(xs, xo, ys, yo) return { X = dim(xs, xo), Y = dim(ys, yo) } end

-- Source fragments are the complete existing functions, linked together so
-- practiceOpen/tablePanel and every actual callback share the production state.
local executable = between(client, 'local PracticeSiege = require(script:WaitForChild("PracticeSiege"))', "local Celebration")
	.. between(client, 'local queueCommand = remotes:WaitForChild("QueueCommand")', "local toastRemote")
	.. between(client, "local inTableView = false", "type ShellPartState")
	.. between(client, "local invitation =", "local function installPrivateDetail")
	.. between(client, "local inBattleView = false", "local herald = Herald.new(")
	.. between(client, "local camera = workspace.CurrentCamera", "local function refreshLocationVisibility")
	.. between(client, "local function villageById(", "local function battleById(")
	.. between(client, "local function makeLabel", "-- The world stays visually quiet")
	.. between(client, "local function addCorner", "local function compactAmount")
	.. between(client, "local orders = {", "-- Defined down in the battle-view")
	.. between(client, "local function exitTableView()", "local function invokeQueue")
	.. between(client, "local function sectionHeader", "-- Every troop the report actually saw")
	.. between(client, "local function reportFor(", "local function battleVerdict(")
	.. between(client, "local function watchText(", "local function recall(")
	.. between(client, "local function scoutPowerText", "function buildTablePanel()")
	.. between(client, "function buildTablePanel()", "local function openTableView")
	.. between(client, "local function openTableView", "requestOpenLocalTable = openTableView")
	.. between(client, 'local function refreshViewport()', 'banner:GetPropertyChangedSignal("Visible"):Connect(')
	.. between(client, "invitation.ready = function()", 'battleCall:GetPropertyChangedSignal("Visible"):Connect(function()')
	.. between(client, 'workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(', '-- Check live orders on receipt')
	.. [[
buildBattlePanel = guardProduction
return {
	interrupt = interruptStory,
	controller = practiceSiege,
	bindHanging = function(handler) invitation.stitch = handler end,
	configure = function(view, tab)
		inTableView = view
		activeTab = tab
		tableInfo = { villageId = "home" }
	end,
	state = function()
		return { panel = tablePanel, practice = practiceOpen, inTable = inTableView, inBattle = inBattleView, tab = activeTab }
	end,
	build = buildTablePanel,
	open = openTableView,
	lesson = function(defend, flight)
		activeTab = "war"
		openTableTraining("home", defend, flight)
	end,
	leave = exitTableView,
	refreshPrompts = refreshLocalPromptAvailability,
	hookPrompt = hookLocalPrompt,
	heartbeat = function()
]]
	.. between(client, "\t-- The war table must refresh even when no job or march exists.", "\tapplyHudLayout()")
	.. [[
	end,
}
]]

-- The layout cases use the production planner in the same tree as the
-- production table. The other scenarios retain the controller spy.
local function mobilePlanner(input, deferred, playback)
	local shared = { WaitForChild = function(_, name) return name end }
	local storage = { WaitForChild = function() return shared end }
	local modules = {
		PracticeSiegeConfig = Config, PracticeReview = require("../src/client/PracticeReview"),
		DefenseDrill = require("../src/client/DefenseDrill"), KestrelRun = require("../src/client/KestrelRun"),
		MerlinTrial = luau.load(fs.readFile("roblox/src/client/MerlinTrial.luau"), { environment = {
			game = { GetService = function() return storage end },
			require = function(name) assert(name == "PracticeSiegeConfig"); return Config end,
		} })(),
		MerlinEffigy = { mount = function() end },
	}
	local gallery = {}
	for _, name in { "RingFortVision", "ArthurVision", "WallWitness", "LastBanner", "LastBannerScene" } do
		local token = instance("ModuleScript")
		gallery[name] = token
		modules[token] = luau.load(fs.readFile("roblox/src/client/" .. name .. ".luau"), { environment = {
			Instance = { new = instance }, Enum = enum, UDim = roblox.UDim, UDim2 = roblox.UDim2, Color3 = roblox.Color3,
			Vector3 = roblox.Vector3, CFrame = roblox.CFrame,
			game = { GetService = function() return { ReducedMotionEnabled = true } end },
		} })()
	end
	shared.FindFirstChild = function(_, name)
		if name == "LastBannerScene" and input.noScene then return nil end
		return gallery[name]
	end
	return luau.load(fs.readFile("roblox/src/client/PracticeSiege.luau"), { environment = {
		game = { GetService = function(_, name)
			if name == "UserInputService" then return input end
			assert(name == "ReplicatedStorage")
			return storage
		end },
		script = { Parent = shared }, require = function(name) return assert(modules[name], name) end,
		Instance = { new = instance }, Enum = enum, UDim = roblox.UDim, UDim2 = roblox.UDim2,
		Vector2 = roblox.Vector2, Color3 = roblox.Color3,
		task = { defer = function(callback) table.insert(deferred, callback) end,
			spawn = function(callback) table.insert(playback, callback) end, wait = function() end,
			delay = function(seconds, _) assert(seconds == 30) end },
	} })()
end

local function context(width: number, screen: any?): any
	local gui = instance("ScreenGui")
	local resized = signal()
	local camera = { ViewportSize = { X = width, Y = if screen then screen.height else 844 }, CameraType = "Scriptable" }
	function camera:GetPropertyChangedSignal(name) assert(name == "ViewportSize"); return resized end
	local cameraChange = signal()
	local world = { CurrentCamera = camera, GetPropertyChangedSignal = function(_, key)
		assert(key == "CurrentCamera")
		return cameraChange
	end }
	local input = { InputChanged = signal(), InputEnded = signal(), WindowFocusReleased = signal() }
	local village = { id = "home", name = "Emberfall", kingdomId = "mine", army = { scout = 5 }, buildings = { barracks = 1 } }
	local latest = { status = "online", snapshot = { world = { villages = { village } } } }
	local detail = instance("Model")
	detail:SetAttribute("VillageId", "home")
	local details = { home = detail }
	local character = instance("Model")
	local root = instance("BasePart")
	root.Name, root.Parent = "HumanoidRootPart", character
	local merlin = instance("Model")
	merlin.Name = "Merlin"
	merlin.Parent = detail
	local prompt = instance("ProximityPrompt")
	prompt.Name = "TablePrompt"
	prompt.Enabled = true
	prompt.Parent = detail
	local ownsVillage = true
	local spawned, deferred, playback, sent = {}, {}, {}, {}
	local nextResponse: any = nil
	local networkFailure = false
	local beforeReply = nil
	local planner = { builds = 0, hides = 0, drawing = false, submit = nil, changed = nil, back = nil }
	function planner:beginTrial(model)
		assert(model == detail:FindFirstChild("Merlin"))
		self.trial = { source = model }
		return true
	end
	function planner:beginDefense()
		self.trial = { drill = {wave = 1} }
		return true
	end
	function planner:isDrawing() return self.drawing end
	function planner:build(scroll, onBack)
		self.builds += 1
		self.back = onBack
		self.scroll = scroll
		local marker = instance("TextLabel")
		marker.Text = "Mounted practice planner"
		marker.Parent = scroll
	end
	function planner:hide() self.trial = nil; self.hides += 1; self.drawing = false end
	local plannerModule = {}
	function plannerModule.new(submit, changed)
		assert(planner.submit == nil, "the controller must be created once")
		planner.submit, planner.changed = submit, changed
		return planner
	end
	if screen then plannerModule = mobilePlanner(input, deferred, playback) end
	local function forbidden() error("practice called a production battle/queue action") end
	local moduleToken = {}
	local remote = { InvokeServer = function(_self, request)
		table.insert(sent, request)
		if beforeReply then beforeReply() end
		if networkFailure then error("simulated network loss") end
		return nextResponse
	end }
	local api = luau.load(executable, { environment = {
		script = { WaitForChild = function(_self, name) assert(name == "PracticeSiege"); return moduleToken end },
		require = function(token) assert(token == moduleToken); return plannerModule end,
		remotes = { WaitForChild = function(_self, name) assert(name == "QueueCommand"); return remote end },
		workspace = world, gui = gui, player = { Character = character },
		battleCall = { Visible = false }, villageLabel = tostring,
		MarchBriefing = require("../src/shared/MarchBriefing"), TimeUtil = { isoToEpoch = tonumber },
		nowServerSeconds = function() return 100 end,
		MerlinCouncil = { currentPrompt = function() return nil end, close = function() end, holds = function() return false end },
		Instance = { new = instance }, Enum = enum, UDim = { new = dim },
		UDim2 = { new = dim2, fromOffset = function(x, y) return dim2(0, x, 0, y) end },
		Color3 = { new = function(...) return { ... } end, fromRGB = function(...) return { ... } end },
		CFrame = roblox.CFrame, Vector3 = roblox.Vector3,
		GuiService = { GetGuiInset = function()
			if screen then return { X = screen.left, Y = screen.top }, { X = screen.right, Y = screen.bottom } end
			return {X=0,Y=0}, {X=0,Y=0}
		end },
		resourceBar = { Visible = false }, HUD_GOLD = {}, panelRows = {},
		refreshHudModeVisibility = function() end,
		ownerDetailRoot = function(p)
			local cursor = p
			while cursor do
				if cursor == detail then return detail end
				cursor = cursor.Parent
			end
			return nil
		end,
		myVillage = function(id) assert(id == "home"); return if ownsVillage then village else nil end,
		myKingdomId = function() return "mine" end,
		Buildings = Buildings, attackPlan = Buildings.defaultAttackPlan(), rideWithNobles = false,
		latest = latest, localDetails = details,
		musterCount = function() return 0, 0 end,
		buildMapTab = function(scroll) local label = instance("TextLabel"); label.Text = "Map content"; label.Parent = scroll end,
		buildVillageTab = function(scroll) local label = instance("TextLabel"); label.Text = "Village content"; label.Parent = scroll end,
		invokeQueue = forbidden, guardProduction = forbidden, BattleScene = setmetatable({}, { __index = function() return forbidden end }),
		enterBattle = forbidden, sendOrder = forbidden,
		task = {
			spawn = function(callback) table.insert(spawned, callback) end,
			defer = function(callback) table.insert(deferred, callback) end,
			delay = forbidden,
		},
	} })()
	local function drain(queue)
		while #queue > 0 do table.remove(queue, 1)() end
	end
	return {
		api = api, planner = planner, sent = sent, camera = camera, snapshot = latest.snapshot, input = input,
		cameraSwap = function(nextCamera)
			camera, resized = nextCamera, signal()
			function camera:GetPropertyChangedSignal(name) assert(name == "ViewportSize"); return resized end
			world.CurrentCamera = camera
			cameraChange:Fire()
		end,
		resize = function(nextScreen)
			screen = nextScreen
			camera.ViewportSize = { X = screen.width, Y = screen.height }
			resized:Fire()
		end,
		deliver = function() drain(spawned); drain(deferred) end,
		flush = function() drain(spawned); drain(deferred); drain(playback); drain(deferred) end,
		respond = function(response, fails) nextResponse = response; networkFailure = fails == true end,
		onReply = function(callback) beforeReply = callback end,
		loseVillage = function() ownsVillage = false end,
		replaceDetail = function() details.home = instance("Model") end,
		prompt = prompt,
		meetMerlin = function()
			local anchor, origin = instance("BasePart"), instance("ProximityPrompt")
			anchor.Parent, anchor.Position = merlin, roblox.Vector3.zero
			function anchor:IsDescendantOf(_) return self.Parent == merlin end
			origin.Name, origin.Parent, origin.MaxActivationDistance = "MeetMerlin", anchor, 11.5
			root.Position = roblox.Vector3.new(0, 0, 11.4)
			api.controller.originPrompt = origin
			return function() root.Position = roblox.Vector3.new(0, 0, 11.6) end
		end,
		setStatus = function(status) latest.status = status end,
		setOutdated = function(value) latest.outdated = value end,
		buildPrompt = function(name, villageId)
			local building = instance("Model")
			building:SetAttribute("VillageId", villageId or "home")
			building:SetAttribute("Building", "barracks")
			building:SetAttribute("Level", 1)
			building.Parent = detail
			local part = instance("Part")
			part.Parent = building
			local action = instance("ProximityPrompt")
			action.Name, action.Parent = name, part
			api.hookPrompt(action)
			return action
		end,
		newPrompt = function()
			local added = instance("ProximityPrompt")
			added.Parent = detail
			api.hookPrompt(added)
			return added
		end,
	}
end

local flightMode = require("@lune/process").args[1]
-- A council lesson begins in the street. The table itself is still a
-- deliberate overhead view, including after a camera replacement.
if not flightMode then
	local portrait = { width=320, height=640, left=0, right=0, top=36, bottom=20 }
	local wide = { width=844, height=390, left=44, right=44, top=36, bottom=12 }
	local tableEye = roblox.Vector3.new(805, 150, 674)
	local function street(cam, x)
		cam.CameraType = "Custom"
		cam.CameraSubject = {}
		cam.FieldOfView = 68
		cam.CFrame = roblox.CFrame.new(x, 6, 619)
		local point, rider = cam.CFrame, cam.CameraSubject
		return function()
			assert(cam.CameraType == "Custom" and cam.CFrame == point
				and cam.CameraSubject == rider and cam.FieldOfView == 68, "lesson stole the walking camera")
		end
	end
	for _, path in { "Merlin", "Elin", "Toma", "Leave", "Watch" } do
		local ctx = context(portrait.width, portrait)
		local assertWalk = street(ctx.camera, 808)
		ctx.api.open({ villageId="home", centerX=805, centerZ=604, boundsHalf=75, onFootLesson=true })
		ctx.api.lesson(path == "Elin", path == "Toma")
		local walkAway = ctx.meetMerlin()
		ctx.flush()
		assertWalk()
		assert(ctx.api.state().practice and findText(ctx.api.state().panel,"Leave lesson"), path)
		ctx.resize(wide)
		ctx.flush()
		assertWalk()
		local replacement = { ViewportSize = { X=wide.width, Y=wide.height } }
		local assertReplacement = street(replacement, 807)
		ctx.cameraSwap(replacement)
		ctx.flush()
		assertWalk()
		assertReplacement()
		local panel = assert(ctx.api.state().panel)
		if path == "Merlin" or path == "Toma" then
			assert(findText(panel, if path == "Toma" then "Map" else "War")).Activated:Fire()
			ctx.flush()
			assert(replacement.CameraType == "Scriptable" and replacement.CFrame.Position == tableEye)
			assert(findText(ctx.api.state().panel, "Step away from the table")).Activated:Fire()
			assert(replacement.CameraType == "Custom")
		else
			if path == "Leave" then
				assert(findText(panel, "Leave lesson")).Activated:Fire()
			else
				if path == "Watch" then ctx.snapshot.watchReports = {{ status="approaching" }} else walkAway() end
				ctx.api.interrupt()
			end
			assertReplacement()
		end
		ctx.flush()
		assert(not ctx.api.state().inTable and #ctx.sent == 0)
	end
	local ctx = context(390)
	ctx.api.open({ villageId="home", centerX=805, centerZ=604, boundsHalf=75 })
	assert(ctx.camera.CameraType == "Scriptable" and ctx.camera.CFrame.Position == tableEye)
	local nextCamera = {ViewportSize=ctx.camera.ViewportSize}
	ctx.cameraSwap(nextCamera)
	assert(nextCamera.CameraType == "Scriptable" and nextCamera.CFrame.Position == tableEye)
	ctx.api.leave()
	assert(nextCamera.CameraType == "Custom")
	print("PASS  three street lessons keep the walking view through rotation and camera changes. Only table choices go overhead.")
end
if flightMode == "--toma-orders" or flightMode == "--toma" then
	local json = require("@lune/serde")
	local replies = if flightMode == "--toma" then json.decode("json", require("@lune/stdio").readToEnd()) else nil
	local screens = {
		{width=320,height=568,left=0,right=0,top=36,bottom=12},
		{width=568,height=320,left=0,right=0,top=36,bottom=12},
	}
	for i, screen in screens do
		local ctx = context(screen.width,screen)
		ctx.api.configure(true,"war")
		ctx.api.build()
		ctx.flush()
		local function find(name)
			local panel = assert(ctx.api.state().panel)
			for _, child in panel:GetDescendants() do
				if child.Name == name then return child end
			end
			return findText(panel, name)
		end
		local function press(name)
			assert(find(name),name).Activated:Fire()
			ctx.flush()
		end
		local c = ctx.api.controller
		local kept = c.routes
		local stitches, last = 0, nil
		ctx.api.bindHanging(function(home,route)
			assert(home:GetAttribute("VillageId")=="home")
			if route then stitches+=1; last=route end
			return true
		end)
		c.tapMode, c.selectedSquad = true, "archers"
		press("Fly with Toma")
		assert(c.trial and c.trial.flight and find("Kestrel") and not find("ObjectiveButton"))
		local function point(x,y,swipe)
			local board = find("RouteCanvas")
			board.AbsolutePosition = roblox.Vector2.new(8,80)
			local event = { UserInputType = enum.UserInputType.Touch,
				Position = board.AbsolutePosition + roblox.Vector2.new(x/100*board.AbsoluteSize.X,(1-y/100)*board.AbsoluteSize.Y) }
			board.InputBegan:Fire(event)
			if swipe then event.Position += roblox.Vector2.new(0,28) end
			ctx.input.InputEnded:Fire(event)
			ctx.flush()
		end
		local function play(n)
			if replies then ctx.respond({ok=true,practiceSiege=replies[n]}) end
			press("FlyLine")
			assert(#ctx.sent==n)
			assert(ctx.sent[n].kind=="practiceSiege")
		end
		local stale = find("Flight_reeds")
		point(90,14,true)
		play(1)
		if replies then assert(find("FlightReport").Text:find("WEST") and c.trial.flight.reading.lost == 2) end
		press("Flight_track")
		play(2)
		if replies then assert(c.trial.flight.reading.lost == 1) end
		ctx.resize(screens[3-i])
		ctx.api.heartbeat()
		ctx.flush()
		stale.Activated:Fire()
		assert(#ctx.sent == 2 and c.routes.vanguard[2].x == 50)
		press("Flight_reeds")
		play(3)
		if replies then
			assert(find("FlightReport").Text:find("18") and c.trial.flight.reading.clear and find("OldLine"))
			assert(not find("FlyLine") and find("FlightBadge"))
		end
		local retired = find("StitchRoute")
		point(94,20)
		if replies then
			assert(retired)
			retired.Activated:Fire()
			assert(stitches==0 and not find("StitchRoute"))
		end
		play(4)
		if not replies then print(json.encode("json",ctx.sent)); return end
		assert(not c.trial.flight.reading.clear and not find("FlightBadge"),"no losses is not proof of no exposure")
		assert(find("FlightReport").Text:find("No hit"))
		press("Flight_bank")
		ctx.respond({ok=true,practiceSiege=replies[3]})
		press("FlyLine")
		assert(not c.result and not find("FlightBadge") and find("FlyLine"), "stale report accepted")
		press("Flight_reeds")
		ctx.respond({ok=true,practiceSiege=replies[3]})
		press("FlyLine")
		local hang=assert(find("StitchRoute"))
		if i==1 then
			press("StitchRoute")
			hang.Activated:Fire()
			assert(stitches==1 and last==replies[3].validated.routes.vanguard and not ctx.api.state().inTable)
			ctx.api.configure(true,"war")
			ctx.api.build()
			ctx.flush()
		else
			ctx.replaceDetail()
			hang.Activated:Fire()
			assert(stitches==0)
			press("BackToWar")
		end
		assert(c.routes == kept and c.tapMode and c.selectedSquad == "archers" and not c.trial)
		press("Fly with Toma")
		if i == 1 then ctx.snapshot.watchReports = {{status="approaching"}} else ctx.loseVillage() end
		press("FlyLine")
		assert(#ctx.sent==6 and not ctx.api.state().inTable and c.routes==kept)
	end
	print("PASS  Toma, two orientations, changed exposure, old taps, stale receipt, interruption")
	return
end

-- Feed the two unmodified game-core reports through the real table callbacks.
-- Keep the body scrolled across the timeline, a resize and a heartbeat.
if flightMode == "--bolt" or flightMode == "--wall" or flightMode == "--banner" then
	local evidence = require("@lune/serde").decode("json", require("@lune/stdio").readToEnd())
	local screens = {
		{width=320, height=568, left=0, right=0, top=36, bottom=12},
		{width=568, height=320, left=0, right=0, top=36, bottom=12},
	}
	for i, screen in screens do
		local ctx = context(screen.width, screen)
		ctx.api.configure(true, "war")
		ctx.api.build()
		ctx.flush()
		local function find(name)
			local panel = assert(ctx.api.state().panel)
			for _, child in panel:GetDescendants() do
				if child.Name == name then return child end
			end
			return findText(panel, name)
		end
		local function press(name)
			assert(find(name), name).Activated:Fire()
			ctx.flush()
		end
		if flightMode == "--banner" then
			local planner = ctx.api.controller
			press("Practice siege")
			press("Archers")
			press("ToggleWaypoints")
			press("UndoRoute")
			local draft = Config.fingerprint(planner:_request())
			press("BackToWar")
			press("Play as Merlin")
			local leave = ctx.meetMerlin()
			ctx.respond({ok=true, practiceSiege=evidence.first})
			press("SubmitPracticeSiege")
			press("Land_gate")
			ctx.respond({ok=true, practiceSiege=evidence.gate})
			press("SubmitPracticeSiege")
			press("ArthurBolt")
			assert(not find("TakeBanner"))
			press("Bolt_riders")
			press("Bolt_gate")
			local home, account = planner.result, planner.status
			local oldGift = find("RepeatBolt")
			press("TakeBanner")
			oldGift.Activated:Fire()
			assert(find("CastBanner") and not find("SubmitPracticeSiege") and not find("BackToWar"))
			assert(not find("CastBanner").Active and not find("BannerStage") and not find("WallWitness"))
			press("CastBanner")
			assert(#ctx.sent == 2)
			local function touchPoint(r,c,dx,dy)
				local mark, square = find("BannerMark" .. r .. c), planner.canvas
				square.AbsolutePosition = roblox.Vector2.new(35,48)
				local pos = square.AbsolutePosition + pixels(mark.Position,square.AbsoluteSize)
				return {UserInputType=enum.UserInputType.Touch, Position=pos+roblox.Vector2.new(dx or 0,dy or 0)}
			end
			local finger = touchPoint(1,2)
			planner.canvas.InputBegan:Fire(finger)
			assert(planner:isDrawing() and planner.scroll.ScrollingEnabled)
			find("Bend21").Activated:Fire()
			finger.Position += roblox.Vector2.new(0,26)
			ctx.input.InputChanged:Fire(finger)
			ctx.input.InputEnded:Fire(finger)
			ctx.flush()
			assert(not next(planner.trial.banner.choices) and #ctx.sent == 2)
			local function tap(r,c)
				local item = touchPoint(r,c,if i==1 then 21 else -21,21)
				planner.canvas.InputBegan:Fire(item)
				ctx.input.InputEnded:Fire(item)
				ctx.flush()
			end
			local function choose(row,column)
				if i == 1 then tap(row,column) else press("Bend" .. row .. column) end
			end
			local function checkMap()
				local board = planner.canvas
				local points = {}
				local function bounds(node, square)
					return pixels(node.Position, square) - pixels(node.Size,square)/2
				end
				for row = 1,2 do
					for col = 1,3 do
						local marker = assert(find("BannerMark" .. row .. col))
						assert(marker.Parent == board and marker.ZIndex > find("gate").ZIndex,
							"target can disappear behind the gate in sibling mode")
						local center = pixels(marker.Position,board.AbsoluteSize)
						for _,pt in points do assert(math.max(math.abs(pt.X-center.X),math.abs(pt.Y-center.Y))>=44) end
						table.insert(points,center)
						local label = marker:FindFirstChild("Bend")
						local corner = bounds(marker,board.AbsoluteSize) + pixels(label.Position,marker.AbsoluteSize)
						for _, delta in {roblox.Vector2.zero,label.AbsoluteSize} do
							local p = corner + delta - center
							assert(math.max(math.abs(p.X),math.abs(p.Y))<=22,"printed number extends beyond hit area")
						end
						assert((marker.AbsoluteSize.X>=40) and (marker.AbsoluteSize.Y>=36))
					end
				end
				assert(find("Stake") and not find("BarricadeState").Visible)
			end
			checkMap()
			ctx.resize({width=568,height=320,left=44,right=44,top=36,bottom=12})
			ctx.flush()
			assert(planner.canvas.AbsoluteSize.X==224)
			checkMap()
			ctx.resize(screen)
			ctx.flush()
			local baseline = Config.fingerprint(evidence.gate.validated)
			local previous = evidence.gate.attackerSurvivors.archers
			for w = 1,3 do
				for y = 1,3 do
					local n = (w-1)*3+y
					local record = evidence.nine[n]
					choose(1,w)
					if n == 1 then assert(not find("CastBanner").Active) end
					choose(2,y)
					assert(find("CastBanner").Active and not find("BannerScore"))
					local stamp = Config.fingerprint(record.validated)
					assert(Config.fingerprint(planner:_request()) == stamp)
					if n == 1 then
						local held = find("CastBanner")
						ctx.resize(screens[3-i])
						ctx.flush()
						held.Activated:Fire()
						assert(#ctx.sent == 2)
						ctx.respond({ok=true,practiceSiege=evidence.nine[2]})
						press("CastBanner")
						assert(not planner.result and find("BannerNotice") and not find("WallWitness"))
					end
					-- Correct envelope, events from another route. Do not let
					-- the wrong wall or barricade enter the comparison.
					local other = ({ [2]=5, [4]=5, [5]=4, [8]=2 })[n]
					if other then
						local mixed = table.clone(evidence.nine[other])
						mixed.validated = record.validated
						ctx.respond({ok=true,practiceSiege=mixed})
						press("CastBanner")
						assert(find("BannerNotice") and not planner.result and not find("BannerScore"),
							"accepted events from a different line")
						assert(Config.fingerprint(planner:_request()) == stamp)
					end
					if n == 5 then
						local partial = table.clone(record)
						partial.phaseEvents = {}
						for _,e in record.phaseEvents do
							if e.squad ~= "archers" or e.phase ~= "courtyard" then table.insert(partial.phaseEvents, e) end
						end
						ctx.respond({ok=true,practiceSiege=partial})
						press("CastBanner")
						assert(find("BannerNotice") and not planner.result and not find("BannerScore"))
						ctx.respond(nil,true)
						press("CastBanner")
						assert(find("BannerNotice") and not find("BannerScore") and not find("BannerStage"))
						assert(Config.fingerprint(planner:_request()) == stamp)
					end
					local before = #ctx.sent
					ctx.respond({ok=true,practiceSiege=record})
					local cast = find("CastBanner")
					cast.Activated:Fire()
					cast.Activated:Fire()
					ctx.flush()
					assert(#ctx.sent == before+1 and ctx.sent[before+1].kind == "practiceSiege")
					assert(Config.fingerprint(ctx.sent[before+1]) == stamp and Config.fingerprint(evidence.gate.validated)==baseline)
					local reading = planner.trial.banner.reading
					assert(reading and reading.report == record and not find("CastBanner") and not find("Bend11"))
					assert(find("BannerScore").Text:find(record.attackerSurvivors.archers .. " of 14",1,true))
					assert(find("BannerScore").Text:find("Previous   " .. previous,1,true))
					previous = record.attackerSurvivors.archers
					local event = record.phaseEvents[reading.step]
					assert(event.squad == "archers" and find("BannerReason").Text == event.text)
					assert(not find("ridersFlag") and not find("vanguardFlag") and find("archersFlag"))
					if w == 2 then
						assert(find("LastBannerScene") and not find("WallWitness") and event.phase == "courtyard")
						assert(reading.clear == (y ~= 2) and event.casualties == (if y == 2 then 2 else 0))
						local clock = reading.motion
						ctx.api.heartbeat()
						ctx.flush()
						assert(find("LastBannerScene") and planner.trial.banner.reading.motion == clock)
						ctx.input.noScene = true
						ctx.api.build()
						ctx.flush()
						assert(not find("BannerStage") and find("BannerReason").Text == event.text and find("RetryBanner"))
						ctx.input.noScene = false
					else
						assert(find("WallWitness") and not find("LastBannerScene") and event.code == "blockedAtWall")
						assert(not find("archersPoint4") and not find("BannerMark11"))
					end
					for _, child in ctx.api.state().panel:GetDescendants() do
						if child:IsA("TextButton") then assert(child.AbsoluteSize.X >= 44 and child.AbsoluteSize.Y >= 44) end
					end
					press("RetryBanner")
					assert(not planner.result and not find("LastBannerScene") and not find("WallWitness"))
				end
			end
			assert(Config.fingerprint(evidence.gate.validated) == baseline)
			press("LeaveBanner")
			assert(find("ArthurBoard") and find("TakeBanner") and planner.result == home and planner.status == account)
			assert(Config.fingerprint(planner:_request()) == baseline)
			press("TakeBanner")
			press("Bend12")
			press("Bend23")
			local before = #ctx.sent
			ctx.respond({ok=true,practiceSiege=evidence.nine[6]})
			if i==1 then ctx.onReply(leave) else ctx.snapshot.watchReports={{status="approaching"}} end
			press("CastBanner")
			assert(not ctx.api.state().inTable and not planner.trial and not planner.busy)
			assert(#ctx.sent == before+(if i==1 then 1 else 0))
			assert(planner.tapMode and planner.selectedSquad=="archers" and Config.fingerprint(planner:_request())==draft)
			continue
		end
		if flightMode == "--wall" then
			local planner = ctx.api.controller
			local start, turned = Config.fingerprint(evidence.first.validated), Config.fingerprint(evidence.gate.validated)
			press("Practice siege")
			ctx.respond({ok=true, practiceSiege=evidence.first})
			assert(find("SubmitPracticeSiege")).Activated:Fire()
			ctx.deliver()
			assert(not find("WalkWall"), "revealed a crossing before the replay")
			press("ShowAll")
			assert(find("FORT HELD") and #ctx.sent == 1)
			press("Previous")
			assert(not find("WalkWall"), "walk exposed a later event")
			press("ShowAll")
			find("Body").CanvasPosition = roblox.Vector2.new(0, 410)
			local obsolete = find("SubmitPracticeSiege")
			press("WalkWall")
			obsolete.Activated:Fire()
			assert(find("Body").CanvasPosition.Y == 0 and find("WallWitness") and find("Wall_archers"))
			assert(not find("SubmitPracticeSiege") and not find("BackToWar") and not find("FORT HELD"))
			assert(find("WallAccount").Text == evidence.first.phaseEvents[8].text)
			local old = find("AddGateTurn")
			press("Wall_vanguard")
			old.Activated:Fire()
			assert(not find("AddGateTurn") and find("vanguard") and find("vanguard").CFrame.Z < 0)
			assert(find("WallAccount").Text == evidence.first.phaseEvents[7].text)
			press("Wall_riders")
			assert(find("riders").CFrame.Z > 0 and find("ServerEvent").Position.X.Scale > 0.7)
			assert(find("WallAccount").Text == evidence.first.phaseEvents[9].text)
			assert(find("ridersPoint2") and not find("ridersPoint3") and not find("vanguardPoint1"))
			assert(not planner.canvas.Active and planner.scroll.ScrollingEnabled)
			planner.canvas.InputBegan:Fire({UserInputType=enum.UserInputType.Touch, Position=roblox.Vector2.zero})
			assert(not planner:isDrawing() and #ctx.sent == 1)
			local retired = find("AddGateTurn")
			ctx.resize(screens[3-i])
			ctx.api.heartbeat()
			ctx.flush()
			retired.Activated:Fire()
			assert(find("WallWitness") and find("riders") and (find("PracticeBoard") ~= nil) == (i == 1))
			for _, child in ctx.api.state().panel:GetDescendants() do
				if child:IsA("TextButton") then assert(child.AbsoluteSize.X >= 44 and child.AbsoluteSize.Y >= 44, child.Name) end
			end
			press("WallReport")
			assert(find("Body").CanvasPosition.Y == 410 and find("FORT HELD") and not find("WallWitness"))
			assert(planner.selectedSquad == "vanguard" and Config.fingerprint(planner:_request()) == start)
			press("WalkWall")
			press("Wall_riders")
			press("WallEdit")
			assert(planner.selectedSquad == "riders" and find("Body").CanvasPosition.Y == 0)
			assert(Config.fingerprint(planner:_request()) == start and #ctx.sent == 1)
			press("WalkWall")
			press("AddGateTurn")
			assert(not planner.result and not find("WalkWall") and not find("WallWitness"))
			assert(Config.fingerprint(planner:_request()) == turned and Config.fingerprint(evidence.first.validated) == start)
			assert(#ctx.sent == 1 and find("Undo GATE turn"))
			-- An unrelated line must not turn Undo into a cut to a
			-- different waypoint on the Riders' original route.
			press("Archers")
			press("UndoRoute")
			press("Riders")
			assert(find("Undo GATE turn"), "editing Archers changed Riders undo")
			press("UndoRoute")
			assert(#planner.routes.archers == 3 and planner.routes.riders[3].y == 48 and #planner.routes.riders == 4)
			press("ResetPracticeSiege")
			assert(Config.fingerprint(planner:_request()) == start and not find("Undo GATE turn"))
			press("Riders")
			press("SubmitPracticeSiege")
			press("WalkWall")
			press("AddGateTurn")
			ctx.respond({ok=true, practiceSiege=evidence.gate})
			press("SubmitPracticeSiege")
			assert(#ctx.sent == 3 and ctx.sent[3].kind == "practiceSiege" and Config.fingerprint(ctx.sent[3]) == turned)
			assert(find("FORT TAKEN") and find("FirstChange"))
			press("WalkWall")
			press("Wall_riders")
			assert(find("riders").CFrame.Z < 0 and not find("AddGateTurn") and find("ridersPoint3"))
			assert(find("WallAccount").Text == evidence.gate.phaseEvents[9].text and find("GateState").Text == "OPEN")
			assert(not find("EarlierEvent") and math.abs(find("ServerEvent").Position.X.Scale - 0.5) < 1e-5)
			press("Wall_archers")
			if i == 1 then ctx.snapshot.watchReports = {{status="approaching"}} else ctx.loseVillage() end
			press("AddGateTurn")
			assert(not ctx.api.state().inTable and not planner.walk and #ctx.sent == 3)
			assert(Config.fingerprint(planner:_request()) == turned, "an interrupted tap changed the draft")
			continue
		end
		press("Play as Merlin")
		ctx.respond({ok=true, practiceSiege=evidence.first})
		press("SubmitPracticeSiege")
		press("Land_gate")
		ctx.respond({ok=true, practiceSiege=evidence.gate})
		press("SubmitPracticeSiege")
		local planner = ctx.api.controller
		assert(find("ArthurBolt") and find("RingFortVision") and #ctx.sent == 2)
		find("Body").CanvasPosition = roblox.Vector2.new(0, 96)
		local retired = find("ArthurBolt")
		press("Echo_gate")
		retired.Activated:Fire()
		assert(not find("ArthurBolt") and find("Body").CanvasPosition.Y == 96 and not planner.trial.page)
		press("Echo_end")
		press("ArthurBolt")
		assert(find("Body").CanvasPosition.Y == 0 and not find("RouteCanvas") and find("ArthurVision"))
		assert((find("ArthurBoard").Parent == find("PracticeBoard")) == (i == 2))
		press("Bolt_riders")
		local stale = find("Bolt_gate")
		ctx.resize(screens[3-i])
		ctx.api.heartbeat()
		ctx.flush()
		stale.Activated:Fire()
		assert(planner.trial.page.bolt == "proof" and find("ArthurVision"))
		assert((find("ArthurBoard").Parent == find("PracticeBoard")) == (i == 1))
		press("Bolt_gate")
		assert(planner.trial.page.bolt == "gift" and planner.result == evidence.gate)
		press("RepeatBolt")
		if i == 1 then ctx.snapshot.watchReports = {{status="approaching"}} else ctx.loseVillage() end
		press("Bolt_riders")
		assert(not ctx.api.state().inTable and not planner.trial and #ctx.sent == 2)
	end
	-- A physical Merlin lesson retains its original prompt through Arthur and Elin.
	-- Step outside between interruption polls, on either side of the remote.
	if flightMode == "--bolt" then
		for _, phase in { "held", "queued", "reply", "cached", "merlin", "elin" } do
			local ctx = context(320, screens[1])
			local planner = ctx.api.controller
			ctx.api.configure(true, "war")
			ctx.api.build()
			local function control(name)
				local panel = ctx.api.state().panel
				for _, node in panel:GetDescendants() do if node.Name == name then return node end end
				return assert(findText(panel, name), name)
			end
			local function press(name)
				control(name).Activated:Fire()
				ctx.flush()
			end
			press("Practice siege")
			press("Riders")
			press("ToggleWaypoints")
			press("UndoRoute")
			local draft = Config.fingerprint(planner:_request())
			press("BackToWar")
			press("Play as Merlin")
			local leave = ctx.meetMerlin()
			local action = "SubmitPracticeSiege"
			if phase ~= "merlin" then
				ctx.respond({ok=true, practiceSiege=evidence.first})
				press(action)
				press("Land_gate")
				ctx.respond({ok=true, practiceSiege=evidence.gate})
				press(action)
				press("ArthurBolt")
				press("Bolt_riders")
				press("Bolt_gate")
				press("LeaveBolt")
				action = "TrainDefense"
			end
			if action == "TrainDefense" and phase ~= "elin" then
				press(action)
				action = "guardGate"
			end
			local drill = planner.trial.drill
			if phase == "cached" then
				press(action)
				assert(drill.records.guardGate == evidence.gate)
				ctx.resize(screens[2])
				ctx.flush()
			end
			local guard, before = control(action), #ctx.sent
			if phase == "reply" then ctx.onReply(leave)
			elseif phase ~= "queued" then leave() end
			guard.Activated:Fire()
			if phase == "queued" then leave()
			elseif phase ~= "reply" then assert(not planner.trial, phase .. " accepted a stale press") end
			ctx.flush()
			assert(#ctx.sent == before + (if phase == "reply" then 1 else 0), phase .. " stale submission")
			assert(not drill or phase == "cached" or not drill.records.guardGate, phase .. " stale receipt")
			assert(not ctx.api.state().inTable and not planner.trial and not planner.busy, phase .. " retained a stale lesson")
			guard.Activated:Fire()
			ctx.flush()
			assert(planner.tapMode and Config.fingerprint(planner:_request()) == draft, phase .. " damaged free practice")
		end
	end
	print(if flightMode == "--banner" then "PASS  nine Archer routes, both boards, lost and mismatched reports, old taps, interruptions and preserved plans"
		elseif flightMode == "--wall" then "PASS  all three standards, undo, new turn, both orientations and interruption"
		else "PASS  two reports, two orientations, no extra orders, warning, owner and lesson range interruption")
	return
end

for _, width in { 320, 390 } do
	local ctx = context(width)
	ctx.api.configure(true, "war")
	ctx.api.build()
	ctx.flush()
	local warPanel = assert(ctx.api.state().panel)
	local practiceButton = assert(findText(warPanel, "Practice siege"), "War must render a Practice siege button")
	check(width .. " War practice button has a 44px target", practiceButton.Size.Y.Offset >= 44)
	warPanel:FindFirstChild("Body").CanvasPosition = { X = 0, Y = 180 }
	practiceButton.Activated:Fire()
	ctx.flush()
	local state = ctx.api.state()
	check(width .. " actual War callback opens and mounts practice", state.practice and ctx.planner.builds == 1 and findText(state.panel, "Mounted practice planner") ~= nil)
	check(width .. " practice has its own content identity", state.panel:GetAttribute("ContentView") == "practice")
	check(width .. " opening practice starts at its own top", ctx.planner.scroll.CanvasPosition.Y == 0)
	check(width .. " entry sends no battle or world request", #ctx.sent == 0 and state.inBattle == false)
	check(width .. " panel fits within phone margins", state.panel.Size.X.Offset == math.min(340, width - 16))

	local prior = state.panel
	ctx.planner.scroll.CanvasPosition = { X = 0, Y = 96 }
	ctx.api.heartbeat()
	ctx.flush()
	check(width .. " real heartbeat rebuilds idle practice", prior.Destroyed == true and ctx.planner.builds == 2)
	check(width .. " same-page rebuild restores scroll", ctx.planner.scroll.CanvasPosition.Y == 96)
	prior = ctx.api.state().panel
	ctx.planner.drawing = true
	ctx.api.heartbeat()
	ctx.planner.changed()
	ctx.flush()
	check(width .. " drawing survives heartbeat and invalidation", ctx.api.state().panel == prior and not prior.Destroyed and ctx.planner.builds == 2)
	ctx.planner.drawing = false
	ctx.planner.changed()
	ctx.flush()
	check(width .. " completed gesture can refresh the panel", prior.Destroyed == true and ctx.planner.builds == 3 and ctx.planner.scroll.CanvasPosition.Y == 96)

	local hides = ctx.planner.hides
	ctx.planner.back()
	ctx.flush()
	state = ctx.api.state()
	check(width .. " actual planner Back callback returns to War and hides", not state.practice and ctx.planner.hides == hides + 1 and findText(state.panel, "Practice siege") ~= nil)
	check(width .. " Back does not inherit practice scroll", state.panel:FindFirstChild("Body").CanvasPosition.Y == 0)
	assert(findText(state.panel, "Practice siege")).Activated:Fire()
	ctx.flush()
	hides = ctx.planner.hides
	assert(findText(ctx.api.state().panel, "War")).Activated:Fire()
	ctx.flush()
	state = ctx.api.state()
	check(width .. " tapping the active War tab exits its practice subpage", not state.practice and state.tab == "war" and ctx.planner.hides == hides + 1 and findText(state.panel, "Practice siege") ~= nil)
	assert(findText(state.panel, "Practice siege")).Activated:Fire()
	ctx.flush()
	hides = ctx.planner.hides
	assert(findText(ctx.api.state().panel, "Map")).Activated:Fire()
	ctx.flush()
	state = ctx.api.state()
	check(width .. " changing tabs hides practice and builds the selected page", not state.practice and state.tab == "map" and ctx.planner.hides == hides + 1 and findText(state.panel, "Map content") ~= nil)
	local builds = ctx.planner.builds
	prior = state.panel
	ctx.planner.changed()
	ctx.flush()
	check(width .. " hidden planner invalidation does not rebuild another tab", ctx.api.state().panel == prior and ctx.planner.builds == builds)
	assert(findText(state.panel, "War")).Activated:Fire()
	ctx.flush()
	assert(findText(ctx.api.state().panel, "Practice siege")).Activated:Fire()
	ctx.flush()
	hides = ctx.planner.hides
	prior = ctx.api.state().panel
	assert(findText(prior, "Step away from the table")).Activated:Fire()
	ctx.flush()
	state = ctx.api.state()
	check(width .. " leaving closes and hides the controller", not state.inTable and not state.practice and state.panel == nil and ctx.planner.hides == hides + 1 and prior.Destroyed == true)
	check(width .. " leaving restores the normal camera without battle view", ctx.camera.CameraType == "Custom" and state.inBattle == false)
	ctx.planner.changed()
	ctx.api.heartbeat()
	ctx.flush()
	check(width .. " hidden completion and heartbeat do not reopen the table", ctx.api.state().panel == nil)
end

for _, width in { 320, 390 } do
	local ctx = context(width)
	ctx.api.configure(true, "war")
	ctx.api.build()
	local stale = assert(findText(ctx.api.state().panel, "Train defense"))
	ctx.api.heartbeat()
	ctx.flush()
	stale.Activated:Fire()
	check(width .. " stale War button cannot start training", not ctx.planner.trial and not ctx.api.state().practice)
	local elin = assert(findText(ctx.api.state().panel, "Train defense"))
	elin.Activated:Fire()
	ctx.flush()
	check(width .. " Elin starts a training wave without launching a march", ctx.planner.trial.drill.wave == 1 and #ctx.sent == 0)
	ctx.planner.back()
	ctx.flush()
	local button = assert(findText(ctx.api.state().panel, "Play as Merlin"))
	check(width .. " wizard entry has a 44px target", button.Size.Y.Offset >= 44)
	button.Activated:Fire()
	ctx.flush()
	check(width .. " wizard entry uses practice without a remote", ctx.api.state().practice and ctx.planner.trial and #ctx.sent == 0)
	ctx.planner.back()
	ctx.flush()
	check(width .. " exit returns to normal War and clears the spell", not ctx.planner.trial and not ctx.api.state().practice and findText(ctx.api.state().panel, "Practice siege") ~= nil)
end

-- Danger can arrive between drawing a row and handling its tap, before
-- the banner has repainted. Exercise the current state, not a stale button.
for field, warning in {
	battleSessions = { status = "open", defenderVillageId = "home" },
	marches = { status = "awaiting_battle", id = "wave", targetVillageId = "fort" },
	watchReports = { status = "at_walls", targetVillageId = "home", direction = "N" },
} do
	local ctx = context(320)
	ctx.api.configure(true, "war")
	ctx.api.build()
	local original = ctx.api.state().panel
	local buttons = { "Play as Merlin", "Train defense", "Practice siege", "Fly with Toma" }
	ctx.snapshot[field] = { warning }
	for _, caption in buttons do
		assert(findText(original, caption)).Activated:Fire()
		check(field .. " blocks a pending " .. caption .. " tap", not ctx.api.state().practice and ctx.planner.builds == 0)
	end
	ctx.api.heartbeat()
	ctx.flush()
	local panel = ctx.api.state().panel
	for _, caption in buttons do assert(not findText(panel, caption)) end
	if field == "marches" then assert(findText(panel, "Take field")) end
	check(field .. " leaves live controls in charge", ctx.api.state().inTable and #ctx.sent == 0)
	ctx.snapshot[field] = {}
	ctx.snapshot.battleSessions = { { status = "resolved" } }
	ctx.snapshot.marches = { { status = "returning", fromVillageId = "home", targetVillageId = "fort", arrivesAt = "125" } }
	ctx.api.heartbeat()
	ctx.flush()
	assert(findText(ctx.api.state().panel, "Play as Merlin")).Activated:Fire()
	check(field .. " clearing permits training during an ordinary return", ctx.api.state().practice and ctx.planner.trial)
	ctx.api.interrupt()
	check(field .. " War Table lesson stays independent of a physical prompt", ctx.api.state().practice and not ctx.planner.originPrompt)
	ctx.snapshot[field] = { warning }
	ctx.api.interrupt()
	check(field .. " interrupts practice before the banner repaints", not ctx.api.state().inTable and not ctx.planner.trial and #ctx.sent == 0)
end

-- Project the actual table and board sizes, including the non-scrolling
-- tabs and exit button. For inline practice, scroll the board into view.
-- We don't simulate automatic text layout or the device's gesture recognizer.
local portrait = { width = 320, height = 568, top = 36, bottom = 12, left = 0, right = 0 }
local landscape = { width = 568, height = 320, top = 36, bottom = 12, left = 0, right = 0 }
local notch = { width = 640, height = 360, top = 36, bottom = 12, left = 24, right = 16 }
local phone = context(portrait.width, portrait)
local controller = phone.api.controller
local function project(screen, edge, controls, split)
	phone.flush()
	local panel = phone.api.state().panel
	local body = panel:FindFirstChild("Body")
	local canvas = controller.canvas
	local host = panel:FindFirstChild("PracticeBoard")
	local origin = pixels(panel.Position, roblox.Vector2.new(screen.width, screen.height))
	local lower = origin + panel.AbsoluteSize
	local tag = string.format("%dx%d", screen.width, screen.height)
	assert(lower.X <= screen.width - screen.right - 8 and lower.Y <= screen.height - screen.bottom - 8)
	assert(origin.X >= screen.left + 8 and origin.Y >= screen.top + 8)
	assert(canvas and canvas.Active and canvas.ClipsDescendants)
	if split then
		assert(host and canvas.Parent == host and not panel.ClipsDescendants,
			string.format("%s board height %d cannot fit the %dpx scroll window", tag, canvas.AbsoluteSize.Y, body.AbsoluteSize.Y))
		canvas.AbsolutePosition = origin + pixels(host.Position, panel.AbsoluteSize) + pixels(canvas.Position, host.AbsoluteSize)
		assert(host.AbsoluteSize == canvas.AbsoluteSize)
		assert(canvas.AbsolutePosition.X + edge + 8 == origin.X)
	else
		assert(not host and canvas.Parent.Parent == body and body.AbsoluteSize.Y >= edge)
		canvas.AbsolutePosition = origin + pixels(body.Position, panel.AbsoluteSize) + roblox.Vector2.new(0, body.AbsoluteSize.Y - edge)
	end
	assert(canvas.AbsolutePosition.X >= screen.left + 8 and canvas.AbsolutePosition.Y >= screen.top + 8)
	assert(canvas.AbsolutePosition.Y + edge <= lower.Y)
	check(tag .. " square fits safe bounds and leaves room for the controls", canvas.AbsoluteSize == roblox.Vector2.new(edge, edge)
		and body.AbsoluteSize.X == controls and body.AbsoluteSize.Y >= 44)
	local boards = 0
	for _, node in panel:GetDescendants() do
		if node.Name == "RouteCanvas" then boards += 1 end
		if node:IsA("TextButton") then
			assert(node.AbsoluteSize.X >= 44 and node.AbsoluteSize.Y >= 44 and node.AbsoluteSize.X <= controls,
				"Small or overflowing control: " .. tostring(node.Text))
		end
	end
	assert(boards == 1)
	local right = 0
	for _, name in { "westTower", "gate", "eastTower" } do
		local marker = canvas:FindFirstChild(name)
		local center = pixels(marker.Position, canvas.AbsoluteSize)
		assert(center.X - marker.AbsoluteSize.X / 2 > right, "wall labels overlap")
		right = center.X + marker.AbsoluteSize.X / 2
	end
	return canvas
end

local function touch(canvas, name)
	local marker = assert(canvas:FindFirstChild(name))
	local point = pixels(marker.Position, canvas.AbsoluteSize)
	local half = marker.AbsoluteSize / 2
	assert(point.X >= half.X and point.X + half.X <= canvas.AbsoluteSize.X)
	assert(point.Y >= half.Y and point.Y + half.Y <= canvas.AbsoluteSize.Y)
	return canvas.AbsolutePosition + point
end

local function begin(canvas)
	local finger = { UserInputType = enum.UserInputType.Touch, Position = touch(canvas, "vanguardFlag") }
	canvas.InputBegan:Fire(finger)
	assert(controller:isDrawing())
	finger.Position = touch(canvas, "gate")
	phone.input.InputChanged:Fire(finger)
	return finger
end

phone.api.configure(true, "war")
phone.api.build()
assert(findText(phone.api.state().panel, "Practice siege")).Activated:Fire()
local inline = project(portrait, 292, 304, false)
phone.resize(landscape)
local board = project(landscape, 256, 288, true)
assert(inline.Destroyed)
assert(board:FindFirstChild("gate"):FindFirstChild("AssignedTarget"))
assert(board:FindFirstChild("vanguardFlag"):FindFirstChild("SelectedFlag"))
local swipe = begin(board)
swipe.Position = board.AbsolutePosition + board.AbsoluteSize * roblox.Vector2.new(0.30, 0.36)
phone.input.InputChanged:Fire(swipe)
swipe.Position = touch(board, "keep")
phone.input.InputEnded:Fire(swipe)
local complete = controller.routes.vanguard
check("one landscape stroke reaches the gate, bends round the barricade and ends at the keep",
	#complete == 4 and complete[2].y == Config.GATE.y and complete[3].x == 30 and complete[4].y == Config.KEEP.y)

local previous = project(landscape, 256, 288, true)
local interrupted = begin(previous)
phone.resize(notch)
local remounted = project(notch, 296, 280, true)
phone.input.InputEnded:Fire(interrupted)
previous.InputBegan:Fire(interrupted)
check("rotation cancels the partial stroke and ignores the detached board", previous.Destroyed and not controller:isDrawing()
	and controller.routes.vanguard == complete and controller.scroll.ScrollingEnabled and controller.canvas == remounted)
assert(findText(phone.api.state().panel, "Archers")).Activated:Fire()
phone.resize(portrait)
local restored = project(portrait, 292, 304, false)
check("return to portrait retains the selected squad, objective and completed draft without a remote",
	restored:FindFirstChild("archersFlag"):FindFirstChild("SelectedFlag") ~= nil
	and restored:FindFirstChild("westTower"):FindFirstChild("AssignedTarget") ~= nil
	and controller.routes.vanguard == complete and #phone.sent == 0)

-- At this width keep a usable flag, distinct towers and 44-pixel buttons.
-- The notched phone has the same safe width as the small landscape phone.
for _, small in {
	{ width = 480, height = 320, top = 36, bottom = 12, left = 0, right = 0 },
	{ width = 568, height = 320, top = 36, bottom = 12, left = 44, right = 44 },
} do
	phone.resize(small)
	local compactBoard = project(small, 224, 232, true)
	assert(compactBoard:FindFirstChild("archersFlag"):FindFirstChild("SelectedFlag"))
end

-- The table skips rebuilds beneath an active finger. In tap-turn mode a
-- swipe scrolls the page and can outlast the final events of a replay.
do
	local ctx = context(portrait.width, portrait)
	local c = ctx.api.controller
	ctx.api.configure(true, "war")
	ctx.api.build()
	assert(findText(ctx.api.state().panel, "Practice siege")).Activated:Fire()
	ctx.flush()
	assert(findText(ctx.api.state().panel, "Drawing   /   Switch to tap turns")).Activated:Fire()
	ctx.flush()
	ctx.respond({ ok = true, practiceSiege = { outcome = "attackerWin", phaseEvents = {
		{ phase = "gate", text = "The gate opened.", feature = "gate", code = "objectiveWon" },
		{ phase = "keep", text = "The keep fell." },
	} } })
	assert(findText(ctx.api.state().panel, "Try this plan")).Activated:Fire()
	ctx.deliver()
	local route = c.routes.vanguard
	local turns = #route
	local function scrollBoard()
		local canvas = c.canvas
		canvas.AbsolutePosition = roblox.Vector2.new(8, 128)
		local finger = { UserInputType = enum.UserInputType.Touch, Position = touch(canvas, "gate") }
		canvas.InputBegan:Fire(finger)
		assert(c:isDrawing() and c.scroll.ScrollingEnabled)
		finger.Position -= roblox.Vector2.new(0, 48)
		ctx.input.InputChanged:Fire(finger)
		c.scroll.CanvasPosition = roblox.Vector2.new(0, 180)
		return canvas, finger
	end
	local canvas, finger = scrollBoard()
	ctx.flush()
	assert(c.revealedEvents == 2 and c.canvas == canvas and not findText(ctx.api.state().panel, "FORT TAKEN"))
	ctx.input.InputEnded:Fire(finger)
	ctx.flush()
	check("scroll release shows a replay that finished under a finger without waiting for a heartbeat",
		findText(ctx.api.state().panel, "FORT TAKEN") ~= nil and findText(ctx.api.state().panel, "The keep fell.") ~= nil)
	assert(c.routes.vanguard == route and #route == turns and not c:isDrawing() and #ctx.sent == 1)
	assert(c.scroll.CanvasPosition.Y == 180 and findText(c.canvas, "OPEN"))
	assert(findText(ctx.api.state().panel, "Back")).Activated:Fire()
	ctx.flush()
	local paused, drag = scrollBoard()
	ctx.input.InputEnded:Fire(drag)
	ctx.flush()
	check("ordinary scrolling leaves a paused replay and its board untouched",
		c.canvas == paused and c.manual and c.revealedEvents == 1 and not findText(ctx.api.state().panel, "FORT TAKEN"))
	assert(findText(ctx.api.state().panel, "Try this plan")).Activated:Fire()
	ctx.deliver()
	local _, pending = scrollBoard()
	ctx.flush()
	ctx.snapshot.watchReports = { { targetVillageId = "home", status = "approaching" } }
	ctx.api.interrupt()
	ctx.input.InputEnded:Fire(pending)
	ctx.flush()
	check("a real watch retires the gesture before release can reopen practice",
		not ctx.api.state().inTable and not c.visible and not c:isDrawing() and #ctx.sent == 2)
end

local transport = context(390)
transport.api.configure(true, "war")
transport.api.build()
assert(findText(transport.api.state().panel, "Practice siege")).Activated:Fire()
transport.flush()
local routes, objectives = Config.defaults()
local request = { kind = "practiceSiege", version = Config.VERSION, defensePlan = Config.DEFENSE_PLAN, routes = routes, objectives = objectives }
for _, response in {
	{ ok = true, practiceSiege = { mode = "practice", reasons = { "The gate held." }, phaseEvents = {} } },
	{ ok = false, code = "INVALID_PRACTICE_SIEGE", message = "Vanguard must finish at the keep doors." },
} do
	transport.respond(response)
	local received, completions = nil, 0
	local before = #transport.sent
	transport.planner.submit(request, function(result) received = result; completions += 1 end, function() return true end)
	check("dedicated practice submit is scheduled asynchronously", #transport.sent == before and completions == 0)
	transport.flush()
	check("dedicated submit invokes QueueCommand exactly once", #transport.sent == before + 1 and transport.sent[#transport.sent] == request)
	check("dedicated submit preserves the practice command and version", request.kind == "practiceSiege" and request.version == 1 and request.routes == routes and request.objectives == objectives)
	check("accepted or rejected response reaches planner unchanged", completions == 1 and received == response)
end
transport.respond(nil, true)
local failure, finished = nil, 0
transport.planner.submit(request, function(result) failure = result; finished += 1 end, function() return true end)
transport.flush()
check("transport exceptions complete with saved-routes retry feedback", finished == 1 and failure.ok == false and failure.message == "The realm did not answer. Your routes are saved; try again.")
local retryResponse = { ok = true, practiceSiege = { mode = "practice", reasons = { "The gate fell." } } }
transport.respond(retryResponse)
transport.planner.submit(request, function(result) failure = result; finished += 1 end, function() return true end)
transport.flush()
check("dedicated transport remains usable after a failed request", #transport.sent == 4 and finished == 2 and failure == retryResponse)
check("practice transport never enters production battle state", transport.api.state().inBattle == false)

-- The remote runs in its own task. A reset, warning or lost settlement can
-- intervene after the button is pressed but before the request leaves.
for _, reason in { "reset", "close", "watch", "battle", "ownership", "offline" } do
	local ctx = context(320)
	ctx.api.configure(true, "war")
	ctx.api.build()
	assert(findText(ctx.api.state().panel, "Practice siege")).Activated:Fire()
	ctx.flush()
	local live, answer = true, nil
	ctx.planner.submit(request, function(result) answer = result end, function() return live end)
	if reason == "reset" then live = false
	elseif reason == "close" then ctx.planner.back()
	elseif reason == "watch" then ctx.snapshot.watchReports = { { targetVillageId = "home" } }
	elseif reason == "battle" then ctx.snapshot.battleSessions = { { status = "open" } }
	elseif reason == "ownership" then ctx.loseVillage()
	else ctx.setStatus("offline") end
	ctx.flush()
	check(reason .. " blocks a queued practice request", #ctx.sent == 0 and (not answer or not answer.ok))
end

-- Real controller, real button, queued remote. Exercise the token from
-- reset and the snapshot gate independently at both sides of the call.
for _, change in { "reset", "watch", "capture", "offline", "ordinary" } do
	for _, during in { false, true } do
		local ctx = context(320, portrait)
		ctx.api.configure(true, "war")
		ctx.api.build()
		assert(findText(ctx.api.state().panel, "Practice siege")).Activated:Fire()
		ctx.flush()
		local c = ctx.api.controller
		local original = c.routes
		ctx.respond({ ok = true, practiceSiege = { phaseEvents = {}, outcome = "defenderWin" } })
		local function interrupt()
			if change == "reset" then c:reset()
			elseif change == "watch" then ctx.snapshot.watchReports = { { targetVillageId = "home" } }
			elseif change == "capture" then ctx.loseVillage()
			elseif change == "offline" then ctx.setStatus("offline")
			else ctx.snapshot.marches = { { status = "returning", fromVillageId = "home", targetVillageId = "fort", arrivesAt = "125" } } end
		end
		if during then ctx.onReply(interrupt) end
		assert(findText(ctx.api.state().panel, "Try this plan")).Activated:Fire()
		assert(c.busy and #ctx.sent == 0)
		if not during then interrupt() end
		ctx.flush()
		local ok = change == "ordinary"
		assert(#ctx.sent == (if during or ok then 1 else 0) and not c.busy)
		assert((c.result ~= nil) == ok)
		if change ~= "reset" then assert(c.routes == original) end
		if not ok then assert(not c.lastAccepted and not c.comparison) end
		ctx.api.leave()
		ctx.flush()
	end
end
check("practice tokens and the active settlement gate both dispatch and reply", true)

local lost = context(390)
lost.api.configure(true, "war")
lost.api.build()
assert(findText(lost.api.state().panel, "Practice siege")).Activated:Fire()
lost.flush()
local hides = lost.planner.hides
lost.planner.drawing = true
lost.loseVillage()
lost.api.heartbeat()
lost.flush()
check("lost village ownership closes the practice table", lost.api.state().panel == nil and not lost.api.state().practice and not lost.api.state().inTable and lost.planner.hides == hides + 1)

do
	local ctx = context(390)
	local action = ctx.buildPrompt("InteractPrompt")
	assert(action.ActionText == "Upgrade to Lv 2")
	action.PromptButtonHoldBegan:Fire()
	ctx.snapshot.waitingConstructionJobs = { { villageId = "home", building = "barracks", targetLevel = 2 } }
	local quotes = { barracks = { targetLevel = 3, cost = { wood = 113, stone = 135, iron = 90 } } }
	ctx.snapshot.villageEconomy = { { villageId = "home", buildQuotes = quotes } }
	ctx.api.refreshPrompts()
	assert(action.ActionText == "Queue Lv 3" and action.ObjectText:find("113 wood", 1, true))
	ctx.snapshot.villageEconomy[1].storageCapacity = 132
	local stock = {wood=120,iron=130,stone=132}
	ctx.snapshot.world.villages[1].resources = stock
	ctx.api.refreshPrompts()
	assert(action.ActionText:find("Over storage limit",1,true))
	stock.stone=135
	ctx.api.refreshPrompts()
	check("the door compares the price with delivered stock as well as storage", action.ActionText == "Queue Lv 3")
	action.Triggered:Fire()
	ctx.flush()
	check("an upgrade cannot become a more expensive order during a hold", #ctx.sent == 0)
	action.PromptButtonHoldBegan:Fire()
	action.Triggered:Fire()
	ctx.flush()
	check("the next deliberate hold asks for the newly displayed level", #ctx.sent == 1 and ctx.sent[1].expectedLevel == 3)
	action.PromptButtonHoldBegan:Fire()
	action.Triggered:Fire()
	quotes.barracks = { problem = "Queue full" }
	ctx.api.refreshPrompts()
	ctx.flush()
	check("an unavailable quote cancels a delayed door order", not action.Enabled and #ctx.sent == 1)
end

for _, name in { "RecruitPrompt", "InteractPrompt" } do
	local delayed = context(390)
	local door = delayed.buildPrompt(name)
	door.PromptButtonHoldBegan:Fire()
	door.Triggered:Fire()
	delayed.setStatus("offline")
	delayed.api.refreshPrompts()
	delayed.setStatus("online")
	delayed.api.refreshPrompts()
	delayed.flush()
	door.Triggered:Fire()
	delayed.flush()
	check(name .. " never carries a hold or tap through an outage", #delayed.sent == 0)
	door.PromptButtonHoldBegan:Fire()
	door.Triggered:Fire()
	delayed.flush()
	check(name .. " permits a fresh hold after recovery", #delayed.sent == 1)
	local live = context(390)
	local action = live.buildPrompt(name)
	live.respond({ ok = true })
	action.Triggered:Fire()
	live.flush()
	check(name .. " sends exactly one order while current", #live.sent == 1 and live.sent[1].villageId == "home"
		and live.sent[1].kind == (if name == "RecruitPrompt" then "recruit" else "build"))
	local mismatch = context(390)
	mismatch.buildPrompt(name, "other").Triggered:Fire()
	mismatch.flush()
	check(name .. " rejects a mismatched building and village", #mismatch.sent == 0)
	for _, change in { "capture", "offline", "outdated", "removed", "replacement", "table" } do
		local test = context(390)
		local pending = test.buildPrompt(name)
		pending.Triggered:Fire()
		if change == "capture" then test.loseVillage()
		elseif change == "offline" then test.setStatus("offline")
		elseif change == "outdated" then test.setOutdated(true)
		elseif change == "removed" then pending.Parent = nil
		elseif change == "replacement" then test.replaceDetail()
		else test.api.configure(true, "war") end
		test.flush()
		pending.Triggered:Fire()
		test.flush()
		check(name .. " declines stale activations after " .. change, #test.sent == 0)
	end
end
do
	local ctx = context(320)
	local captain = ctx.buildPrompt("TrainDefense")
	local tablePrompt = ctx.prompt
	local door = ctx.buildPrompt("InteractPrompt")
	for _, danger in {{"watchReports",{status="approaching"}},{"battleSessions",{status="open"}},
		{"marches",{status="awaiting_battle"}}} do
		ctx.snapshot[danger[1]] = {danger[2]}
		local wizard = ctx.buildPrompt("MeetMerlin")
		assert(not wizard.Enabled, "A new publication showed training during a warning")
		ctx.api.refreshPrompts()
		assert(not captain.Enabled and not wizard.Enabled and tablePrompt.Enabled and door.Enabled)
		ctx.snapshot[danger[1]] = {}
		ctx.api.refreshPrompts()
		assert(captain.Enabled and wizard.Enabled and not ctx.api.state().inTable and #ctx.sent == 0)
	end
	check("new and existing invitations yield to danger, preserve real controls, and recover", #ctx.sent == 0)
end
local prompts = context(390)
local tableInfo = { centerX = 0, centerZ = 0, boundsHalf = 200, villageId = "home" }
prompts.api.open(tableInfo)
check("opening the real table hides owner prompts", not prompts.prompt.Enabled and prompts.api.state().inTable)
local replacement = prompts.newPrompt()
check("private detail installed during table view starts with hidden prompts", not replacement.Enabled)
prompts.api.refreshPrompts()
check("online state refresh does not reveal prompts over table view", not prompts.prompt.Enabled and not replacement.Enabled)
prompts.api.leave()
check("leaving an online table restores owner prompts", prompts.prompt.Enabled and replacement.Enabled)
prompts.api.open(tableInfo)
prompts.setStatus("offline")
prompts.api.leave()
check("leaving while offline keeps owner prompts disabled", not prompts.prompt.Enabled and not replacement.Enabled)
prompts.setStatus("online")
prompts.api.refreshPrompts()
check("reconnecting outside table view restores owner prompts", prompts.prompt.Enabled and replacement.Enabled)
print(string.format("---- %d practice wiring checks, 0 failed (runtime stubs, not visual proof) ----", checks))
