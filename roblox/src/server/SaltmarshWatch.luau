--!strict
-- Timber joints, dressed stone and the keeper's lantern at Saltmarsh.
-- The original tower owns its light, collision and lens target.
local Style = require(script.Parent:WaitForChild("WorldStyle"))
local Watch = {}
local cf, v, turn = CFrame.new, Vector3.new, CFrame.Angles
local P, M = Style.PALETTE, Style.MATERIAL
local BUDGET = 28

function Watch.build(crossing: CFrame, wilderness: Instance): Model?
	local road = wilderness:FindFirstChild("SaltmarshCauseway")
	if not road then return nil end
	local old = wilderness:FindFirstChild("SaltmarshWatch")
	if old then return if old:IsA("Model") then old else nil end

	-- These joints fit the public lookout built by SaltmarshRoad. If
	-- that layout changes, leave the old stonework standing on its own.
	local foot = crossing * cf(29, 0, 44)
	local pieces = road:GetChildren()
	local function fitted(name: string, x: number, y: number, z: number): boolean
		local center = foot:PointToWorldSpace(v(x,y,z))
		for _, piece in pieces do
			if piece.Name == name and piece:IsA("BasePart") and piece.Anchored
				and (piece.CFrame.Position - center).Magnitude < 0.02 then return true end
		end
		return false
	end
	if not fitted("Watchtower",0,13,0) or not fitted("Foundation",0,1,0) or not fitted("Door",-6.55,4.2,0)
		or not fitted("WatchDeck",0,26,0) or not fitted("Beacon",0,31,0) or not fitted("Ridge",0,39,0) then return nil end
	for _, side in {-1,1} do
		if not fitted("ArrowLoop",0,17,side*6.55) or not fitted("OakPost",-7,30,side*7)
			or not fitted("OakPost",7,30,side*7) then return nil end
	end

	local group = Instance.new("Model")
	group.Name = "SaltmarshWatch"
	local count = 0
	local function part(name: string, at: CFrame, size: Vector3, color: Color3, material: Enum.Material)
		count += 1
		assert(count <= BUDGET, "Saltmarsh watch exceeded part budget")
		local item = Style.part(name, size, foot * at, group, color, material)
		item.CanCollide, item.CanQuery, item.CanTouch, item.CastShadow = false, false, false, false
	end

	-- A worn half-step, two sandstone jambs and a single long lintel.
	-- The straps meet the hinge side of the existing oak door.
	part("Threshold", cf(-8.14,0.5,0), v(1.48,1,5.65), P.stone, M.block)
	part("DoorLintel", cf(-6.8,8.17,0), v(1.1,1.08,6.15), P.stoneWarm, M.block)
	for _, side in {-1,1} do
		part("DoorJamb", cf(-6.75,4.82,2.35*side), v(0.82,5.72,0.83), P.stoneWarm, M.block)
		part("StrapHinge", cf(-6.73,4.85+1.7*side,-0.54), v(0.15,0.31,3), P.iron, M.iron)
		part("LoopSill", cf(0,14.79,side*6.68), v(2.36,0.55,0.89), P.stone, M.block)
		part("LoopLintel", cf(0,19.23,side*6.6), v(2.18,0.64,0.71), P.stoneWarm, M.block)

		-- Two long oak plates carry the projecting gallery. The diagonal
		-- knees bed into the masonry below each of the four corner posts.
		part("WallPlate", cf(0,24.88,side*6.96), v(16.42,1.04,1.0), P.timber, Enum.Material.Wood)
		for _, edge in {-1,1} do
			local a, b = v(edge*6.13,20.8,side*6.13), v(edge*7.45,24.74,side*6.74)
			local axis = CFrame.lookAt((a+b)/2,b) * turn(0,math.pi/2,0)
			part("OakKnee", axis, v((b-a).Magnitude,1.1,1.08), P.timberLight, Enum.Material.Wood)
		end
		-- Tie both pairs of posts across the gables, just above the
		-- flame. The short king posts sit under the existing ridge pole.
		part("GableTie", cf(0,34.02,side*7), v(15.2,0.94,0.92), P.timber, Enum.Material.Wood)
		part("KingPost", cf(0,36.3,side*7), v(1.04,4.36,1.03), P.timber, Enum.Material.Wood)
	end

	-- Hammered corners leave the centre of each pane open. A dark
	-- smoke hood, brass vent and ash pan silhouette the existing light.
	part("BeaconPedestal", cf(0,27.78,0), v(1.65,2.32,1.65), P.iron, M.iron)
	part("AshPan", cf(0,29,0), v(3.6,0.44,3.6), P.bannerGold, M.iron)
	part("SmokeHood", cf(0,33,0), v(3.9,0.46,3.9), P.iron, M.iron)
	part("BrassVent", cf(0,33.54,0) * turn(0,math.pi/4,0), v(1.46,0.72,1.46), P.bannerGold, M.iron)
	for _, x in {-1,1} do for _, z in {-1,1} do
		part("BeaconRib", cf(x*1.24,31,z*1.24) * turn(0,math.pi/4,0), v(0.27,4.08,0.27), P.bannerGold, M.iron)
	end end
	group:SetAttribute("VisualPartBudget", BUDGET)
	group:SetAttribute("VisualPartCount", count)
	group.Parent = wilderness
	return group
end

return Watch
