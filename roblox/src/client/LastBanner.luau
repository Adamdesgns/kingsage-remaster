--!strict
-- Arthur's question after the two rides. Let the player move two bends
-- on a copy of his last attack. All costs come from the returned events.
local Banner = {}
Banner.__index = Banner

local function read(report: any, config: any, wallX: number, yardX: number?): any?
	local wall, yard, gate, tower, entered, step
	for index, event in report.phaseEvents do
		if event.phase == "wall" and event.code == "objectiveWon" then
			if event.feature == "gate" then gate = true end
			if event.feature == "westTower" then tower = true end
		end
		if event.squad ~= "archers" then continue end
		if event.code == "enteredFort" or event.code == "blockedAtWall" then
			if wall or not gate or not tower or event.phase ~= "wall" or not event.position then return nil end
			wall, entered, step = event, event.code == "enteredFort", index
		elseif event.code == "barricadeHit" or event.code == "barricadeAvoided" then
			if yard or not entered or event.phase ~= "courtyard" or event.feature ~= "barricade" then return nil end
			yard, step = event, index
		end
	end
	-- In this lesson each line turns inward exactly at its wall mark.
	-- Reject a matching plan paired with another line's crossing.
	if not wall or type(wall.position) ~= "table" or wall.position.y ~= config.FRONT_WALL_Y
		or wall.position.x ~= wallX or entered ~= (wallX == config.GATE.x) then return nil end
	if entered then
		if not yard or not yardX or wall.casualties ~= 0 then return nil end
		-- Only the middle of these three turns runs through the timber.
		if (yard.code == "barricadeHit") ~= (yardX == config.GATE.x) then return nil end
	end
	local event = yard or wall
	local cost = event.casualties
	local losses, left = report.attackerCasualties, report.attackerSurvivors
	if type(cost) ~= "number" or not (cost >= 0 and cost % 1 == 0)
		or type(losses) ~= "table" or type(losses.archers) ~= "number" or type(left) ~= "table"
		or type(left.archers) ~= "number" or not (left.archers >= 0 and left.archers <= config.FORCES.archers and left.archers % 1 == 0)
		or losses.archers + left.archers ~= config.FORCES.archers or cost > losses.archers
		or ((event.code == "barricadeAvoided") ~= (cost == 0)) then return nil end
	return { event = event, step = step, cost = cost, count = left.archers, entered = entered,
		clear = event.code == "barricadeAvoided", report = report, motion = { age = 0 } }
end

function Banner.new(source: any, config: any): any?
	local first = read(source, config, config.WEST_TOWER.x, nil)
	if not first or first.entered then return nil end
	local columns = { config.WEST_TOWER.x, config.GATE.x, config.EAST_TOWER.x }
	return setmetatable({ base = source.validated, config = config, first = first, previous = first,
		columns = columns, rows = { config.FRONT_WALL_Y, 66 }, choices = {} }, Banner)
end

function Banner:routes()
	local routes = table.clone(self.base.routes)
	local original = routes.archers
	-- The prior order already includes deployment and the west tower.
	local line = { original[1], original[2] }
	local wall, yard = self.choices[1], self.choices[2]
	if wall and wall ~= 1 then table.insert(line, { x = self.columns[wall], y = self.rows[1] }) end
	if wall and yard then
		table.insert(line, { x = self.columns[yard], y = self.rows[2] })
		table.insert(line, original[#original])
	end
	routes.archers = line
	return routes
end

function Banner:choose(row: number, column: number): boolean
	if self.reading or not self.rows[row] or not self.columns[column] or self.choices[row] == column then return false end
	self.choices[row] = column
	self.problem = nil
	return true
end

function Banner:ready(): boolean
	return not self.reading and self.choices[1] ~= nil and self.choices[2] ~= nil
end

function Banner:accept(report: any): boolean
	if not self:ready() then return false end
	local reading = read(report, self.config, self.columns[self.choices[1]], self.columns[self.choices[2]])
	if not reading then return false end
	self.reading, self.problem = reading, nil
	return true
end

function Banner:retry()
	self.previous = self.reading
	self.reading, self.problem = nil, nil
end

-- Mirror the six labelled choices on the plan. The hit rectangles are
-- 44 pixels even on the smallest board. Sample before any scrolling.
function Banner:hit(canvas: CanvasGroup, x: number, y: number): (number?, number?)
	if self.reading then return nil, nil end
	local size = canvas.AbsoluteSize
	local grid = self.config.GRID_SIZE
	for row, level in self.rows do
		for column, center in self.columns do
			if math.abs(x - center / grid * size.X) <= 22 and math.abs(y - (1 - level / grid) * size.Y) <= 22 then
				return row, column
			end
		end
	end
	return nil, nil
end

function Banner:marks(layer: Frame, feature: any)
	if self.reading then return end
	for row, level in self.rows do
		for column, x in self.columns do
			local selected = self.choices[row] == column
			local color = if selected then Color3.fromRGB(255, 218, 104) else Color3.fromRGB(246, 238, 216)
			local marker = feature(layer, "BannerMark" .. row .. column, { x = x, y = level }, color, 42, 38)
			marker.ZIndex, marker.BackgroundTransparency, marker.Active = 7, 1, false
			local rim = Instance.new("UIStroke")
			rim.Color, rim.Thickness, rim.Parent = color, if selected then 3 else 1, marker
			local curve = Instance.new("UICorner")
			curve.CornerRadius, curve.Parent = UDim.new(0, 9), marker
			local number = Instance.new("TextLabel")
			number.Name, number.Text, number.TextSize, number.Font = "Bend", tostring(row), 12, Enum.Font.GothamBold
			number.Size, number.Position = UDim2.fromOffset(14,14), UDim2.fromOffset(14,if row == 1 then 26 else -2)
			number.BackgroundColor3 = if selected then color else Color3.fromRGB(33, 43, 46)
			number.TextColor3 = if selected then Color3.fromRGB(41, 38, 30) else color
			number.BorderSizePixel, number.ZIndex, number.Active, number.Parent = 0, 8, false, marker
		end
	end
end

function Banner:account(): (string,string,string)
	local r = self.reading
	local title, line
	if not r.entered then
		title = "Stopped at the wall"
		local x = r.event.position.x
		line = if x == self.config.EAST_TOWER.x then "They passed the opening. Turn into the fort at GATE."
			else "They silenced the west tower. The stone beneath it still stands."
	elseif not r.clear then
		title = "Caught at the timber"
		line = "They entered at the gate. The straight run took them into the barricade."
	else
		title = "The last banner"
		line = "“We counted the banners from the keep,” Arthur says. “You counted the men.”"
	end
	local text = string.format("Archers left   %d of %d\nPrevious   %d   ·   With Arthur   %d",
		r.count, self.config.FORCES.archers, self.previous.count, self.first.count)
	return title, line, text
end

return Banner
