--!strict
-- Executes the real table helpers with small Roblox UI stubs. This checks
-- binding, costs and layout constraints; it is NOT a Studio rendering test.
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function between(source: string, first: string, after: string): string
	local from = assert(string.find(source, first, 1, true), first .. " missing")
	local finish = assert(string.find(source, after, from + #first, true), after .. " missing")
	return string.sub(source, from, finish - 1)
end

local function load(source: string, environment: any): any
	return luau.load(source, { environment = environment })()
end

local scenarios = 0
local function pass(name: string)
	scenarios += 1
	print("PASS  " .. name)
end

local client = fs.readFile("roblox/src/client/init.client.luau")
local builder = fs.readFile("roblox/src/server/SettlementBuilder.luau")
local warTable = fs.readFile("roblox/src/server/WarTable.luau")
local Buildings = load(fs.readFile("roblox/src/shared/Buildings.luau"), {})

-- Run the actual owner filter and table fan-out with 50 owned settlements,
-- then transfer one away. A capital-only implementation fails this scenario.
local player = { UserId = 41 }
local ids = {}
local rendered = {}
for i = 1, 50 do
	local id = "holding-" .. i
	table.insert(ids, id)
	rendered[id] = { detail = { ownerUserId = 41, model = { id = id } } }
end
table.insert(ids, "foreign")
rendered.foreign = { detail = { ownerUserId = 99, model = { id = "foreign" } } }
local settlementApi = {}
settlementApi.getSettlements = load(
	between(builder, "function SettlementBuilder.getSettlements", "function SettlementBuilder.getSettlement(player")
		.. "\nreturn SettlementBuilder.getSettlements",
	{ SettlementBuilder = settlementApi, playerVillageIds = { [player] = ids }, rendered = rendered })
local reached = {}
local ensureTables = load(
	between(warTable, "local function ensureTables", "WorldSession.StateChanged.Event:Connect")
		.. "\nreturn ensureTables",
	{ SettlementBuilder = settlementApi, ensureTable = function(owner, settlement)
		assert(owner == player)
		reached[settlement.id] = true
	end })
ensureTables(player)
for i = 1, 50 do
	assert(reached["holding-" .. i], "holding " .. i .. " has no table")
end
assert(not reached.foreign, "foreign private detail reached the table renderer")
rendered["holding-2"].detail.ownerUserId = 99
table.clear(reached)
ensureTables(player)
assert(not reached["holding-2"] and reached["holding-50"])
pass("all 50 owned holdings receive tables; transferred and foreign detail is excluded")

-- UI object stubs retain parent/child relationships and activated callbacks.
local function signal(): any
	local event = {}
	function event:Connect(callback)
		self.callback = callback
	end
	return event
end
local function instance(class: string): any
	local object = { ClassName = class, children = {}, Activated = signal() }
	function object:Destroy()
		if self.Parent then table.remove(self.Parent.children, table.find(self.Parent.children, self)) end
		self.Parent = nil
	end
	function object:FindFirstChild(name)
		for _, child in self.children do
			if child.Name == name then return child end
		end
		return nil
	end
	return setmetatable(object, { __newindex = function(self, key, value)
		rawset(self, key, value)
		if key == "Parent" and value then table.insert(value.children, self) end
	end })
end
local function descendants(root: any): { any }
	local all = {}
	for _, child in root.children do
		table.insert(all, child)
		for _, nested in descendants(child) do table.insert(all, nested) end
	end
	return all
end
local function findText(root: any, fragment: string): any
	for _, child in descendants(root) do
		if typeof(child.Text) == "string" and string.find(child.Text, fragment, 1, true) then return child end
	end
	error("No rendered text: " .. fragment)
end
local function buttonIn(row: any): any
	for _, child in row.children do
		if child.ClassName == "TextButton" then return child end
	end
	error("row has no action button")
end
local enum = setmetatable({}, { __index = function(self, key)
	local values = setmetatable({}, { __index = function(_, item) return item end })
	rawset(self, key, values)
	return values
end })

-- Studio reproduced nearly black table controls: Instance.new created a Global
-- root, so the ZIndex-2 panel drew over its ZIndex-1 children at 98% opacity.
-- Execute the real root constructor with that observed starting value. Removing
-- the explicit Sibling assignment must fail; UI doubles cannot prove rendering.
do
	local playerGui = instance("PlayerGui")
	local hud = load(between(client, 'local gui = Instance.new("ScreenGui")', "local function makeLabel") .. "\nreturn gui", {
		Instance = { new = function(class)
			local object = instance(class)
			object.ZIndexBehavior = enum.ZIndexBehavior.Global
			return object
		end },
		Enum = enum,
		playerGui = playerGui,
	})
	assert(hud.Name == "WorldHud" and hud.Parent == playerGui, "HUD root was not installed")
	assert(hud.ZIndexBehavior == enum.ZIndexBehavior.Sibling,
		"Global ordering lets the table background cover its own controls")
end
pass("HUD root uses sibling ordering so raised table backgrounds cannot cover their children")

local function dim(scale, offset) return { Scale = scale or 0, Offset = offset or 0 } end
local function dim2(xs, xo, ys, yo) return { X = dim(xs, xo), Y = dim(ys, yo) } end
-- Drive the real notice factory and expiry callbacks. The surface test is
-- about sibling stacking and reading constraints, not physical touch hits.
do
	local root = instance("ScreenGui")
	local timers = {}
	local args: any = {
		Instance = { new = function(kind)
			local obj = instance(kind)
			function obj:GetChildren() return table.clone(self.children) end
			function obj:IsA(name) return self.ClassName == name end
			return obj
		end },
		Enum = enum, gui = root, UDim = {new = dim}, UDim2 = {new = dim2, fromOffset = function(x,y) return dim2(0,x,0,y) end},
		Color3 = {new = function() return {} end, fromRGB = function() return {} end},
		task = {delay = function(_, callback) table.insert(timers, callback) end},
		TweenInfo = {new = function() return {} end},
		TweenService = {Create = function(_, obj)
			assert(obj.Parent, "expired notice tween")
			local done = {Once = function(self, f) self.callback = f end}
			return {Completed = done, Play = function() done.callback() end}
		end},
	}
	local show = load(between(client, "-- toasts", "localCommandFeedback = function") .. "\nreturn toast", args)
	local tray = root:FindFirstChild("Toasts")
	local tableLayer = tonumber(client:match("panel%.ZIndex = (%d+)"))
	local holdLayer = tonumber(client:match("holding%.ZIndex = (%d+)"))
	assert((tray.ZIndex or 1) > tableLayer and tray.ZIndex < holdLayer, "War Table hides order feedback")
	local alarm = "Watch! Riders at the south gate"
	show(alarm, false)
	show("New horse", true)
	show("Job complete", true)
	show(alarm, false)
	assert(#tray.children == 3 and #timers == 3)
	local alert = findText(tray, alarm)
	assert(alert.TextWrapped and alert.TextSize >= 14 and alert.AutomaticSize == enum.AutomaticSize.Y)
	assert(alert.Size.Y.Offset >= 44 and not alert.Selectable)
	show("The guard has changed. Send a scout.", false)
	show("New horse", true)
	assert(findText(tray, alarm) == alert and #tray.children == 3)
	assert(findText(tray, "guard").Parent == tray)
	show("A second order was refused.", false)
	assert(alert.Parent == tray, "two ordinary errors evicted the only watch")
	assert(findText(tray, "second order").Parent == tray)
	alert.Activated.callback()
	assert(alert.Parent == nil)
	for _, f in timers do f() end
	assert(#tray.children == 1 and tray.children[1].ClassName == "UIListLayout")
	local size = load("return function(availableWidth, safeLeft, safeBottom, viewport)\n"
		.. between(client, "local toastWidth =", "\nend") .. "\nend", {toastFrame=tray, UDim2=args.UDim2})
	for _, screen in {{320,568},{390,844},{844,390},{1024,768}} do
		local w,h = screen[1],screen[2]
		size(w-42,24,24,{Y=h})
		assert(tray.Position.X.Offset >= 24 and tray.Position.X.Offset + tray.Size.X.Offset <= w-18)
		assert(tray.Position.Y.Offset + tray.Size.Y.Offset <= h-24-56, "exit hidden by order feedback")
	end
end
pass("wrapped alerts above table, below holding, clear of Exit, survive bursts and dismiss without an order")

local levels = {}
for _, building in Buildings.ORDER do levels[building] = 20 end
local village = { id = "holding-50", kingdomId = "mine", buildings = levels, army = { axe = 50, sword = 25, scout = 3 }, horses = 25, horsesMax = 102 }
local catalog = {
	{ troop = "axe", cost = { wood = 60, stone = 30, iron = 40 }, population = 1, requires = {}, researchLevel = 1 },
	{ troop = "lightCavalry", cost = { wood = 0, stone = 0, iron = 0 }, population = 4, requires = {}, researchLevel = 1,
		conversion = { from = "axe", soldiersPerUnit = 1, horsesPerUnit = 1 } },
	{ troop = "heavyCavalry", cost = { wood = 0, stone = 0, iron = 0 }, population = 6, requires = {}, researchLevel = 1,
		conversion = { from = "sword", soldiersPerUnit = 1, horsesPerUnit = 1 } },
	{ troop = "noble", cost = { wood = 100, stone = 100, iron = 100 }, population = 100, requires = {}, researchLevel = 1 },
}
local latest = { snapshot = { world = { villages = { village } }, troopCatalog = catalog,
	scoutReports = { { targetVillageName = "Saltmarsh", targetKingdomName = "Freehold", observedArmy = {}, observedBuildings = {},
		observedRealmOfPower = 1250, observedRealmOfPowerMax = 5000, createdAt = "2026-09-03T00:00:00Z" } } } }
local requests = {}
local env = {
	Instance = { new = instance }, Enum = enum, UDim = { new = dim }, UDim2 = { new = dim2 },
	Color3 = { fromRGB = function(...) return { ... } end, new = function(...) return { ... } end },
	Buildings = Buildings, latest = latest, panelRows = {},
	TimeUtil = { isoToEpoch = function(v) return tonumber(v) end },
	Vector2 = {new = function(x,y) return {X=x,Y=y} end},
	inTableView = true, activeTab = "village", tablePanel = instance("Frame"),
	myVillage = function(id) return if id == village.id then village else nil end,
	MarchBriefing = load(fs.readFile("roblox/src/shared/MarchBriefing.luau"), {}),
	invokeQueue = function(request) table.insert(requests, request) end,
	buildTablePanel = function() end, myKingdomId = function() return "mine" end,
	musterCount = function() return 0, 0 end, attackPlan = Buildings.defaultAttackPlan(), rideWithNobles = false,
	armySummary = function() return "No troops" end, ageText = function() return "2m ago" end,
}
do
	local pending, sent = nil, 0
	local issue = load(between(client, "local connectionRevision = 0", "-- ---- war-table row helpers") .. [[
return function(panel)
	tablePanel = panel
	invokeQueue({ kind = "build", building = "timber", villageId = "holding-50", expectedLevel = 21 })
	return function() tablePanel = nil end
end]], {
		latest = { status = "online", snapshot = latest.snapshot }, Buildings = Buildings, myVillage = env.myVillage,
		task = { spawn = function(fn) pending = fn end }, inTableView = true, activeTab = "village",
		queueCommand = { InvokeServer = function() sent += 1; return {ok = true, message = "OK"} end },
		toast = function() end,
	})
	local close = issue(env.tablePanel)
	close()
	pending()
	issue(env.tablePanel)
	latest.snapshot.waitingConstructionJobs = {{villageId = village.id, building = "timber", targetLevel = 21}}
	pending()
	assert(sent == 0)
	latest.snapshot.waitingConstructionJobs = nil
	issue(env.tablePanel)
	pending()
	assert(sent == 1)
	pass("scheduled build taps require the visible table and the original level")
end
local helpers = between(client, "local function makeLabel", "-- The world stays visually quiet")
	.. between(client, "local function sectionHeader", "-- Every troop the report actually saw")
	.. between(client, "local orders = {", "-- Defined down in the battle-view")
	.. between(client, "local function scoutPowerText", "function buildTablePanel()")
	.. "\nreturn { buildVillageTab = buildVillageTab, buildWarTab = buildWarTab, actionRow = actionRow, dualActionRow = dualActionRow, scoutPowerText = scoutPowerText }"
local ui = load(helpers, env)

-- Synthetic private state from build-queue-recovery.test.ts. A disabled
-- row may explain a refusal, but must never send a purchase.
if require("@lune/process").args[1] == "--quotes" then
	local books = require("@lune/serde").decode("json", require("@lune/stdio").readToEnd())
	local total, live, full, locked = 0, 0, 0, 0
	for _, book in books do
		local root = instance("ScrollingFrame")
		root.Parent = env.tablePanel
		table.clear(env.panelRows)
		village.id, village.buildings, village.resources = book.id, book.buildings, book.resources
		latest.snapshot = book.snapshot
		ui.buildVillageTab(root, village, book.id)
		local quotes = book.snapshot.villageEconomy[1].buildQuotes
		for _, building in Buildings.ORDER do
			local quote = assert(quotes[building])
			local title = Buildings.displayName(building) .. "  Lv " .. book.buildings[building]
			local row = findText(root, title)
			if quote.problem then
				assert(row.Name == "Note" and row.Text:find(quote.problem,1,true))
				if quote.code == "QUEUE_FULL" then full += 1 end
				if quote.code == "PREREQUISITE_MISSING" then locked += 1 end
			else
				local c = quote.cost
				assert(row.Text:find(string.format("Wood %d · Stone %d · Iron %d",c.wood,c.stone,c.iron),1,true))
				local buy = buttonIn(row.Parent)
				assert(buy.Text:match("Lv (%d+)$") == tostring(quote.targetLevel))
				table.clear(requests)
				buy.Activated.callback()
				local intent = requests[1]
				assert(#requests == 1 and intent.kind == "build" and intent.villageId == book.id
					and intent.building == building and intent.expectedLevel == quote.targetLevel and not intent.cost)
				live += 1
			end
			total += 1
		end
		root:Destroy()
	end
	assert(live>0 and full>0 and locked>0)
	print(string.format("PASS  %d owner construction rows, %d available, %d full, %d prerequisites",total,live,full,locked))
	return
end

do
	local book = latest.snapshot
	local cost = {wood=1281,stone=1538,iron=1025}
	local warehouse = { targetLevel=2, cost={wood=87,stone=73,iron=58} }
	local ledger = { timber={targetLevel=9,cost=cost}, warehouse=warehouse }
	local oldLevels = village.buildings
	village.buildings = { timber=8,warehouse=1 }
	village.resources = { wood=1464,stone=1464,iron=1464 }
	local localBook = {villageId=village.id,storageCapacity=1464,buildQuotes=ledger}
	book.villageEconomy = { {villageId="other",storageCapacity=99999}, localBook }
	local function page()
		local root=instance("ScrollingFrame")
		root.Parent=env.tablePanel
		root.AbsolutePosition,root.CanvasPosition={Y=60},{Y=0}
		root.AbsoluteCanvasSize,root.AbsoluteSize={Y=1200},{Y=426}
		ui.buildVillageTab(root,village,village.id)
		return root
	end
	local function no(root,fragment)
		for _,node in descendants(root) do
			assert(not node.Text or not node.Text:find(fragment,1,true),fragment)
		end
	end
	local root=page()
	assert(findText(root,"Timber Camp  Lv 8").Text:find("Storage stops at 1464 stone",1,true))
	village.resources.stone=1538
	no(page(),"Storage stops")
	village.resources.stone=1464
	local order = {villageId=village.id,building="timber",targetLevel=9,cost=cost,position=1}
	book.waitingConstructionJobs = {order,{villageId="other",building="warehouse",targetLevel=20,position=2}}
	ledger.timber = {targetLevel=10,cost={wood=1922,stone=2307,iron=1538}}
	root=page()
	local read = findText(root,"Review Warehouse")
	local row = findText(root,"Warehouse  Lv 1")
	row.Parent.AbsolutePosition={Y=624}
	local before = #requests
	read.Activated.callback()
	assert(root.CanvasPosition.Y==556 and #requests==before)
	root.Parent=nil
	root.CanvasPosition={Y=0}
	read.Activated.callback()
	assert(root.CanvasPosition.Y==0 and #requests==before)
	local queued = {villageId=village.id,building="warehouse",targetLevel=2,cost=warehouse.cost,position=2}
	book.waitingConstructionJobs={order,queued}
	ledger.warehouse={targetLevel=3,cost={wood=126,stone=105,iron=84}}
	root=page()
	assert(findText(root,"Warehouse Lv 2 can go first"))
	no(root,"Review Warehouse")
	book.waitingConstructionJobs={order}
	book.constructionJobs={queued}
	root=page()
	assert(findText(root,"Check the limit again when Warehouse Lv 2 finishes."))
	no(root,"Review Warehouse")
	book.constructionJobs=nil
	ledger.warehouse={problem="Queue full"}
	root=page()
	no(root,"Review Warehouse")
	village.resources.stone=1538
	no(page(),"Rowan")
	book.waitingConstructionJobs,book.villageEconomy=nil,nil
	village.buildings,village.resources=oldLevels,nil
	table.clear(env.panelRows)
	pass("Rowan reads this holding only, accounts for over-cap stock and leads to a price without spending")
end

for _, batch in { 1, 5, 25 } do
	local root = instance("ScrollingFrame")
	ui.buildVillageTab(root, village, village.id)
	local rider = findText(root, "Crusaders ·")
	assert(string.find(rider.Text, "Berserkers × " .. batch .. " · Horses × " .. batch, 1, true), rider.Text)
	assert(not string.find(rider.Text, "Wood", 1, true), "cavalry still advertises resource spending")
	buttonIn(rider.Parent).Activated.callback()
	local sent = requests[#requests]
	assert(sent.kind == "recruit" and sent.villageId == "holding-50" and sent.troop == "lightCavalry" and sent.quantity == batch)
	assert(string.find(findText(root, "Black Knights ·").Text, "Templars × " .. batch, 1, true))
	local foot = findText(root, "Berserkers ·")
	assert(string.find(foot.Text, "Wood " .. (60 * batch), 1, true))
	buttonIn(findText(root, "Counts ·").Parent).Activated.callback()
	assert(requests[#requests].quantity == 1)
	findText(root, "Change").Activated.callback()
end
pass("x1/x5/x25 cavalry rows name actual consumed soldiers and horses; callbacks bind the secondary holding")

do
	local root = instance("ScrollingFrame")
	root.Parent = env.tablePanel
	local pending = { id = "test-2", villageId = village.id, building = "timber", targetLevel = 22,
		position = 2, cost = { wood = 200, stone = 300, iron = 155 } }
	village.resources = { wood = 199, stone = 400, iron = 150 }
	latest.snapshot.constructionJobs = { { villageId = village.id, building = "timber", targetLevel = 21, completesAt = "728" } }
	local quotes = { timber = { targetLevel = 23, cost = { wood = 777, stone = 88, iron = 99 } },
		hq = { problem = "No room for another floor." } }
	latest.snapshot.villageEconomy = { { villageId = "other", buildQuotes = {} }, { villageId = village.id, buildQuotes = quotes } }
	latest.snapshot.waitingConstructionJobs = { pending, { villageId = "other", building = "timber", targetLevel = 99 } }
	ui.buildVillageTab(root, village, village.id)
	assert(findText(root, "Paid · Timber Camp Lv 21") and env.panelRows[1].completesAt == 728)
	local waiting = findText(root, "Waiting · Timber Camp Lv 22")
	assert(waiting.Text:find("Wood 200") and waiting.Text:find("Still need 1 wood, 5 iron") and #env.panelRows == 1)
	assert(findText(root, "No room for another floor.").Name == "Note")
	local row = findText(root, "Timber Camp  Lv 20")
	assert(row.Text:find("Lv 20") and row.Text:find("2 orders") and row.Text:find("Lv 22") and not row.Text:find("Lv 99"))
	local button = buttonIn(row.Parent)
	assert(button.Text == "Queue Lv 23" and row.Text:find("Wood 777"))
	local count = #requests
	button.Activated.callback()
	assert(#requests == count+1 and requests[#requests].expectedLevel == 23 and requests[#requests].villageId == village.id)
	quotes.timber.targetLevel = 24
	button.Activated.callback()
	quotes.timber.targetLevel = 23
	root.Parent = nil
	button.Activated.callback()
	assert(#requests == count+1, "stale build was sent")
	latest.snapshot.constructionJobs, latest.snapshot.waitingConstructionJobs, latest.snapshot.villageEconomy = nil, nil, nil
	pass("construction rows show the last ordered level only for this holding")
end
-- The actual row constructors must reserve full-width wrapping text above
-- controls and grow vertically, at both required phone widths. Pixel wrapping
-- itself remains Roblox's job and must still be visually checked in Studio.
for _, viewport in { 320, 390 } do
	local panelWidth = math.min(340, viewport - 16)
	local root = instance("ScrollingFrame")
	local clicked = 0
	local row = ui.actionRow(root, 1, string.rep("Long recruitment cost ", 12), "Recruit", {}, function() clicked += 1 end)
	local label = row:FindFirstChild("Name")
	local button = buttonIn(row)
	local width = row.Size.X.Scale * panelWidth + row.Size.X.Offset - 16
	assert(width > 0 and label.Size.X.Scale == 1 and label.Size.X.Offset == 0)
	assert(label.TextWrapped and label.AutomaticSize == "Y" and row.AutomaticSize == "Y")
	assert(label.LayoutOrder < button.LayoutOrder and button.Size.Y.Offset >= 44)
	button.Activated.callback()
	local pair = ui.dualActionRow(root, 2, string.rep("Settlement name ", 10),
		{ label = "Scout", color = {}, onClick = function() clicked += 1 end },
		{ label = "Conquer", color = {}, onClick = function() clicked += 1 end })
	local actions = pair:FindFirstChild("Actions")
	assert(actions.Size.Y.Offset >= 44 and pair:FindFirstChild("Name").LayoutOrder < actions.LayoutOrder)
	for _, child in actions.children do
		assert(child.Size.X.Scale * width + child.Size.X.Offset >= 44)
		child.Activated.callback()
	end
	assert(clicked == 3)
end
pass("320px and 390px table rows wrap and grow above separate 44px action targets")

local warRoot = instance("ScrollingFrame")
ui.buildWarTab(warRoot, village, village.id)
local report = findText(warRoot, "Realm of Power: 1250 / 5000 (observed)")
assert(string.find(report.Text, "seen 2m ago", 1, true), "observed strength lost its age")
assert(report.TextWrapped and report.AutomaticSize == "Y" and report.Parent.AutomaticSize == "Y")
assert(string.find(ui.scoutPowerText({}), "not recorded", 1, true))
assert(string.find(ui.scoutPowerText({ observedRealmOfPower = 0, observedRealmOfPowerMax = 5000 }), "0 / 5000", 1, true))
pass("scout cards show observed hold/max and age; unknown data stays unknown and zero remains valid")

local myVillage = load("local myVillage\n" .. between(client, "myVillage = function", "local function villageById") .. "\nreturn myVillage",
	{ latest = latest, myKingdomId = env.myKingdomId, myCapital = function() return village end })
assert(myVillage("holding-50") == village)
village.kingdomId = "enemy"
assert(myVillage("holding-50") == nil, "an open table stayed bound to a lost village")
pass("a table loses its village binding when ownership changes")

-- Read-only reports work even after the player loses their last War Table.
local rb = require("@lune/roblox")
local Herald = load(fs.readFile("roblox/src/client/Herald.luau"), {
	Instance = {new = instance}, Enum = rb.Enum, Color3 = rb.Color3,
	UDim = rb.UDim, UDim2 = rb.UDim2, Vector2 = rb.Vector2,
})
local playerGui = instance("ScreenGui")
local readable = true
local panelApi = Herald.new(playerGui, function() return readable end, tostring, env.ageText)
local panel, badge = playerGui:FindFirstChild("Herald"), panelApi.badge
local body = panel:FindFirstChild("Reports")
local function click(control)
	assert(control.Size.Y.Offset >= 44, "small touch target " .. control.Name)
	control.Activated.callback()
end
local function content()
	local rows = {}
	for _, obj in body.children do
		if obj.Text then
			assert(obj.TextWrapped and obj.AutomaticSize == rb.Enum.AutomaticSize.Y)
			table.insert(rows, obj.Text)
		end
	end
	return table.concat(rows, "\n")
end
local function contains(text) return content():find(text, 1, true) ~= nil end
local home = {id = "a", name = "Stone End", kingdomId = "mine"}
local state = {
	kingdom = { id = "mine" }, world = { villages = {home, {id = "b", name = "Marsh", kingdomId = "other"}} },
	constructionJobs = {{building = "hq", targetLevel = 3, villageId = "a", startedAt = 1, completesAt = 50}},
	recruitmentJobs = {{troop = "axe", quantity = 5, villageId = "a", startedAt = 2, completesAt = 30}},
	researchJobs = {{kingdomId = "mine", troop = "axe", targetLevel = 7, startedAt = 1, completesAt = 24}},
	marches = {
		{kingdomId = "mine", status = "returning", departedAt = 1, arrivesAt = 21, fromVillageId = "a"},
		{kingdomId = "mine", status = "outbound", kind = "scout", departedAt = 1, arrivesAt = 42, targetVillageId = "b"},
		{kingdomId = "other", status = "awaiting_battle", targetVillageId = "a"},
		{kingdomId = "mine", status = "complete", loot = { wood = 9999 }},
	},
	notifications = {{kind = "march", message = "Delivered 15 wood, 26 stone and 2 iron.", createdAt = "t"}},
}
local function refresh(time)
	local entries, owns = Herald.orders(state, Buildings, function(v) return v end)
	panelApi.update(state, entries, owns, time, readable)
end
badge.Size, badge.Visible = rb.UDim2.fromOffset(84, 44), true
panelApi.layout(314, 84, 308, 630)
refresh(20)
assert(panel.Size.X.Offset == 308 and panel.Position.X.Offset == 6)
assert(not panel.Visible and badge.Text == "Orders 5\n1")
click(badge)
assert(panel.Visible and contains("Army returning to Stone End") and contains("Research") and contains("Train 5"))
assert(contains("Lv 3") and contains("Scouts → Marsh") and not contains("at the walls"))
panelApi.tick(21)
assert(contains("Checking") and not contains("Delivered"), "deadline was confused with a receipt")
click(panel:FindFirstChild("Recent"))
assert(contains("Delivered 15 wood") and contains("2m ago") and not contains("9999"))
body.CanvasPosition = rb.Vector2.new(0, 57)
refresh(22)
assert(body.CanvasPosition.Y == 57 and contains("Delivered 15 wood"))
pass("reports separate receipts from timers, honor private orders and retain the reader's place")
state.waitingConstructionJobs = {
	{ id = "later", villageId = "a", building = "timber", targetLevel = 3,
		position = 2, cost = { wood = 90, stone = 110, iron = 70 } },
	{ id = "first", villageId = "a", building = "timber", targetLevel = 2,
		position = 1, cost = { wood = 75, stone = 90, iron = 60 } },
	{ id = "rival", villageId = "b", building = "smithy", targetLevel = 7,
		position = 1, cost = { wood = 999, stone = 999, iron = 999 } },
}
refresh(22)
assert(badge.Text == "Orders 7"..string.char(10).."Checking")
click(panel:FindFirstChild("Active"))
assert(contains("Waiting 1") and contains("Waiting 2") and contains("Wood 75") and contains("Iron 60"))
assert(not contains("999") and not contains("Smithy"))
assert(content():find("Waiting 1") < content():find("Waiting 2"))
state.constructionJobs, state.recruitmentJobs, state.researchJobs, state.marches = {}, {}, {}, {}
refresh(23)
assert(badge.Text == "Orders 2"..string.char(10).."Waiting")
assert(not contains("At the walls") and not contains("Checking") and not contains("No active timers"))
state.waitingConstructionJobs = nil
click(panel:FindFirstChild("Recent"))
pass("waiting construction stays private, preserves queue order and has no false deadline")
home.kingdomId = "other"
state.researchJobs, state.marches = {}, {{kingdomId = "mine", status = "complete", loot = {wood = 9999}}}
state.notifications = {{kind = "march", message = "The troops were lost.", createdAt = "t"}}
refresh(30)
assert(badge.Text == "Reports" and contains("no settlement") and contains("troops were lost"))
assert(not contains("Delivered") and not contains("9999"))
click(panel:FindFirstChild("Active"))
assert(contains("No active timers") and not contains("Train 5"))
click(panel:FindFirstChild("Close"))
assert(not panel.Visible)
click(badge)
assert(contains("troops were lost"))
state.kingdom, state.notifications = {id = "different"}, {}
refresh(35)
assert(not panel.Visible and content() == "")
click(badge)
assert(contains("No reports yet") and not contains("troops were lost"))
readable = false
refresh(36)
click(badge)
assert(not panel.Visible and content() == "" and badge.Text == "Offline")
readable = true
refresh(37)
click(badge)
assert(panel.Visible and badge.Text == "Reports")
badge.Visible = false
panelApi.layout(314, 84, 308, 630)
assert(not panel.Visible)
pass("reports survive loss of every city and clear on disconnection or identity change")
assert(client:find('herald.update(snapshot, entries, hasCity, nowServerSeconds(), latest.status == "online")', 1, true))
assert(client:find("if battleCall.Visible then herald.close() end", 1, true))
print("---- " .. scenarios .. " client audit scenarios passed (runtime stubs, not visual proof) ----")
