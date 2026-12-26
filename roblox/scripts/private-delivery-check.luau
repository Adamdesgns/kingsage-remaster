--!strict
-- Model actual out-of-order parent/attribute/descendant events with one
-- deterministic frame queue. Real Studio replication still needs a device run.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local r = require("@lune/roblox")
local queue = {}
local module = luau.load(fs.readFile("roblox/src/client/PrivateDelivery.luau"), {
	environment = { task = { defer = function(callback) table.insert(queue, callback) end } },
})()
local function flush()
	local work = queue
	queue = {}
	for _, callback in work do callback() end
end
local function signal()
	local listeners = {}
	return {
		Connect = function(_, f)
			listeners[f] = true
			return { Disconnect = function() listeners[f] = nil end }
		end,
		fire = function(...)
			for f in listeners do f(...) end
		end,
	}
end
local gui, views, installs, revoked = {}, {}, 0, 0
local bind = module.new(47, gui, function(item)
	local copy = item.model:Clone()
	assert(copy:FindFirstChild("WarTable") and copy:FindFirstChild("SeatPrompt", true))
	views[copy:GetAttribute("VillageId")] = copy:GetAttribute("Publication")
	installs += 1
end, function(id)
	assert(views[id])
	views[id] = nil
	revoked += 1
end)
local function folder()
	local f = { Name = "SettlementDetailsPrivate", Parent = gui, ChildAdded = signal(),
		ChildRemoved = signal(), AncestryChanged = signal(), GetChildren = function() return {} end }
	bind(f)
	bind(f)
	return f
end
local scans = 0
local function send(f, id, revision, owner)
	local model = r.Instance.new("Model")
	model.Name = "SettlementDetail_" .. id
	for key, value in { VillageId = id, OwnerUserId = owner, Foreign = false, VisibilityLayer = "OwnerDetail",
		Publication = revision, PrivatePlayerGuiSource = true, PublishedDescendants = 3 } do
		model:SetAttribute(key, value)
	end
	local part = r.Instance.new("Part")
	part.Name, part.Parent = "Street", model
	local nameChange = signal()
	local item = { Name = model.Name, Parent = f, model = model, DescendantAdded = signal(), AttributeChanged = signal(),
		GetPropertyChangedSignal = function() return nameChange end,
		IsA = function(_, class) return class == "Model" end,
		GetAttribute = function(_, key) return model:GetAttribute(key) end,
		GetDescendants = function() scans += 1 return model:GetDescendants() end }
	f.ChildAdded.fire(item)
	return item
end
local function finish(item)
	local board = r.Instance.new("Model")
	board.Name, board.Parent = "WarTable", item.model
	local prompt = r.Instance.new("ProximityPrompt")
	prompt.Name, prompt.Parent = "SeatPrompt", board
	for _ = 1, 300 do item.DescendantAdded.fire(prompt) end
end
local function drop(item)
	local f = item.Parent
	item.Parent = nil
	f.ChildRemoved.fire(item)
end
local first = folder()
local late = send(first, "home", 1, 47)
flush()
assert(not views.home and scans == 1)
finish(late)
assert(#queue == 1)
flush()
assert(views.home == 1 and scans == 2 and installs == 1)
local incoming = send(first, "home", 2, 47)
flush()
assert(views.home == 1)
local second = folder()
local nextTown = send(second, "home", 3, 47)
finish(nextTown)
flush()
finish(incoming)
flush()
drop(late)
first.Parent = nil
first.AncestryChanged.fire()
assert(views.home == 3 and installs == 2 and revoked == 0)
print("PASS  late War Table, burst coalescing, superseded revision and old folder removal")

local partial = send(second, "hamlet", 4, 47)
partial.model:SetAttribute("Publication", nil)
finish(partial)
flush()
assert(not views.hamlet)
partial.model:SetAttribute("Publication", 4)
partial.AttributeChanged.fire("Publication")
flush()
assert(views.hamlet == 4)
local foreign = send(second, "enemy", 5, 51)
finish(foreign)
local revokedPending = send(second, "lost", 6, 47)
finish(revokedPending)
drop(revokedPending)
flush()
assert(not views.enemy and not views.lost and installs == 3)
drop(nextTown)
drop(foreign)
assert(not views.home and views.hamlet == 4 and revoked == 1)
local backdated = send(second, "home", 2, 47)
finish(backdated)
flush()
assert(not views.home and installs == 3)
local last = send(second, "home", 7, 47)
finish(last)
second.Parent = nil
second.AncestryChanged.fire()
flush()
assert(not next(views) and installs == 3 and revoked == 2)
print("PASS  attributes last, stale delivery, wrong owner, revoked queue, independent town and respawn cleanup")
