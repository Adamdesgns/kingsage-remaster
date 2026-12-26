--!strict
-- Use the real HUD paint path. The Village panel and the on-foot carpenter
-- must not use the capital's wood when we are in a different holding.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local client = fs.readFile("roblox/src/client/init.client.luau")
local function slice(a,b)
	local at = assert(client:find(a,1,true))
	return client:sub(at,assert(client:find(b,at+1,true))-1)
end
local function noop() end
local function chip() return { value={}, rate={}, fill={} } end
local town = {id="town", kingdomId="us", isCapital=true, name="Tor", resources={wood=300}}
local mill = {id="mill", kingdomId="us", name="Mill", resources={wood=4}}
local latest = {status="online",snapshot={
	kingdom={id="us"}, world={name="March",villages={town,mill}},
	villageEconomy={{villageId="town", productionPerHour={wood=12}, storageCapacity=600},
		{villageId="mill",productionPerHour={wood=2},storageCapacity=400}},
}}
local folder, detail = r.Instance.new("Folder"), r.Instance.new("Model")
detail.Parent = folder
for k,v in {VillageId="mill",VisibilityLayer="OwnerDetail",Foreign=false,OwnerUserId=27,
	CenterX=8100,CenterZ=-3600,BoundsHalf=220} do detail:SetAttribute(k,v) end
local root = {Position=r.Vector3.new(8100,3,-3480),IsA=function(_,class) return class=="BasePart" end}
local chips, location = {wood=chip()}, {}
local env: any = {
	latest=latest, localDetails={mill=detail}, settlementsFolder=folder,
	player={UserId=27, Character={FindFirstChild=function() return root end}},
	resourceChips=chips, locationLabel=location, compactAmount=tostring, UDim2=r.UDim2,
	refreshLocationVisibility=noop, refreshBattleCall=noop, applyHudLayout=noop, buildTablePanel=noop,
	TimeUtil={isoToEpoch=noop}, Herald={orders=noop}, herald={update=noop}, nowServerSeconds=noop,
}
local paint, walk, sit = luau.load("local inTableView, tableInfo = false,nil\n"..slice("local function myKingdomId()", "local function villageById(")
	..slice("local function economyForVillage(", "-- countdown ticker")
	.."return refreshHud, refreshWalkingStores, function(id) inTableView, tableInfo = id ~= nil,{villageId=id} end",{environment=env})()
local function expect(amount, rate, name)
	assert(chips.wood.value.Text==amount, "Expected "..name.." wood "..amount..", saw "..tostring(chips.wood.value.Text))
	assert(chips.wood.rate.Text=="+"..rate.."/h" and location.Text:find(name,1,true))
end
paint()
expect("4","2","MILL")
assert(math.abs(chips.wood.fill.Size.X.Scale-.01)<.001)
root.Position += r.Vector3.new(0,0,110)
walk()
expect("300","12","TOR")
root.Position -= r.Vector3.new(0,0,110)
walk()
expect("4","2","MILL")
sit("town")
walk()
expect("300","12","TOR")
sit(nil)
walk()
expect("4","2","MILL")
for key,value in {OwnerUserId=99, Foreign=true, PrivatePlayerGuiSource=true, VisibilityLayer="Shell", VillageId="town"} do
	local old=detail:GetAttribute(key)
	detail:SetAttribute(key,value)
	walk()
	expect("300","12","TOR")
	detail:SetAttribute(key,old)
	walk()
	expect("4","2","MILL")
end
detail.Parent=nil
walk()
expect("300","12","TOR")
detail.Parent=folder
mill.kingdomId="them"
paint()
expect("300","12","TOR")
town.kingdomId="them"
paint()
expect("0","0","No settlement held")
print("PASS  local stores on foot, capital outside, table override, wrong owner, lost detail and conquest")
