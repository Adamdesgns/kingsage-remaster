--!strict
-- Exercise the actual scene independently of the book or tournament simulation.
local fs, r = require("@lune/fs"), require("@lune/roblox")
local scene, handlers = require("./book-instance")("PennantScene")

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


for _, width in { 268, 292, 338, 432 } do
	local page = pageFrame(width)
	local peak = 0
	for _, stage in { "start", "marks", "contact", "finish", "stands" } do
		for _, hit in { true, false } do
			scene.mount(page, stage, hit)
			assert(not next(handlers) and #page:GetChildren() == 1)
			local root = page.PennantScene
			local rects, count = project(root, width)
			peak = math.max(peak, count)
			local pair = named(root, "Rider")
			assert(#pair == 2 and #named(root, "Pennant") == 3)
			for _, post in named(root, "Pennant") do
				assert(#named(post, "Mark") == (if stage == "marks" then 1 else 0))
			end
			assert(#named(root, "Spectator") == (if stage == "stands" then 8 else 0))
			local contact = stage == "contact" or stage == "stands"
			assert(#named(root, "Ribbon") == (if contact then (if hit then 2 else 1) else 0))
			for _, rider in pair do
				assert(#named(rider, "Leg") == 4 and #named(rider, "Rein") == 1)
				assert(#named(rider, "Lance") == (if contact then 0 else 1))
				assert(rects[rider.Rein].l < rects[rider.Grip].r and rects[rider.Rein].r > rects[rider.Grip].l)
			end
			if contact then
				local tips = named(root, "Tip")
				assert(#tips == 2)
				for i, lance in named(root, "Lance") do
					local grip = rects[pair[i].Grip]
					local tip = rects[tips[i]]
					assert(math.abs(rects[lance].x - (grip.x + tip.x) / 2) <= 0.5)
					assert(math.abs(rects[lance].y - (grip.y + tip.y) / 2) <= 0.5)
				end
				for _, ribbon in named(root, "Ribbon") do
					assert(rects[ribbon].y == rects[named(root, "Rail")[2]].y)
				end
				assert(rects[tips[1]].x ~= rects[tips[2]].x)
			end
		end
	end
	page:Destroy()
	print(string.format("PASS  %dpx tournament, both lanes, rider recovery and spectator view (%d frames max)", width, peak))
end

local marks = {
	'<svg xmlns="http://www.w3.org/2000/svg" width="1248" height="746" viewBox="0 0 624 373">',
	'<title>Kingsmarch | The Silver Pennant</title>',
	'<desc>Arthur in blue and Elin in red meet across the rail. Both catch a ribbon and ride clear.</desc>',
	'<rect width="624" height="373" fill="#101B25"/>',
	'<g font-family="DejaVu Sans, sans-serif" font-weight="bold">',
}
local text, visit = require("./book-art")(marks)
local cream, green, gold = "FFF3D8", "9DE0C9", "FFCA71"
text(30, 32, 11, gold, "KINGSMARCH     /     MERLIN’S BOOK")
text(30, 69, 27, cream, "The Silver Pennant")
text(594, 65, 11, green, "268 PX    /    SCENE PROJECTION", "end")
local function panel(x, title, stage, caption)
	local frame = pageFrame(268)
	scene.mount(frame, stage, true)
	text(x, 109, 15, cream, title)
	visit(frame.PennantScene, x, 123, 268, 142)
	text(x, 287, 12, green, "Arthur   1     ·     Elin   1")
	text(x, 310, 12, cream, caption)
	frame:Destroy()
end
panel(30, "At the rail", "contact", "Both lances catch a ribbon.")
panel(326, "Riding clear", "finish", "The riders lift their lances.")
text(30, 350, 11, "B8C5CB", "Projected from the private lesson. Check the rail and sightlines in Studio.")
table.insert(marks, "</g></svg>")
local sheet = table.concat(marks, "\n") .. "\n"
local file = "docs/verification/silver-pennant.svg"
if require("@lune/process").args[1] == "--write" then fs.writeFile(file, sheet) end
assert(fs.readFile(file):gsub("\r\n", "\n") == sheet, "Refresh the artwork with lune run roblox/scripts/pennant-scene-check.luau --write")
print("PASS  both tourney illustrations match the projected scene")
