--!strict
-- Manual sampler in an isolated fake client. No Studio or device evidence.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local source = fs.readFile("roblox/scripts/studio-watch.luau")
local function node(parent: any, class: string, name: string): any
	local n: any = { Name=name, Parent=parent, children={}, Visible=true, Enabled=true,
		AbsolutePosition={X=10,Y=99}, AbsoluteSize={X=300,Y=40},
		Text="", TextTransparency=0, TextFits=true, TextBounds={X=170,Y=20} }
	function n:IsA(kind) return kind==class or kind=="GuiObject" end
	function n:FindFirstChild(id)
		for _, child in self.children do if child.Name==id then return child end end
	end
	function n:GetChildren() return self.children end
	if parent then table.insert(parent.children, n) end
	return n
end

local function test(mode: string)
	local output, warnings, store, now = {}, {}, {}, 100
	local listener, timer, released = nil, nil, 0
	local camera: any = {ViewportSize={X=320,Y=568}}
	local world: any = {CurrentCamera=camera}
	local seat: any = {UserId=({ real=987654, zero=0, unknown=-6, fractional=-1.5 })[mode] or -2}
	local players: any = {LocalPlayer=seat}
	local screen = node(nil, "PlayerGui", "PlayerGui")
	screen.Parent=seat
	function seat:FindFirstChildOfClass(kind) assert(kind=="PlayerGui"); return screen end
	local hud = node(screen, "ScreenGui", "WorldHud")
	local banner = node(hud, "TextButton", "BattleCall")
	local cover = node(hud, "TextLabel", "StatusBanner")
	cover.Visible = mode=="offline"
	local stack = node(hud, "Frame", "Toasts")
	local panel = node(hud, "Frame", "TablePanel")
	local body = node(panel, "ScrollingFrame", "Body")
	body.AbsolutePosition.Y,body.AbsoluteSize.Y=150,230
	local private = "HiddenPlace987  ·  from NE  ·  "
	local line = "Watch! " .. private .. "5–11s  ·  Recall 884"
	banner.Text = if mode=="late" then line else "This is not a warning."
	local function art()
		banner.Text, banner.TextTransparency = line, 1
		local ribbon=node(banner,"Frame","WatchRibbon")
		local target=node(ribbon,"TextLabel","Target")
		local timing=node(ribbon,"TextLabel","Timing")
		local verb=node(ribbon,"TextLabel","Verb")
		target.Text,timing.Text,verb.Text="HiddenPlace987","From NE  ·  5–11s","Recall 884"
		return ribbon,target,timing,verb
	end
	if mode=="lateArt" then art() end
	local run = {
		IsStudio=function() return mode~="live" end, IsClient=function() return mode~="server" end,
		IsRunning=function() return mode~="edit" end, PreRender={Connect=function(_,fn)
			assert(not listener)
			listener=fn
			return {Disconnect=function() assert(listener==fn); listener=nil; released+=1 end}
		end},
	}
	local env = {
		game={PlaceId=if mode=="published" then 12 else 0, GameId=if mode=="universe" then 42 else 0,
			GetService=function(_,name)
				if name=="RunService" then return run end
				assert(name=="Players"); return players
			end},
		workspace=world,shared=store,os={clock=function() return now end},
		typeof=function(value)
			return if type(value)=="table" and value.Disconnect then "RBXScriptConnection" else typeof(value)
		end,
		task={
			delay=function(seconds,fn) assert(seconds==90 and not timer); timer=coroutine.create(fn); return timer end,
			cancel=function(thread) assert(thread==timer); timer=nil end,
		},
		print=function(line) table.insert(output,line) end, warn=function(line) table.insert(warnings,line) end,
	}
	local function paste() luau.load(source,{environment=env})() end
	local function idle() return not listener and not timer and not next(store) end
	if table.find({"live","server","edit","published","universe","real","zero","unknown","fractional","offline","late","lateArt"},mode) then
		assert(not pcall(paste) and idle() and #output==0 and #warnings==0,mode)
		return
	end
	paste()
	assert(listener and timer and #output==1)
	local stale, expired = listener, timer
	local expected = nil
	now=102.125
	if mode=="banner" or mode=="restart" then
		if mode=="restart" then
			paste()
			assert(idle() and released==1 and #warnings==1)
			now=100
			paste()
			now=102.125
			stale()
			assert(coroutine.resume(expired))
			assert(listener and timer and #output==2 and #warnings==1)
		end
		banner.Text=line
		banner.Visible=false; listener(); banner.Visible=true
		banner.TextTransparency=1; listener(); banner.TextTransparency=0
		banner.TextBounds.X=0; listener(); banner.TextBounds.X=170
		banner.AbsolutePosition.Y=600; listener(); banner.AbsolutePosition.Y=99
		listener()
		expected="banner | displayed 5-11s | TextFits yes | box inside"
	elseif table.find({"art","confirm","news","artCover","artContact","fallback","holding","outdated"},mode) then
		local ribbon,target,timing,verb=art()
		banner.Visible=false; listener(); banner.Visible=true
		banner.AbsoluteSize.X=0; listener(); banner.AbsoluteSize.X=300
		ribbon.Visible=false; listener(); ribbon.Visible=true
		ribbon.AbsoluteSize.Y=0; listener(); ribbon.AbsoluteSize.Y=40
		for _,part in {target,timing,verb} do
			part.Visible=false; listener(); part.Visible=true
			part.TextTransparency=1; listener(); part.TextTransparency=0
			part.TextBounds.Y=0; listener(); part.TextBounds.Y=20
			part.AbsoluteSize.Y=0; listener(); part.AbsoluteSize.Y=40
			part.AbsolutePosition.Y=600; listener(); part.AbsolutePosition.Y=99
			local saved=part.Text
			part.Text=""; listener(); part.Text=saved
		end
		verb.Name="Missing"; listener(); verb.Name="Verb"
		timing.Text="Battle at the walls"; listener()
		timing.Text="From NE  ·  12–3s"; listener()
		timing.Text="From NE  ·  5–11s  ·  Recall 884"; listener()
		timing.Text="From NE  ·  5–11s"
		if mode=="art" then
			banner.TextFits=false
			expected="banner | displayed 5-11s | TextFits yes | box inside"
		elseif mode=="confirm" then
			verb.Text, timing.Text="Confirm 884","From W  ·  any moment"
			target.TextFits=false
			verb.AbsolutePosition.X=30
			expected="banner | displayed imminent | TextFits no | box partial"
		elseif mode=="news" then
			timing.Text,verb.TextFits="SE  ·  awaiting news",false
			expected="banner | displayed pending | TextFits no | box inside"
		elseif mode=="artContact" then
			timing.Text,timing.TextFits="S  ·  at the walls",false
			target.AbsolutePosition.Y=94
			expected="banner | displayed contact | TextFits no | box partial"
		elseif mode=="fallback" then
			ribbon.Visible=false
			banner.TextTransparency=0
			expected="banner | displayed 5-11s | TextFits yes | box inside"
		elseif mode=="artCover" then
			cover.Visible=true
		else
			node(hud,"Frame",if mode=="holding" then "Holding" else "Outdated")
		end
		listener()
	elseif mode=="notice" then
		node(stack,"TextButton","Receipt").Text=line
		node(stack,"TextButton","Attention").Text="Private notice."
		local warning=node(stack,"TextButton","Attention")
		warning.Text="Watch! " .. private .. "any moment"
		warning.TextFits=false
		stack.Visible=false; listener(); stack.Visible=true
		listener()
		expected="notice | displayed imminent | TextFits no | box inside"
	elseif mode=="table" then
		local note=node(body,"TextLabel","Note")
		note.Text="  " .. private .. "at the walls"
		listener() -- above the scroll window
		panel.Visible=false; note.AbsolutePosition.Y=130; listener()
		panel.Visible=true; body.AbsoluteSize.Y=0; listener()
		body.AbsoluteSize.Y=230; listener()
		expected="table | displayed contact | TextFits yes | box partial"
	elseif mode=="pending" or mode=="unclocked" then
		banner.Text="Watch! " .. private .. (if mode=="pending" then "awaiting news" else "approaching")
		listener()
		expected="banner | displayed "..mode.." | TextFits yes | box inside"
	elseif mode=="timeout" then
		timer=nil
		assert(coroutine.resume(expired))
	elseif mode=="lateFrame" then now=190; banner.Text=line; listener()
	elseif mode=="resize" then camera.ViewportSize={X=568,Y=320}; listener()
	elseif mode=="replace" then world.CurrentCamera=nil; listener()
	elseif mode=="seat" then players.LocalPlayer={UserId=987654}; listener()
	elseif mode=="detach" then hud.Parent=nil; listener()
	elseif mode=="reconnect" then cover.Visible=true; listener()
	elseif mode=="slot" then table.clear(store); listener()
	elseif mode=="error" then hud.FindFirstChild=function() error(private) end; listener()
	else error("missing test") end
	assert(idle() and released==(if mode=="restart" then 2 else 1),mode)
	local count = if mode=="restart" then 2 else 1
	if expected then
		assert(#output==count+1 and #warnings==count-1 and output[#output]=="[Kingsmarch watch] 320x568 | 2.125s from arm | "..expected,mode)
	elseif mode=="slot" then
		assert(#warnings==0 and #output==1)
	else
		assert(#warnings==1 and #output==count,mode)
	end
	local before=#output+#warnings
	stale()
	assert(idle() and before==#output+#warnings)
	for _, lines in {output,warnings} do
		for _, message in lines do
			for _, secret in {"HiddenPlace","From NE","From W","From SE","from NE","884","987654","Private notice"} do
				assert(not message:find(secret,1,true),"unsanitized output")
			end
		end
	end
end
local cases = {"live","server","edit","published","universe","real","zero","unknown","fractional","offline","late","lateArt",
	"art","confirm","news","artCover","artContact","fallback","holding","outdated","banner","notice","table","pending","unclocked","timeout","lateFrame","resize","replace","seat","detach","reconnect","error","restart","slot"}
for _,mode in cases do test(mode) end
print("PASS  " .. #cases .. " synthetic watch sampler cases, visible windows, redaction and bounded cleanup")
