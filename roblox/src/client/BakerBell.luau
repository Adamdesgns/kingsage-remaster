--!strict
-- Only the owner's installed local copy can carry this prompt. A cast
-- leaves a still life on that copy until another bell or a replacement.
-- No state on the PlayerGui publication, no audio, no orders or remotes.
local Bell = {}

local function lip(detail: Model): BasePart?
	if detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail" or detail:GetAttribute("Foreign") ~= false
		or detail:GetAttribute("PrivatePlayerGuiSource") then return nil end
	local market = detail:FindFirstChild("B_market")
	if not market or not market:IsA("Model") or market:GetAttribute("Building") ~= "market"
		or market:GetAttribute("VillageId") ~= detail:GetAttribute("VillageId") then return nil end
	local part = market:FindFirstChild("BellLip")
	if not part or not part:IsA("BasePart") or part:GetAttribute("MarketRow") ~= true then return nil end
	return part
end

function Bell.install(detail: Model)
	local anchor = lip(detail)
	if not anchor or anchor:FindFirstChild("ReadBell") then return end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name, prompt.ActionText, prompt.ObjectText = "ReadBell", "See a memory", "The Baker’s Bell"
	prompt.Enabled, prompt.ClickablePrompt, prompt.RequiresLineOfSight = false, true, false
	prompt.MaxActivationDistance, prompt.HoldDuration = 6, 0
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	prompt.Parent = anchor
end

function Bell.here(detail: Model, prompt: ProximityPrompt): boolean
	local anchor = lip(detail)
	return anchor ~= nil and anchor:FindFirstChild("ReadBell") == prompt
end

-- Only the bell now being read can move. Keep the interaction sphere at
-- the original lip, including a reader standing exactly on the boundary.
local playing: {prompt: ProximityPrompt, center: Vector3, stop: () -> ()}? = nil
function Bell.center(prompt: ProximityPrompt): Vector3?
	local active = playing
	return if active and active.prompt == prompt then active.center else nil
end

function Bell.stop(prompt: ProximityPrompt)
	local active = playing
	if active and active.prompt == prompt then active.stop() end
end

local function ring(prompt: ProximityPrompt, market: Instance, detail: Model)
	local gui = game:GetService("GuiService")
	if gui.ReducedMotionEnabled or not detail:IsDescendantOf(workspace) then return end
	local player = game:GetService("Players").LocalPlayer
	if detail:GetAttribute("OwnerUserId") ~= player.UserId then return end
	local parts: {BasePart} = {}
	local rest: {CFrame} = {}
	for _, name in {"BellCrown", "BellWaist", "BellLip", "BellClapper", "BellHook"} do
		local part = market:FindFirstChild(name)
		if not part or not part:IsA("BasePart") or not part.Anchored or part.CanCollide
			or part.CanTouch or part.CanQuery or part:GetAttribute("MarketRow") ~= true then return end
		table.insert(parts, part)
		table.insert(rest, part.CFrame)
	end
	if prompt.Parent ~= parts[3] then return end
	local hinge = rest[5] * CFrame.new(0, -parts[5].Size.Y * 0.45, 0)
	local relative: {CFrame} = {}
	for i = 1, 4 do relative[i] = hinge:ToObjectSpace(rest[i]) end
	local arm = hinge.Y - rest[4].Y
	-- Throw the clapper into the inner edge once. The tail is a softer
	-- rebound. The hook itself stays planted in the timber yoke.
	local strike = math.asin((parts[2].Size.Y/2 - parts[4].Size.X/4)/arm)
	if not (strike > 0 and strike < 0.6) then return end
	local rate, duration = 30, 0.8
	local elapsed, sample = 0, 0
	local connection: RBXScriptConnection? = nil
	local function stop()
		local active = playing
		if not active or active.stop ~= stop then return end
		playing = nil
		if connection then connection:Disconnect() end
		for i = 1, 4 do
			local part = parts[i]
			if part.Parent == market then part.CFrame = rest[i] end
		end
	end
	local function step(dt: number)
		if not playing or playing.stop ~= stop then return end
		elapsed += dt
		local now = math.floor(elapsed * rate + 0.00001)
		if now >= duration * rate or gui.ReducedMotionEnabled or market.Parent ~= detail
			or not detail:IsDescendantOf(workspace) or detail:GetAttribute("OwnerUserId") ~= player.UserId
			or not Bell.here(detail, prompt) then stop(); return end
		for _, part in parts do if part.Parent ~= market then stop(); return end end
		if parts[5].CFrame ~= rest[5] then stop(); return end
		if now <= sample then return end
		sample = now
		local t = now / rate
		local fade = math.min(1, (duration-t)/0.23)
		local shell = 0.29 * math.exp(-4.8*t) * math.sin(10.5*t) * fade
		local swing = if t <= 0.1 then math.sin(5*math.pi*t) else math.exp(-7*(t-0.1))*math.cos(17*(t-0.1))
		local body = hinge * CFrame.Angles(0, 0, shell)
		for i = 1, 3 do parts[i].CFrame = body * relative[i] end
		parts[4].CFrame = body * CFrame.Angles(0, 0, -strike*swing*fade) * relative[4]
	end
	connection = game:GetService("RunService").Heartbeat:Connect(function(dt: number)
		if not pcall(step, dt) then stop() end
	end)
	playing = {prompt=prompt, center=rest[3].Position, stop=stop}
end

function Bell.show(prompt: ProximityPrompt, count: number)
	local anchor = prompt.Parent
	local market = anchor and anchor.Parent
	if not market or not market.Parent or not market.Parent:IsA("Model") or not Bell.here(market.Parent, prompt) then return end
	if count ~= 1 and count ~= 2 then return end
	-- Delivery after the shift must not put bread into a guard's hands
	-- retroactively. Only ringing the bell can change the lower shelf.
	for _, name in { "RackLoafTwo", "RackLoafTwoCut1", "RackLoafTwoCut2" } do
		local part = market:FindFirstChild(name)
		if part and part:IsA("BasePart") and part:GetAttribute("MarketRow") then
			part.LocalTransparencyModifier = if count == 1 then 1 else 0
		end
	end
	prompt:SetAttribute("FlourAtBell", count)
	prompt.ActionText = "Rewind the bell"
	prompt.ObjectText = if count == 1 then "One loaf at the bell" else "Two loaves at the bell"
	local active = playing
	if active then active.stop() end
	-- Art is optional. The witness and the shelf were already updated.
	pcall(ring, prompt, market, market.Parent)
end

return Bell
