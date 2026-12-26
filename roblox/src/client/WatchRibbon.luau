--!strict
-- Optional face for the existing call. Only the parent button receives
-- input. It keeps the full plain-language message even without this skin.
local Ribbon = {}
local rgb = Color3.fromRGB
local paper, gilt, ink = rgb(255,244,217), rgb(251,202,120), rgb(32,23,21)
local colors = {
	watch = { rgb(67,33,35), rgb(48,28,34), gilt },
	walls = { rgb(37,51,71), rgb(24,31,49), rgb(206,230,255) },
	recall = { rgb(24,61,63), rgb(13,40,46), rgb(151,232,210) },
	battle = { rgb(77,26,41), rgb(42,20,32), rgb(255,194,133) },
}

local function inert(item: GuiObject, name: string, x: number, y: number, size: UDim2, z: number)
	item.Name, item.Position, item.Size = name, UDim2.fromOffset(x,y), size
	item.ZIndex, item.BorderSizePixel = z, 0
	item.Active, item.Selectable, item.Interactable = false, false, false
end

local function panel(parent: Instance, name: string, x: number, y: number, size: UDim2, z: number, radius: number)
	local item = Instance.new("Frame")
	inert(item, name, x, y, size, z)
	if radius > 0 then
		local corner = Instance.new("UICorner")
		corner.CornerRadius, corner.Parent = UDim.new(0,radius), item
	end
	item.Parent = parent
	return item
end

local function words(parent: Instance, name: string, x: number, y: number, size: UDim2,
	maximum: number, center: boolean, color: Color3): TextLabel
	local item = Instance.new("TextLabel")
	inert(item, name, x, y, size, 3)
	item.BackgroundTransparency, item.TextColor3 = 1, color
	item.Font = if name == "Target" then Enum.Font.Garamond else Enum.Font.GothamBold
	item.TextXAlignment = if center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
	item.TextScaled, item.TextWrapped, item.Text = true, name == "Roster", ""
	item.TextTruncate = Enum.TextTruncate.AtEnd
	local bound = Instance.new("UITextSizeConstraint")
	bound.MinTextSize, bound.MaxTextSize, bound.Parent = 11, maximum, item
	item.Parent = parent
	return item
end

-- The rank and file are already in canonical order. A full garrison
-- can have too many names for two lines. Say how many kinds are omitted.
local function roster(summary: string): string
	if #summary <= 55 then return "At home    " .. summary end
	local names = string.split(summary, ", ")
	if #names <= 2 then return "At home    " .. summary end
	return string.format("At home    %s, %s\n+ %d other troop types",names[1],names[2],#names-2)
end

function Ribbon.new(button: TextButton)
	local sigil = nil
	pcall(function()
		local module = script.Parent:FindFirstChild("WatchSigil")
		if module then sigil = require(module) end
	end)
	local face = panel(button, "WatchRibbon", 0, 0, UDim2.fromScale(1,1), 2, 6)
	face.BackgroundColor3, face.Visible = Color3.new(1,1,1), false
	local shade = Instance.new("UIGradient")
	shade.Parent = face
	local edge = Instance.new("UIStroke")
	edge.Color, edge.Thickness, edge.Transparency, edge.Parent = gilt, 1, .35, face
	local crest = panel(face,"Insignia",7,4,UDim2.fromOffset(40,44),2,0)
	crest.BackgroundTransparency = 1
	local title = words(face,"Target",54,1,UDim2.new(1,-163,0,27),23,false,paper)
	local timing = words(face,"Timing",54,28,UDim2.new(1,-163,0,18),14,false,gilt)
	local badge = panel(face,"Action",0,5,UDim2.fromOffset(94,42),2,5)
	badge.Position = UDim2.new(1,-100,0,5)
	local verb = words(face,"Verb",0,12,UDim2.fromOffset(86,23),14,true,ink)
	local hint = words(badge,"Hint",3,22,UDim2.fromOffset(88,16),12,true,ink)
	local separator = panel(face,"Rule",12,51,UDim2.new(1,-24,0,1),2,0)
	separator.BackgroundColor3, separator.BackgroundTransparency = gilt,.6
	local list = words(face,"Roster",12,54,UDim2.new(1,-24,0,34),14,false,paper)
	local mode: string? = nil
	local function show(data: any?)
		if not data then
			face.Visible, button.TextTransparency = false, 0
			title.Text, timing.Text, verb.Text, hint.Text, list.Text = "", "", "", "", ""
			if button:GetAttribute("RollOpen") then button:SetAttribute("RollOpen",nil) end
			return
		end
		if data.mode ~= mode then
			mode = data.mode
			local tones = assert(colors[data.mode])
			shade.Color = ColorSequence.new(tones[1], tones[2])
			timing.TextColor3, badge.BackgroundColor3 = tones[3], tones[3]
			local ok, drawn = pcall(function() return sigil and sigil.mount(crest,data.mode) end)
			crest.Visible = ok and drawn == true
			local x = if crest.Visible then 54 else 13
			title.Position, timing.Position = UDim2.fromOffset(x,1), UDim2.fromOffset(x,28)
			title.Size, timing.Size = UDim2.new(1,-109-x,0,27), UDim2.new(1,-109-x,0,18)
		end
		title.Text = if data.mode == "watch" or data.mode == "recall" then "Watch! " .. data.target else data.target
		local prefix = if data.window and #data.window >= 10 then "" else "From "
		timing.Text = data.detail or (prefix .. (data.direction or "?") .. "  ·  " .. data.window)
		verb.Text, hint.Text = data.verb, data.hint or ""
		verb.Position = UDim2.new(1,-96,0,if data.hint then 5 else 14)
		hint.Visible = data.hint ~= nil
		local open = data.roster ~= nil
		separator.Visible, list.Visible = open, open
		list.Text = if open then roster(data.roster) else ""
		if (button:GetAttribute("RollOpen") == true) ~= open then
			button:SetAttribute("RollOpen", if open then true else nil)
		end
		face.Visible, button.TextTransparency = true, 1
	end
	local function close()
		show(nil)
		face:Destroy()
	end
	return { show = show, close = close }
end

return Ribbon
