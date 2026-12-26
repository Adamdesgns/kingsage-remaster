--!strict
-- A route for the player's eyes. No pathfinding, orders or saved progress.
local Walk = {}
local function p(x: number,z: number): Vector3 return Vector3.new(x,.64,z) end

-- The two close turns pass between the fence, the planter and the bench.
Walk.stops = {p(15.6,133.4),p(2,133),p(-5,69.5),p(-24.4,69.5),p(-29.6,62.55),p(-35,61.75),p(-41,62.8)}
Walk.home = {Walk.stops[7],Walk.stops[6],Walk.stops[5],Walk.stops[4],Walk.stops[3],p(4,74)}
Walk.direct = {Walk.stops[1],Walk.stops[2],p(3,74)}

-- Project onto the closest span so a detour or walking back never leaves
-- the compass pointing at a checkpoint behind the player. Look ahead a
-- little on the long street, but avoid cutting through the last bends.
function Walk.aim(path: {Vector3}, here: Vector3): (Vector3,number,number,number)
	local flat = Vector3.new(here.X,.64,here.Z)
	local gap, index, along = math.huge, 1, 0
	local walked, start = 0, 0
	for i=1,#path-1 do
		local a, b = path[i],path[i+1]
		local line = b-a
		local distance = math.clamp((flat-a):Dot(line.Unit),0,line.Magnitude)
		local error = (a+line.Unit*distance-flat).Magnitude
		if error <= gap then gap,index,along,walked = error,i,distance,start+distance end
		start += line.Magnitude
	end
	local left = gap-along
	local aim = path[#path]
	local look = along + (if gap > 7 then 0 else 3)
	for i=index,#path-1 do
		local a,b = path[i],path[i+1]
		local length = (b-a).Magnitude
		left += length
		if look >= 0 and look <= length then
			aim = a+(b-a).Unit*look
		end
		look -= length
	end
	return aim, math.ceil(left), walked, gap
end

-- Compass uses camera heading, so backing up or turning the character in
-- place does not reverse the sign. A vertical view still has a right axis.
function Walk.bearing(camera: CFrame, here: Vector3, target: Vector3): number
	local axis = camera.RightVector
	local d = target-here
	return math.deg(math.atan2(d.X*axis.X+d.Z*axis.Z, d.X*axis.Z-d.Z*axis.X))
end

-- A rotating arrow alone is hard to follow when the camera is
-- behind the turn. Always describe the turn in camera space.
function Walk.direction(angle: number, gap: number): string
	if math.abs(angle) >= 145 then return "Turn around" end
	if math.abs(angle) <= 28 then return if gap>7 then "Rejoin the trail" else "Follow the gold" end
	if gap > 7 then return if angle < 0 then "Trail on left" else "Trail on right" end
	return if angle < 0 then "Turn left" else "Turn right"
end

-- At the destination the object may be behind the lens even though
-- the player's feet have arrived. Never turn the camera for them.
function Walk.look(camera: Camera, point: Vector3): string?
	local eye = camera.CFrame:PointToObjectSpace(point)
	local size = camera.ViewportSize
	if size.X<=0 or size.Y<=0 or eye.Magnitude<.01 then return nil end
	if eye.Z>0 and eye.Z>=math.abs(eye.X) then return "Turn around" end
	local reach = math.max(0,-eye.Z)*math.tan(math.rad((camera.FieldOfView or 70)/2))
	if math.abs(eye.X)>reach*size.X/size.Y then return if eye.X<0 then "Look left" else "Look right" end
	if math.abs(eye.Y)>reach then return if eye.Y>0 then "Look up" else "Look down" end
	return nil
end

-- Only display prices and receipts from the chosen holding. Even the
-- capital's quote must not fill a gap in this book.
function Walk.read(snapshot: any,village: any,buildings: any,kind: string): (string,string)
	local label = buildings.displayName(kind)
	local level,count,_,quote = buildings.buildOffer(snapshot,village,kind)
	local title = label.."  ·  Lv "..tostring(village.buildings[kind])
	local waiting = nil
	for _,job in snapshot.waitingConstructionJobs or {} do
		if job.villageId == village.id and job.building == kind and (not waiting or job.position < waiting.position) then
			waiting = job
		end
	end
	for _,job in snapshot.constructionJobs or {} do
		if job.villageId==village.id and job.building==kind then
			local nextLine = if waiting then "Lv "..waiting.targetLevel.." waits. No supplies held for it."
				else "See Orders for the clock."
			return title,"Lv "..job.targetLevel.." is paid for. "..nextLine
		end
	end
	local cost = if waiting then waiting.cost else quote and quote.cost
	local target = if waiting then waiting.targetLevel else level
	if not cost or not target then
		return title, if quote and quote.problem then quote.problem else "Check the Village page at the War Table for current orders."
	end
	local line = (if waiting then "Waiting" else "Price").." · Lv "..target
		.." · "..cost.wood.." wood, "..cost.stone.." stone, "..cost.iron.." iron."
	local gap = buildings.storageGap(snapshot,village,cost)
	if gap then return title,line.."\n"..gap end
	local missing = {}
	for _, key in {"wood","stone","iron"} do
		local stock = village.resources and village.resources[key]
		if not stock then return title,line.."\nCheck stores at the table." end
		if stock < cost[key] then table.insert(missing,(cost[key]-stock).." "..key) end
	end
	local note = if #missing>0 then "Short "..table.concat(missing,", ").."."
		elseif count > 0 then "Waiting orders hold no supplies."
		else "Enough now. Pay when work begins."
	return title,line.."\n"..note
end
return Walk
