--!strict
-- Exercise the actual scene independently of the book or market simulation.
local fs, r = require("@lune/fs"), require("@lune/roblox")
local scene, handlers = require("./book-instance")("StableScene")

local function pageFrame(width: number)
	local frame = r.Instance.new("Frame")
	frame.Size, frame.ZIndex = r.UDim2.fromOffset(width, 142), 6
	return frame
end

local function project(root, width)
	local rects, count = {}, 0
	local function visit(node, x, y, w, h)
		assert(node:IsA("Frame") and node.ZIndex == 6, "the picture must not intercept a choice")
		local p, s, a = node.Position, node.Size, node.AnchorPoint
		local nw, nh = s.X.Scale * w + s.X.Offset, s.Y.Scale * h + s.Y.Offset
		local left = x + p.X.Scale * w + p.X.Offset - a.X * nw
		local top = y + p.Y.Scale * h + p.Y.Offset - a.Y * nh
		local cx, cy = left + nw / 2, top + nh / 2
		local angle = math.rad(node.Rotation)
		local u, v = math.abs(math.sin(angle)), math.abs(math.cos(angle))
		local dx, dy = (nw * v + nh * u) / 2, (nh * v + nw * u) / 2
		assert(cx - dx >= -0.01 and cy - dy >= -0.01 and cx + dx <= width + 0.01 and cy + dy <= 142.01,
			string.format("%s clipped at %d", node.Name, width))
		rects[node] = { l = cx - dx, r = cx + dx, t = cy - dy, b = cy + dy, x = cx, y = cy }
		count += 1
		for _, child in node:GetChildren() do
			if child:IsA("GuiObject") then visit(child, left, top, nw, nh) end
		end
	end
	visit(root, 0, 0, width, 142)
	assert(count < 200, "picture exceeds its frame budget")
	return rects, count
end

local function named(parent, name)
	local matches = {}
	for _, item in parent:GetChildren() do
		if item.Name == name then table.insert(matches, item) end
	end
	return matches
end

local function test(width: number)
	local frame = pageFrame(width)
	local other = r.Instance.new("UIStroke")
	other.Parent = frame
	local peak = 0
	local function draw(home: number, ally: number, travelling: boolean)
		scene.mount(frame, home, ally, travelling)
		assert(not next(handlers) and #frame:GetChildren() == 2 and other.Parent == frame)
		local root = frame.StableScene
		local bounds, count = project(root, width)
		peak = math.max(peak, count)
		local left, right, saddle = root.Rowan, root.Elin, root.EmptySaddle
		assert(bounds[left].r < bounds[saddle].l and bounds[saddle].r < bounds[right].l)
		assert(saddle.Horn and saddle.Stirrup and saddle.Cantle)
		assert(saddle.Sprig.BackgroundColor3 == left.Sprig.BackgroundColor3)
		assert(saddle.Gate.BackgroundColor3 == right.Gate.BackgroundColor3)
		assert(saddle.Gate.BackgroundColor3 ~= saddle.Sprig.BackgroundColor3)
		assert(#named(saddle.Sprig, "Leaf") == 2 and #named(saddle.Gate, "Post") == 2)
		assert(bounds[saddle.Sprig].r < bounds[saddle.Gate].l)
		for _, mark in { saddle.Sprig, saddle.Gate } do
			assert(bounds[mark].r - bounds[mark].l >= 16 and bounds[mark].b < bounds[saddle.Stirrup].t)
		end
		local track = named(root, "Road")
		assert(#track >= 2 and bounds[track[1]].t < bounds[saddle].t and bounds[track[#track]].b == 142)
		local function checkHorses(parent, expected, dir)
			local horses = named(parent, "Horse")
			assert(#horses == expected, "wrong horse count in " .. parent.Name)
			for i, horse in horses do
				local eye = bounds[horse.Eye]
				assert(eye.l > bounds[parent].l and eye.r < bounds[parent].r)
				if dir then
					assert(eye.b < bounds[parent.Rail].t and bounds[horse.Ear].t >= bounds[parent.Lintel].b)
					assert((bounds[horse.Muzzle].x - eye.x) * dir > 7, "horse faces away from road")
				else
					assert(horse.Body and #named(horse, "Leg") == 4 and bounds[horse.Shadow].b < bounds[saddle.Horn].t)
				end
				if i > 1 then
					assert(bounds[horses[i - 1]].r < bounds[horse].l, "horses overlap")
					assert(horse.Neck.BackgroundColor3 ~= horses[i - 1].Neck.BackgroundColor3)
				end
			end
		end
		checkHorses(left, home, 1)
		checkHorses(right, ally, -1)
		local pair = root:FindFirstChild("RoadPair")
		if travelling and home == 0 and ally == 0 then
			assert(pair and bounds[pair].l > bounds[left].r and bounds[pair].r < bounds[right].l)
			checkHorses(pair, 2, nil)
		else
			assert(not pair, "the same pair appeared on the road and in a stall")
		end
	end
	for home = 0, 2 do
		for ally = 0, 2 do draw(home, ally, false) end
	end
	draw(2, 0, false)
	draw(0, 0, true)
	draw(0, 2, false)
	draw(1, 1, true)
	draw(0, 0, false)
	frame:Destroy()
	return peak
end

for _, width in { 268, 292, 338, 432 } do
	print(string.format("PASS  %dpx stables, nine count combinations, travel, both marks and remounts (%d frames max)", width, test(width)))
end

local marks = {
	'<svg xmlns="http://www.w3.org/2000/svg" width="1248" height="746" viewBox="0 0 624 373">',
	'<title>Kingsmarch | The Empty Saddle</title>',
	'<desc>A chestnut and a pale horse leave Rowan’s stable for Elin’s. The saddle bears the leaf and gate of both houses.</desc>',
	'<rect width="624" height="373" fill="#101B25"/>',
	'<g font-family="DejaVu Sans, sans-serif" font-weight="bold">',
}
local text, visit = require("./book-art")(marks)
local cream, green, gold = "FFF3D8", "9DE0C9", "FFCA71"
text(30, 32, 11, gold, "KINGSMARCH     /     MERLIN’S BOOK")
text(30, 69, 27, cream, "The Empty Saddle")
text(594, 65, 11, green, "268 PX    /    SCENE PROJECTION", "end")
local function panel(x, title, home, ally, caption)
	local frame = pageFrame(268)
	scene.mount(frame, home, ally, false)
	text(x, 109, 15, cream, title)
	visit(frame.StableScene, x, 123, 268, 142)
	text(x, 287, 12, green, string.format("Rowan   %d     ·     Elin   %d", home, ally))
	text(x, 310, 12, cream, caption)
	frame:Destroy()
end
panel(30, "01   At the mill", 2, 0, "Rowan’s leaf hangs over the pair.")
panel(326, "02   After delivery", 0, 2, "Elin’s gate marks their new stable.")
text(30, 350, 11, "B8C5CB", "Projected from the client. Check the two marks on the saddle in Studio.")
table.insert(marks, "</g></svg>")
local sheet = table.concat(marks, "\n") .. "\n"
local file = "docs/verification/empty-saddle.svg"
if require("@lune/process").args[1] == "--write" then fs.writeFile(file, sheet) end
assert(fs.readFile(file):gsub("\r\n", "\n") == sheet, "Refresh the stables with lune run roblox/scripts/stable-scene-check.luau --write")
print("PASS  both stable illustrations match the projected scene")
