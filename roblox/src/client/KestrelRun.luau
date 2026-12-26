--!strict
-- Toma reads one squad on the approach. All distances, timing, casualties
-- and battle results come from the ordinary practice resolver.
local Flight = {}

Flight.turns = {
	{ id = "bank", name = "Bank", x = 28, y = 22 },
	{ id = "track", name = "Track", x = 50, y = 20 },
	{ id = "reeds", name = "Reeds", x = 90, y = 14 },
}

-- One bend in the open field. Leave room for the bird at the edge and
-- for the player to read the wall. The same route can be drawn in free play.
function Flight.point(site: any): any?
	if site.y < 14 or site.y > 26 then return nil end
	return { x = math.clamp(site.x, 6, 94), y = site.y }
end

function Flight.plan(site: any, trial: any): (any, any)
	local routes, objectives = trial.plan("gate")
	table.insert(routes.vanguard, 2, assert(Flight.point(site)))
	return routes, objectives
end

function Flight.read(record: any, config: any): any?
	local clear, lost, step, tower = false, 0, 0, nil
	local gate, inside, seen, down = false, false, {}, {}
	for i, event in record.phaseEvents do
		if event.phase == "approach" and event.squad == "vanguard" then
			if event.code == "outsideTowerRange" then
				if step > 0 or event.casualties ~= 0 then return nil end
				clear, step = true, i
			elseif event.code == "towerFire" then
				local id, count = event.feature, event.casualties
				if clear or (id ~= "westTower" and id ~= "eastTower") or seen[id]
					or type(count) ~= "number" or count%1 ~= 0 or count < 1 then return nil end
				seen[id] = true
				lost += count
				tower = if tower then "Both towers" else assert(config.objective(id)).short
				step = i
			else return nil end
		elseif event.phase == "wall" then
			if event.code == "objectiveWon" then
				if event.feature == "gate" then gate = true
				elseif event.feature == "westTower" or event.feature == "eastTower" then down[event.feature] = true end
			end
			if event.squad == "vanguard" and event.code == "enteredFort" then inside = true end
		end
	end
	local force = config.FORCES.vanguard
	if not inside or not gate or not down.westTower or not down.eastTower or lost >= force then return nil end
	local line
	if clear then
		line = string.format("All %d reached the wall clear of fire. The longer turn gave the others time to silence the towers.", force)
	elseif tower then
		line = string.format("%s caught the Vanguard. %d of %d reached the wall. Can the Riders silence EAST before you reach its ring?", tower, force - lost, force)
	else
		-- A short exposure can cost zero troops. Silence in the event list
		-- is not evidence of a clean approach.
		line = "No hit recorded. I still need a path clear of active fire. Try a wider turn near the flags."
	end
	return { clear = clear, lost = lost, step = step, line = line, point = record.validated.routes.vanguard[2] }
end

function Flight.compare(previous: any, current: any): string?
	if not previous or not current then return nil end
	return string.format("Vanguard lost to arrows    %d → %d", previous.lost, current.lost)
end

return Flight
