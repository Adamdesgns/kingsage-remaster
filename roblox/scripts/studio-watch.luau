--!strict
-- Paste this entire file in the local Studio CLIENT command bar on a
-- synthetic seat before an attack. Paste again to cancel, once more to arm.
-- First eligible HUD frame only. Elapsed is from arming, not dispatch.
-- TextFits and screen bounds cannot prove legibility, occlusion or attention.
local run = game:GetService("RunService")
local function localClient(): boolean
	return run:IsStudio() and run:IsClient() and run:IsRunning() and game.PlaceId == 0 and game.GameId == 0
end
assert(localClient(), "Use the local unpublished Studio client during play.")
local players = game:GetService("Players")
local seat = players.LocalPlayer
local function synthetic(): boolean
	return seat ~= nil and players.LocalPlayer == seat and seat.UserId >= -5 and seat.UserId <= -1 and seat.UserId % 1 == 0
end
assert(seat and synthetic(), "Use a synthetic seat in the local multiplayer drill.")
local slot = "KingsmarchLocalWatchSampler"
local previous = shared[slot]
if previous then
	assert(typeof(previous) == "table" and typeof(previous.connection) == "RBXScriptConnection"
		and typeof(previous.timer) == "thread", "Sampler slot unavailable.")
	shared[slot] = nil
	previous.closed = true
	previous.connection:Disconnect()
	task.cancel(previous.timer)
	warn("[Kingsmarch watch] Canceled. Paste again to arm.")
	return
end

local camera = workspace.CurrentCamera
assert(camera and camera.ViewportSize.X > 0 and camera.ViewportSize.Y > 0, "Wait for the game view.")
local size = camera.ViewportSize
local screen = seat:FindFirstChildOfClass("PlayerGui")
local hud = screen and screen:FindFirstChild("WorldHud")
assert(hud and hud:IsA("ScreenGui"), "Wait for the game HUD.")

-- Never emit the source label, a village, a direction or a troop count.
local function window(text: string): string?
	local tail = text:match("  ·  from [NESW]+  ·  (.+)$")
	if not tail then return nil end
	tail = tail:gsub("  ·  Recall %d+$", "")
	local a, b = tail:match("^(%d+)–(%d+)s$")
	local low, high = tonumber(a), tonumber(b)
	if low and high and low <= high and high <= 9999 then return string.format("%d-%ds", low, high) end
	if tail == "any moment" then return "imminent" end
	if tail == "at the walls" then return "contact" end
	if tail == "awaiting news" then return "pending" end
	if tail == "approaching" then return "unclocked" end
	return nil
end

local function read(node: Instance?, surface: string, clip: GuiObject?): string?
	if not node or not (node:IsA("TextButton") or node:IsA("TextLabel")) then return nil end
	if not node.Visible or node.TextTransparency >= 1 or node.TextBounds.X <= 0 or node.TextBounds.Y <= 0 then return nil end
	local p, s = node.AbsolutePosition, node.AbsoluteSize
	local left, top, right, bottom = 0, 0, size.X, size.Y
	if clip then
		local origin, span = clip.AbsolutePosition, clip.AbsoluteSize
		left, top = math.max(left, origin.X), math.max(top, origin.Y)
		right, bottom = math.min(right, origin.X + span.X), math.min(bottom, origin.Y + span.Y)
	end
	if left >= right or top >= bottom or s.X <= 0 or s.Y <= 0
		or p.X >= right or p.Y >= bottom or p.X + s.X <= left or p.Y + s.Y <= top then return nil end
	if not clip and not node.Text:match("^Watch! ") then return nil end
	local remaining = window(node.Text)
	if not remaining then return nil end
	local whole = p.X >= left and p.Y >= top and p.X + s.X <= right and p.Y + s.Y <= bottom
	return string.format("%s | displayed %s | TextFits %s | box %s", surface, remaining,
		if node.TextFits then "yes" else "no", if whole then "inside" else "partial")
end

local function sample(): string?
	local banner = read(hud:FindFirstChild("BattleCall"), "banner", nil)
	if banner then return banner end
	local stack = hud:FindFirstChild("Toasts")
	if stack and stack:IsA("Frame") and stack.Visible and stack:FindFirstChild("Attention") then
		for _, node in stack:GetChildren() do
			if node.Name ~= "Attention" then continue end
			local toast = read(node, "notice", nil)
			if toast then return toast end
		end
	end
	local panel = hud:FindFirstChild("TablePanel")
	if not panel or not panel:IsA("Frame") or not panel.Visible then return nil end
	local body = panel:FindFirstChild("Body")
	if not body or not body:IsA("ScrollingFrame") or not body.Visible then return nil end
	for _, node in body:GetChildren() do
		if node.Name ~= "Note" then continue end
		local row = read(node, "table", body)
		if row then return row end
	end
	return nil
end

local function ready(): boolean
	if not localClient() or not synthetic() or workspace.CurrentCamera ~= camera
		or camera.ViewportSize ~= size or not screen or screen.Parent ~= seat or hud.Parent ~= screen or not hud.Enabled then return false end
	for _, name in { "Holding", "Outdated", "StatusBanner" } do
		local cover = hud:FindFirstChild(name)
		if cover and cover:IsA("GuiObject") and cover.Visible then return false end
	end
	return true
end
assert(ready(), "Wait for a stable online game view.")
assert(not sample(), "A warning is already visible. Wait until it clears before arming.")
local take: any = {}
local started = os.clock()
local function stop(reason: string?, result: string?)
	if take.closed then return end
	take.closed = true
	take.connection:Disconnect()
	if take.timer then task.cancel(take.timer) end
	if shared[slot] ~= take then return end
	shared[slot] = nil
	if result then
		print(string.format("[Kingsmarch watch] %dx%d | %.3fs from arm | %s", size.X, size.Y, os.clock() - started, result))
	else
		warn("[Kingsmarch watch] " .. (reason or "Discard this take."))
	end
end
local function frame()
	if not ready() then stop("Client or view changed. Discard this take.", nil); return end
	if os.clock() - started >= 90 then stop("Timed out. No warning measured.", nil); return end
	local result = sample()
	if result then stop(nil, result) end
end
shared[slot] = take
take.connection = run.PreRender:Connect(function()
	if shared[slot] ~= take then stop(nil, nil); return end
	if not pcall(frame) then stop("HUD unavailable. Discard this take.", nil) end
end)
take.timer = task.delay(90, function()
	take.timer = nil
	stop("Timed out. No warning measured.", nil)
end)
print("[Kingsmarch watch] Armed for 90s. Paste again to cancel.")
