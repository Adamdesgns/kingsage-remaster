--!strict
-- Drive both stories and the ViewportFrame, including the exact-bell
-- boundary. Projection is geometric and does not simulate phone rendering.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local story = require("../src/client/MerlinStory")
local fixture = {
	version = 1, ferryMs = 30000, chainMs = 15000,
	road = { arrivalMs = 25000, spottedMs = 6250 },
	woods = { arrivalMs = 34000, spottedMs = 22000 },
}
local reduced = { ReducedMotionEnabled = false }
local tick
local services = { GuiService = reduced, RunService = { Heartbeat = { Connect = function(_, fn)
	assert(not tick, "a prior leaf is still playing")
	tick = fn
	return { Disconnect = function() tick = nil end }
end } } }
local file = "roblox/src/client/CrossingVision.luau"
local vision = luau.load(fs.readFile(file), { debugName = file, environment = {
	game = { GetService = function(_, name) return assert(services[name], name) end },
	UDim2 = r.UDim2, CFrame = r.CFrame, Color3 = r.Color3, Vector3 = r.Vector3, Enum = r.Enum, Instance = r.Instance,
} })()
local function draw(page, width, onPage)
	local parent = r.Instance.new("Frame")
	parent.ZIndex, parent.Parent = 6, r.Instance.new("Folder")
	assert(vision.mount(parent, page, width, onPage))
	local view = parent.CrossingVision
	assert(view:IsA("ViewportFrame") and not view.Active)
	return parent,view
end
local function check(view, width, aboard)
	local height = math.clamp(math.floor(width*0.43),76,118)
	local camera = view:FindFirstChildOfClass("Camera")
	local focal = height / 2 / math.tan(math.rad(camera.FieldOfView / 2))
	local guards, count = 0,0
	local boat = view:FindFirstChild("Deck")
	for _, p in view:GetChildren() do
		if p == camera then continue end
		assert(p:IsA("BasePart") and p.Anchored and not p.CanCollide and not p.CanQuery and not p.CanTouch)
		count += 1
		if p.Name == "Guard" then
			guards += 1
			local x = p.CFrame.X
			if boat and aboard then
				assert(math.abs(x - boat.CFrame.X) < 1 and math.abs(p.CFrame.Z) < 1)
			elseif aboard ~= nil then
				assert(if aboard then x > 1.4 else x < 0)
			end
		elseif p.Name == "Chain" and aboard ~= nil then
			assert(p.CFrame.Y > 1.6)
		end
		for x = -1,1,2 do for y = -1,1,2 do for z = -1,1,2 do
			local at = p.CFrame:PointToWorldSpace(p.Size * r.Vector3.new(x,y,z) / 2)
			local eye = camera.CFrame:PointToObjectSpace(at)
			assert(eye.Z < 0 and math.abs(focal*eye.X/eye.Z)<width/2
				and math.abs(focal*eye.Y/eye.Z)<height/2, p.Name.." clipped at "..width)
		end end end
	end
	assert(guards == 12 and count <= 56)
	if boat and aboard ~= nil then assert(boat.CFrame.X > 5) end
end
local function play(page, width, early)
	local parent, view = draw(page,width)
	assert(tick)
	check(view,width,nil)
	tick(0.9)
	check(view,width,nil)
	tick(3)
	assert(not tick)
	check(view,width,early)
	parent:Destroy()
end
for _, width in { 176, 268, 338, 432 } do
	local reader = assert(story.begin(fixture, width ~= 338))
	if width ~= 338 then assert(reader.choose("secondSight")) end
	assert(not reader.page().vision and reader.choose("woods"))
	play(reader.page(),width,false)
	assert(reader.choose("compare"))
	play(reader.page(),width,true)
	assert(reader.choose("next") and reader.choose("road"))
	play(reader.page(),width,false)
	assert(reader.choose("compare"))
	play(reader.page(),width,true)
end
print("PASS  all twelve guards, four outcomes, real story clocks and four projected widths")
local tied = table.clone(fixture)
tied.ferryMs, tied.chainMs = 34000, 18750
local book = assert(story.begin(tied,false))
assert(book.choose("woods"))
play(book.page(),268,false)
assert(book.choose("compare") and book.choose("next") and book.choose("road"))
play(book.page(),268,false)
local parent, view = draw(book.page(),268)
parent.Parent = nil
tick(0.5)
assert(not tick)
parent:Destroy()
local reading = false
local _, waiting = draw(book.page(),268,function() return reading end)
local guard = waiting.Guard.CFrame
tick(6)
assert(tick and waiting.Guard.CFrame == guard, "replay ended before scroll")
reading = true
tick(0.9)
assert(tick and waiting.Guard.CFrame ~= guard)
reduced.ReducedMotionEnabled = true
tick(0.01)
assert(not tick)
check(waiting,268,false)
local _, still = draw(book.page(),268)
assert(not tick)
check(still,268,false)
local empty = r.Instance.new("Frame")
assert(not vision.mount(empty,{},268) and not vision.mount(empty,book.page(),120))
local bad = book.page()
bad.vision.used = 0/0
assert(not vision.mount(empty,bad,268) and #empty:GetChildren() == 0)
print("PASS  both exact bell ties stay ashore, interrupted leaf, reduced motion and malformed page")
