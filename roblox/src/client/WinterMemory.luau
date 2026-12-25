--!strict
-- An authored page in Merlin's book, checked against the offline first-winter
-- rehearsal in merlin-story-check. No extra snapshot or live route forecast.
local Winter = {}
Winter.ink = {
	version = 1, deadlineMs = 280000, rainMs = 20000, delayMs = 180000,
	routes = {
		west = { dryMs = 267000, wetMs = 267000 },
		center = { dryMs = 131000, wetMs = 311000 },
		east = { dryMs = 294000, wetMs = 294000 },
	},
}
local ink = Winter.ink
local names: { [string]: string } = { west = "Oak", center = "Fort", east = "Arch" }
local function clock(ms: number)
	return string.format("%d:%02d", ms // 60000, ms // 1000 % 60)
end

function Winter.begin()
	local picked: string? = nil
	local raining = false
	local function duration(id: string): number
		local route = ink.routes[id]
		return if raining then route.wetMs else route.dryMs
	end
	local function choose(id: string): boolean
		if names[id] and not picked then
			picked = id
		elseif id == "rain" and not raining and picked == "center" then
			raining, picked = true, nil
		elseif id == "retryRoad" and picked then
			picked = nil
		elseif id == "restartRoad" and raining and picked then
			raining, picked = false, nil
		else
			return false
		end
		return true
	end

	local function page()
		local actions = {}
		local prompt = if raining then "Reach the beacon in under " .. clock(ink.deadlineMs) .. "."
			else "Which road gets him there first?"
		local line = if raining then
			"Another rider! In " .. (ink.rainMs // 1000) .. "s the stones by the fort flood. That road takes " .. clock(ink.delayMs) .. " longer."
			else "Arthur gives you two sealed letters. His first rider waits at the Round Table carving. The roads are dry."
		if not picked then
			for _, id in { "west", "center", "east" } do
				table.insert(actions, { id = id, text = names[id] .. "\n" .. clock(duration(id)) })
			end
		else
			local id = picked :: string
			local arrival = duration(id)
			if not raining and id == "center" then
				line = "The first rider takes the stepping stones to Ring Fort. A raindrop rolls up your staff."
				prompt = "Cast Rain Sight to see tomorrow’s roads."
				table.insert(actions, { id = "rain", text = "Rain Sight" })
			elseif not raining then
				line = names[id] .. " takes " .. clock(arrival) .. ". Ring Fort is " .. clock(arrival - duration("center")) .. " quicker in dry weather."
				prompt = "Try the short road before the clouds break."
				table.insert(actions, { id = "retryRoad", text = "Try again" })
			elseif arrival < ink.deadlineMs then
				line = "Both letters reach the tower. The first says ‘Bar the gate.’ The second says ‘Let Rhys through. I still owe him a ferry fare.’"
				prompt = "The high path by the oak saved " .. ((ink.deadlineMs - arrival) // 1000) .. " seconds before the gate shut."
				table.insert(actions, { id = "restartRoad", text = "Start over" })
			else
				line = if id == "center" then "The stones are underwater. Your rider waits on the bank."
					else "Four bridges keep his boots dry, but he hears the gate close ahead."
				prompt = names[id] .. " is " .. ((arrival - ink.deadlineMs) // 1000) .. "s late. Look for higher ground."
				table.insert(actions, { id = "retryRoad", text = "Try again" })
			end
			table.insert(actions, { id = "book", text = "Back to book" })
		end
		return {
			heading = "The Winter Road", line = line, prompt = prompt, actions = actions,
			raining = raining, picked = picked,
			note = if raining then "First ride fixed at " .. clock(ink.routes.center.dryMs) else "First ride   ·   Clear skies",
		}
	end
	return { choose = choose, page = page }
end
return Winter
