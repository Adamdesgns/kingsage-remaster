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

local function changed(a: any, b: any, id: string): boolean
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
		if changed(a, b, squad.id) then table.insert(names, squad.label) end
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

return Review
