--!strict
-- Two carvings for Elin's first change. Their left-to-right order follows
-- the post buttons. Nothing animates or listens for input.
local Vision = {}
local NAME, BUDGET = "ElinVision", 52
local v, cf, turn, rgb = Vector3.new, CFrame.new, CFrame.Angles, Color3.fromRGB
local ivory, sandstone, slate = rgb(248, 228, 184), rgb(195, 156, 107), rgb(75, 87, 128)
local ink, charcoal, oak = rgb(18, 22, 39), rgb(45, 45, 66), rgb(142, 76, 46)
local brass, gold, iron = rgb(211, 138, 61), rgb(255, 202, 88), rgb(145, 157, 177)
local teal, garnet = rgb(37, 133, 126), rgb(134, 46, 54)

-- Drill.difference already found the first changed event. Never search the
-- rest of either report, use final scores, or decide a winner from orders.
local function receipt(record: any, post: string, step: number): any?
	if type(record) ~= "table" or record.mode ~= "practice" or type(record.validated) ~= "table"
		or record.validated.defensePlan ~= post or type(record.phaseEvents) ~= "table" then return nil end
	local event = record.phaseEvents[step]
	if type(event) ~= "table" then return nil end
	if event.phase == "wall" and event.feature == "gate" then
		if event.code == "objectiveWon" then return { feature = "gate", open = true } end
		if event.code == "objectiveHeld" then return { feature = "gate", open = false } end
	elseif event.phase == "keep" and event.feature == "keep" then
		if event.code == "siegeWon" then return { feature = "keep", open = true } end
		if event.code == "siegeLost" then return { feature = "keep", open = false } end
	end
	return nil
end

local function build(view: ViewportFrame, left: any, right: any, selected: string, width: number)
	view.Name, view.Active, view.BorderSizePixel = NAME, false, 0
	view.Size = UDim2.new(1, 0, 0, math.clamp(math.round(width / 2.64), 80, 124))
	view.BackgroundColor3 = ink
	view.Ambient, view.LightColor = rgb(132, 145, 179), rgb(255, 218, 165)
	view.LightDirection = v(0.65, -1, -0.7).Unit
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.lookAt(v(0, 10, 26), v(0, 2.32, 0))
	camera.FieldOfView = 19.5
	camera.Parent, view.CurrentCamera = view, camera

	local count = 0
	local function carve(name: string, at: CFrame, size: Vector3, color: Color3, round: boolean?, gable: boolean?)
		count += 1
		assert(count <= BUDGET, "Elin's comparison exceeded its part budget")
		local item: BasePart = if gable then Instance.new("WedgePart") else Instance.new("Part")
		item.Name, item.Size, item.CFrame, item.Color = name, size, at, color
		item.Anchored, item.CastShadow, item.CanCollide, item.CanTouch, item.CanQuery = true, false, false, false, false
		item.Material = Enum.Material.SmoothPlastic
		item.TopSurface, item.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		if round and item:IsA("Part") then item.Shape = Enum.PartType.Cylinder end
		item.Parent = view
	end
	local face = turn(0, math.pi/2, 0)
	local upright = turn(0, 0, math.pi/2)
	local function token(base: CFrame, open: boolean)
		if not open then
			-- Elin carries this round shield on her free arm.
			local centre = base * cf(0, 1.12, 0)
			carve("ShieldRim", centre * face, v(0.33, 2.24, 2.24), iron, true)
			carve("ShieldFace", centre * cf(0, 0, 0.18) * face, v(0.14, 1.92, 1.92), teal, true)
			carve("ShieldBoss", centre * cf(0, 0, 0.28) * face, v(0.26, 0.74, 0.74), gold, true)
			return
		end
		-- The two iron leaves keep the 0.89-radian bend of her original.
		-- Both outside corners touch the shelf. The pin stands proud.
		local angle, span, half = 0.445, 2.15, 0.28
		local joint = base * cf(0, span*math.sin(angle) + half*math.cos(angle), 0)
		for _, edge in {-1,1} do
			local arm = joint * turn(0, 0, -edge*angle)
			carve(if edge == -1 then "BentHinge" else "HingeLeaf",
				arm * cf(edge*span/2, 0, 0), v(span, half*2, 0.42), brass)
			carve("HingeRivet", arm * cf(edge*1.61, 0, 0.22) * face, v(0.15, 0.31, 0.31), ivory, true)
		end
		carve("HingePin", joint * upright, v(1.4, 0.72, 0.72), gold, true)
	end
	local function side(sign: number, post: string, event: any)
		local open = event.open
		local base = cf(sign*5.65, 0, 0)
		local crest = if open then garnet else teal
		carve(post, base * cf(0, -0.43, 0), v(9.86, 0.48, 6.22), charcoal)
		carve("Rim", base * cf(0, -0.28, 0), v(10, 0.2, 6.35), if post == selected then gold else slate)
		carve("Enamel", base * cf(0, -0.10, 0), v(9.75, 0.2, 6.1), crest)

		-- The paired doors pivot back against the piers on a breach.
		local door = base * cf(0, 1.53, 0.63)
		carve("Doorway", door, v(3.8, 3.06, 0.42), ink)
		for _, edge in {-1,1} do
			local leaf = door * cf(edge*1.89, 0, 0.36)
			if open then leaf *= turn(0, edge*2.44, 0) end
			carve("OakLeaf", leaf * cf(-edge*0.93, 0, 0), v(1.86, 3.03, 0.26), oak)
		end
		if not open then carve("Drawbar", door * cf(0, 0.52, 0.56), v(4.1, 0.35, 0.23), gold) end

		if event.feature == "gate" then
			carve("GateLintel", base * cf(0, 3.34, 0.27), v(6.2, 0.64, 1.75), sandstone)
			for _, edge in {-1,1} do
				local postAt = base * cf(edge*3.15, 0, -0.35)
				carve("GateTower", postAt * cf(0, 2.04, 0) * upright, v(4.08, 3, 3), ivory, true)
				carve("Cornice", postAt * cf(0, 4.22, 0) * upright, v(0.42, 3.35, 3.35), brass, true)
				carve("ArrowSlit", postAt * cf(0, 2.52, 1.5), v(0.36, 1.19, 0.14), ink)
				for _, notch in {-1,1} do
					carve("Merlon", postAt * cf(notch*0.94, 4.77, 0), v(0.9, 0.72, 1.25), ivory)
				end
			end
			local mast = base * cf(sign*3.15, 4.39, -0.35)
			carve("Staff", mast * cf(0, 0.86, 0), v(0.16, 1.8, 0.16), brass)
			carve("Pennon", mast * turn(0, 0, sign*0.1) * cf(-sign*0.8, 1.35, 0), v(1.88, 0.79, 0.16), crest)
			carve("GateSeal", base * cf(0, 3.36, 1.18) * turn(0, 0, math.pi/4), v(0.77, 0.77, 0.18), crest)
		else
			carve("Keep", base * cf(0, 2, -0.86), v(7.8, 4, 2.9), ivory)
			carve("Eaves", base * cf(0, 4, -0.86), v(8.34, 0.32, 3.25), sandstone)
			for _, edge in {-1,1} do
				local wing = base * cf(edge*2.14, 4.78, -0.86) * turn(0, 0, -edge*0.37)
				carve("Gable", base * cf(edge*1.69, 4.73, -0.86) * turn(0, -edge*math.pi/2, 0),
					v(2.90, 1.34, 3.38), sandstone, false, true)
				carve("SlateRoof", wing, v(4.72, 0.43, 3.59), slate)
				carve("Buttress", base * cf(edge*3.65, 1.9, 0.69), v(0.68, 3.8, 0.75), sandstone)
				carve("Hanging", base * cf(edge*2.67, 2.45, 0.67), v(0.78, 2.91, 0.22), crest)
				carve("Braid", base * cf(edge*2.67, 1.29, 0.79), v(0.8, 0.22, 0.08), gold)
			end
			carve("Ridge", base * cf(0, 5.6, -0.86), v(0.52, 0.47, 3.75), brass)
			carve("KeepSeal", base * cf(0, 3.56, 0.62) * turn(0, 0, math.pi/4), v(0.72, 0.72, 0.2), brass)
		end
		token(base * cf(sign*1.47, 0, 2.64), open)
	end
	side(-1, "guardGate", left)
	side(1, "holdKeep", right)
end

function Vision.mount(parent: Frame, drill: any, step: number, shown: number, width: number): ViewportFrame?
	local old = parent:FindFirstChild(NAME)
	if old and old:IsA("ViewportFrame") then old:Destroy() end
	if type(drill) ~= "table" or type(drill.records) ~= "table"
		or (drill.post ~= "guardGate" and drill.post ~= "holdKeep")
		or type(width) ~= "number" or not (width >= 216 and width < math.huge)
		or type(step) ~= "number" or type(shown) ~= "number"
		or not (step >= 1 and step <= shown and shown <= 32)
		or step ~= math.floor(step) or shown ~= math.floor(shown) then return nil end
	local left = receipt(drill.records.guardGate, "guardGate", step)
	local right = receipt(drill.records.holdKeep, "holdKeep", step)
	if not left or not right or left.feature ~= right.feature or left.open == right.open then return nil end
	local view = Instance.new("ViewportFrame")
	local ok = pcall(build, view, left, right, drill.post, width)
	if not ok then view:Destroy(); return nil end
	view.Parent = parent
	return view
end

return Vision
