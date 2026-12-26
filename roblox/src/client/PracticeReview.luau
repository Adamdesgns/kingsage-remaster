--!strict
-- Compare only the two reports returned by the resolver. The drawing is
-- never a second simulation. Event numbers are positions in those reports.
local Review = {}

local function samePoint(a: any, b: any): boolean
	return a == b or (a ~= nil and b ~= nil and a.x == b.x and a.y == b.y)
end

function Review.firstChange(before: any, after: any): number?
	for step = 1, math.max(#before.phaseEvents, #after.phaseEvents) do
		local a, b = before.phaseEvents[step], after.phaseEvents[step]
		if not a or not b or a.phase ~= b.phase or a.code ~= b.code or a.squad ~= b.squad
			or a.feature ~= b.feature or a.text ~= b.text or a.casualties ~= b.casualties
			or not samePoint(a.position, b.position) then return step end
	end
	return nil
end

function Review.changed(a: any, b: any, id: string): boolean
	if a.objectives[id] ~= b.objectives[id] then return true end
	local old, new = a.routes[id], b.routes[id]
	if #old ~= #new then return true end
	for i, point in old do
		if not samePoint(point, new[i]) then return true end
	end
	return false
end

local function report(result: any): string
	local fort = if result.outcome == "attackerWin" then "Taken" else "Held"
	return string.format("%s, %d lost", fort, result.attackerCasualties.total)
end

local function line(event: any): string
	if not event then return "The assault had ended." end
	return if event.casualties and event.casualties > 0 then string.format("%s (%d lost)", event.text, event.casualties)
		else event.text
end

function Review.compare(before: any, after: any, squads: any): any
	if not before or not before.validated or not after.validated then return nil end
	local a, b = before.validated, after.validated
	if a.version ~= b.version or a.defensePlan ~= b.defensePlan then return nil end
	local names = {}
	for _, squad in squads do
		if Review.changed(a, b, squad.id) then table.insert(names, squad.label) end
	end
	local title = if #names == 0 then "Same orders" else "Changed orders  ·  " .. table.concat(names, ", ")
	local score = "Before   " .. report(before) .. "\nNow        " .. report(after)
	local step = Review.firstChange(before, after)
	if not step then
		return { title = title, score = score, reason = "The same events played out." }
	end
	local previous, current = before.phaseEvents[step], after.phaseEvents[step]
	local reason = "Before   " .. line(previous) .. "\nNow        " .. line(current)
	local mark = if previous and current and previous.position and current.position
		and not samePoint(previous.position, current.position) then previous.position else nil
	return { title = title, score = score, step = step, reason = reason, previous = mark,
		jump = if current then step else nil }
end

-- A walk is an index into one complete report. The gate verdict and the
-- last point of each approach come from the server, even for a near miss.
function Review.walk(report: any, selected: string): any?
	local steps, first, stopped, gate = {}, nil, nil, nil
	for i, event in report.phaseEvents do
		if event.phase ~= "wall" then continue end
		if event.feature == "gate" then gate = event.code end
		local squad = event.squad
		if squad and event.position and (event.code == "blockedAtWall" or event.code == "enteredFort") then
			steps[squad] = i
			first = first or squad
			if event.code == "blockedAtWall" and (not stopped or selected == squad) then stopped = squad end
		end
	end
	if not first then return nil end
	return { steps = steps, id = stopped or (steps[selected] and selected) or first, gate = gate }
end

-- An eliminated squad has no wall event. Never reuse a marker from
-- the previous run or infer the reason from the selected route.
function Review.shortfall(report: any, config: any): string?
	local losses, here = {}, {}
	for _, event in report.phaseEvents do
		local id = event.squad
		if id and event.phase == "approach" and event.code == "towerFire" then
			losses[id] = (losses[id] or 0) + event.casualties
		elseif id and event.phase == "wall" then
			here[id] = true
		end
	end
	local lines = {}
	for _, unit in config.SQUADS do
		local n = losses[unit.id]
		if not here[unit.id] and n and n == config.FORCES[unit.id] then
			table.insert(lines, unit.label .. " lost all " .. n .. " to tower fire before the wall.")
		end
	end
	return if #lines > 0 then table.concat(lines, "\n") else nil
end

-- A suggestion is an edit to a copy, never a prediction. Keep the tower
-- and all subsequent turns. Don't evict a point or miss the old target.
function Review.bend(report: any, walk: any, config: any): any?
	local id = walk.id
	local event = report.phaseEvents[walk.steps[id]]
	if walk.gate ~= "objectiveWon" or event.code ~= "blockedAtWall" then return nil end
	local candidate = table.clone(report.validated)
	candidate.routes = table.clone(candidate.routes)
	local route = table.clone(candidate.routes[id])
	candidate.routes[id] = route
	for i, point in route do
		if point.y > config.FRONT_WALL_Y then
			table.insert(route, i, { x = config.GATE.x, y = config.GATE.y })
			if config.validateRequest(candidate) then return candidate end
			break
		end
	end
	return nil
end

return Review
