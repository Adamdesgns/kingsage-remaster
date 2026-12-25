--!strict
-- The Gate That Stood. Spells edit a single copy of a practice route or
-- revisit an already observed event. Winning, losses and reasons only ever
-- come from the world service. There is no progression or live-order path.
local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("WorldShared"):WaitForChild("PracticeSiegeConfig"))
local Trial = {}
Trial.anchors = { "westTower", "gate", "eastTower" }

function Trial.new(): any
	return { anchor = nil, first = nil, last = nil, source = nil }
end

-- The three landings are on one horizontal wall. Keeping the east objective
-- and all other vertices fixed isolates what one new turn actually changes.
function Trial.plan(anchor: string?): (any, any)
	local routes, objectives = Config.defaults()
	if anchor then
		assert(table.find(Trial.anchors, anchor), "Unknown landing")
		local landing = assert(Config.objective(anchor)).position
		-- Drop the redundant leg if the chosen landing is the starting tower.
		if anchor ~= objectives.riders then
			table.insert(routes.riders, 3, { x = landing.x, y = landing.y })
		end
	end
	return routes, objectives
end

function Trial.landing(point: any): string?
	for _, id in Trial.anchors do
		local center = assert(Config.objective(id)).position
		if math.abs(point.x - center.x) <= 9 and math.abs(point.y - center.y) <= 10 then return id end
	end
	return nil
end

-- Look up an event. Never infer an entry or damage from line geometry.
function Trial.wall(result: any): any?
	for _, event in result.phaseEvents do
		if event.squad == "riders" and (event.code == "blockedAtWall" or event.code == "enteredFort") then
			return event
		end
	end
	return nil
end

-- Echo revisits the recorded decisions. A missing event cannot be cast.
function Trial.echoes(result: any): { [string]: number }
	local steps = { ["end"] = #result.phaseEvents }
	local riders = Trial.wall(result)
	for index, event in result.phaseEvents do
		if event == riders then
			steps.riders = index
		elseif (event.feature == "gate" or event.feature == "eastTower")
			and (event.code == "objectiveWon" or event.code == "objectiveHeld" or event.code == "objectiveSkipped") then
			steps[event.feature] = index
		end
	end
	return steps
end

local function lastWord(result: any): string
	return if result.outcome == "attackerWin" then "Taken" else "Held"
end

local function loss(result: any): number
	local casualties = result.attackerCasualties
	return casualties.vanguard + casualties.archers + casualties.riders
end

function Trial.read(state: any, result: any): string
	local event = Trial.wall(result)
	local account = if event then event.text else result.phaseEvents[#result.phaseEvents].text
	if state.first == nil then
		state.first = result
		return string.format("First vision   /   %s, %d lost\n%s", lastWord(result), loss(result), account)
	end
	state.last = result
	local summary = string.format("%s, %d lost   →   %s, %d lost\n%s",
		lastWord(state.first), loss(state.first), lastWord(result), loss(result), account)
	-- The prediction belongs to the wizard. Only an observed wall event
	-- can answer it, even if the final victory went the other way.
	if state.prediction and event then
		local guess = if state.prediction == "enteredFort" then "You foresaw the Riders entering." else "You foresaw the Riders stopping."
		local verdict = if state.prediction == event.code then "You saw it coming." else "Look again at the wall."
		return summary .. "\n" .. guess .. " " .. verdict
	end
	return summary
end

function Trial.prompt(state: any): string
	if not state.first then
		return "Arthur rides for Ring Fort. Look ahead before the bell sounds."
	elseif state.last then
		local event = Trial.wall(state.last)
		if event and event.code == "enteredFort" and state.last.outcome == "attackerWin" then
			return "Arthur slips the gate bolt into your palm. “Keep it, Merlin. Next time I’ll remember the door.”"
		end
		return "The bell sounds again. Turn back time and try a different landing."
	elseif state.anchor == "eastTower" then
		return "Stay beneath the east tower. Did clearing it make a door?"
	elseif state.anchor then
		return "Waylight will lead the riders from EAST to " .. assert(Config.objective(state.anchor)).short .. ". Will they get inside?"
	end
	return "Where should your staff lead the riders after EAST? Touch a mark on the wall."
end

return Trial
