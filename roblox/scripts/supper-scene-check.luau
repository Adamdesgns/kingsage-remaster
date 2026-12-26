--!strict
-- Project the actual book art at four pane sizes. The story supplies each
-- outcome, including opposite results for the same post on different nights.
local fs, r = require("@lune/fs"), require("@lune/roblox")
local scene, handlers = require("./book-instance")("SupperScene")
local memory = require("../src/client/SupperMemory")
local guest = require("../src/client/GuestMemory")

local function pageFrame(width: number)
	local frame = r.Instance.new("Frame")
	frame.Size, frame.ZIndex = r.UDim2.fromOffset(width, 142), 6
	return frame
end

local function project(root, width)
	local groups, count = {}, 0
	local function visit(node, x, y, w, h)
		assert((node:IsA("Frame") and node.ZIndex == 6) or (node:IsA("TextLabel") and (node.Name == "GuestName" or node.Name == "Maker") and node.ZIndex == 7),
			"the picture must not intercept a choice")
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
		groups[node.Name] = groups[node.Name] or {}
		table.insert(groups[node.Name], { l = cx - dx, r = cx + dx, t = cy - dy, b = cy + dy, x = cx, y = cy,
			angle = angle, height = nh, text = if node:IsA("TextLabel") then node.Text else nil })
		count += 1
		for _, child in node:GetChildren() do
			if child:IsA("GuiObject") then visit(child, left, top, nw, nh) end
		end
	end
	visit(root, 0, 0, width, 142)
	assert(count < 200, "picture exceeds its frame budget")
	return groups
end

-- Council writes the note directly to a TextLabel. Exercise each
-- branch, including the unsigned supper and the withdrawn signature.
local guestBook = guest.begin()
local function guestPage()
	local page = guestBook.page()
	assert(type(page.note) == "string" and #page.note > 0, "missing guest note on " .. page.stage)
	return page
end
assert(guestPage().stage == "bridge" and guestBook.choose("trace"))
local invitations = guestPage()
local actions = invitations.actions
assert(invitations.line:find("gate") and invitations.line:find("oar"))

local function bridgeAt(frame, width)
	for _, stage in { "bridge", "choose", "elin", "merlin" } do
		scene.mount(frame, "guest", stage, nil)
		local g = project(frame.SupperScene, width)
		assert(#g.Stone == 8 and #g.Pier == 2 and g.River)
		if stage == "bridge" then
			assert(not g.Mark and not g.Maker)
		else
			assert(#g.Mark == 2 and #g.Maker == 2 and g.Oar and g.Gate)
			for i = 1, 2 do
				assert(g.Maker[i].t > g.Mark[i].b and g.Maker[i].x == g.Mark[i].x)
			end
			for _, mark in g.Mark do
				local bearing = 0
				for _, stone in g.Stone do
					if stone.l <= mark.l and stone.r >= mark.r and stone.t <= mark.t and stone.b >= mark.b then
						bearing += 1
					end
				end
				assert(bearing == 1, "a maker’s mark sits on a mortar joint")
			end
			assert(g.Maker[1].x < g.Maker[2].x and g.Maker[1].text == actions[1].text
				and g.Maker[2].text == actions[3].text, "the names run opposite to the invitations")
			assert(g.Gate[1].x == g.Mark[1].x and g.Oar[1].x == g.Mark[2].x, "the symbols identify the wrong makers")
			assert(g.Pier[1].r < g.Maker[1].l and g.Pier[2].l > g.Maker[2].r, "the names cover the masonry")
			assert(math.abs(g.Maker[1].x - g.Maker[2].x) >= 55)
		end
	end
end

local function test(width: number)
	local frame = pageFrame(width)
	local other = r.Instance.new("UIStroke")
	other.Parent = frame
	local function draw(stage: string, post: string?, held: boolean?)
		scene.mount(frame, stage, post, held)
		assert(#frame:GetChildren() == 2 and other.Parent == frame and not next(handlers))
		local g = project(frame.SupperScene, width)
		local chair, bowl, arch = g.KingsChair[1], g.Bowl[1], g.Arch[1]
		assert(chair.x == width / 2 and bowl.x == chair.x and g.Crown[1].b < g.Seat[1].t)
		assert(g.Seat[1].b < bowl.t and g.TablePlank[1].b < bowl.t)
		assert(g.Wax[1].r < chair.l and chair.r < arch.l and g.Bread[1].r < g.Plate[1].l)
		assert(g.Fort and g.Gate and g.Goblet and g.Stew and #g.TablePlank > 1)
		assert(g.TablePlank[1].l > g.TablePlank[#g.TablePlank].l)
		if stage == "supper" then
			assert(not g.Orders and not g.Seal and #g.Steam >= 3)
			for _, curl in g.Steam do assert(curl.b < g.Stew[1].t and curl.l > bowl.l and curl.r < bowl.r) end
		else
			assert(not g.Steam and g.Orders and g.Seal and g.Ribbon)
			assert(g.Orders[1].l > g.Plate[1].r and g.Orders[1].t > g.GobletFoot[1].b)
			assert(g.Seal[1].l > g.Orders[1].l and g.Seal[1].r < g.Orders[1].r)
			if post == "guardGate" then assert(g.GateImpression and not g.KeepImpression) end
			if post == "holdKeep" then assert(g.KeepImpression and not g.GateImpression) end
		end
		if stage == "dawn" then
			assert(not g.Flame and not g.Glow and g.Spent and not g.Moon)
			if held == nil then assert(not g.Banner and not g.FallenBanner)
			elseif held then assert(g.Banner and not g.FallenBanner and g.Banner[1].b < g.Tower[1].t)
			else
				assert(g.FallenBanner and g.BrokenStaff and not g.Banner and #g.Tatter == 2)
				assert(g.FallenBanner[1].x == g.Gate[1].x and g.FallenBanner[1].y > g.Tower[1].t)
			end
		else
			assert(g.Flame and g.Glow and not g.Spent and g.Flame[1].b <= g.Wax[1].t)
			assert(g.Banner and not g.FallenBanner and (g.Moon ~= nil) == (stage == "sealed"))
		end
		local flag = g.Banner or g.FallenBanner
		if flag then
			assert(flag[1].l > arch.l and flag[1].r < arch.r and flag[1].t > arch.t and flag[1].b < g.Sill[1].t)
		end
		return g.Wax[1].t
	end
	bridgeAt(frame, width)
	for _, stage in { "rhys", "private", "named", "hidden", "done" } do
		scene.mount(frame, "guest", stage, nil)
		local g = project(frame.SupperScene, width)
		assert(not g.Crown and #g.Oar == 2 and #g.Blade == 2 and not g.Orders)
		for i, shaft in g.Oar do
			local blade = g.Blade[i]
			local x, y = blade.x - shaft.x, blade.y - shaft.y
			local u, v = math.sin(shaft.angle), math.cos(shaft.angle)
			local along = y * v - x * u
			assert(blade.angle == shaft.angle and math.abs(x * v + y * u) < 0.5,
				"an oar blade sits across the wrong shaft")
			assert(along - blade.height / 2 < shaft.height / 2 and along + blade.height / 2 > shaft.height / 2,
				"the blade must cover the end of the shaft")
		end
		assert((g.GuestName ~= nil) == (stage == "named"))
		assert((g.Closed ~= nil) == (stage == "hidden"))
		assert((g.GuestCard ~= nil) == (stage == "private" or stage == "named" or stage == "hidden"))
		if g.GuestCard then
			assert(g.GuestCard[1].l > g.Plate[1].r and g.GuestCard[1].t > g.GobletFoot[1].b)
		end
	end
	local first = draw("supper", nil, nil)
	for _, post in { "guardGate", "holdKeep" } do
		assert(draw("supper", post, false) == first)
		local night = draw("sealed", post, nil)
		for _, held in { true, false } do
			local dawn = draw("dawn", post, held)
			assert(first < night and night < dawn, "candle did not burn down")
		end
	end
	draw("dawn", nil, nil)
	assert(draw("supper", nil, nil) == first, "rewind did not restore the meal")
	frame:Destroy()
end
for _, width in { 268, 292, 338, 432 } do
	test(width)
	print("PASS  " .. width .. "px empty chair, untouched meal, seal, spent candle, both standards and rewind")
end

for _, width in { 176, 212, 245 } do
	local frame = pageFrame(width)
	bridgeAt(frame, width)
	frame:Destroy()
end
for _, id in { "elin", "reconsider", "merlin", "reconsider", "rhys", "welcome", "sign",
	"hideName", "closeHall", "again", "trace", "rhys", "welcome", "closeHall" } do
	assert(guestBook.choose(id))
	guestPage()
end
local final = guestPage()
assert(final.prompt:find("Read the carving", 1, true) and final.prompt:find("Saltmarsh")
	and final.prompt:find("oar") and final.prompt:find("chair"), "missing direction to the public oar")
assert(guestBook.choose("again") and guestBook.page().stage == "bridge")

print("PASS  seven bridge widths, invitation order, individual stones, crossed oars and the Saltmarsh clue")

local marks = {
	'<svg xmlns="http://www.w3.org/2000/svg" width="1248" height="746" viewBox="0 0 624 373">',
	'<title>Kingsmarch | The King Who Waited</title>',
	'<desc>Arthur’s supper waits by candlelight. The same bowl sits cold in the morning, the gate still flying its banner.</desc>',
	'<rect width="624" height="373" fill="#101B25"/>',
	'<g font-family="DejaVu Sans, sans-serif" font-weight="bold">',
}
local text, visit = require("./book-art")(marks)
local cream, green, gold = "FFF3D8", "9DE0C9", "FFCA71"
local story = memory.begin()
text(30, 32, 11, gold, "KINGSMARCH     /     MERLIN’S BOOK")
text(30, 69, 27, cream, story.page().heading)
text(594, 65, 11, green, "268 PX    /    SCENE PROJECTION", "end")
local function panel(x, title, caption)
	local frame = pageFrame(268)
	local page = story.page()
	scene.mount(frame, page.stage, page.post, page.held)
	text(x, 109, 15, cream, title)
	visit(frame.SupperScene, x, 123, 268, 142)
	text(x, 287, 12, green, page.note)
	text(x, 310, 12, cream, caption)
	frame:Destroy()
end
assert(story.page().stage == "supper")
panel(30, "01   Supper", "A hot meal waits for Arthur.")
assert(story.choose("guardGate") and story.choose("sealPost") and story.page().stage == "sealed")
assert(story.choose("firstLight") and story.page().held == true)
panel(326, "02   First light", "The stew is cold. The banner still flies.")
text(30, 350, 11, "B8C5CB", "Projected from the client. Check light and scale in Studio.")
table.insert(marks, "</g></svg>")
local sheet = table.concat(marks, "\n") .. "\n"
local file = "docs/verification/cold-supper.svg"
if require("@lune/process").args[1] == "--write" then fs.writeFile(file, sheet) end
assert(fs.readFile(file):gsub("\r\n", "\n") == sheet, "Update the supper sheet using lune run roblox/scripts/supper-scene-check.luau --write")
print("PASS  the first night matches its illustrated supper and dawn")
