--!strict
-- Elin's two drills are disposable practice plans. The only choice sent
-- with a fixed wave is an existing defensePlan. No city preference is set.
local Drill = {}
Drill.posts = {
	{ id = "guardGate", label = "Guard gate" },
	{ id = "holdKeep", label = "Hold keep" },
}

function Drill.new()
	return { wave = 1, post = nil :: string?, records = {} :: { [string]: any } }
end

function Drill.orders(wave: number, config: any, trial: any): (any, any)
	-- Same attacker that the player could have guided personally as Merlin.
	if wave == 1 then return trial.plan("gate") end
	assert(wave == 2, "Unknown attack")
	local routes, objectives = config.defaults()
	for _, squad in config.SQUADS do
		objectives[squad.id] = if squad.id == "vanguard" then "keep" else "gate"
		routes[squad.id] = config.defaultRoute(squad.id, "gate")
	end
	return routes, objectives
end

function Drill.brief(wave: number): string
	if wave == 1 then
		return "Elin hands you the gate keys. The Vanguard attacks the gate. Riders will turn in after the east tower. Where will you make your stand?"
	end
	return "The second army has changed its orders. Only Archers and Riders attack the gate. Their Vanguard is heading straight for the keep."
end

-- These reports are written for Merlin, the attacker. Elin keeps the
-- observation and leaves out the attacker's second-person instructions.
function Drill.narrate(event: any): string
	local text = tostring(event.text or "No account of this stage.")
	if event.code == "siegeWon" or event.code == "blockedAtWall" then
		return string.match(text, "^.-%.") or text
	end
	return text
end

-- A stale response for the other post (or even the other wave) cannot
-- supply a carving, change a route or decide a watch.
function Drill.matches(record: any, request: any, config: any): boolean
	if type(record) ~= "table" or record.mode ~= "practice" or type(record.validated) ~= "table"
		or not config.validateRequest(record.validated)
		or config.fingerprint(record.validated) ~= config.fingerprint(request)
		or (record.outcome ~= "defenderWin" and record.outcome ~= "attackerWin")
		or type(record.phaseEvents) ~= "table" or #record.phaseEvents < 1 then return false end
	for i = 1, #record.phaseEvents do
		local event = record.phaseEvents[i]
		if type(event) ~= "table" or type(event.text) ~= "string" or type(event.phase) ~= "string" then return false end
	end
	return true
end

local function account(post: string, result: any): string
	local team = result.fixedForces and result.fixedForces.defender
	local verdict = post .. "   /   " .. (if result.outcome == "defenderWin" then "Held" else "Fell")
	if type(team) ~= "table" or type(team.gate) ~= "number" or type(team.barricade) ~= "number"
		or type(team.keep) ~= "number" then return verdict end
	return string.format("%s\nGate %d   ·   Block %d   ·   Keep %d", verdict, team.gate, team.barricade, team.keep)
end

function Drill.difference(state: any, review: any)
	local one, two = state.records.guardGate, state.records.holdKeep
	if not one or not two then return nil end
	local step = review.firstChange(one, two)
	if not step then return nil end
	local event, other = one.phaseEvents[step], two.phaseEvents[step]
	if not event or not other then return nil end
	return {
		step = step,
		title = string.format("First change   /   %s, step %d", string.upper(event.phase), step),
		lines = "Guard gate   /   " .. Drill.narrate(event) .. "\nHold keep   /   " .. Drill.narrate(other),
	}
end

function Drill.describe(state: any, result: any, review: any): string
	local one, two = state.records.guardGate, state.records.holdKeep
	if one and two then
		local change = Drill.difference(state, review)
		local changed = if change then "\n" .. change.title else ""
		return account("Guard gate", one) .. "\n" .. account("Hold keep", two) .. changed
	end
	return account(if state.post == "guardGate" then "Guard gate" else "Hold keep", result) .. "\nTry the other defense against the same routes."
end

-- A watch is a reading of two complete pairs of reports. If a future
-- balance pass changes what they teach, leave the ordinary reports alone.
function Drill.watchable(waves: any, review: any): boolean
	for wave = 1, 2 do
		local records = waves[wave]
		if not records or not records.guardGate or not records.holdKeep then return false end
		if records.guardGate.outcome == records.holdKeep.outcome then return false end
		for _, post in Drill.posts do
			local record = records[post.id]
			local last = record.phaseEvents[#record.phaseEvents]
			if last.phase ~= "keep" or last.code ~= (if record.outcome == "defenderWin" then "siegeLost" else "siegeWon") then return false end
		end
		local change = Drill.difference({ records = records }, review)
		if not change then return false end
		local a, b = records.guardGate.phaseEvents[change.step], records.holdKeep.phaseEvents[change.step]
		if a.feature ~= b.feature or a.phase ~= b.phase or a.code == b.code then return false end
		if a.feature == "keep" then
			if change.step ~= #records.guardGate.phaseEvents or change.step ~= #records.holdKeep.phaseEvents then return false end
		elseif a.feature == "gate" then
			for _, post in Drill.posts do
				local record = records[post.id]
				local event = record.phaseEvents[change.step]
				if event.phase ~= "wall" or event.code ~= (if record.outcome == "defenderWin" then "objectiveHeld" else "objectiveWon") then return false end
			end
		else
			return false
		end
	end
	return true
end

function Drill.call(wave: number): string
	return if wave == 1 then "Vanguard boots at the gate. Riders are turning in from the east tower. Where do you stand?"
		else "Bows and horses at the gate. The Vanguard is pushing for the keep. Where do you stand?"
end

function Drill.lesson(state: any, review: any): string
	local step = assert(Drill.difference(state, review)).step
	local record = state.records[state.post]
	local event = record.phaseEvents[step]
	local post = if state.post == "guardGate" then "Guard gate" else "Hold keep"
	local held = record.outcome == "defenderWin"
	local reason = if event.feature == "gate"
		then (if held then "Those two squads could not break your gate. No one got through."
			else "The gate gave way. Even your last line at the keep could not stop them.")
		else (if held then "They broke through the gate, but your last line stopped them at the keep."
			else "They broke through the gate and overwhelmed the last guards at the keep.")
	return post .. (if held then "   /   Held" else "   /   Fell") .. "\n" .. reason
end

return Drill
