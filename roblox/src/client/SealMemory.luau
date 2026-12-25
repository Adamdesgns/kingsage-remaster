--!strict
-- Two fixed, victorious battles from the practice book. The only choice
-- is the time between them. A rewind starts at the first claim.
local Seal = {}
Seal.ink = {
	version = 1, maximum = 1000, guards = { sent = 3, survived = 2 }, counts = 2, spent = 1,
	first = 500, quick = { minutes = 1, before = 500, remaining = 0, newHold = 300 },
	late = { minutes = 60, before = 510, remaining = 10, newHold = 0 },
}

function Seal.begin()
	local ink = Seal.ink
	local stage = "gate"
	local second: typeof(ink.quick)? = nil

	local function choose(id: string): boolean
		if stage == "gate" and id == "readSeal" then
			stage = "first"
		elseif stage == "first" and (id == "rideSoon" or id == "waitHour") then
			second = if id == "rideSoon" then ink.quick else ink.late
			stage = "second"
		elseif stage == "second" and id == "rewindSeal" then
			second, stage = nil, "first"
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
		local line = "Arthur’s two Counts win the first battle at Raven Keep. The warden still holds the keys."
		local prompt = "Cast Sight to read the seal on the gate."
		local note = "Raven Keep   /   First victory"
		local hold = ink.maximum
		local owner = "Warden"
		if stage == "gate" then
			action("readSeal", "Cast Sight")
		elseif not second then
			hold = ink.first
			line = string.format("%d of %d guards survive. Only one Count may press a claim. He breaks half the hold and spends his seal.",
				ink.guards.survived, ink.guards.sent)
			prompt = "Both attacks win. When should the second Count ride?"
			note = string.format("%d seal left   /   Same escort", ink.counts - ink.spent)
			action("rideSoon", "In 1 min")
			action("waitHour", "In 1 hour")
		else
			local result = second
			local drop = result.before - result.remaining
			note = if result.minutes == 1 then "One minute later" else "One hour later"
			if result.newHold > 0 then
				hold, owner = result.newHold, "Arthur"
				line = string.format("The hold is still %d. The second Count breaks all %d. The warden hands Arthur the keys.", result.before, drop)
				prompt = string.format("Arthur starts with a fragile hold of %d.", hold)
			else
				hold = result.remaining
				line = string.format("The keep regained %d. The Count breaks %d of %d. The warden keeps the keys.", result.before - ink.first, drop, result.before)
				prompt = string.format("The keep recovers 1%% an hour. %d remains.", hold)
			end
			action("rewindSeal", "Rewind")
		end
		action("book", "Book")
		return {
			heading = "The Count’s Seal", line = line, prompt = prompt, note = note,
			actions = actions, canPick = stage == "first", stage = stage, owner = owner, hold = hold, maximum = ink.maximum,
		}
	end
	return { choose = choose, page = page }
end

return Seal
