--!strict
-- Wind-cut slate on the exposed ends of the downs. The original public
-- wedges remain the only walkable slopes. No change to march or tree data.
local Outcrops = {}
local cf, turn, v = CFrame.new, CFrame.Angles, Vector3.new
local rgb = Color3.fromRGB
local slate, shale, ledge = rgb(80,91,89), rgb(101,108,100), rgb(120,126,114)
local peat, heath, gorse = rgb(66,80,63), rgb(95,108,70), rgb(120,128,77)
local BUDGET = 36

function Outcrops.build(crossing: CFrame, wilderness: Instance): Model?
	local hills = wilderness:FindFirstChild("SaltmarshHills")
	if not hills or not hills:IsA("Model") or (crossing.Position - v(4186.05,-1.05,8151.49)).Magnitude > 0.1 then return nil end
	local old = wilderness:FindFirstChild("SaltmarshOutcrops")
	if old then return if old:IsA("Model") then old else nil end
	local group = Instance.new("Model")
	group.Name = "SaltmarshOutcrops"
	local count = 0

	-- Locate an actual pair of opposing, grounded faces. The broad vertical
	-- end between their feet carries all the strata in that cluster.
	local function face(x: number, z: number, span: number, height: number,
		rise: number, fall: number, far: boolean?): CFrame?
		local at = crossing.Position + v(x,0,z)
		local inward, outward
		for _, p in hills:GetChildren() do
			if not p:IsA("WedgePart") or p.Name ~= "Downland" or not p.CanCollide or not p.Anchored
				or p.Size.X ~= span or p.Size.Y ~= height or p.CFrame.YVector.Y < 0.9999 then continue end
			local foot = p.CFrame:PointToWorldSpace(v(0,-p.Size.Y/2,p.Size.Z/2))
			if (foot - at).Magnitude > 0.01 then continue end
			if p.Size.Z == rise then inward = p elseif p.Size.Z == fall then outward = p end
		end
		if not inward or not outward or inward.CFrame.ZVector:Dot(outward.CFrame.ZVector) > -0.999 then return nil end
		local normal = inward.CFrame.XVector
		if normal:Dot(at - crossing.Position) > 0 then normal = -normal end
		if far then normal = -normal end
		return CFrame.lookAt(at + normal * (inward.Size.X/2), at)
	end

	-- Each piece is centred on a cliff face, buried halfway into the hill.
	-- At most five studs of rock project beyond the existing wall.
	local scale = 1
	local function seam(base: CFrame, x: number, y: number, width: number, height: number, depth: number,
		tilt: number, tone: Color3, round: boolean?)
		local p = Instance.new("Part")
		count += 1
		assert(count <= BUDGET, "Saltmarsh outcrop budget exceeded")
		local green = tone == heath or tone == peat or tone == gorse
		p.Name = if green then "Turf" else "Slate"
		p.Size = v(width * scale, height * scale, depth)
		p.CFrame = base * cf(x*scale,y*scale,0) * turn(0,0,math.rad(tilt))
		if round then p.Shape = Enum.PartType.Ball end
		p.Color, p.Material = tone, if green then Enum.Material.Grass else Enum.Material.Slate
		p.Anchored = true
		p.CanCollide, p.CanTouch, p.CanQuery, p.CastShadow = false, false, false, false
		p.Parent = group
	end

	-- Close above the alders. The two published valley layouts put the
	-- eastern bank at different distances from the crossing.
	local east = face(198,103,45,56,71,64)
	local nearEast = face(305,111,48,46,91,62,true)
	if not east then
		east = face(335,280,67,47,55,65)
		scale = 47/56
	end
	if east then
		seam(east, -19,29, 54,19,5.5, 20, shale,true)
		seam(east, -11,45, 30,18,4.5, 19, slate,true)
		seam(east, -15,48, 35,10,7, 26, heath,true)
		seam(east, -23,38, 15,10,4, 8, slate)
		seam(east, -6,36, 25,7,5, 20, ledge)
		seam(east, 0,26, 47,19,7.5, -18, heath,true)
		seam(east, 14,32, 27,12,5.5, -31, gorse,true)
		seam(east, 19,35, 16,21,4.5, -19, slate)
		seam(east, 15,43, 23,12,6, -17, heath,true)
		seam(east, 32,23, 32,12,6, -29, shale,true)
		if not nearEast then
			seam(east, 41,13, 17,7,7, -21, ledge)
			seam(east, 12,9, 31,15,8.5, -11, heath,true)
			seam(east, -7,10, 49,16,10, 13, peat,true)
			seam(east, -27,14, 41,14,8.5, 21, heath,true)
		end
	end
	scale = 1
	if nearEast then
		seam(nearEast, -23,27, 45,19,5.5, 14, shale,true)
		seam(nearEast, -29,26, 21,22,5, 11, slate)
		seam(nearEast, -20,39, 32,16,7, 7, heath,true)
		seam(nearEast, -43,17, 41,19,8.5, 11, peat,true)
	end
	local south = face(82,359,81,43,52,51)
	if south then
		seam(south, -20,22, 25,15,5, 12, slate)
		seam(south, -15,26, 43,19,6.5, 15, heath,true)
		seam(south, -3,29, 22,26,5, 19, shale,true)
		seam(south, 8,30, 26,26,5.5, -16, slate,true)
		seam(south, 1,37, 15,6,7, -7, ledge)
		seam(south, 17,31, 15,18,7, -10, shale)
		seam(south, 11,39, 31,14,8, -4, peat,true)
		seam(south, 25,18, 18,12,5.5, -12, slate)
		seam(south, 23,12, 27,15,8, -9, shale,true)
		seam(south, 28,20, 31,11,9, -24, heath,true)
		seam(south, 6,16, 34,20,10, 22, peat,true)
		seam(south, -12,9, 43,22,9.5, 3, heath,true)
	end
	local west = face(-57,377,52,30,74,39)
	if west then
		seam(west, -20,12, 22,11,5, 22, slate)
		seam(west, -12,20, 15,16,6, 9, shale)
		seam(west, -10,24, 32,15,6.5, 12, peat,true)
		seam(west, 10,18, 31,20,7.5, -12, slate,true)
		seam(west, 13,27, 24,7,7, -8, ledge)
		seam(west, 28,13, 26,17,5.5, -17, shale)
		seam(west, 36,16, 36,13,6.5, -17, heath,true)
		seam(west, 44,11, 22,11,6, -14, ledge)
		seam(west, -17,7, 26,17,8, 9, heath,true)
		seam(west, 6,8, 36,20,9, 23, peat,true)
	end
	if count == 0 then group:Destroy(); return nil end
	group:SetAttribute("VisualPartCount", count)
	group:SetAttribute("VisualPartBudget", BUDGET)
	group.Parent = wilderness
	return group
end

return Outcrops
