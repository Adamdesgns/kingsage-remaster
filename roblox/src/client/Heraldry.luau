--!strict
-- A gust travelling from the gate to the market. Use only the loose
-- fabrics already present in the nearest local owner clone. The stall
-- roofs have fixed posts and the hall banners hang behind its oak canopy.
local Heraldry = {}
local distance = 136
local maxCenter = 220 + distance
local interval = 1 / 15

type Cloth = {
	part: BasePart, host: Instance, rest: CFrame, pivot: CFrame, hem: CFrame,
	phase: number, limit: number, moved: boolean,
}

-- Angles in degrees. Academy cloth has less than a stud of clearance
-- in front of the pediment. The market faces east, the gates face south.
local gate = { GateBanner = 9, GateTowerBanner = 8 }
local academy = { AcademyBanner = 3 }
local market = { HangingCloth = 11, Stall1TableSkirt = 4, Stall2TableSkirt = 4, Stall3TableSkirt = 4 }

local function collect(detail: Model, id: string): { Cloth }
	local cloth: { Cloth } = {}
	local function hang(host: Instance?, limits: { [string]: number })
		if not host or (host ~= detail and host:GetAttribute("VillageId") ~= id) then return end
		for _, part in host:GetChildren() do
			if #cloth >= 9 then return end
			local degrees = limits[part.Name]
			if not degrees or not part:IsA("BasePart") or part.Material ~= Enum.Material.Fabric
				or not part:GetAttribute("Decorative") or not part.Anchored
				or part.CanCollide or part.CanTouch or part.CanQuery then continue end
			local rest = part.CFrame
			local half = part.Size.Y / 2
			table.insert(cloth, {
				part = part, host = host, rest = rest, pivot = rest * CFrame.new(0, half, 0),
				hem = CFrame.new(0, -half, 0), phase = rest.X * 0.035 + rest.Z * 0.048,
				limit = math.rad(degrees), moved = false,
			})
		end
	end
	hang(detail, gate)
	hang(detail:FindFirstChild("B_academy"), academy)
	hang(detail:FindFirstChild("B_market"), market)
	return cloth
end

local function restore(sheet: Cloth)
	if sheet.moved then
		sheet.part.CFrame = sheet.rest
		sheet.moved = false
	end
end

-- Each sample starts at the authored top seam. Keeping the rotation
-- outward prevents a banner's hem swinging through the masonry.
local function lift(sheet: Cloth, eye: Vector3, time: number)
	local range = (sheet.rest.Position - eye).Magnitude
	if range >= distance then restore(sheet); return end
	local fade = math.clamp((distance - range) / 40, 0, 1)
	local phase = sheet.phase
	local gust = math.max(0, math.sin(0.63 * time + phase + 0.62 * math.sin(0.29 * time)))^3
	local swell = 0.33 + 0.11 * math.sin(1.48 * time + phase) + 0.05 * math.sin(3.32 * time + phase * 2)
	local angle = sheet.limit * (swell + 0.50 * gust) * fade * fade * (3 - 2 * fade)
	sheet.part.CFrame = sheet.pivot * CFrame.Angles(-angle, 0, 0) * sheet.hem
	sheet.moved = true
end

function Heraldry.start(run: RunService, world: Workspace, details: { [string]: Model }, userId: number,
	owns: (string) -> boolean)
	local current: Model? = nil
	local cloth: { Cloth } = {}
	local function attached(sheet: Cloth): boolean
		return sheet.part.Parent == sheet.host and (sheet.host == current or sheet.host.Parent == current)
	end
	local function clear()
		for _, sheet in cloth do
			if attached(sheet) then restore(sheet) end
		end
		table.clear(cloth)
		current = nil
	end
	local function update()
		local camera, folder = world.CurrentCamera, world:FindFirstChild("Settlements")
		if not camera or not folder then clear(); return end
		local eye = camera.CFrame.Position
		local nearest: Model? = nil
		local village, best = "", maxCenter ^ 2
		for id, detail in details do
			if detail.Parent ~= folder then continue end
			local x, z = detail:GetAttribute("CenterX"), detail:GetAttribute("CenterZ")
			if type(x) ~= "number" or type(z) ~= "number" then continue end
			local square = (eye.X - x)^2 + eye.Y^2 + (eye.Z - z)^2
			if square >= best or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail"
				or detail:GetAttribute("OwnerUserId") ~= userId or detail:GetAttribute("VillageId") ~= id
				or detail:GetAttribute("Foreign") ~= false or detail:GetAttribute("PrivatePlayerGuiSource")
				or not owns(id) then continue end
			nearest, village, best = detail, id, square
		end
		if nearest ~= current then
			clear()
			if nearest then
				current = nearest
				cloth = collect(nearest, village)
			end
		end
		if #cloth == 0 then return end
		local time = world:GetServerTimeNow()
		for _, sheet in cloth do
			if attached(sheet) then lift(sheet, eye, time) end
		end
	end

	local connection: RBXScriptConnection? = nil
	local function stop()
		if connection then connection:Disconnect(); connection = nil end
		clear()
	end
	local elapsed = 0
	connection = run.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < interval then return end
		elapsed %= interval
		local ok, reason = pcall(update)
		if not ok then
			stop()
			warn("[World] banners at rest: " .. tostring(reason))
		end
	end)
	return stop
end

return Heraldry
