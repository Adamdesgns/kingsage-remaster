--!strict
local fs, r = require("@lune/fs"), require("@lune/roblox")
local lake, handlers = require("./book-instance")("LakeScene")
local function project(root, width: number)
	local items, groups = {}, {}
	local function visit(node, x, y, w, h)
		local p, s, a = node.Position, node.Size, node.AnchorPoint
		local nw, nh = s.X.Scale * w + s.X.Offset, s.Y.Scale * h + s.Y.Offset
		local nx, ny = x + p.X.Scale * w + p.X.Offset - a.X * nw, y + p.Y.Scale * h + p.Y.Offset - a.Y * nh
		local radians = math.rad(node.Rotation)
		local u, v = math.abs(math.sin(radians)), math.abs(math.cos(radians))
		local dx, dy = (nw * v + nh * u) / 2, (nh * v + nw * u) / 2
		local cx, cy = nx + nw / 2, ny + nh / 2
		assert(cx >= dx - 0.01 and cy >= dy - 0.01 and cx + dx <= width + 0.01 and cy + dy <= 142.01,
			string.format("%s clipped at %d", node.Name, width))
		local rect = { node = node, x = nx, y = ny, w = nw, h = nh, cx = cx, cy = cy }
		table.insert(items, rect)
		groups[node.Name] = groups[node.Name] or {}
		table.insert(groups[node.Name], rect)
		for _, child in node:GetChildren() do
			if child:IsA("GuiObject") then visit(child, nx, ny, nw, nh) end
		end
	end
	visit(root, 0, 0, width, 142)
	return groups, items
end

local function test(width: number)
	local parent = r.Instance.new("Frame")
	parent.Size, parent.ZIndex = r.UDim2.fromOffset(width, 142), 6
	local other = r.Instance.new("UIStroke")
	other.Parent = parent
	local calls = {}
	local function choose(id) table.insert(calls, id) end
	local function draw(repaired, allow, mended, dry)
		lake.mount(parent, repaired, if allow then choose else nil, mended, dry)
		assert(other.Parent == parent and #parent:GetChildren() == 2)
		local scene = parent.LakeScene
		local g, items = project(scene, width)
		local buttons = 0
		for _, frame in items do
			assert(frame.node.ZIndex >= 6 and frame.node.ZIndex <= 8)
			if frame.node:IsA("GuiButton") then buttons += 1 end
		end
		assert(buttons == (if allow then 2 else 0) and #items < 190)
		assert(g.HighWater[1].y + g.HighWater[1].h < g.Pommel[1].y and g.Pommel[1].y < g.SwordCut[1].y)
		assert(g.SwordCut[1].cx == g.HighWater[1].cx and g.HighWater[1].w >= 26)
		assert(g.MillWall[1].cx < g.Well[1].cx and g.Well[1].cx < g.MarkerStone[1].cx)
		assert(g.FloodedWell and g.Overflow and g.Pool and g.Waterwheel)
		if mended then
			assert(not g.Breach and not g.Leak and not g.Crack and #g.NewStone == 4 and g.Seal)
		else
			assert(g.Breach and g.Leak and g.Splash and not g.NewStone)
		end
		if repaired then
			local deck = g.BridgeDeck[1]
			assert(deck.x < g.WestBank[1].w and deck.x + deck.w > g.EastBank[1].x)
			assert(#g.Pier == 4 and #g.Keystone == 3 and #g.Lamp == 4)
			assert(not g.SubmergedStone and not g.ExposedStone)
		elseif dry then
			assert(not g.BridgeDeck and not g.Wash and #g.ExposedStone == 6)
			for i, top in g.DryTop do assert(top.y + top.h < g.Foam[i].y) end
		else
			assert(not g.BridgeDeck and not g.ExposedStone and #g.SubmergedStone == 6)
			for i, stone in g.SubmergedStone do
				assert(stone.cx > g.WestBank[1].w and stone.cx < g.EastBank[1].x)
				assert(g.Wash[i].cy == stone.cy and g.Wash[i].w > stone.w)
			end
		end
		if allow then
			local wall, bridge = g.wall[1], g.bridge[1]
			assert(wall.x + wall.w < bridge.x and wall.node.Text == "Wall" and bridge.node.Text == "Bridge")
			for _, hit in { wall, bridge } do
				assert(hit.w >= 44 and hit.h >= 44 and hit.node.TextSize >= 14 and handlers[hit.node])
				local target = if hit == wall then g.MillWall[1] else g.SubmergedStone[1]
				assert(hit.x <= target.x and hit.x + hit.w >= target.x + target.w and hit.y <= target.y)
				assert(hit.y + hit.h >= target.y + target.h)
			end
		end
		return scene
	end
	local stale = handlers[draw(false, true).wall]
	draw(false, false)
	stale()
	assert(#calls == 0, "a retired choice fired")
	for i, id in { "wall", "bridge" } do
		local scene = draw(false, true, false, false)
		assert(#calls == i - 1, "mount chose automatically")
		handlers[scene[id]]()
		handlers[scene.bridge]()
		handlers[scene.wall]()
		assert(#calls == i and calls[i] == id)
	end
	draw(false, false, true)
	draw(true, false, false, false)
	draw(false, false, true, true)
	draw(false, false)
	parent:Destroy()
end

for _, width in { 268, 292, 338, 432 } do
	test(width)
	print("PASS  " .. width .. "px lake, mill, high water, bridge, dry and submerged stones, one choice and remount")
end

-- Play the real choices and project the two endings at phone width.
local story = require("../src/client/LakeMemory").begin()
local marks = {
	'<svg xmlns="http://www.w3.org/2000/svg" width="1248" height="746" viewBox="0 0 624 373">',
	'<title>Kingsmarch | The Lake’s Debt</title>',
	'<desc>The same river with a finished bridge, then dry stepping stones beside a repaired mill.</desc>',
	'<rect width="624" height="373" fill="#101B25"/>',
	'<g font-family="DejaVu Sans, sans-serif" font-weight="bold">',
}
local text, visit = require("./book-art")(marks)
local cream, green, gold = "FFF3D8", "9DE0C9", "FFCA71"
text(30, 32, 11, gold, "KINGSMARCH     /     MERLIN’S BOOK")
text(30, 69, 27, cream, "The Lake’s Debt")
text(594, 65, 11, green, "268 PX    /    SCENE PROJECTION", "end")
local function panel(x: number, title: string, caption: string)
	local frame = r.Instance.new("Frame")
	frame.Size, frame.ZIndex = r.UDim2.fromOffset(268, 142), 6
	local page = story.page()
	lake.mount(frame, page.repaired, nil, page.mended, page.dryCrossing)
	text(x, 109, 15, cream, title)
	visit(frame.LakeScene, x, 123, 268, 142)
	text(x, 287, 12, green, "North   " .. page.north .. "   ·   South   " .. page.south)
	text(x, 310, 12, cream, caption)
	frame:Destroy()
end
assert(story.choose("waterSight") and story.choose("bridge"))
panel(30, "01   Build the bridge", "Both riders beat the flood.")
assert(story.choose("later") and story.choose("waterSight") and story.choose("wall"))
panel(326, "02   Mend the mill wall", "The north rider crosses after the flood.")
text(30, 350, 11, "B8C5CB", "Projected from the client. Check light, type and touch targets in Studio.")
table.insert(marks, "</g></svg>")
local sheet = table.concat(marks, "\n") .. "\n"
local file = "docs/verification/lakes-debt.svg"
if require("@lune/process").args[1] == "--write" then fs.writeFile(file, sheet) end
assert(fs.readFile(file):gsub("\r\n", "\n") == sheet, "Update the lake sheet using lune run roblox/scripts/lake-scene-check.luau --write")
print("PASS  both lake endings match the projected scene")
