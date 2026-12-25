--!strict
-- Two tellings of a single decision. The printed times are checked against
-- the atlas, both banks and the two fictional repair receipts in game-core.
local Lake = {}
Lake.ink = {
	version = 1, clearsMs = 280000,
	early = {
		departureMs = 15000,
		south = { bankMs = 25070, stonesMs = 311000, bridgeMs = 131000 },
		north = { bankMs = 104609, stonesMs = 311000, bridgeMs = 131000 },
	},
	late = {
		departureMs = 180000,
		south = { bankMs = 25070, stonesMs = 311000, bridgeMs = 131000 },
		north = { bankMs = 104609, stonesMs = 131000, bridgeMs = 131000 },
	},
}

local function time(ms: number)
	return string.format("%d:%02d", ms // 60000, ms // 1000 % 60)
end

function Lake.begin()
	local late = false
	local seen = false
	local stone: string? = nil

	local function choose(id: string): boolean
		if id == "waterSight" and not seen then
			seen = true
		elseif (id == "wall" or id == "bridge") and seen and not stone then
			stone = id
		elseif id == "rewindLake" and stone then
			stone = nil
		elseif id == "later" and not late and stone == "bridge" then
			late, seen, stone = true, false, nil
		elseif id == "resetLake" and late and stone == "wall" then
			late, seen, stone = false, false, nil
		else
			return false
		end
		return true
	end

	local function page()
		local ride = if late then Lake.ink.late else Lake.ink.early
		local actions: { { id: string, text: string } } = {}
		local function add(id: string, text: string)
			table.insert(actions, { id = id, text = text })
		end
		local line = if late then "See the same day with a later start. Only the north rider carries orders. Rain still leaks into the mill."
			else "Rhys laid the first stone. Elin has one left. She can finish his bridge or seal the mill wall and save the flour."
		local prompt = if late then "Get the north rider home in 3 minutes and keep the flour dry."
			else "Get both riders home in 3 minutes. Look into the well."
		local repaired = stone == "bridge"
		if not seen then
			add("waterSight", "Water Sight")
		elseif not stone then
			if late then
				local ahead = (ride.departureMs + ride.north.bankMs - Lake.ink.clearsMs) // 1000
				line = "The water drops just over " .. ahead .. " seconds before the north rider reaches the stones. The south rider still has to wait."
			else
				line = "Both riders reach the river in flood. A bridge saves " .. time(ride.north.stonesMs - ride.north.bridgeMs) .. " each. Water seeps through the mill wall."
			end
			if not late then prompt = "Both must beat 3:00. Where does Elin put her stone?" end
			add("wall", "Mend wall")
			add("bridge", "Build bridge")
		else
			if not late and repaired then
				line = "Both make it. Rhys runs a thumb over the sword mark by the well. ‘You never did ask when they left, Merlin.’"
				prompt = "Turn the day forward. Try another telling."
				add("later", "Ride later")
			elseif not late then
				line = "The flour stays dry. Both riders are late. Across the water Rhys holds up half a bridge."
				prompt = "Rewind and try to save both journeys."
			elseif repaired then
				line = "The south rider is faster. The north rider gains nothing. A sack of wet flour splits down the middle."
				prompt = "Can you save the orders and the bread?"
			else
				line = "The north rider crosses on dry stones. Elin plugs the leak. Arthur gives Rhys the first loaf of bread."
				prompt = "The flood mark sits a hand above the sword cut. Rhys was right."
				add("resetLake", "Start over")
			end
			add("rewindLake", "Rewind")
		end
		add("book", "Back to book")
		return {
			heading = "The Lake’s Debt", line = line, prompt = prompt, actions = actions,
			note = if late then "Later ride   ·   One stone" else "First ride   ·   One stone",
			canPick = seen and not stone, repaired = repaired, mended = stone == "wall",
			dryCrossing = late and stone == "wall",
			north = if seen then time(if repaired then ride.north.bridgeMs else ride.north.stonesMs) else nil,
			south = if seen then time(if repaired then ride.south.bridgeMs else ride.south.stonesMs) else nil,
		}
	end
	return { choose = choose, page = page }
end
return Lake
