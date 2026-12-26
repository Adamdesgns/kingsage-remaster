--!strict
-- Drive both stories, including a refused early visit and the reveal
-- at the oar. Projection is geometric. All input and time are simulated.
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
local file = "roblox/src/client/ChairVision.luau"
local vision = luau.load(fs.readFile(file), { debugName = file, environment = {
	game = { GetService = function(_, name) return assert(services[name], name) end },
	UDim2 = r.UDim2, CFrame = r.CFrame, Color3 = r.Color3, Vector3 = r.Vector3, Enum = r.Enum, Instance = r.Instance,
} })()
local function draw(page, width, onPage)
	local parent = r.Instance.new("Frame")
	parent.ZIndex, parent.Parent = 6, r.Instance.new("Folder")
	assert(vision.mount(parent, page, width, onPage))
	local view = parent.ChairVision
	assert(view:IsA("ViewportFrame") and not view.Active)
	return parent,view
end
local function reveal(carving)
	local book = assert(story.begin(fixture,carving))
	local function hidden()
		local page = book.page()
		assert(not page.chair and not vision.mount(r.Instance.new("Frame"),page,320))
	end
	hidden()
	if carving then assert(book.choose("secondSight")); hidden() end
	assert(book.choose("woods") and not book.choose("next")); hidden()
	assert(book.choose("compare")); hidden()
	assert(book.choose("next")); hidden()
	assert(book.choose("road") and not book.choose("next")); hidden()
	assert(book.choose("compare")); hidden()
	assert(book.choose("next"))
	local ending = book.page()
	assert(ending.chair and ending.secondSight == carving)
	assert(book.choose("again"))
	hidden()
	return ending
end
local function inspect(view,width)
	local count, cups, rays = 0,0,0
	local height = math.clamp(math.floor(width * 0.43),76,152)
	local camera = view:FindFirstChildOfClass("Camera")
	local focal = height * 0.5 / math.tan(math.rad(camera.FieldOfView / 2))
	local function project(p)
		local q = camera.CFrame:PointToObjectSpace(p)
		assert(q.Z < 0)
		return width*0.5-q.X*focal/q.Z, height*0.5+q.Y*focal/q.Z
	end
	for _, bit in view:GetChildren() do
		if bit == camera then continue end
		assert(bit:IsA("Part") and bit.Anchored and not bit.CanCollide and not bit.CanTouch and not bit.CanQuery)
		count += 1
		if bit.Name == "GuardCup" then cups += 1 end
		if bit.Name == "Ray" then rays += 1 end
		if table.find({"Point","Boot","Blade","OarSun","FrontLeg","Post","KingsHand","Face","GuardCup","RhysCup","Sun"},bit.Name) then
			for x=-1,1,2 do for y=-1,1,2 do for z=-1,1,2 do
				local p = bit.CFrame:PointToWorldSpace(r.Vector3.new(x,y,z)*bit.Size*0.5)
				local u,w = project(p)
				assert(u > 0 and u < width and w > 0 and w < height, bit.Name.." missing from "..width.." frame: "..u.."/"..w)
			end end end
		end
	end
	assert(cups == 12 and rays == 4 and count <= 96)
	local function endAt(bit,sign) return bit.CFrame:PointToWorldSpace(r.Vector3.new(sign*bit.Size.X/2,0,0)) end
	local top, cuff = view.Upper, view.Cuff
	assert(math.abs(top.Size.X - 0.94) < 0.001 and math.abs(cuff.Size.X - 0.94) < 0.001,"elastic arm")
	assert((endAt(top,1)-endAt(cuff,-1)).Magnitude < 0.002, "elbow opened")
	assert((endAt(cuff,1)-view.KingsHand.CFrame.Position).Magnitude < 0.002, "hand left sleeve")
	assert((view.KingsHand.CFrame.Position - view.Seat.CFrame.Position - r.Vector3.new(0.641,1.667,0.55)).Magnitude < 0.002, "hand left chair")
	assert(view.Post.CFrame.Z - 0.1 > 3.56, "chair through table")
	assert(math.abs(view.FrontLeg.CFrame.Y-view.FrontLeg.Size.Y/2-0.02)<0.001, "chair above runner")
end
local hall, shore = reveal(false), reveal(true)
assert(not vision.mount(r.Instance.new("Frame"),hall,175))
for _,width in {176,248,288,328,432} do
	local parent,view = draw(if width%3==0 then hall else shore,width)
	local start, still = view.Seat.CFrame, view.Cap.CFrame
	local old = start.Z
	local bowed = false
	inspect(view,width)
	for i=1,54 do
		assert(tick)(1/24)
		inspect(view,width)
		local z = view.Seat.CFrame.Z
		assert(z >= old-0.001 and z-old < 0.08)
		if z > old + 0.001 then assert(view.RhysCup.CFrame.Z < z) end
		if view.Cap.CFrame ~= still then bowed = true end
		old = z
	end
	assert(not tick and bowed and (view.Cap.CFrame.Position-still.Position).Magnitude < 0.001)
	assert(math.abs(old - start.Z - 1.34) < 0.001)
	parent:Destroy()
end
print("PASS  both endings only after two correct decisions, twelve cups and one for Rhys, framing, grip and nod across five sizes")
local reading = false
local parent, view = draw(shore,288,function() return reading end)
local parked = view.Seat.CFrame
assert(tick)(6)
assert(tick and view.Seat.CFrame == parked, "chair performed while offscreen")
reading = true
assert(tick)(0.82)
local moving = view.Seat.CFrame
assert(tick and moving.Z > parked.Z)
reading = false
assert(tick)(10)
assert(tick and moving == view.Seat.CFrame, "chair moved under another page")

parent.Parent = nil
assert(tick)(0.3)
assert(not tick)
parent,view = draw(hall,288)
assert(tick)(0.34)
reduced.ReducedMotionEnabled = true
assert(tick)(0.01)
assert(not tick and math.abs(view.Seat.CFrame.Z-4.65) < 0.001)
local final = view.Seat.CFrame
local _,still = draw(shore,288)
assert(not tick and still.Seat.CFrame == final)
print("PASS  removal during playback, interrupted motion and immediate still pose")
