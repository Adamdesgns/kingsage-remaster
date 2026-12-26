--!strict
-- Synthetic frame intervals exercise the optional command-bar meter.
-- They are fixtures and say nothing about Roblox or this device's FPS.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local meter = fs.readFile("roblox/scripts/studio-frames.luau")
local function sample(mode)
	local output, errors, ticker, timer, released = {},{},nil,nil,0
	local camera = {ViewportSize={X=568,Y=320}}
	local world: any = {CurrentCamera=camera}
	local clock = {
		IsStudio=function() return mode~="live" end, IsClient=function() return mode~="server" end,
		IsRunning=function() return mode~="edit" end, PreRender={Connect=function(_,callback)
			ticker = callback
			return {Disconnect=function() ticker=nil; released+=1 end}
		end},
	}
	local run = luau.load(meter,{environment={
		game={PlaceId=if mode=="published" then 99 else 0,GetService=function(_,name)
			assert(name=="RunService")
			return clock
		end},
		workspace=world,
		task={defer=function(task) task() end, delay=function(dt,fn) assert(dt==25);timer=fn end},
		print=function(message) table.insert(output,message) end, warn=function(message) table.insert(errors,message) end,
	}})
	local ok = pcall(run)
	if table.find({"live","server","edit","published"},mode) then
		assert(not ok and not ticker and not timer and #output==0)
		return
	end
	assert(ok and ticker and timer)
	for _=1,30 do ticker(0.101) end
	if mode=="valid" then
		-- 11.996 seconds plus a 104 ms hitch. A nearest-rank 95th
		-- percentile distinguishes 16 ms frames from the slower ones.
		for _=1,675 do ticker(0.016) end
		for _=1,39 do ticker(0.030) end
		ticker(0.026)
		ticker(0.104)
		assert(not ticker and released==1)
		assert(output[2]:find("568x320 | 12.10s | 716 frames | mean 59.2 fps | p50 16.00 ms | p95 30.00 ms | worst 104.00 ms",1,true))
	elseif mode=="window" then
		world.CurrentCamera.ViewportSize = {X=320,Y=568}
		ticker(0.02)
	elseif mode=="replace" then
		world.CurrentCamera=nil
		ticker(0.02)
	elseif mode=="overflow" then
		for _=1,8192 do ticker(0.0001) end
	elseif mode=="invalid" then ticker(0/0)
	else assert(mode=="stalled") end
	timer()
	assert(not ticker and released==1 and #output==if mode=="valid" then 2 else 1)
	assert(#errors==if mode=="valid" then 0 else 1)
end
for _,mode in {"live","server","edit","published","valid","window","replace","stalled","overflow","invalid"} do sample(mode) end
print("PASS  manual Studio sampler, synthetic percentiles, guards, interrupted takes and bounded cleanup")
