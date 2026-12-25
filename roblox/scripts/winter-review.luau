--!strict
-- Project the real map's fixed-size GUI into a review sheet. This is a
-- narrow geometric check. Font metrics, gradients and touch need Studio.
local r = require("@lune/roblox")
local function escape(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

return function(instantiate, mount, winter)
	local marks = {
		'<svg xmlns="http://www.w3.org/2000/svg" width="1248" height="1240" viewBox="0 0 624 620">',
		'<title>Kingsmarch | The Winter Road</title>',
		'<desc>Four 268-pixel map projections from Merlin’s story. Dry and flooded crossings, the late rider and the successful detour.</desc>',
		'<rect width="624" height="620" fill="#101B25"/>',
		'<g font-family="DejaVu Sans, sans-serif" font-weight="bold">',
	}
	local function put(pattern: string, ...)
		table.insert(marks, string.format(pattern, ...))
	end
	local function text(x, y, size, color, copy, anchor)
		put('<text x="%g" y="%g" font-size="%d" fill="#%s" text-anchor="%s">%s</text>',
			x, y, size, color, anchor or "start", escape(copy))
	end
	local function visit(item, x, y, width, height)
		local p, s, a = item.Position, item.Size, item.AnchorPoint
		local w, h = s.X.Scale * width + s.X.Offset, s.Y.Scale * height + s.Y.Offset
		x = x + p.X.Scale * width + p.X.Offset - w * a.X
		y = y + p.Y.Scale * height + p.Y.Offset - h * a.Y
		local edge = item:FindFirstChildOfClass("UICorner")
		local border = item:FindFirstChildOfClass("UIStroke")
		local color = if item.Name == "WinterMap" then "243D42" else item.BackgroundColor3:ToHex()
		if item.BackgroundTransparency < 1 then
			local attributes = ""
			if item.Rotation ~= 0 then
				attributes ..= string.format(' transform="rotate(%g %g %g)"', item.Rotation, x + w / 2, y + h / 2)
			end
			if edge then attributes ..= string.format(' rx="%d"', edge.CornerRadius.Offset) end
			if border then
				attributes ..= string.format(' stroke="#%s" stroke-width="%g"', border.Color:ToHex(), border.Thickness)
			end
			put('<rect x="%g" y="%g" width="%g" height="%g" fill="#%s"%s/>', x, y, w, h, color, attributes)
		end
		if item:IsA("TextButton") or item:IsA("TextLabel") then
			local baseline = if item.TextYAlignment == r.Enum.TextYAlignment.Bottom then y + h - 7 else y + h / 2 + 4
			text(x + w/2, baseline, item.TextSize, item.TextColor3:ToHex(), item.Text, "middle")
		end
		for _, child in item:GetChildren() do
			if child:IsA("GuiObject") then visit(child, x, y, w, h) end
		end
	end
	local cream, green, gold = "FFF3D8", "9DE0C9", "FFCA71"
	text(30, 30, 11, gold, "KINGSMARCH     /     MERLIN’S BOOK")
	text(30, 66, 27, cream, "The Winter Road")
	text(594, 64, 11, green, "268 PX    /    MAP PROJECTION", "end")
	local function time(ms)
		return string.format("%d:%02d", ms // 60000, ms // 1000 % 60)
	end
	local ink = winter.ink
	local direct, oak = ink.routes.center, ink.routes.west
	local state = winter.begin()
	local function panel(x, y, heading, note)
		local frame = instantiate()
		local page = state.page()
		mount(frame, page.raining, page.picked, function() error("Unexpected action") end)
		text(x, y, 15, cream, heading)
		visit(frame.WinterMap, x, y + 14, 268, 160)
		text(x, y + 196, 12, green, note)
		frame:Destroy()
	end
	panel(30, 110, "01   The first letter", "The dry road takes " .. time(direct.dryMs) .. " via the fort.")
	assert(state.choose("center") and state.choose("rain"))
	panel(326, 110, "02   Rain Sight", "The second rider has " .. time(ink.deadlineMs) .. " to arrive.")
	assert(state.choose("center"))
	panel(30, 356, "03   The crossing floods", "Fort   " .. time(direct.wetMs) .. "   /   " .. (direct.wetMs - ink.deadlineMs) // 1000 .. " seconds late")
	assert(state.choose("retryRoad") and state.choose("west"))
	panel(326, 356, "04   The high road", "Oak   " .. time(oak.wetMs) .. "   /   " .. (ink.deadlineMs - oak.wetMs) // 1000 .. " seconds to spare")
	text(30, 595, 11, "B8C5CB", "Layout study from the game UI. Fonts and lighting still need a Studio check.")
	table.insert(marks, "</g></svg>")
	return table.concat(marks, "\n") .. "\n"
end
