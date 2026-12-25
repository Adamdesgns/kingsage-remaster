--!strict
-- A pair of fixed stories checked against the offline market rehearsal.
-- The stable counts belong to the characters. No account, sale or reward.
local Saddle = {}
Saddle.ink = {
	version = 1, dispatchMs = 10000, arrivalMs = 50000, deadlineMs = 60000,
	firstHorseMs = 9000000, pairMs = 18000000,
	keep = { home = 2, ally = 0 }, sell = { home = 0, ally = 2 },
}
local ink = Saddle.ink

local function hours(ms: number): string
	local h, m = ms // 3600000, ms // 60000 % 60
	return string.format("%dh", h) .. (if m > 0 then string.format(" %dm", m) else "")
end

function Saddle.begin()
	local stage = "choice"
	local kept = false
	local sent = false

	local function choose(id: string): boolean
		if stage == "choice" and id == "reserve" then
			kept, stage = true, "home"
		elseif stage == "choice" and id == "sendPair" then
			stage = "road"
		elseif stage == "road" and id == "farSight" then
			sent, stage = true, "fort"
		elseif (stage == "home" or stage == "fort") and id == "rewindSaddle" then
			stage = "choice"
		elseif (stage == "home" or stage == "fort") and kept and sent and id == "weigh" then
			stage = "puzzle"
		elseif stage == "puzzle" and id == "firstHorse" then
			stage = "single"
		elseif stage == "single" and id == "weigh" then
			stage = "puzzle"
		elseif stage == "puzzle" and id == "fullPair" then
			stage = "answer"
		elseif stage == "answer" and id == "resetSaddle" then
			kept, sent, stage = false, false, "choice"
		else
			return false
		end
		return true
	end

	local function page()
		local home, ally = ink.keep.home, ink.keep.ally
		local actions: { { id: string, text: string } } = {}
		local function add(id: string, text: string)
			table.insert(actions, { id = id, text = text })
		end
		local line = "Two riders need mounts at Rowan’s mill. Two more wait at Elin’s fort. Only one pair is ready."
		local prompt = "Who rides before the bell in " .. ink.deadlineMs // 1000 .. " seconds? Try both futures."
		if stage == "choice" then
			add("reserve", "Keep pair")
			add("sendPair", "Send pair")
		elseif stage == "road" then
			home, ally = 0, 0
			line = string.format("The horses set off after %ds. The ride takes %ds. Elin’s payment waits until they arrive.",
				ink.dispatchMs // 1000, (ink.arrivalMs - ink.dispatchMs) // 1000)
			prompt = "Cast Far Sight to follow them to the fort."
			add("farSight", "Far Sight")
		else
			if stage ~= "home" then home, ally = ink.sell.home, ink.sell.ally end
			if stage == "home" or stage == "fort" then
				line = if stage == "home" then "Rowan’s messengers ride. Elin’s saddles hang empty. No payment changes hands."
					else string.format("Elin receives both horses with %ds left. Rowan gets paid but has no mounts for his messengers.",
						(ink.deadlineMs - ink.arrivalMs) // 1000)
				if kept and sent then
					prompt = "You saw both futures. Look back at the empty stable."
					add("weigh", "Compare")
				else
					prompt = "Rewind and see who waits if you " .. (if kept then "send the pair." else "keep the pair.")
				end
				add("rewindSaddle", "Rewind")
			elseif stage == "puzzle" then
				line = "After the sale, Rowan still raises horses. His stable adds one every " .. hours(ink.firstHorseMs) .. "."
				prompt = "How long from the first request until he has two again?"
				add("firstHorse", hours(ink.firstHorseMs))
				add("fullPair", hours(ink.pairMs))
			elseif stage == "single" then
				line = "One horse, two riders. ‘Which one of us gets to walk?’ asks the baker."
				prompt = "Give the stable time to raise a second horse."
				add("weigh", "Try again")
			else
				line = "In " .. hours(ink.pairMs) .. " Rowan has another pair. Merlin lifts a saddle. It bears Rowan’s leaf and Elin’s gate."
				prompt = "The same saddle has served two houses. Only one could ride at the bell."
				add("resetSaddle", "Start over")
			end
		end
		add("book", "Back to book")
		return {
			heading = "The Empty Saddle", line = line, prompt = prompt, actions = actions,
			home = home, ally = ally, travelling = stage == "road",
			note = if stage == "road" then "Two on the road"
				elseif stage == "choice" then string.format("Rowan   %d     ·     Elin   %d", home, ally)
				else string.format("At bell   ·   Rowan %d   /   Elin %d", home, ally),
			canPick = stage == "choice" or stage == "puzzle",
		}
	end
	return { choose = choose, page = page }
end
return Saddle
