--!strict
-- An optional chapter in Merlin's book. Walk the same timeline backwards
-- one bell at a time. The world service supplies both possible return trips.
local Beacon = {}
type Action = { id: string, text: string }

local function whole(n: any): boolean
	return type(n) == "number" and n >= 0 and n <= 3600000 and n % 1 == 0
end

local function readable(memory: any): boolean
	if type(memory) ~= "table" or memory.version ~= 1 or type(memory.moments) ~= "table"
		or #memory.moments ~= 3 then return false end
	for i = 1, 3 do
		local entry = memory.moments[i]
		if type(entry) ~= "table" or not whole(entry.remainingMs) or not whole(entry.latestMs)
			or entry.remainingMs >= entry.latestMs or (entry.best ~= "oak" and entry.best ~= "ash") then return false end
		local earlier = if i > 1 then memory.moments[i - 1] else nil
		if earlier and (entry.remainingMs ~= earlier.remainingMs + 1000 or entry.latestMs ~= earlier.latestMs + 1000) then return false end
		for _, id in { "oak", "ash" } do
			local crew = entry[id]
			if type(crew) ~= "table" or not whole(crew.returnMs) or not whole(crew.count) or crew.count == 0
				or crew.marginMs ~= entry.remainingMs - crew.returnMs then return false end
			if earlier and (crew.count ~= earlier[id].count or crew.returnMs ~= earlier[id].returnMs - 1000) then return false end
		end
		if entry[entry.best].marginMs <= 0 then return false end
	end
	-- This telling needs one uncertain arrival and one reversal.
	local m = memory.moments
	return m[1].oak.count < m[1].ash.count and m[1].best == "oak" and m[1].ash.marginMs < 0
		and m[2].ash.marginMs == 0 and m[2].best == "oak" and m[3].best == "ash"
end

function Beacon.begin(memory: any, time: (number) -> string)
	if not readable(memory) then return nil end
	local moment = 1
	local lit: string? = nil

	local function page()
		local m = memory.moments[moment]
		local prompt = string.format("Raid in %s to %s. Get all %d home before the first possible arrival.",
			time(m.remainingMs), time(m.latestMs), m.ash.count)
		local line = string.format("One spark, Merlin. Oak calls %d home in %s. Ash calls %d home in %s.",
			m.oak.count, time(m.oak.returnMs), m.ash.count, time(m.ash.returnMs))
		local actions: { Action } = {}
		if lit then
			local crew = m[lit]
			if crew.marginMs == 0 then
				line = "The riders reach the gate on the first possible bell. They might be too late. Wind back one more second."
			elseif crew.marginMs < 0 then
				line = "The raiders could arrive " .. time(-crew.marginMs) .. " before your riders. Wind back a second. The riders will be closer, too."
			elseif lit ~= m.best then
				line = "The smaller party is safe. There is time for the larger one now. Try the other flame."
			elseif lit == "oak" then
				line = string.format("You brought %d home with %s to spare. Can you save the larger party? Turn back the bell.", crew.count, time(crew.marginMs))
			else
				line = string.format("All %d home with %s to spare. Arthur finds two lamp hooks on the tower. One has burned clean through.", crew.count, time(crew.marginMs))
				prompt = "Call earlier and the riders have less road to ride back."
			end
			table.insert(actions, { id = "retry", text = "Try again" })
		else
			table.insert(actions, { id = "oak", text = "Light Oak" })
			table.insert(actions, { id = "ash", text = "Light Ash" })
		end
		if moment < #memory.moments then
			table.insert(actions, { id = "earlier", text = "Rewind 1s" })
		else
			table.insert(actions, { id = "resetBell", text = "Start over" })
		end
		if lit then table.insert(actions, { id = "book", text = "Back to book" }) end
		return { heading = "The Last Light", line = line, prompt = prompt, actions = actions, moment = moment, lit = lit,
			clock = m, span = math.max(memory.moments[3].latestMs, memory.moments[1].ash.returnMs) }
	end

	local function choose(id: string): boolean
		if (id == "ash" or id == "oak") and not lit then lit = id
		elseif id == "retry" and lit then lit = nil
		elseif id == "earlier" and moment < #memory.moments then moment, lit = moment + 1, nil
		elseif id == "resetBell" and moment == #memory.moments then moment, lit = 1, nil
		else return false end
		return true
	end
	return { page = page, choose = choose }
end

return Beacon
