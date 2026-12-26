--!strict
-- Two weathered shelves on opposite banks of the crossing. The bridge
-- supplies both the ground plane and the direction of the old road.
-- Nothing here reads a player, an army or a clock.
local Style = require(script.Parent:WaitForChild("WorldStyle"))
local Banks = {}
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local rgb = Color3.fromRGB
local shale, chalk, flint = rgb(95, 102, 99), rgb(141, 143, 125), rgb(115, 117, 109)
local moss, heath, fern = rgb(93, 106, 68), rgb(128, 127, 80), rgb(72, 92, 66)
local pine, leaf, willow = rgb(45, 76, 65), rgb(77, 101, 65), rgb(115, 126, 72)
local BUDGET = 65

-- Rhys returned for Arthur alone. A cloak still hangs over the vacant
-- thwart. Only the boat carries these details, so the entire set can
-- follow the punt while the shore post and its tide mark stay put.
local function dressPunt(wilderness: Instance)
	local road = wilderness:FindFirstChild("SaltmarshCauseway")
	local landing = road and road:FindFirstChild("SaltmarshLanding")
	if not road or not landing or road:FindFirstChild("PuntFittings") then return end
	local floor = landing:FindFirstChild("PuntFloor")
	local pin = landing:FindFirstChild("TiePin")
	if not floor or not floor:IsA("BasePart") or not pin or not pin:IsA("BasePart") then return end
	local boat = floor.CFrame * cf(0, -0.17, 0)
	local set = Instance.new("Model")
	set.Name = "PuntFittings"
	local count, budget = 0, 16
	local brass, iron = Style.PALETTE.bannerGold, Style.PALETTE.iron
	local metal, wool = Enum.Material.Metal, Enum.Material.Fabric
	local upright = turn(0, 0, math.pi/2)
	local function piece(name: string, frame: CFrame, size: Vector3, color: Color3, material: Enum.Material, round: boolean?)
		count += 1
		assert(count <= budget, "Saltmarsh punt fittings exceeded budget")
		local p = Style.part(name, size, frame, set, color, material)
		if round then p.Shape = Enum.PartType.Cylinder end
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
	end

	-- The existing line ends at this pin. Seat an eye of hemp around
	-- the same point, beneath a transverse horn that keeps it captive.
	piece("HempEye", pin.CFrame, v(0.23, 0.53, 0.53), rgb(168, 137, 88), wool, true)
	piece("CleatHorn", pin.CFrame * cf(0.265, 0, 0) * upright, v(1.08, 0.17, 0.17), brass, metal, true)

	-- A narrow rub strip above the painted strake. Set the same little
	-- diamond as the oar's sun into a relief of dark oak below it.
	piece("BrassRail", boat * cf(0, 1.29, 3.11), v(15.6, 0.09, 0.07), brass, metal)
	local sun = boat * cf(-0.6, 0.77, 3.125) * turn(0, 0, math.pi/4)
	piece("CarvedSun", sun, v(0.65, 0.65, 0.08), Style.PALETTE.timberDark, Enum.Material.Wood)
	piece("SunInlay", sun * cf(0, 0, 0.055), v(0.46, 0.46, 0.065), brass, metal)

	-- Fold the wool up over the rail and down the weather side. The
	-- worn hem follows the slight tilt of the hanging cloth.
	local red, madder = rgb(159, 50, 39), rgb(116, 39, 36)
	local seat = boat * cf(3.55, 1.25, 0)
	piece("FoldedCloak", seat * cf(0, 0.11, 1.25) * turn(0, -0.09, 0), v(1.62, 0.22, 2.8), madder, wool)
	piece("CloakTurn", seat * cf(0, 0.34, 2.78) * turn(-0.16, 0, 0), v(1.65, 0.21, 0.96), red, wool)
	local tail = seat * cf(0, -0.17, 3.205) * turn(0, 0, 0.035)
	piece("CloakTail", tail, v(1.64, 1.16, 0.19), red, wool)
	piece("CloakPleat", tail * cf(-0.51, 0.03, 0.114) * turn(0, 0, -0.08), v(0.34, 1.08, 0.11), madder, wool)
	piece("WornHem", tail * cf(0.21, -0.42, 0.097), v(1.18, 0.077, 0.05), rgb(202, 153, 83), wool)

	-- A low horn lantern rests on the other thwart, clear of the sweep.
	-- The amber pane glows without adding a light or a clock.
	local lamp = boat * cf(-3.55, 1.25, -0.52)
	piece("LanternFoot", lamp * cf(0, 0.08, 0) * upright, v(0.16, 1.02, 1.02), iron, metal, true)
	piece("HornPane", lamp * cf(0, 0.635, 0) * upright, v(0.96, 0.74, 0.74), rgb(247, 133, 43), Enum.Material.Neon, true)
	for _, side in {-1, 1} do
		piece("LanternGuard", lamp * cf(side * 0.245, 0.635, 0), v(0.075, 0.99, 0.67), iron, metal)
	end
	piece("LanternHood", lamp * cf(0, 1.2, 0) * upright, v(0.18, 1.06, 1.06), iron, metal, true)
	piece("LanternVent", lamp * cf(0, 1.4, 0) * upright, v(0.25, 0.37, 0.37), brass, metal, true)
	set:SetAttribute("VisualPartCount", count)
	set:SetAttribute("VisualPartBudget", budget)
	set.Parent = road
end

-- Reserve room for the crown of a neighbouring woodland tree too.
local function exclusion(crossing: CFrame): (number, number) -> boolean
	return function(x: number, z: number): boolean
		local p = crossing:PointToObjectSpace(v(x, 0, z))
		return math.abs(p.X) < 175 and math.abs(p.Z) < 165
	end
end

function Banks.build(crossing: CFrame, wilderness: Instance): (number, number) -> boolean
	local reserve = exclusion(crossing)
	if wilderness:FindFirstChild("SaltmarshBanks") then return reserve end
	-- Assemble off the scene so an optional scenery failure leaves no
	-- partial collision wall or unaccounted prop in the wilderness.
	local group = Instance.new("Model")
	group.Name = "SaltmarshBanks"
	local count = 0
	local function place(part: BasePart, solid: boolean)
		count += 1
		assert(count <= BUDGET, "Saltmarsh banks exceeded part budget")
		part.Anchored = true
		part.CanTouch = false
		part.CanCollide = solid
		part.CanQuery = solid
		part.CastShadow = solid
		part.Parent = group
	end

	-- The benches sit flush on the same solid ground as the bridge. Their
	-- upper surfaces are the actual planting planes for the trees.
	local function bench(x: number, z: number, yaw: number, w: number, h: number, d: number, tint: Color3)
		local foot = crossing * cf(x, 0, z) * turn(0, yaw, 0)
		local rock = Style.part("StoneLedge", v(w, h, d), foot * cf(0, h/2, 0), group, tint, Enum.Material.Slate)
		place(rock, true)
		return foot * cf(0, h, 0)
	end

	-- A wedge's high edge is local +Z. Narrower bands of turf follow the
	-- same pitch, leaving a vein of bare rock on each side.
	local function face(x: number, z: number, yaw: number, w: number, h: number, d: number,
		stone: Color3, turf: Color3?)
		local frame = crossing * cf(x, h/2, z) * turn(0, yaw, 0)
		local rock = Instance.new("WedgePart")
		rock.Name, rock.Size, rock.CFrame = "SlopingSlate", v(w, h, d), frame
		rock.Material, rock.Color = Enum.Material.Slate, stone
		place(rock, true)
		if turf then
			local slope = frame * turn(-math.atan2(h, d), 0, 0)
			local grass = Style.part("MossSeam", v(w * 0.91, 0.68, math.sqrt(h*h + d*d) * 0.92),
				slope * cf(0, 0.13, 0), group, turf, Enum.Material.Grass)
			place(grass, false)
		end
	end

	-- Alternating narrow and spreading crowns keep the skyline open over
	-- the tower. The lower crown encloses the trunk tip in both profiles.
	local function alder(root: CFrame, height: number, spread: number, lean: number, broad: boolean)
		local trunk = Style.part("BankTrunk", v(height, 1.9, 1.9),
			root * cf(0, height / 2, 0) * turn(0, 0, math.pi/2), group, Style.PALETTE.timberDark, Enum.Material.Wood)
		trunk.Shape = Enum.PartType.Cylinder
		place(trunk, true)
		local function crown(x: number, y: number, z: number, diameter: number, shade: Color3)
			local leaves = Style.part("BankCrown", v(diameter, diameter, diameter),
				root * cf(x, height + y, z), group, shade, Enum.Material.Grass)
			leaves.Shape = Enum.PartType.Ball
			place(leaves, false)
		end
		-- A round canopy gets its profile from the spacing of its lobes.
		-- The sheltered side is lower and darker than the windblown tip.
		if broad then
			crown(0, 0, 0, math.min(15, spread * 0.96), pine)
			crown(lean * 2.1, 4.8, -1.5, spread * 0.80, leaf)
			crown(-lean * 1.7, 2.8, 1.6, spread * 0.63, willow)
		else
			crown(0, 0, 0, spread + 1.5, pine)
			crown(lean * 1.9, 5.2, -0.6, spread * 0.89, leaf)
		end
	end
	-- Sink most of each circular bar into the ground. A shallow pitch
	-- leaves a narrow arc of dark soil that meets the grass flush, then
	-- rises just above the water. The low shore stays walkable as before.
	local function silt(x: number, edge: number, radius: number, shade: Color3)
		local toward = if edge < 0 then 1 else -1
		local pitch = -toward * 0.014
		local at = crossing * cf(x, 0.21, edge) * turn(pitch, 0, math.pi/2) * cf(-0.14, 0, -toward * radius)
		local part = Style.part("TideLine", v(0.28, radius*2, radius*2), at, group, shade, Enum.Material.Ground)
		part.Shape = Enum.PartType.Cylinder
		place(part, false)
	end
	silt(43, -15.25, 20, rgb(95, 101, 64))
	silt(-38, -21.6, 24, rgb(99, 94, 68))
	silt(54, 22.3, 24, rgb(97, 99, 64))
	silt(-55, 13.8, 20, rgb(85, 93, 63))

	-- Follow Rhys's feet from the rutted verge past his chair to the
	-- landward end of the boards. Bed each end under its neighbour.
	local function wear(a: Vector3, b: Vector3, width: number, level: number, colour: Color3)
		local mid = (a + b) / 2
		local at = crossing * CFrame.lookAt(mid, b) * cf(0, level, 0)
		local part = Style.part("FerryTrack", v(width, 0.1, (b-a).Magnitude + 0.85), at, group, colour, Enum.Material.Ground)
		place(part, false)
	end
	local chair = v(12.6, 0, -41.25)
	wear(v(7.1, 0, -43.6), chair, 2.85, -0.021, rgb(120, 102, 73))
	wear(chair, v(20.15, 0, -34.6), 2.5, -0.004, rgb(110, 97, 66))
	local function rushes(x: number, z: number, yaw: number, scale: number)
		local root = crossing * cf(x, 0, z) * turn(0, yaw, 0)
		for i, tint in { fern, heath, Style.PALETTE.straw } do
			local h = (if i == 2 then 3.6 else 2.7) * scale
			local foot = root * cf((i-2)*0.46, -0.12, 0) * turn(0, 0.37*i, (2-i) * 0.41)
			local tuft = Style.part("BankRush", v(0.25 * scale, 0.93 * scale, h),
				foot * cf(0, h/2, 0) * turn(math.pi/2,0,0), group, tint, Enum.Material.Grass)
			tuft.Shape = Enum.PartType.Wedge
			place(tuft, false)
		end
	end

	-- A low spur reaches into the shallows on the left. Keep the saddle
	-- between it and the distant ridge open behind Rhys's notched oar.
	local toe = bench(57, 111, 0.22, 19, 10, 16, chalk)
	local middle = bench(87, 108, 0.18, 20, 13, 17, flint)
	local crest = bench(123, 36, -0.13, 26, 11, 14, shale)
	face(48, 101, 0.49, 21, 9, 27, flint, heath)
	face(69, 99, -0.25, 30, 13, 30, chalk, moss)
	face(88, 95, 0.18, 24, 12, 30, shale, fern)
	face(118, 24, 0.30, 26, 10, 25, flint, moss)
	face(139, 31, -1.29, 15, 10, 27, shale)
	face(79, 84, 0.62, 11, 6, 15, flint)
	face(103, 34, 0.96, 9, 6, 17, chalk)
	alder(toe * cf(5, 0, 0), 8, 13, -2, true)
	alder(middle * cf(-4, 0, 1), 12, 9, -1, false)
	alder(crest * cf(-7, 0, 0), 10, 19, -2.5, true)
	alder(crest * cf(7, 0, -2), 15, 8, -1, false)

	-- Looking back from the boat, a low saddle breaks the high bank's
	-- silhouette. Leave air around the oar and the sun pin.
	local shelf = bench(-67, -111, -0.16, 24, 16, 18, shale)
	local saddle = bench(-104, -117, 0.31, 23, 10, 19, flint)
	local bluff = bench(-127, -110, -0.3, 17, 19, 16, chalk)
	face(-47, -95, 3.63, 21, 11, 37, flint, heath)
	face(-69, -93, 3.11, 34, 14, 29, chalk, moss)
	face(-96, -96, 3.45, 28, 8, 32, shale, moss)
	face(-122, -95, 3.02, 22, 18, 28, flint, fern)
	face(-138, -115, 1.75, 20, 16, 29, shale)
	face(-85, -85, 2.6, 13, 6, 17, flint)
	face(-42, -80, 3.27, 11, 5, 12, chalk)
	alder(shelf * cf(8, 0, 2), 12, 10, -1.4, false)
	alder(shelf * cf(-6, 0, -1), 8, 20, -3, true)
	alder(saddle * cf(-3, 0, 0), 7, 14, -2, true)
	alder(bluff * cf(-1, 0, 2), 16, 10, -1.5, false)
	rushes(35, -18.4, -0.35, 0.78)
	group:SetAttribute("VisualPartBudget", BUDGET)
	group:SetAttribute("VisualPartCount", count)
	group.Parent = wilderness
	local ok, reason = pcall(dressPunt, wilderness)
	if not ok then warn("Saltmarsh punt fittings unavailable: " .. tostring(reason)) end
	return reserve
end

return Banks
