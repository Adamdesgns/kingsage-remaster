--!strict
-- The two private futures share the same flour, weather and bell time.
-- The book never sends a convoy or reads a player's stock.
local Baker = {}
Baker.ink = {
	version = 1, bellMs = 280000, repairMs = 120000, stock = 1,
	early = { departedMs = 0, arrivesMs = 311000, atBell = 1, delivered = 2 },
	late = { departedMs = 120000, arrivesMs = 251000, atBell = 2, delivered = 2 },
}

local function time(ms: number): string
	return string.format("%d:%02d", ms // 60000, ms // 1000 % 60)
end

function Baker.begin()
	local ink = Baker.ink
	local step = "opening"
	local trip: typeof(ink.early)? = nil

	local function choose(id: string): boolean
		if step == "opening" and id == "farSight" then
			step = "choice"
		elseif step == "choice" and (id == "sendNow" or id == "waitBridge") then
			trip = if id == "sendNow" then ink.early else ink.late
			step = "bridge"
		elseif step == "bridge" and id == "ringBell" then
			step = "bell"
		elseif step == "bell" and id == "openStores" then
			step = "stores"
		elseif step == "stores" and id == "rewindBell" then
			trip, step = nil, "choice"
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
		local line = "The beacon baker has one sack of flour. The watch comes in hungry at the bell. She needs two."
		local prompt = "Cast Far Sight over the river."
		local note = "Bell at " .. time(ink.bellMs)
		local stock, moment = ink.stock, 0
		if step == "opening" then
			action("farSight", "Far Sight")
		elseif not trip then
			line = "The stones are under water. Rhys and Elin will finish the bridge at " .. time(ink.repairMs) .. ". A wagon on the road keeps its original journey time."
			prompt = "Send the flour now or wait for the bridge?"
			action("sendNow", "Send now")
			action("waitBridge", "Wait")
		else
			local load = trip
			local onTime = load.atBell == load.delivered
			if step == "bridge" then
				moment = ink.repairMs
				line = if load.departedMs == 0 then "The bridge is ready. Your wagon is still waiting at the flooded stones. Its promise holds."
					else "Rhys lifts the last plank into place. Your wagon leaves now and crosses without a wait."
				prompt = "Due " .. time(load.arrivesMs) .. "   ·   Bell " .. time(ink.bellMs)
				action("ringBell", "Ring bell")
			elseif step == "bell" then
				moment, stock = ink.bellMs, load.atBell
				line = if onTime then "The watch comes in. The baker has both sacks and cuts a slice for every guard."
					else "The bell sounds. The baker has one sack. The second is still on the road."
				prompt = if onTime then "Arrived " .. time(load.arrivesMs) .. "   ·   Before the bell"
					else "Due " .. time(load.arrivesMs) .. "   ·   After the bell"
				action("openStores", "Open stores")
			else
				stock, moment = load.delivered, math.max(ink.bellMs, load.arrivesMs)
				line = if onTime then "The second sack arrived before the bell. The baker sets out bread for the returning watch."
					else "The wagon arrives after the bell. The baker takes the second sack and saves it for the next watch."
				prompt = string.format("At the bell %d   ·   In the store %d", load.atBell, stock)
				action("rewindBell", "Rewind")
			end
			note = "At " .. time(moment) .. "   /   Bell " .. time(ink.bellMs)
		end
		action("book", "Book")
		return {
			heading = "The Baker’s Bell", line = line, prompt = prompt, note = note,
			canPick = step == "choice", actions = actions, stage = step, stock = stock,
			bridge = moment >= ink.repairMs, due = if trip then trip.arrivesMs else nil, bell = ink.bellMs,
			span = math.max(ink.early.arrivesMs, ink.late.arrivesMs, ink.bellMs),
		}
	end
	return { choose = choose, page = page }
end

return Baker
