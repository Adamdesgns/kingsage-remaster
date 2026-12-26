--!strict
-- The fixed choices are checked against the shared repair and invitation
-- rehearsal. The book has no access to a player's clan, stock or identity.
local Guest = {}
Guest.ink = {
	version = 1, crossing = "v1:2:2:S", guest = "Rhys",
	unfinished = "UNFINISHED", fighter = "INELIGIBLE", witness = "INELIGIBLE",
	anonymous = true, hidden = true, vacated = true,
}

local notes: { [string]: string } = {
	bridge = "Lost crossing", choose = "Two marks", elin = "Seat taken", merlin = "A witness",
	rhys = "An invitation", private = "Blank card", named = "Signed card", hidden = "Folded card",
	done = "Rhys’s oar",
}

function Guest.begin()
	local step = "bridge"
	local function choose(id: string): boolean
		if step == "bridge" and id == "trace" then
			step = "choose"
		elseif step == "choose" and (id == "elin" or id == "merlin" or id == "rhys") then
			step = id
		elseif (step == "elin" or step == "merlin") and id == "reconsider" then
			step = "choose"
		elseif step == "rhys" and id == "welcome" then
			step = "private"
		elseif step == "private" and id == "sign" then
			step = "named"
		elseif step == "named" and id == "hideName" then
			step = "hidden"
		elseif (step == "hidden" or step == "private") and id == "closeHall" then
			step = "done"
		elseif step == "done" and id == "again" then
			step = "bridge"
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
		local line = "The river took the old crossing. Arthur saved a chair for someone who helped rebuild it."
		local prompt = "Cast Trace to read the marks on the new bridge."
		if step == "bridge" then
			action("trace", "Cast Trace")
		elseif step == "choose" then
			line = "Elin carved a gate. Rhys carved an oar. Elin rides with the twelve. Merlin watched from the bank."
			prompt = "Who helped build the bridge and has no seat among the twelve?"
			action("elin", "Elin")
			action("merlin", "Merlin")
			action("rhys", "Rhys")
		elseif step == "elin" or step == "merlin" then
			line = if step == "elin" then "Elin laid a stone, but her sword already has a place at the table."
				else "“I remember every stone,” says Merlin. “I carried none of them.”"
			prompt = "Which maker has no seat among the twelve?"
			action("reconsider", "Try again")
		elseif step == "rhys" then
			line = "Rhys set the first stone. Arthur pulls out the chair with the crossed oars."
			prompt = "“Will you sit with us, ferryman?”"
			action("welcome", "Take the seat")
		elseif step == "private" then
			line = "Rhys sits down. The place card is blank. He can share his name or leave it off."
			prompt = "Choose for Rhys."
			action("sign", "Sign the card")
			action("closeHall", "Leave it blank")
		elseif step == "named" then
			line = "Rhys writes his name. Across the hall, a boy asks how to spell it."
			prompt = "The ferryman can still take his name back."
			action("hideName", "Fold the card")
		elseif step == "hidden" then
			line = "Rhys folds the card. His name is private again. His bowl is still warm."
			prompt = "What will remain when the guests go home?"
			action("closeHall", "End supper")
		else
			line = "The chair stands empty. Tomorrow the first cart will cross the river on Rhys’s stone."
			prompt = "At Saltmarsh, find the notched oar by the empty chair. Choose “Read the carving”."
			action("again", "Start over")
		end
		action("book", "Back to book")
		return {
			heading = "The Guest at the Bridge", line = line, prompt = prompt, note = notes[step], actions = actions,
			stage = step, canPick = step == "choose" or step == "private",
		}
	end
	return { choose = choose, page = page }
end
return Guest
