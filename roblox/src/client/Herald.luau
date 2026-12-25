--!strict
-- The badge and the ledger share a single list and a single synced clock.
-- A completed march might be a loss. Only a private notice confirms delivery.
local Herald = {}
local ink = Color3.fromRGB(22, 25, 33)
local paper = Color3.fromRGB(246, 235, 211)
local gold = Color3.fromRGB(236, 195, 120)
local mint = Color3.fromRGB(157, 217, 195)
local topics = { construction = "Building", recruitment = "Garrison", research = "Study",
	march = "Road", scout = "Scouts", battle = "Battle" }

type Entry = { text: string, startedAt: number?, completesAt: number?, position: number?, villageId: string? }

function Herald.orders(snapshot: any, buildings: any, parse: (string?) -> number?): ({ Entry }, boolean)
	local owner = snapshot.kingdom and snapshot.kingdom.id
	local names, owned = {}, {}
	for _, village in snapshot.world.villages do
		names[village.id] = village.name
		if owner and village.kingdomId == owner then owned[village.id] = true end
	end
	local rows: { Entry } = {}
	local function jobRow(job: any, title: string)
		table.insert(rows, {
			text = title, startedAt = parse(job.startedAt), completesAt = parse(job.completesAt),
		})
	end
	for _, job in snapshot.constructionJobs or {} do
		if owned[job.villageId] then
			jobRow(job, string.format("%s → Lv %d · %s", buildings.displayName(job.building), job.targetLevel, names[job.villageId]))
		end
	end
	for _, job in snapshot.waitingConstructionJobs or {} do
		if owned[job.villageId] then
			local cost = job.cost
			table.insert(rows, {
				position = job.position, villageId = job.villageId,
				text = string.format("Waiting %d · %s → Lv %d · %s\nWood %d · Stone %d · Iron %d",
					job.position, buildings.displayName(job.building), job.targetLevel, names[job.villageId],
					cost.wood, cost.stone, cost.iron),
			})
		end
	end
	for _, job in snapshot.recruitmentJobs or {} do
		if owned[job.villageId] then
			jobRow(job, string.format("Train %d %s · %s", job.quantity, buildings.troopName(job.troop), names[job.villageId]))
		end
	end
	for _, job in snapshot.researchJobs or {} do
		if owner and job.kingdomId == owner then
			jobRow(job, string.format("Research %s → Lv %d", buildings.troopName(job.troop), job.targetLevel))
		end
	end
	for _, march in snapshot.marches or {} do
		if not owner or march.kingdomId ~= owner then continue end
		local target = names[march.targetVillageId] or "the frontier"
		local what = if march.kind == "scout" then "Scouts" else "Army"
		if march.status == "outbound" or march.status == "returning" then
			local home = march.fromVillageId
			local title = if march.status == "outbound" then what .. " → " .. target
				elseif owned[home] then what .. " returning to " .. names[home]
				else what .. " returning · home has fallen"
			table.insert(rows, { text = title, startedAt = parse(march.departedAt), completesAt = parse(march.arrivesAt) })
		elseif march.status == "awaiting_battle" then
			table.insert(rows, { text = "Army at the walls of " .. target })
		end
	end
	table.sort(rows, function(a, b)
		if a.position and b.position then
			if a.villageId ~= b.villageId then return (a.villageId or "") < (b.villageId or "") end
			return a.position < b.position
		end
		if a.position or b.position then return b.position ~= nil end
		local first, second = a.completesAt or -math.huge, b.completesAt or -math.huge
		if first == second then return a.text < b.text end
		return first < second
	end)
	return rows, next(owned) ~= nil
end

local function textNode(parent, name, button, size)
	local node = Instance.new(if button then "TextButton" else "TextLabel") :: any
	node.Name = name
	node.Font = if button then Enum.Font.GothamBold else Enum.Font.Gotham
	node.TextSize = size
	node.TextColor3 = paper
	node.BackgroundTransparency = 1
	node.Text = ""
	node.TextWrapped = true
	node.Parent = parent
	return node
end

function Herald.new(gui: ScreenGui, canRead: () -> boolean, clockText: (number) -> string, ageText: (string?) -> string)
	local self = {}
	local badge = textNode(gui, "Queues", true, 12)
	badge.BackgroundColor3 = ink
	badge.BackgroundTransparency = 0.04
	badge.TextColor3 = gold
	badge.ZIndex = 3
	local fill = Instance.new("Frame")
	fill.Name = "Progress"
	fill.Position = UDim2.new(0, 0, 1, -2)
	fill.BackgroundColor3 = mint
	fill.BorderSizePixel = 0
	fill.Parent = badge
	local panel = Instance.new("Frame")
	panel.Name = "Herald"
	panel.BackgroundColor3 = ink
	panel.Visible = false
	panel.ZIndex = 4
	panel.Parent = gui
	for _, node in { badge, panel } do
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = node
		local stroke = Instance.new("UIStroke")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Color = gold
		stroke.Transparency = 0.45
		stroke.Parent = node
	end
	local title = textNode(panel, "Title", false, 17)
	title.Text = "The Herald"
	title.TextColor3 = gold
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Position = UDim2.fromOffset(12, 0)
	title.Size = UDim2.new(1, -92, 0, 48)
	local close = textNode(panel, "Close", true, 14)
	close.Text = "Close"
	close.Size = UDim2.fromOffset(76, 48)
	close.Position = UDim2.new(1, -76, 0, 0)
	local recent = textNode(panel, "Recent", true, 14)
	local active = textNode(panel, "Active", true, 14)
	for index, control in { recent, active } do
		control.Size = UDim2.new(0.5, -12, 0, 44)
		control.Position = UDim2.new((index-1)/2, 6, 0, 48)
		control.BackgroundColor3 = Color3.fromRGB(49, 61, 74)
	end
	local body = Instance.new("ScrollingFrame")
	body.Name = "Reports"
	body.Position = UDim2.fromOffset(12, 100)
	body.Size = UDim2.new(1, -20, 1, -112)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body.AutomaticCanvasSize = Enum.AutomaticSize.Y
	body.CanvasSize = UDim2.new()
	body.ScrollBarThickness = 5
	body.ScrollBarImageColor3 = gold
	body.Parent = panel
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = body

	local entries: { Entry } = {}
	local lines = {}
	local owner, notices, hasCity = nil, {}, false
	local now, lastSecond, compact, connected = 0, nil, false, false
	local showOrders = false
	local function remaining(entry: Entry): string
		if entry.position then return "Waiting" end
		if not entry.completesAt then return "At the walls" end
		local left = math.ceil(entry.completesAt - now)
		return if left > 0 then clockText(left) else "Checking"
	end
	local function paint()
		local first = entries[1]
		fill.Visible = false
		if not connected then
			badge.Text = "Offline"
			return
		end
		if first then
			local count = tostring(#entries)
			badge.Text = if compact then "Orders " .. count .. "\n" .. remaining(first)
				else "Orders " .. count .. "   ·   " .. remaining(first)
			if first.startedAt and first.completesAt and first.completesAt > first.startedAt then
				fill.Size = UDim2.new(math.clamp((now - first.startedAt) / (first.completesAt - first.startedAt), 0, 1), 0, 0, 2)
				fill.Visible = true
			end
		else
			badge.Text = "Reports"
		end
		if not panel.Visible then return end
		recent.Text = "Reports"
		active.Text = "Orders (" .. #entries .. ")"
		recent.BackgroundTransparency = if showOrders then 1 else 0
		active.BackgroundTransparency = if showOrders then 0 else 1
		recent.TextColor3 = if showOrders then paper else mint
		active.TextColor3 = if showOrders then mint else paper
		local index = 0
		local function line(text, color, heading)
			index += 1
			local node = lines[index]
			if not node then
				node = textNode(body, "Line" .. index, false, 14)
				node.TextXAlignment = Enum.TextXAlignment.Left
				node.Size = UDim2.new(1, -10, 0, 0)
				node.AutomaticSize = Enum.AutomaticSize.Y
				node.LayoutOrder = index
				lines[index] = node
			end
			node.TextColor3 = color
			node.Font = if heading then Enum.Font.GothamBold else Enum.Font.Gotham
			if node.Text ~= text then node.Text = text end
		end
		if not hasCity then line("Your realm holds no settlement.", gold, true) end
		if showOrders then
			if not first then line("No active timers. Check Reports for results.", paper, false) end
			for _, job in entries do
				line(if job.completesAt then remaining(job) .. "   " .. job.text else job.text, paper, false)
			end
		else
			if #notices == 0 then line("No reports yet.", paper, false) end
			for _, notice in notices do
				line((topics[notice.kind] or "Realm") .. "  ·  " .. ageText(notice.createdAt) .. "\n" .. notice.message, paper, false)
			end
		end
		for i = #lines, index + 1, -1 do
			lines[i]:Destroy()
			lines[i] = nil
		end
	end
	function self.close()
		panel.Visible = false
	end
	function self.layout(right, top, available, bottom)
		local width = math.min(336, available)
		local height = math.min(464, math.max(0, bottom - top))
		panel.Size = UDim2.fromOffset(width, height)
		panel.Position = UDim2.fromOffset(right - width, top)
		compact = badge.Size.X.Offset < 160
		if not badge.Visible or height < 164 then self.close() end
		paint()
	end
	function self.update(snapshot, rows, ownsAny, time, online)
		connected = online == true
		local id = snapshot.kingdom and snapshot.kingdom.id
		if id ~= owner or not connected or not canRead() then
			self.close()
			for _, line in lines do line:Destroy() end
			table.clear(lines)
		end
		owner, notices, entries, hasCity, now = id, snapshot.notifications or {}, rows, ownsAny, time
		paint()
	end
	function self.tick(time)
		now = time
		if lastSecond == math.floor(time) then return end
		lastSecond = math.floor(time)
		paint()
	end
	local function selectPage(orders)
		if not panel.Visible then return end
		showOrders = orders
		body.CanvasPosition = Vector2.zero
		paint()
	end
	recent.Activated:Connect(function() selectPage(false) end)
	active.Activated:Connect(function() selectPage(true) end)
	badge.Activated:Connect(function()
		if panel.Visible then self.close() return end
		if not connected or not owner or not badge.Visible or not canRead() or panel.Size.Y.Offset < 164 then return end
		panel.Visible = true
		selectPage(entries[1] ~= nil)
	end)
	close.Activated:Connect(self.close)
	self.badge = badge
	return self
end

return Herald
