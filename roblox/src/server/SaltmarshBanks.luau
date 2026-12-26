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
		local function crown(x: number, y: number, size: Vector3, shade: Color3)
			local leaves = Style.part("BankCrown", size,
				root * cf(x, height + y, 0) * turn(0, lean * 0.23, -lean * 0.06), group, shade, Enum.Material.Grass)
			leaves.Shape = Enum.PartType.Ball
			place(leaves, false)
		end
		crown(0, 0, v(spread, 12, spread * 0.83), pine)
		crown(lean, if broad then 5 else 7, v(spread * 0.76, if broad then 11 else 17, spread * 0.81), leaf)
		if broad then crown(-lean * 1.5, 3, v(spread * 0.65, 10, spread * 0.66), willow) end
	end
	local function rushes(x: number, z: number, yaw: number, scale: number)
		local root = crossing * cf(x, 0, z) * turn(0, yaw, 0)
		for i, tint in { fern, heath, Style.PALETTE.straw } do
			local h = (if i == 2 then 3.6 else 2.25) * scale
			local tuft = Style.part("BankRush", v(0.64 * scale, h, 1.45 * scale),
				root * cf((i-2)*scale, 0, 0) * turn(0, 0, (2-i) * 0.35) * cf(0, h/2, 0), group, tint, Enum.Material.Grass)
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
	rushes(57, 25, 0.4, 1.35)
	rushes(36, -37, 1.04, 0.82)
	rushes(-43, 27, -0.7, 1.2)
	group:SetAttribute("VisualPartBudget", BUDGET)
	group:SetAttribute("VisualPartCount", count)
	group.Parent = wilderness
	return reserve
end

return Banks
