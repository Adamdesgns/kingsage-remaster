--!strict
-- A short, replayable memory. Its only input is the public exercise in the
-- world snapshot. The player never sends an order, even on the last page.
local Story = {}
export type Action = { id: string, text: string }
export type Page = {
	heading: string, line: string, prompt: string, actions: { Action },
	scale: number?, limit: number?, road: number?, woods: number?,
	secondSight: boolean?, chair: boolean?, vision: { ferry: boolean, used: number }?,
}
export type State = { page: () -> Page, choose: (string) -> boolean }

local function time(ms: number): string
	return (string.format("%.3f", ms / 1000):gsub("0+$", ""):gsub("%.$", "")) .. "s"
end

local function interval(ms: any): boolean
	return type(ms) == "number" and ms >= 0 and ms <= 3600000 and ms % 1 == 0
end

local function valid(leg: any): boolean
	return type(leg) == "table" and interval(leg.spottedMs) and interval(leg.arrivalMs)
		and leg.spottedMs < leg.arrivalMs
end

local function readable(m: any): boolean
	return type(m) == "table" and m.version == 1 and valid(m.road) and valid(m.woods)
		and interval(m.ferryMs) and interval(m.chainMs)
		-- No misleading advice if an incompatible balance change removes
		-- the tradeoff. Data outside this contract needs a new story.
		and m.road.arrivalMs < m.ferryMs and m.ferryMs <= m.woods.arrivalMs
		and m.woods.arrivalMs - m.woods.spottedMs < m.chainMs
		and m.chainMs <= m.road.arrivalMs - m.road.spottedMs
end

function Story.begin(fixture: any, carving: boolean): State?
	-- Hold one edition of the two nights until the reader puts the oar
	-- back. The inscription survives even if the exercise is unavailable.
	local memory: any = nil
	if readable(fixture) then
		memory = {
			ferryMs = fixture.ferryMs, chainMs = fixture.chainMs,
			road = { spottedMs = fixture.road.spottedMs, arrivalMs = fixture.road.arrivalMs },
			woods = { spottedMs = fixture.woods.spottedMs, arrivalMs = fixture.woods.arrivalMs },
		}
	elseif not carving then
		return nil
	end
	local inscription = carving
	local night, route, ending = 1, "", false

	local function page(): Page
		if inscription then
			local actions: { Action } = {}
			if memory then table.insert(actions, { id = "secondSight", text = "Cast Second Sight" }) end
			table.insert(actions, { id = "leave", text = "Set the oar back" })
			return {
				heading = "Under the oar",
				line = "“They say I saved a king. I saw twelve wet lads and a man in a very fine coat. I charged him for thirteen.”",
				prompt = "Rhys, ferryman of Saltmarsh\nA little sun is carved beside his name.",
				actions = actions,
			}
		end
		if ending then
			return {
				secondSight = carving,
				chair = true,
				heading = "The thirteenth chair",
				line = "“Rhys rowed back alone for Arthur. At dawn the twelve stood for their king. Arthur pulled out the thirteenth chair for Rhys.”",
				prompt = if carving then "A ripple takes the hall. Only the little sun remains beneath your thumb."
					else "In my day, his chair stood just left of the stone bridge on the old road south from (19, 33).",
				actions = { { id = "again", text = if carving then "Cast again" else "Play again" },
					{ id = "leave", text = if carving then "Set the oar back" else "Back to town" } },
			}
		end
		local ferry = night == 1
		local limit = if ferry then memory.ferryMs else memory.chainMs
		local function elapsed(leg: any): number
			return if ferry then leg.arrivalMs else leg.arrivalMs - leg.spottedMs
		end
		local road, woods = elapsed(memory.road), elapsed(memory.woods)
		local actions: { Action } = {
			{ id = "road", text = "Road   " .. time(road) },
			{ id = "woods", text = "Woods   " .. time(woods) },
		}
		local line = if ferry
			then "“Arthur had twelve guards. I set thirteen places for his guests. Bring the twelve to Rhys’s last ferry and I’ll tell you why.”"
			else "“Next night the twelve came back for Arthur. The watch needs " .. time(limit) .. " to raise the chain once they see you. Beat them to the ford.”"
		local prompt = if ferry
			then "Travel time   /   Ferry leaves at " .. time(limit)
			else "Time in sight   /   Chain up at " .. time(limit)
		local vision = nil
		if route ~= "" then
			local leg = memory[route]
			local used = elapsed(leg)
			vision = { ferry = ferry, used = used }
			local margin = limit - used
			local door = if route == "road" then "Road" else "Woods"
			local rewind = if not carving then nil elseif route == "road" then "Rewind · Woods" else "Rewind · Road"
			if margin > 0 then
				line = if ferry then "“All twelve aboard with " .. time(margin) .. " to spare. Arthur stayed to guard the island.”"
					else "“The trees hid them for " .. time(leg.spottedMs) .. ". They cleared the ford with " .. time(margin) .. " to spare. Arthur was still on the island.”"
				actions = { { id = "next", text = if ferry then "The next night" else "Who sat there?" },
					{ id = "compare", text = rewind or "Try the other way" } }
			else
				local miss = if margin == 0 then "right on the bell" else time(-margin) .. " late"
				line = if ferry then "“We got there " .. miss .. ". All I could see was the white curl of his oar. Take the shorter way.”"
					else "“We were " .. miss .. ". The watch saw the helmets at " .. time(leg.spottedMs) .. ". Where could we hide them longer?”"
				actions = { { id = "compare", text = rewind or (if ferry then "Try the road" else "Try the woods") } }
			end
			prompt = door .. "   /   " .. time(used) .. (if ferry then " to ferry" else " in sight") .. "   /   Beat " .. time(limit)
		end
		return {
			secondSight = carving, vision = vision,
			heading = if ferry then "I     The last ferry" else "II     The iron chain",
			line = line, prompt = prompt, actions = actions,
			limit = limit, scale = math.max(limit, road, woods), road = road, woods = woods,
		}
	end

	local function choose(action: string): boolean
		-- Only the buttons on this page can advance it. Leaving belongs to
		-- the view, never to a quest log or a persistent completion flag.
		if action == "leave" then return false end
		local allowed = false
		for _, option in page().actions do
			if option.id == action then allowed = true end
		end
		if not allowed then return false end
		if action == "secondSight" then
			inscription = false
		elseif action == "again" then
			night, route, ending = 1, "", false
		elseif action == "next" then
			if night == 2 then ending = true else night, route = 2, "" end
		elseif action == "compare" then
			route = if route == "road" then "woods" else "road"
		else
			route = action
		end
		return true
	end
	return { page = page, choose = choose }
end

-- Advice at real review is optional reading. Use the recorded scout
-- identity and visible comparison, never a live foreign garrison.
function Story.counsel(route: string, guard: number, extra: number, seenOwner: string?, currentOwner: string): string
	if seenOwner and seenOwner ~= "" and currentOwner ~= "" and seenOwner ~= currentOwner then
		return "Your scout named a different ruler. Send a fresh spy before you trust that report."
	elseif guard == 0 then
		return "Every fighter here would march. Try Half if you want a guard at home."
	elseif extra <= 0 then
		return "A scout saw one moment. The garrison may have changed."
	elseif route == "woods" then
		return "The trees cost " .. extra .. "s. They hide you longer, but the watch can still see you."
	end
	return "The road saves " .. extra .. "s. The watch can spot your banners sooner."
end

Story.time = time
return Story
