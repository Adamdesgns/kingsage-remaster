--!strict
-- Exercise the Studio server evidence checks with Lune instances and
-- deliberately broken publications. This cannot establish client replication.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local spec = require("../src/shared/MarketRowSpec")
local scriptText = fs.readFile("roblox/scripts/evidence-run.luau")
local first = assert(scriptText:find("local function checkBuildingBudget", 1, true))
local last = assert(scriptText:find("local sharedFolder", first, true))
local failures = {}
local budget, publications = luau.load(scriptText:sub(first, last - 1) ..
	"\nreturn checkBuildingBudget, checkPrivateFolders", {
	environment = { check = function(name, ok) if not ok then table.insert(failures, name) end end },
})()
local function expect(valid: boolean, scenario: string)
	assert(valid == (#failures == 0), scenario .. " " .. table.concat(failures, ", "))
	table.clear(failures)
end
local function create(kind, name, parent)
	local item = r.Instance.new(kind)
	item.Name, item.Parent = name, parent
	return item
end

-- The observed level-14 case has 134 architecture parts plus 37 stalls
-- and goods. Each stays under its own cap even though 171 exceeds 170.
local market = create("Model", "B_market", nil)
market:SetAttribute("Level", 14)
market:SetAttribute("ArchitecturePartBudget", 170)
market:SetAttribute("ArchitecturePartCount", 134)
for _ = 1, 134 do create("Part", "Wall", market) end
local row = spec.parts()
market:SetAttribute("MarketRowPartBudget", spec.BUDGET)
market:SetAttribute("MarketRowPartCount", #row)
for _, prop in row do create("Part", prop.name, market):SetAttribute("MarketRow", true) end
local function building(valid, scenario)
	budget(market, #row, spec.BUDGET)
	expect(valid, scenario)
end
building(true, "valid split counts")
market.Name = "B_hq"
building(false, "non-market claiming stall allowance")
market.Name = "B_market"
market:SetAttribute("Level", 0)
building(false, "vacant market with stalls")
market:SetAttribute("Level", 14)
local extra = create("Part", "Extra", market)
building(false, "unrecorded architecture")
extra:SetAttribute("MarketRow", true)
market:SetAttribute("MarketRowPartCount", #row + 1)
building(false, "extra stall with forged count")
print("PASS  separate architecture and market budgets, tag misuse and count drift")

local function recipient(id)
	local player = create("Player", "Player" .. id, nil)
	player.UserId = id
	local folder = create("Folder", "SettlementDetailsPrivate", create("PlayerGui", "PlayerGui", player))
	folder:SetAttribute("OwnerUserId", id)
	return player, folder
end
local owner, home = recipient(41)
local visitor, away = recipient(42)
local detail = create("Model", "SettlementDetail_keep", nil)
detail:SetAttribute("OwnerUserId", owner.UserId)
detail:SetAttribute("VillageId", "keep")
detail:SetAttribute("Foreign", false)
detail:SetAttribute("VisibilityLayer", "OwnerDetail")
local copy = detail:Clone()
copy:SetAttribute("PrivatePlayerGuiSource", true)
copy.Parent = home
local function published(valid, scenario)
	publications({ owner, visitor }, { keep = detail })
	expect(valid, scenario)
end
published(true, "one copy")
local stray = copy:Clone()
stray.Parent = away
published(false, "visitor received a second copy")
stray.Parent = home
published(false, "two copies for one holding")
stray.Name = "SettlementDetail_old"
stray:SetAttribute("VillageId", "old")
published(false, "revoked holding")
stray:Destroy()
home:SetAttribute("OwnerUserId", 42)
published(false, "wrong private folder owner")
home:SetAttribute("OwnerUserId", 41)
copy:Destroy()
published(false, "missing private source")
print("PASS  private recipients, duplicates, revoked holdings, folder owner and missing sources")
