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

local function account(result: any): string
	local team = result.fixedForces and result.fixedForces.defender
	local verdict = if result.outcome == "defenderWin" then "Held" else "Fell"
	if type(team) ~= "table" or type(team.gate) ~= "number" or type(team.barricade) ~= "number"
		or type(team.keep) ~= "number" then return verdict end
	return string.format("%s   /   Gate %d   ·   Block %d   ·   Keep %d", verdict, team.gate, team.barricade, team.keep)
end

function Drill.describe(state: any, result: any): string
	local one, two = state.records.guardGate, state.records.holdKeep
	if one and two then
		local changed = ""
		for i, event in one.phaseEvents do
			local other = two.phaseEvents[i]
			if other and (event.code ~= other.code or event.text ~= other.text or event.casualties ~= other.casualties) then
				changed = string.format("\nFirst change   /   %s, step %d\n%s\n%s",
					string.upper(event.phase), i, "Guard gate   /   " .. event.text, "Hold keep   /   " .. other.text)
				break
			end
		end
		return account(one) .. "\n" .. account(two) .. changed
	end
	return account(result) .. "\nTry the other defense against the same routes."
end

return Drill
