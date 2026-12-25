--!strict
-- Use real Roblox GUI properties and datatypes. Lune has no input service,
-- so only Activated is supplied by a stand-in. This is not a device render.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local handlers, proxies, originals = {}, {}, {}
local function instance(kind)
	local item = r.Instance.new(kind)
	local node = setmetatable({}, {
		__index = function(_, key)
			if key == "Activated" then
				assert(kind == "TextButton" and not handlers[item])
				return { Connect = function(_, callback) handlers[item] = callback end }
			end
			local value = item[key]
			return proxies[value] or value
		end,
		__newindex = function(_, key, value) item[key] = originals[value] or value end,
	})
	proxies[item], originals[node] = node, item
	return node
end
local map = luau.load(fs.readFile("roblox/src/client/WinterMap.luau"), { environment = {
	Instance = { new = instance }, Vector2 = r.Vector2, UDim = r.UDim, UDim2 = r.UDim2,
	Color3 = r.Color3, ColorSequence = r.ColorSequence, Enum = r.Enum,
} })()
local ids = { "west", "center", "east" }
local names = { "OAK", "FORT", "ARCH" }
local function test(width: number, rain: boolean)
	local frame = r.Instance.new("Frame")
	frame.Size, frame.ZIndex = r.UDim2.fromOffset(width, 160), 6
	local unrelated = r.Instance.new("UIStroke")
	unrelated.Parent = frame
	local choices = {}
	local function choose(id) table.insert(choices, id) end
	local function mount(picked: string?)
		map.mount(frame, rain, picked, choose)
		assert(#frame:GetChildren() == 2 and unrelated.Parent == frame)
		local root = frame.WinterMap
		assert(root.Size == r.UDim2.fromScale(1, 1) and root.ZIndex == 6)
		local function bounds(node)
			local size, pos, anchor = node.Size, node.Position, node.AnchorPoint
			local w, h = size.X.Scale * width + size.X.Offset, size.Y.Scale * 160 + size.Y.Offset
			local x, y = pos.X.Scale * width + pos.X.Offset - anchor.X * w, pos.Y.Scale * 160 + pos.Y.Offset - anchor.Y * h
			assert(x >= 0 and y >= 0 and x + w <= width and y + h <= 160, "off-map " .. node.Name)
			return x, y, w, h
		end
		local buttons, stones, marks = 0, 0, 0
		for _, child in root:GetDescendants() do
			if child:IsA("TextButton") then buttons += 1 end
			if child.Name == "SteppingStone" then
				local x, y, w, h = bounds(child)
				assert(x > width / 3 and x + w < 2 * width / 3 and y > 30 and y + h < 57)
				stones += 1
			end
			if child.Name == "Direction" then
				local _, y, w, h = bounds(child)
				local radius = math.sqrt(w * w + h * h) / 2
				assert(y + h / 2 - radius > 119 and y + h / 2 + radius < 130, "arrow clips choice or beacon")
			end
			if child.Name == "Selected" then marks += 1 end
			if child:IsA("GuiObject") then
				assert(child.ZIndex >= 6)
				if child.Parent == root then bounds(child) end
			end
		end
		assert(buttons == (if picked then 0 else 3) and marks == (if picked then 1 else 0))
		assert(stones == (if rain then 0 else 3))
		local flood = root:FindFirstChild("FloodedStones")
		assert((flood ~= nil) == rain)
		if flood then
			local x, y, w, h = bounds(flood)
			assert(x > width / 3 and x + w < 2 * width / 3 and y > 30 and y + h < 57)
			assert(flood.FLOOD.Text == "FLOOD")
		end
		assert(root.RoundTable.Carving and root.PendragonBeacon.Flame)
		assert(root.west.Hollow and root.center.Rampart and root.east.Archway)
		for _, endpoint in { root.RoundTable, root.PendragonBeacon } do
			local left, _, w = bounds(endpoint)
			assert(math.abs(left + w / 2 - width / 2) < 0.1)
		end
		local last = -8
		for i, id in ids do
			local face = root[id]
			local x, y, w, h = bounds(face)
			assert(w >= 44 and h >= 44 and x >= last + 8 and y >= 60 and y + h <= 116)
			last = x + w
			assert(face.Text == names[i] and face.TextSize >= 14)
			if not picked then assert(handlers[face] and face.SelectionOrder == i) end
			local north, south = root[id .. "North"], root[id .. "South"]
			local nx, ny, nw, nh = bounds(north)
			local sx, sy, sw, sh = bounds(south)
			assert(math.abs(nx + nw / 2 - (x + w / 2)) < 0.1 and math.abs(sx - nx) < 0.1)
			assert(ny == 17 and sy == 88 and ny + nh == sy and sy + sh == 143 and sw == nw)
			assert((face:FindFirstChild("Selected") ~= nil) == (picked == id))
			if picked == id then assert(nw > 3) end
			local turns = 0
			for _, child in root:GetChildren() do
				if child.Name ~= id .. "Turn" then continue end
				turns += 1
				local left, top, length, depth = bounds(child)
				assert(math.abs(left - math.min(width / 2, nx + nw / 2)) < 0.1 and math.abs(length - width / 3) < 0.1)
				assert(top + depth / 2 == 17 or top + depth / 2 == 143)
			end
			assert(turns == (if id == "center" then 0 else 2))
		end
		return root
	end
	local stale = handlers[mount(nil).west]
	for index, id in ids do
		local root = mount(nil)
		stale()
		assert(#choices == index - 1, "remount accepted an obsolete tap")
		handlers[root[id]]()
		handlers[root[ids[index % 3 + 1]]]()
		assert(#choices == index and choices[index] == id, "wrong or duplicate route")
		mount(id)
		assert(#choices == index, "selection preview auto-played")
	end
	frame:Destroy()
end
for _, width in { 268, 292, 338, 432 } do
	test(width, false)
	test(width, true)
	print("PASS  " .. width .. "px private winter map, dry and rain, routes, one-shot choices and remounts")
end

local review = require("./winter-review")
local sheet = review(function()
	local frame = r.Instance.new("Frame")
	frame.Size, frame.ZIndex = r.UDim2.fromOffset(268, 160), 6
	return frame
end, map.mount, require("../src/client/WinterMemory"))
local file = "docs/verification/winter-road.svg"
if require("@lune/process").args[1] == "--write" then fs.writeFile(file, sheet) end
assert(fs.readFile(file):gsub("\r\n", "\n") == sheet, "Update the winter sheet using lune run roblox/scripts/winter-map-check.luau --write")
print("PASS  four map projections match the story")
