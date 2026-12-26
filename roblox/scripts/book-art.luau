--!strict
-- Render the fixed-size in-book diagrams from the same Luau builders used
-- by the client. This deliberately omits Roblox font metrics and input.
local r = require("@lune/roblox")
local function escape(s: string): string
	return (s:gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

-- Lune's ToHex changed both case and rounding. Keep the book's original
-- uppercase, truncated RGB bytes even for colors interpolated by the scene.
local function hex(color): string
	local function byte(channel: number): number
		return math.floor(math.clamp(channel, 0, 1) * 255)
	end
	return string.format("%02X%02X%02X", byte(color.R), byte(color.G), byte(color.B))
end

return function(marks)
	local function put(pattern: string, ...)
		table.insert(marks, string.format(pattern, ...))
	end
	local function text(x, y, size, color, copy, anchor)
		put('<text x="%g" y="%g" font-size="%d" fill="#%s" text-anchor="%s">%s</text>',
			x, y, size, color, anchor or "start", escape(copy))
	end
	local gradientId = 0
	local function visit(item, x, y, width, height)
		local p, s, a = item.Position, item.Size, item.AnchorPoint
		local w, h = s.X.Scale * width + s.X.Offset, s.Y.Scale * height + s.Y.Offset
		x = x + p.X.Scale * width + p.X.Offset - w * a.X
		y = y + p.Y.Scale * height + p.Y.Offset - h * a.Y
		local edge = item:FindFirstChildOfClass("UICorner")
		local border = item:FindFirstChildOfClass("UIStroke")
		local color = if item.Name == "WinterMap" then "243D42" else hex(item.BackgroundColor3)
		if item.BackgroundTransparency < 1 then
			local attributes, fill = "", "#" .. color
			local wash = item:FindFirstChildOfClass("UIGradient")
			if wash and item.Name ~= "WinterMap" then
				assert(wash.Rotation == 90 and #wash.Color.Keypoints == 2)
				gradientId += 1
				put('<linearGradient id="wash%d" x2="0%%" y2="100%%"><stop stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient>',
					gradientId, hex(wash.Color.Keypoints[1].Value), hex(wash.Color.Keypoints[2].Value))
				fill = string.format("url(#wash%d)", gradientId)
			end
			if item.BackgroundTransparency > 0 then
				attributes ..= string.format(' opacity="%.2f"', 1 - item.BackgroundTransparency)
			end
			if item.Rotation ~= 0 then
				attributes ..= string.format(' transform="rotate(%g %g %g)"', item.Rotation, x + w / 2, y + h / 2)
			end
			if edge then attributes ..= string.format(' rx="%d"', edge.CornerRadius.Offset) end
			if border then
				attributes ..= string.format(' stroke="#%s" stroke-width="%g"', hex(border.Color), border.Thickness)
			end
			put('<rect x="%g" y="%g" width="%g" height="%g" fill="%s"%s/>', x, y, w, h, fill, attributes)
		end
		if item:IsA("TextButton") or item:IsA("TextLabel") then
			local baseline = if item.TextYAlignment == r.Enum.TextYAlignment.Bottom then y + h - 7 else y + h / 2 + 4
			text(x + w/2, baseline, item.TextSize, hex(item.TextColor3), item.Text, "middle")
		end
		for _, child in item:GetChildren() do
			if child:IsA("GuiObject") then visit(child, x, y, w, h) end
		end
	end
	return text, visit
end
