--!strict
-- Paste the complete file into the CLIENT command bar during a local
-- Studio playtest. It is deliberately outside every Rojo source tree.
-- Return focus to the game during the 3-second lead. Stay on this client.
local run = game:GetService("RunService")
assert(run:IsStudio() and run:IsClient() and run:IsRunning() and game.PlaceId == 0,
	"Use a local unpublished Studio playtest in client context.")
local view = workspace.CurrentCamera
assert(view and view.ViewportSize.X > 0 and view.ViewportSize.Y > 0, "Wait for the game view.")
local size = view.ViewportSize
local frames: {number} = table.create(1440)
local warmup, elapsed = 0, 0
local connection: RBXScriptConnection? = nil
local function finish(reason: string?)
	if not connection then return end
	connection:Disconnect()
	connection = nil
	if reason then
		warn("[Kingsmarch frames] Discard this take. " .. reason)
		return
	end
	-- Sort once after the last sample, never in the measured interval.
	task.defer(function()
		table.sort(frames)
		local count = #frames
		print(string.format("[Kingsmarch frames] %dx%d | %.2fs | %d frames | mean %.1f fps | p50 %.2f ms | p95 %.2f ms | worst %.2f ms",
			size.X, size.Y, elapsed, count, count/elapsed, frames[math.ceil(count*0.5)],
			frames[math.ceil(count*0.95)], frames[count]))
	end)
end
print("[Kingsmarch frames] Focus play now. Recording 12 seconds after a 3-second lead.")
connection = run.PreRender:Connect(function(dt: number)
	if workspace.CurrentCamera ~= view or view.ViewportSize ~= size then
		finish("Camera or window changed.")
	elseif not (dt > 0 and dt < math.huge) then
		finish("Invalid render interval.")
	elseif warmup < 3 then
		warmup += dt
	else
		elapsed += dt
		table.insert(frames, dt * 1000)
		if elapsed >= 12 then
			finish(nil)
		elseif #frames >= 8192 then
			finish("Frame budget exceeded.")
		end
	end
end)
task.delay(25, function() finish("Render callbacks stalled.") end)
