--!strict
-- Visual motion of Rhys's empty boat. Only anchored, noninteractive props
-- are eligible. No passengers, physics constraints or owner data.
local Punt = {}
local cf, turn = CFrame.new, CFrame.Angles
local axis = turn(0, math.pi / 2, 0)
local count: { [string]: number } = { PuntFloor = 1, Hull = 2, Gunwale = 2, Transom = 2, Thwart = 2,
	TiePin = 1, SteeringSweep = 1, SweepBlade = 1, Hawser = 2 }
local function inert(part: Instance): boolean
	return part:IsA("BasePart") and part.Anchored and not part.CanCollide and not part.CanTouch and not part.CanQuery
end

-- Smooth the change of support from one corner to the next over
-- eight thousandths of a stud, avoiding a hard stop as the hull rolls.
local function softAbs(x: number): number
	return math.sqrt(x * x + 0.008^2)
end

-- Resolve the actual supporting sheet once per mount. The two
-- outlying pools may stream in before the water under the boat.
local function berth(road: Instance, base: CFrame): Part?
	for _, child in road:GetChildren() do
		if child.Name == "Shallows" and child:IsA("Part") and child.Shape == Enum.PartType.Block
			and child.CFrame.XVector.Y > 0.999 then
			local at = child.CFrame:PointToObjectSpace(base.Position)
			if math.abs(at.Y) < child.Size.Y/2 and math.abs(at.Z) < child.Size.Z/2 then
				return child
			end
		end
	end
	return nil
end

type Rig = {
	landing: Instance, trim: Instance?, restore: () -> (), move: (Workspace, number) -> boolean,
}

local function moor(landing: Instance, trim: Instance?): Rig?
	local tie, pin, floor = landing:FindFirstChild("HempTurns"), landing:FindFirstChild("TiePin"), landing:FindFirstChild("PuntFloor")
	if not (tie and tie:IsA("BasePart") and pin and pin:IsA("BasePart") and floor and floor:IsA("BasePart")) then return nil end
	local anchor, base = tie.CFrame.Position, floor.CFrame
	local road, half = landing.Parent, floor.Size / 2
	if not road then return nil end
	local sheet = berth(road, base)
	if not sheet then return nil end
	local parts: { BasePart }, lines: { BasePart } = {}, {}
	local need: { [string]: number } = table.clone(count)
	for _, part in landing:GetChildren() do
		if need[part.Name] == nil then continue end
		if not part:IsA("BasePart") or not inert(part) then return nil end
		need[part.Name] -= 1
		table.insert(if part.Name == "Hawser" then lines else parts, part)
	end
	for _, missing in need do if missing ~= 0 then return nil end end
	local hullCount = #parts
	if trim then
		for _, part in trim:GetChildren() do
			if not part:IsA("BasePart") or not inert(part) or #parts >= hullCount + 16 then return nil end
			table.insert(parts, part)
		end
		if #parts - hullCount ~= trim:GetAttribute("VisualPartCount") then return nil end
	end
	local a, b = lines[1], lines[2]
	if (a.CFrame.Position - anchor).Magnitude > (b.CFrame.Position - anchor).Magnitude then a, b = b, a end
	local n = #parts
	table.insert(parts, a)
	table.insert(parts, b)
	-- Each cylinder has 0.02 studs overlap at both ends.
	local l, r = a.Size.X - 0.04, b.Size.X - 0.04
	local saved: { CFrame }, localFrames: { CFrame }, poses: { CFrame } = {}, {}, {}
	for i, part in parts do
		saved[i] = part.CFrame
		localFrames[i] = base:ToObjectSpace(part.CFrame)
	end
	local eye = base:PointToObjectSpace(pin.CFrame.Position)
	local function restore()
		for i, part in parts do
			-- Even a detached model may be streamed back without replacement.
			if not part.Parent then
				-- Stream-out can detach a part for later reuse or destroy it.
				pcall(function() part.CFrame = saved[i] end)
			elseif part.Parent == landing or part.Parent == trim then
				part.CFrame = saved[i]
			end
		end
	end
	local function float(world: Workspace, t: number): boolean
		if tie.Parent ~= landing or sheet.Parent ~= road then return false end
		for i, part in parts do
			if part.Parent ~= (if i <= hullCount or i > n then landing else trim) or not inert(part) then return false end
		end
		-- Two swells rock the beam and gently lift the bow. The long sweep
		-- of the current pivots around the tie pin instead of stretching it.
		local phase = (t % 36) * (math.pi / 18)
		local roll = 0.022 * math.sin(phase * 10) + 0.009 * math.sin(phase * 13)
		local pitch = 0.0045 * math.cos(phase * 7)
		local yaw = 0.008 * math.sin(phase * 3)
		local lift = 0.034 * math.sin(phase * 9)
		-- The long axis has more leverage than the beam. Limit the
		-- combined rise of the highest bottom corner so a whole end
		-- never clears the water, even at the crest of the swell.
		local tilt = turn(roll, 0, pitch)
		local rise = softAbs(half.X * tilt.XVector.Y) + softAbs(half.Z * tilt.ZVector.Y)
		-- The same sheet can stream back at a new height between ticks.
		local water = sheet.CFrame.Y + sheet.Size.X/2 - base.Y
		local cap = water + half.Y * tilt.UpVector.Y - rise - 0.006
		lift = (lift + cap - softAbs(lift - cap)) / 2
		local root = base * cf(0, lift, 0) * cf(eye.X, 0, eye.Z) * turn(0, yaw, 0) * cf(-eye.X, 0, -eye.Z)
			* tilt
		local tip = root:PointToWorldSpace(eye)
		local d = (tip - anchor).Magnitude
		if d >= l + r or d <= math.abs(l - r) then return false end
		-- Intersection of two spheres in the vertical plane through the
		-- line. Gravity chooses the lower of the two physically valid bends.
		local dir = (tip - anchor) / d
		local along = (l*l - r*r + d*d) / (2*d)
		local drop = (dir * dir.Y - Vector3.yAxis).Unit
		local bend = anchor + dir * along + drop * math.sqrt(math.max(0, l*l - along*along))
		for i = 1, n do poses[i] = root * localFrames[i] end
		poses[n+1] = CFrame.lookAt((anchor + bend) / 2, bend) * axis
		poses[n+2] = CFrame.lookAt((tip + bend) / 2, tip) * axis
		world:BulkMoveTo(parts, poses, Enum.BulkMoveMode.FireCFrameChanged)
		return true
	end
	return { move = float, restore = restore, landing = landing, trim = trim }
end

function Punt.start(run: RunService, world: Workspace, viewing: () -> boolean)
	local active: Rig? = nil
	local elapsed = 0
	local function clear()
		local old = active
		active = nil
		if old then old.restore() end
	end
	local function frame()
		local camera, wild = world.CurrentCamera, world:FindFirstChild("Wilderness")
		local road = wild and wild:FindFirstChild("SaltmarshCauseway")
		local landing = road and road:FindFirstChild("SaltmarshLanding")
		local floor = landing and landing:FindFirstChild("PuntFloor")
		if not camera or not landing or not floor or not floor:IsA("BasePart") or not viewing()
			or (camera.CFrame.Position - floor.CFrame.Position).Magnitude > (if active then 124 else 108) then
			clear()
			return
		end
		local trim = landing.Parent and landing.Parent:FindFirstChild("PuntFittings")
		if active and (active.landing ~= landing or active.trim ~= trim) then clear() end
		local rig = active or moor(landing, trim)
		active = rig
		if rig and not rig.move(world, world:GetServerTimeNow()) then clear() end
	end
	local heartbeat: RBXScriptConnection? = nil
	local function stop()
		if heartbeat then heartbeat:Disconnect(); heartbeat = nil end
		clear()
	end
	heartbeat = run.Heartbeat:Connect(function(dt)
		elapsed += dt
		local period = if active then 1/20 else 0.5
		if elapsed < period then return end
		elapsed %= period
		local ok, err = pcall(frame)
		if not ok then stop(); warn("[World] ferry movement unavailable: " .. tostring(err)) end
	end)
	return stop
end
return Punt
