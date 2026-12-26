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
	local after: string? = nil
	local correction: string? = nil

	-- Wind forward from the earliest cast to the first page of the book.
	-- Both branches use the same supplied moments. A lost reply can never
	-- turn the late cast into an early one, or prove the first one failed.
	local cast, check = memory.moments[3], memory.moments[1]
	local silence = cast.remainingMs - check.remainingMs
	local function solved(): boolean
		return moment == 3 and lit == "ash" and cast.ash.returnMs > silence
	end

	local function vision(stage: string)
		local actions: { Action } = {}
		local function add(id: string, text: string)
			table.insert(actions, { id = id, text = text })
		end
		local line, prompt, note = "", "", "The unanswered flame"
		if stage == "silence" then
			line = string.format("Go back to the flash. You lit Ash %s ago. Rain drowned the light. No answer.", time(silence))
			prompt = correction or "“Did they turn, Merlin?” Arthur is waiting."
			add("assumeTurn", "They turned")
			add("tracks", "Read tracks")
			add("assumeLoss", "They rode on")
		elseif stage == "turn" then
			note = "First sight"
			line = string.format("On the March shows %d Ash riders returning. Still %s from home. The raid could reach us in %s.",
				cast.ash.count, time(cast.ash.returnMs - silence), time(check.remainingMs))
			prompt = correction or "How many of these riders can guard the gate right now?"
			add("countHome", "All " .. cast.ash.count)
			add("readHome", "None yet")
		elseif stage == "home" then
			note = "First sight"
			line = string.format("Hooves on stone. All %d reach the gate with %s to spare. The signal got through. Only the answer was lost.",
				cast.ash.count, time(cast.ash.marginMs))
			prompt = "Now see the same rain swallow the call itself."
			add("otherNight", "Other future")
		elseif stage == "lost" then
			note = "Second sight"
			line = string.format("Both parties are still riding out. Oak can bring %d back in %s. Ash needs %s to bring %d.",
				check.oak.count, time(check.oak.returnMs), time(check.ash.returnMs), check.ash.count)
			prompt = "One spark left. Who can beat the first possible raid in " .. time(check.remainingMs) .. "?"
			add("chooseAsh", "Light Ash")
			add("chooseOak", "Light Oak")
		elseif stage == "late" then
			note = "Second sight"
			line = "The raid could beat Ash by " .. time(-check.ash.marginMs) .. ". Each second they rode away adds a second to their ride back."
			prompt = "Wind back to the moment you read the tracks."
			add("retrySpark", "Rewind")
		else
			note = "Second sight"
			line = string.format("Oak brings %d home with %s to spare. Arthur lifts the burnt hook. “This told me we called. The hoofprints told me who heard.”",
				check.oak.count, time(check.oak.marginMs))
			prompt = "Look for the two lamp hooks inside your gate. Only one can still carry a light."
			add("againLight", "See it again")
		end
		if stage ~= "silence" then add("book", "Back to book") end
		return { heading = "Afterlight", note = note, line = line, prompt = prompt, actions = actions, afterlight = stage }
	end

	local function page()
		if after then return vision(after) end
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
			if solved() then table.insert(actions, { id = "afterlight", text = "Afterlight" })
			else table.insert(actions, { id = "retry", text = "Try again" }) end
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
			offerAfterlight = solved(), clock = m, span = math.max(memory.moments[3].latestMs, memory.moments[1].ash.returnMs) }
	end

	local function choose(id: string): boolean
		if after then
			if after == "silence" and (id == "assumeTurn" or id == "assumeLoss") then
				correction = "The same silence could mean either. Look for a sign on the road."
			elseif after == "silence" and id == "tracks" then
				after, correction = "turn", nil
			elseif after == "turn" and id == "countHome" then
				correction = "They are still riding. Who is here now?"
			elseif after == "turn" and id == "readHome" then
				after, correction = "home", nil
			elseif after == "home" and id == "otherNight" then after = "lost"
			elseif after == "lost" and id == "chooseOak" then after = "oak"
			elseif after == "lost" and id == "chooseAsh" then after = "late"
			elseif after == "late" and id == "retrySpark" then after = "lost"
			elseif after == "oak" and id == "againLight" then after = nil
			else return false end
		elseif id == "afterlight" and solved() then after = "silence"
		elseif (id == "ash" or id == "oak") and not lit then lit = id
		elseif id == "retry" and lit then lit = nil
		elseif id == "earlier" and moment < #memory.moments then moment, lit = moment + 1, nil
		elseif id == "resetBell" and moment == #memory.moments then moment, lit = 1, nil
		else return false end
		return true
	end
	return { page = page, choose = choose }
end

return Beacon
