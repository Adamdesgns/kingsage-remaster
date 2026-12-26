--!strict
-- Read-only estimates. Both the speeds and tuning come from this world's
-- snapshot. No client duration, sighting or return timestamp travels upstream.
local MarchBriefing = {}

-- Map distance in tiles between two villages, for "how far is that raid".
function MarchBriefing.tileDistance(a: any, b: any): number
	if not a or not b then
		return 0
	end
	local dx = (tonumber(a.x) or 0) - (tonumber(b.x) or 0)
	local dy = (tonumber(a.y) or 0) - (tonumber(b.y) or 0)
	return math.sqrt(dx * dx + dy * dy)
end

function MarchBriefing.estimate(travel: any, army: { [string]: number }, tiles: number)
	if not travel or not travel.speeds then return nil end
	local slowest, pace = "", 0
	for troop, count in army do
		if count <= 0 then continue end
		local speed = travel.speeds[troop]
		if not speed then return nil end
		if speed > pace or (speed == pace and troop < slowest) then
			slowest, pace = troop, speed
		end
	end
	if pace == 0 then return nil end
	local road = math.round(travel.baseSeconds + tiles * travel.perTile * (pace / travel.referenceSpeed))
	return { slowest = slowest, road = road, woods = math.ceil(road * travel.woodsPercent / 100) }
end

function MarchBriefing.window(report: any, now: number, parse: (string?) -> number?): string
	if report.status == "at_walls" then return "at the walls" end
	local early, late = parse(report.earliestArrival), parse(report.latestArrival)
	if not early or not late then return "approaching" end
	if late <= now then return "awaiting news" end
	if early <= now then return "any moment" end
	return string.format("%d–%ds", math.floor(early - now), math.ceil(late - now))
end

-- Only this owner's marches on the reviewed road. Keep recent completed
-- trips as well, so a return to the previous troop count cannot hide a
-- departure. Advancing phase or aging out of history adds no new trip.
type Orders = { [string]: boolean }
type Road = { seen: Orders, travelling: number }
function MarchBriefing.departures(marches: any, kingdom: string, home: string, kind: string): { [string]: Road }
	local roads: { [string]: Road } = {}
	for _, march in marches or {} do
		local target = march.targetVillageId
		if march.kingdomId ~= kingdom or march.fromVillageId ~= home or march.kind ~= kind
			or typeof(target) ~= "string" or typeof(march.id) ~= "string" then continue end
		local road = roads[target]
		if not road then
			road = { seen = {}, travelling = 0 }
			roads[target] = road
		end
		road.seen[march.id] = true
		if march.status == "outbound" or march.status == "returning" or march.status == "awaiting_battle" then
			road.travelling += 1
		end
	end
	return roads
end

function MarchBriefing.unseen(known: Orders, current: Road?): boolean
	if typeof(known) ~= "table" then return true end
	if current then
		for id in current.seen do
			if known[id] ~= true then return true end
		end
	end
	return false
end

-- Bind consent to the actual column, not a changing countdown. Roster keys
-- are sorted so a new snapshot can reorder its fields without losing consent.
function MarchBriefing.recallKey(march: any): string
	local units = {}
	for troop, count in march.army or {} do
		if count > 0 then table.insert(units, troop .. "=" .. tostring(count)) end
	end
	table.sort(units)
	return table.concat({
		tostring(march.fromVillageId), tostring(march.targetVillageId), tostring(march.kind),
		tostring(march.route), tostring(march.departedAt), tostring(march.arrivesAt), table.concat(units, ","),
	}, "|")
end

-- A recall costs as long as the march so far. Only recommend forces whose
-- estimated return precedes even the earliest arrival, never an entire army
-- based at some other village. The server still validates the actual order.
function MarchBriefing.relief(snapshot: any, report: any, now: number, parse: (string?) -> number?)
	if report.status ~= "approaching" then return nil end
	local early = parse(report.earliestArrival)
	if not early or early <= now then return nil end
	local best, most = nil, 0
	for _, march in (snapshot.marches or {}) do
		if march.fromVillageId ~= report.targetVillageId or march.kind ~= "attack"
			or march.status ~= "outbound" or march.kingdomId ~= snapshot.kingdom.id then continue end
		local start, finish = parse(march.departedAt), parse(march.arrivesAt)
		if not start or not finish or now < start or now >= finish then continue end
		local elapsed = now - start
		if now + elapsed >= early then continue end
		local count = 0
		for _, num in march.army do count += num end
		if count > most then
			most = count
			best = { id = march.id, count = count, seconds = math.ceil(elapsed),
				-- Wake the table near the tie. Only the test above decides
				-- eligibility, including subsecond rounding at epoch scale.
				recheckAt = math.min(finish, (early + start) / 2),
				destination = march.targetVillageId, key = MarchBriefing.recallKey(march) }
		end
	end
	return best
end

return MarchBriefing
