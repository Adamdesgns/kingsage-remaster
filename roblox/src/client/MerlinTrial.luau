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

-- Arthur can only question this particular pair of witnessed rides.
-- The first difference comes from the reports, never from a button name.
local function witnessed(result: any, anchor: string?, outcome: string, decision: string, point: any): any?
	if type(result) ~= "table" or result.mode ~= "practice" or result.outcome ~= outcome
		or not Config.validateRequest(result.validated) or type(result.phaseEvents) ~= "table" then return nil end
	local routes, objectives = Trial.plan(anchor)
	if Config.fingerprint(result.validated) ~= Config.fingerprint({
		version = Config.VERSION, defensePlan = Config.DEFENSE_PLAN, routes = routes, objectives = objectives,
	}) then return nil end
	local seen = {}
	for index, event in result.phaseEvents do
		if type(event) ~= "table" then return nil end
		local objective = event.feature == "gate" or event.feature == "eastTower"
		if objective and (event.code == "objectiveWon" or event.code == "objectiveHeld" or event.code == "objectiveSkipped") then
			if seen[event.feature] or event.code ~= "objectiveWon" then return nil end
			seen[event.feature] = index
		elseif event.squad == "riders" and (event.code == "blockedAtWall" or event.code == "enteredFort") then
			if seen.step or not seen.gate or not seen.eastTower or event.code ~= decision
				or type(event.position) ~= "table" or event.position.x ~= point.x or event.position.y ~= point.y then return nil end
			seen.step = index
		end
	end
	return if seen.step then seen else nil
end

function Trial.testimony(first: any, last: any, review: any): any?
	if not review or not review.previous or not review.jump then return nil end
	local stopped = witnessed(first, nil, "defenderWin", "blockedAtWall", Config.EAST_TOWER)
	local entered = witnessed(last, "gate", "attackerWin", "enteredFort", Config.GATE)
	if not stopped or not entered or entered.step ~= review.jump or stopped.step ~= entered.step
		or stopped.gate ~= entered.gate or stopped.eastTower ~= entered.eastTower then return nil end
	return entered
end

-- A local reenactment. The iron is a prop, never a reward. Only the two
-- reviewed memories can supply the lines and the positions of the marks.
function Trial.boltPage(proof: any, stage: string, key: string?): any?
	if not proof then return nil end
	if stage == "offer" then
		local line = "“Merlin, I watched the same battle twice. Show me where the two rides first changed.”"
		if key == "gate" then
			line = string.format("Step %d. The gate team broke the gate open both times. What changed later?", proof.gate)
		elseif key == "eastTower" then
			line = string.format("Step %d. The east tower fell both times. Its arrows stopped. The wall stood.", proof.eastTower)
		elseif key == "riders" then
			return Trial.boltPage(proof, "proof")
		elseif key then return nil end
		return { bolt = "offer", line = line, question = "Find the first change." }
	elseif stage == "proof" then
		local line = string.format("Step %d. The first Riders stopped at EAST. The second group got inside.", proof.step)
		if key == "eastTower" then
			line = "“Here my riders stopped on the first ride. A fallen tower still leaves a wall.”"
		elseif key == "westTower" then
			line = "“Too far, Merlin. Start at EAST and trace the one new turn.”"
		elseif key == "gate" then
			return { bolt = "gift", line = "“I kept this bolt for years. We opened the gate twice. Only once did I tell the riders to use it.”",
				question = "Arthur puts the iron in your hand." }
		elseif key then return nil end
		return { bolt = "proof", line = line, question = "Place the bolt where they entered." }
	end
	return nil
end

function Trial.prompt(state: any): string
	if not state.first then
		return "Arthur rides for Ring Fort. Look ahead before the bell sounds."
	elseif state.last then
		local event = Trial.wall(state.last)
		if event and event.code == "enteredFort" and state.last.outcome == "attackerWin" then
			return "Arthur lays a gate bolt on the map. “One turn, Merlin. Show me.”"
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
