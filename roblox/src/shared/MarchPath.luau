--!strict
-- A projection of a timed order, never a source of travel times or detection.
-- Waypoints are in studs, measured from the same +Z gates as SettlementBuilder.
local MarchPath = {}

MarchPath.MAX_COLUMNS = 2
MarchPath.MAX_BODIES = 12
MarchPath.VISIBLE_RANGE = 850

type Point = { x: number, z: number }
export type Path = { points: { Point }, distances: { number }, length: number }
local function point(x: number, z: number): Point
	return { x = x, z = z }
end

local function distance(a: Point, b: Point): number
	return math.sqrt((b.x - a.x)^2 + (b.z - a.z)^2)
end

-- Clip the segment to each expanded wall square. A tangent is legal.
local function clear(a: Point, b: Point, towns: { Point }, radius: number): boolean
	local dx, dz = b.x - a.x, b.z - a.z
	for _, town in towns do
		local x, z = town.x - a.x, town.z - a.z
		local enter, exit = 0, 1
		if dx == 0 then
			if math.abs(x) >= radius then continue end
		else
			enter = math.max(enter, x / dx - radius / math.abs(dx))
			exit = math.min(exit, x / dx + radius / math.abs(dx))
		end
		if dz == 0 then
			if math.abs(z) >= radius then continue end
		else
			enter = math.max(enter, z / dz - radius / math.abs(dz))
			exit = math.min(exit, z / dz + radius / math.abs(dz))
		end
		if enter + 1e-7 < exit then return false end
	end
	return true
end

-- Only when the direct line cuts through a keep, route round the nearest
-- wall corners with A*. Computed once per order, never in a frame callback.
local function connect(path: { Point }, goal: Point, towns: { Point }, radius: number): boolean
	local start = path[#path]
	if clear(start, goal, towns, radius) then
		table.insert(path, goal)
		return true
	end
	local nodes = { start, goal }
	for _, town in towns do
		for dx = -1, 1, 2 do
			for dz = -1, 1, 2 do
				table.insert(nodes, point(town.x + dx * radius, town.z + dz * radius))
			end
		end
	end
	local costs, scores = table.create(#nodes, math.huge), table.create(#nodes, math.huge)
	local done: { boolean } = {}
	local prev: { number } = {}
	costs[1], scores[1] = 0, 0
	while true do
		local pick, best = 0, math.huge
		for i, score in scores do
			if not done[i] and score < best then pick, best = i, score end
		end
		if pick == 0 then return false end
		if pick == 2 then
			local index = #path + 1
			while pick ~= 1 do
				table.insert(path, index, nodes[pick])
				pick = prev[pick]
			end
			return true
		end
		done[pick] = true
		for i, node in nodes do
			if done[i] then continue end
			local cost = costs[pick] + distance(nodes[pick], node)
			if cost < costs[i] and clear(nodes[pick], node, towns, radius) then
				costs[i], scores[i], prev[i] = cost, cost + distance(node, goal), pick
			end
		end
	end
end

function MarchPath.build(villages: { any }, march: any, config: any): Path?
	local towns: { Point } = {}
	local a: Point?, b: Point? = nil, nil
	local wall = config.WALL_HALF
	local radius = wall + 38
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, village in villages do
		if type(village.x) ~= "number" or type(village.y) ~= "number" then continue end
		local town = point(village.x * config.TILE_STUDS, village.y * config.TILE_STUDS)
		table.insert(towns, town)
		minX, maxX = math.min(minX, town.x), math.max(maxX, town.x)
		minZ, maxZ = math.min(minZ, town.z), math.max(maxZ, town.z)
		if village.id == march.fromVillageId then a = town end
		if village.id == march.targetVillageId then b = town end
	end
	if not a or not b or a == b then return nil end
	-- Stay inside the region floor's 260-stud margin even at the outer gates.
	local start, finish = point(a.x, a.z + radius), point(b.x, b.z + radius)
	local points = { point(a.x, a.z + wall + 16), start }
	if march.route == "woods" then
		local dx, dz = finish.x - start.x, finish.z - start.z
		local midX, midZ = start.x + dx / 2, start.z + dz / 2
		-- Prefer the side with room for a full detour.
		local best: Point? = nil
		local offset = math.min(0.17, 490 / math.max(1, distance(start, finish)))
		for sign = -1, 1, 2 do
			local via = point(math.clamp(midX - sign * dz * offset, minX - radius, maxX + radius),
				math.clamp(midZ + sign * dx * offset, minZ - radius, maxZ + radius))
			for _, town in towns do
				if math.max(math.abs(via.x - town.x), math.abs(via.z - town.z)) < radius then
					via.z = town.z + (if via.z < town.z then -radius else radius)
				end
			end
			if not best or distance(start, via) + distance(via, finish) > distance(start, best) + distance(best, finish) then
				best = via
			end
		end
		if best and not connect(points, best, towns, radius) then return nil end
	end
	if not connect(points, finish, towns, radius) then return nil end
	table.insert(points, point(b.x, b.z + wall + 16))
	local distances = { 0 }
	for i = 2, #points do
		distances[i] = distances[i - 1] + distance(points[i - 1], points[i])
	end
	return { points = points, distances = distances, length = distances[#points] }
end

-- Returning after recall traces exactly the visited prefix, backwards.
function MarchPath.fraction(now: number, started: number, ends: number, returning: boolean, turn: number): number?
	if now < started or now >= ends or ends <= started then return nil end
	local progress = (now - started) / (ends - started)
	return if returning then math.clamp(turn, 0, 1) * (1 - progress) else progress
end

function MarchPath.sample(path: Path, fraction: number): (number, number, number, number, number)
	local at = path.length * math.clamp(fraction, 0, 1)
	local i = 2
	while path.distances[i] < at and i < #path.points do i += 1 end
	local a, b = path.points[i - 1], path.points[i]
	local length = math.max(0.0001, path.distances[i] - path.distances[i - 1])
	local dx, dz = (b.x - a.x) / length, (b.z - a.z) / length
	local t = at - path.distances[i - 1]
	-- Town plates top out at Y=0. The wilderness slabs top out at -1.05.
	local y = -1.05 * math.clamp((math.min(at, path.length - at) - 4) / 4, 0, 1)
	return a.x + dx * t, y, a.z + dz * t, dx, dz
end

return MarchPath
