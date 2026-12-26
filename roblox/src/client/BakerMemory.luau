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

function Baker.begin(atRack: boolean?, previousStock: number?)
	local ink = Baker.ink
	local sawRoad = atRack == true and previousStock == ink.early.atBell
	local sawBridge = atRack == true and previousStock == ink.late.atBell
	local step = if sawRoad or sawBridge then "choice" else "opening"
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
			if trip == ink.early then sawRoad = true else sawBridge = true end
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
		local line = "The baker’s boy has set out two boards. His mother has flour for one. The watch is on its way home."
		local prompt = "Cast Far Sight. Can you feed the whole watch?"
		local note = "Bell at " .. time(ink.bellMs)
		local stock, moment = ink.stock, 0
		if step == "opening" then
			action("farSight", "Far Sight")
		elseif not trip then
			line = "The ford is flooded. Rhys will finish the bridge at " .. time(ink.repairMs) .. ". A wagon already on the road can’t change its crossing."
			prompt = "Send flour now or wait for the bridge?"
			action("sendNow", "Send now")
			action("waitBridge", "Wait for bridge")
		else
			local load = trip
			local onTime = load.atBell == load.delivered
			if step == "bridge" then
				moment = ink.repairMs
				line = if load.departedMs == 0 then "From the new bridge, Rhys can see your cart still waiting at the ford. The driver can’t turn back."
					else "Rhys lifts the last plank into place. Your wagon leaves now and crosses without a wait."
				prompt = "Due " .. time(load.arrivesMs) .. "   ·   Bell " .. time(ink.bellMs)
				action("ringBell", "Ring bell")
			elseif step == "bell" then
				moment, stock = ink.bellMs, load.atBell
				line = if onTime then "Two sacks. Two loaves. Elin puts down her knife and slips the boy the heel, still hot."
					else "One sack. One loaf. Elin hands the boy her knife. “Cut mine in two for the last pair.”"
				prompt = if onTime then "Arrived " .. time(load.arrivesMs) .. "   ·   Before the bell"
					else "Due " .. time(load.arrivesMs) .. "   ·   After the bell"
				action("openStores", "Open stores")
			else
				stock, moment = load.delivered, math.max(ink.bellMs, load.arrivesMs)
				line = if sawRoad and sawBridge then "“Two sacks either way,” the boy says. “Only one way I get the heel.” Waiting for the bridge got the flour here "
						.. time(ink.early.arrivesMs - ink.late.arrivesMs) .. " sooner."
					elseif onTime then "The boy wraps the heel in his apron. Rewind and try the ford. Will he still get it?"
					else "The second sack is here, too late for this watch. Rewind and wait for the bridge."
				prompt = string.format("At the bell %d   ·   In the store %d", load.atBell, stock)
				action("rewindBell", "Rewind")
			end
			note = "At " .. time(moment) .. "   /   Bell " .. time(ink.bellMs)
		end
		if atRack and step == "stores" then
			line ..= " Read the oar at the ferry. Rhys was there."
		end
		action("book", if atRack then "Leave" else "Book")
		return {
			heading = "The Baker’s Bell", line = line, prompt = prompt, note = note,
			canPick = step == "choice", actions = actions, stage = step, stock = stock,
			bridge = moment >= ink.repairMs, due = if trip then trip.arrivesMs else nil, bell = ink.bellMs,
			span = math.max(ink.early.arrivesMs, ink.late.arrivesMs, ink.bellMs),
			compare = sawRoad and sawBridge and step == "stores",
			roadDue = if sawRoad then ink.early.arrivesMs else nil,
			bridgeDue = if sawBridge then ink.late.arrivesMs else nil,
		}
	end
	return { choose = choose, page = page }
end

return Baker
