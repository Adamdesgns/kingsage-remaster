--!strict
-- Two nights from Elin's practice archive. Each entry is checked against
-- a saved and restored game-core replay. No city orders or clocks are read.
local Supper = {}
Supper.ink = {
	version = 1,
	waves = {
		{
			wave = 1, step = 12, phase = "keep",
			guardGate = { gate = 17, keep = 10, held = false, left = 0, code = "siegeWon" },
			holdKeep = { gate = 12, keep = 16, held = true, left = 13, code = "siegeLost" },
		},
		{
			wave = 2, step = 5, phase = "wall",
			guardGate = { gate = 17, keep = 10, held = true, left = 36, code = "objectiveHeld" },
			holdKeep = { gate = 12, keep = 16, held = false, left = 0, code = "objectiveWon" },
		},
	},
}
local names: { [string]: string } = { guardGate = "Guard gate", holdKeep = "Hold keep" }
local account: { [string]: string } = {
	objectiveHeld = "The archers and riders cannot break the guarded gate. The Vanguard never gets inside.",
	objectiveWon = "The smaller gate guard gives way. The Vanguard follows the riders inside.",
	siegeWon = "The Vanguard breaks either gate guard. Too few defenders are left at the keep doors.",
	siegeLost = "The gate breaks. The extra guards at the keep stop the last charge.",
}

function Supper.begin()
	local wave, stage = 2, "supper"
	local post: string? = nil
	local ashes = false

	local function choose(id: string): boolean
		if stage == "supper" and not post and names[id] then
			post = id
		elseif stage == "supper" and post and id == "changePost" then
			post = nil
		elseif stage == "supper" and post and id == "sealPost" then
			stage = "sealed"
		elseif stage == "sealed" and id == "firstLight" then
			stage = "dawn"
		elseif stage == "dawn" and not ashes and id == "readAshes" then
			ashes = true
		elseif stage == "dawn" and id == "rewindMeal" then
			stage, post, ashes = "supper", nil, false
		elseif stage == "dawn" and ashes and id == "nextNight" and post and Supper.ink.waves[wave][post].held then
			stage, post, ashes, wave = "supper", nil, false, 3 - wave
		else
			return false
		end
		return true
	end

	local function page()
		local night = Supper.ink.waves[wave]
		local actions: { { id: string, text: string } } = {}
		local function add(id: string, text: string)
			table.insert(actions, { id = id, text = text })
		end
		local note = if wave == 2 then "First night" else "Second night"
		local line = if wave == 2 then "Arthur’s chair stands empty. Only archers and riders will strike the gate. The Vanguard needs a way in."
			else "This time the Vanguard itself will break through the gate. The riders turn in from the east tower."
		local prompt = "Where should Elin put her strongest guard?"
		local held: boolean? = nil
		if not post then
			add("guardGate", names.guardGate)
			add("holdKeep", names.holdKeep)
		else
			local result = night[post]
			note ..= "   ·   " .. names[post]
			if stage == "supper" then
				prompt = string.format("%d at the gate, %d at the keep. Sealing locks this choice until dawn.", result.gate, result.keep)
				add("sealPost", "Seal orders")
				add("changePost", "Change post")
			elseif stage == "sealed" then
				line = "Elin takes your sealed orders. The candle gutters. Arthur’s supper goes cold."
				prompt = "Cast First Light to see how the fort fared without you."
				add("firstLight", "First Light")
			else
				held = result.held
				if ashes then
					line = string.format("Step %d   /   %s. %s", night.step, string.upper(night.phase), account[result.code])
					prompt = if not result.held then "Turn back to supper. Change only the guard."
						elseif wave == 2 then "Arthur rides in before breakfast. Tomorrow the scouts bring different news."
						else "‘I kept your supper warm,’ says Merlin. Arthur hands him a stone-cold turnip."
					if result.held then add("nextNight", if wave == 2 then "Next night" else "Start over") end
				else
					line = if result.held then string.format("Elin raises the banner. The fort held with %d defenders left.", result.left)
						else "A torn banner hangs over the gate. The practice fort fell."
					prompt = "Read the ashes to find the moment your orders mattered."
					add("readAshes", "Read ashes")
				end
				add("rewindMeal", "Rewind")
			end
		end
		add("book", "Back to book")
		return {
			heading = "The King Who Waited", line = line, prompt = prompt, note = note, actions = actions,
			stage = stage, post = post, held = held, canPick = post == nil,
		}
	end
	return { page = page, choose = choose }
end
return Supper
