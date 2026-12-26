--!strict
-- lune run roblox/scripts/watch-layout-check.luau
-- Actual GUI objects and production layout, without input connections.
-- Lune does not typeset text, draw CoreGui or certify device touch targets.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local client = fs.readFile("roblox/src/client/init.client.luau")
local ledger = fs.readFile("roblox/src/client/Herald.luau")
local function section(first: string, after: string, source: string?): string
	local text = source or client
	local start = assert(text:find(first, 1, true), first)
	return text:sub(start, assert(text:find(after, start + #first, true), after) - 1)
end

-- Stop before each control's event binding. The HUD and table only need
-- the actual frames, first row heights and offsets for this geometry check.
local source = table.concat({
	section("local Herald = {}", "function self.update(", ledger),
	"self.badge = badge; return self end",
	"local inTableView = false",
	section('local gui = Instance.new("ScreenGui")', "local function setLocationVisible"),
	section("local inBattleView = false", "label.Activated:Connect(function() label:Destroy()"),
	"end",
	section('local banner = Instance.new("TextLabel")', "-- holding scene"),
	section("local camera = workspace.CurrentCamera", "local practiceReady:"),
	section("local function refreshHudModeVisibility()", "local resizeListener ="),
	section("local function openBattle()", "local function ownsStoryPrompt("),
	section("function buildTablePanel()", "local function watchHere()"),
	section('local scroll = Instance.new("ScrollingFrame")', 'local layout = Instance.new("UIListLayout")'),
	section('local leave = Instance.new("TextButton")', 'leave.Activated:Connect(exitTableView)'),
	"end",
	section('local battleCall = Instance.new("TextButton")', 'battleCall:GetPropertyChangedSignal("Visible")'),
	[[
	toast("First", false)
	toast("Second", true)
	return gui, function(atTable, visible)
		inTableView = atTable
		if tablePanel then tablePanel:Destroy(); tablePanel = nil end
		activeTab = "war"
		battleCall.Visible = visible
		refreshViewport()
	end, applyHudLayout
	]],
}, "\n")
local camera, latest = {}, { status = "online", snapshot = {} }
local first, last = rb.Vector2.zero, rb.Vector2.zero
local gui, layout, resizeRoll = luau.load(source, {debugName="WatchLayout", environment={
	Instance=rb.Instance, Enum=rb.Enum, Color3=rb.Color3, Vector2=rb.Vector2, UDim=rb.UDim, UDim2=rb.UDim2,
	playerGui=rb.Instance.new("PlayerGui"), workspace={CurrentCamera=camera}, latest=latest,
	GuiService={GetGuiInset=function() return first,last end},
	myVillage=function() return {id="home"} end, refreshLocationVisibility=function() end,
}})()

local function rect(node)
	local x,y = node.Position.X.Offset,node.Position.Y.Offset
	return x,y,x+node.Size.X.Offset,y+node.Size.Y.Offset
end
local function placement(node)
	return {node.Position, node.Size, node.Visible}
end
local function restored(node, before)
	assert(node.Position==before[1] and node.Size==before[2] and node.Visible==before[3], node.Name.." did not recover")
end
local call, tray = gui.BattleCall, gui.Toasts
local stack = assert(tray:FindFirstChildOfClass("UIListLayout"))
assert(stack.VerticalAlignment == rb.Enum.VerticalAlignment.Bottom)
local needed = tray.Receipt.Size.Y.Offset + tray.Attention.Size.Y.Offset + stack.Padding.Offset
assert(tray.Receipt.Size.Y.Offset >= 44 and tray.Attention.Size.Y.Offset >= 44 and stack.Padding.Offset >= 4,
	"two notices require two 44px buttons and a gap")

local function sample(w,h,left,top,right,bottom)
	first,last=rb.Vector2.new(left,top),rb.Vector2.new(right,bottom)
	camera.ViewportSize=rb.Vector2.new(w,h)
	local function inside(x,y,r,b)
		assert(x>=left and y>=top and r<=w-right and b<=h-bottom and x<r and y<b, "outside safe area")
	end
	latest.snapshot={}
	layout(false,false)
	assert(gui.Resources.Visible and gui.Queues.Visible and gui.Queues.Size.Y.Offset>=44)
	local stocks,badge,notices=placement(gui.Resources),placement(gui.Queues),placement(tray)
	for _,mode in {"street","roll","table","field","gate","table"} do
		local tableOpen=mode~="street" and mode~="roll"
		local visible=mode~="table"
		latest.snapshot={
			watchReports={{targetVillageId="home"}},
			battleSessions=if mode=="field" then {{status="open"}} else {},
			marches=if mode=="gate" then {{status="awaiting_battle"}} else {},
		}
		call:SetAttribute("RollOpen",mode=="roll")
		if mode=="roll" then resizeRoll() else layout(tableOpen,visible) end
		local x,y,r,b=rect(call)
		local tx,_,tr,tb=rect(tray)
		assert(tray.Size.Y.Offset>=needed and tray.Visible)
		inside(tx,tb-needed,tr,tb)
		if visible then
			inside(x,y,r,b)
			assert(y==top+6 and r-x==math.min(400,w-left-right-12),"wrong alert slot")
			assert(b-y==(if mode=="roll" then 92 else 52),"unexpected garrison expansion")
			assert(not gui.Resources.Visible and not gui.Queues.Visible, "HUD did not yield to alert")
			assert(tb-needed>=b and gui.Herald.Position.Y.Offset>=b,"notice or ledger overlaps alert")
		end
		if tableOpen then
			local panel=gui.TablePanel
			local px,py,pr,pb=rect(panel)
			inside(px,py,pr,pb)
			local exit=assert(panel:FindFirstChildOfClass("TextButton"))
			local exitTop=pb+exit.Position.Y.Offset
			local body=panel.Body
			local bodyBottom=py+body.Position.Y.Offset+(pb-py)*body.Size.Y.Scale+body.Size.Y.Offset
			assert(exit.Size.Y.Offset>=44 and bodyBottom<=exitTop and bodyBottom>=py+body.Position.Y.Offset+44,
				"table body or exit squeezed by alert")
			if visible then
				assert(py>=b+4, "gate or field call hidden by table")
			else
				assert(py==top+8,"table did not reclaim space after the alert")
			end
			-- 6px on either side of a 144px notice.
			if w-right-pr>=156 then
				assert(tx>=pr+4 and tr-tx>=144,"notices cover War controls despite space beside table")
			else
				assert(tb<=exitTop, "notice blocks Step away")
			end
		end
	end
	latest.snapshot={}
	layout(false,false)
	restored(gui.Resources,stocks)
	restored(gui.Queues,badge)
	restored(tray,notices)
	assert(not gui:FindFirstChild("TablePanel") and not call.Visible)
end
sample(320,568,0,36,0,0)
sample(568,320,0,36,0,0)
sample(568,320,20,44,16,20)
sample(520,320,8,36,8,0) -- exactly 144px beside the panel
sample(519,320,8,36,8,0) -- narrower fallback must keep Step away clear
sample(320,568,20,44,16,20)
-- Lune cannot fire these two native signals.
assert(client:find('battleCall:GetPropertyChangedSignal("Visible"):Connect(refreshHudModeVisibility)', 1, true))
assert(client:find('battleCall:GetAttributeChangedSignal("RollOpen"):Connect(applyHudLayout)', 1, true))
print("PASS  watch, gate and field calls leave room for both notices, ledger and table on narrow phones")
