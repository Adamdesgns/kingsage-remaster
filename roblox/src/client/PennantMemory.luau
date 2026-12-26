--!strict
-- A private replay of the three tested cues. The names and the ribbon are
-- part of the story. The result is printed from the offline referee.
local Pennant = {}
Pennant.ink = {
	version = 1, marks = { 1000, 2000, 3000 }, contactMs = 4000, finishMs = 7000,
	outcomes = { { west = 0, east = 1 }, { west = 1, east = 1 }, { west = 0, east = 1 } },
}

function Pennant.begin()
	local stage = "start"
	local choice = 0
	local function choose(id: string): boolean
		if stage == "start" and id == "slow" then
			stage = "marks"
		elseif stage == "marks" and (id == "early" or id == "silver" or id == "late") then
			choice = if id == "early" then 1 elseif id == "silver" then 2 else 3
			stage = "contact"
		elseif stage == "contact" and id == "recover" then
			stage = "finish"
		elseif stage == "finish" and id == "rewindPass" then
			choice, stage = 0, "marks"
		elseif stage == "finish" and id == "watch" then
			stage = "stands"
		elseif stage == "stands" and id == "returnPass" then
			stage = "finish"
		else
			return false
		end
		return true
	end

	local function page()
		local actions: { { id: string, text: string } } = {}
		local function action(id: string, text: string)
			table.insert(actions, { id = id, text = text })
		end
		local line = "Arthur rides in blue. Elin wears red. Each has the same lance and a ribbon to catch."
		local prompt = "Cast Slow Time and guide Arthur’s hand."
		local marks = Pennant.ink.marks
		local note = "Arthur starts on the left"
		if stage == "start" then
			action("slow", "Slow Time")
		elseif stage == "marks" then
			note = string.format("Red %ds   Silver %ds   Gold %ds", marks[1] // 1000, marks[2] // 1000, marks[3] // 1000)
			line = "Three pennants mark the rail. Elin lowers her lance at silver. Arthur wants to try another mark."
			prompt = "Where should Arthur lower his lance?"
			action("early", "Red")
			action("silver", "Silver")
			action("late", "Gold")
		else
			local points = Pennant.ink.outcomes[choice]
			note = string.format("Lance lowered at %ds", marks[choice] // 1000)
			local tied = points.west == points.east
			local score = string.format("Arthur %d   ·   Elin %d", points.west, points.east)
			if stage == "contact" then
				line = if tied then "Both riders catch a ribbon at the rail."
					elseif choice == 1 then "Arthur lowers too early. His tip rides high. Elin catches her ribbon."
					else "Arthur lowers too late. Only Elin catches a ribbon."
				prompt = score .. "   /   " .. Pennant.ink.contactMs // 1000 .. "s"
				action("recover", "Ride clear")
			elseif stage == "finish" then
				line = "Both lances rise. The horses slow to a walk at the far ends of the rail."
				prompt = score .. "   /   " .. Pennant.ink.finishMs // 1000 .. "s"
				action("rewindPass", "Rewind")
				action("watch", "Watch")
			else
				line = "From the stands, see how far apart the horses pass. Only the tips of the lances reach across the rail."
				prompt = "“The ribbon is the prize,” says Elin. “The horse is a friend.”"
				action("returnPass", "Return")
			end
		end
		action("book", if stage == "marks" then "Book" else "Back to book")
		return {
			heading = "The Silver Pennant", note = note, line = line, prompt = prompt, actions = actions,
			stage = stage, choice = choice, canPick = stage == "marks",
			hit = choice > 0 and Pennant.ink.outcomes[choice].west == 1,
		}
	end
	return { choose = choose, page = page }
end

return Pennant
