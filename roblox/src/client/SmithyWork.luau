--!strict
-- Follow one accepted research job on the local owner's existing props.
-- The world holds the clock and all orders. No new parts, lights or remotes.
local RunService = game:GetService("RunService")
local shared = game:GetService("ReplicatedStorage"):WaitForChild("WorldShared")
local TimeUtil = require(shared:WaitForChild("TimeUtil"))

local SmithyWork = {}
type Work = {
	detail: Model, bellows: BasePart, hearth: BasePart,
	rest: CFrame, cold: Color3, started: number, finish: number,
	now: () -> number, connection: RBXScriptConnection?,
}
local active: Work? = nil
local ember = Color3.fromRGB(231, 105, 40)

local function clear()
	local work = active
	if not work then return end
	active = nil
	if work.connection then work.connection:Disconnect() end
	if work.bellows.Parent then work.bellows.CFrame = work.rest end
	if work.hearth.Parent then work.hearth.Color = work.cold end
end

local function pose(work: Work)
	local now = work.now()
	if not work.detail.Parent or not work.bellows.Parent or not work.hearth.Parent
		or now < work.started or now >= work.finish then
		clear()
		return
	end
	-- The stroke is sampled from server time. Pausing or receiving another
	-- snapshot cannot accumulate a positional offset or extend the job.
	local stroke = 0.5 - 0.5 * math.cos((now - work.started) * math.pi)
	work.bellows.CFrame = work.rest * CFrame.new(0, -0.55 * stroke, 0) * CFrame.Angles(-0.12 * stroke, 0, 0)
	work.hearth.Color = work.cold:Lerp(ember, 0.26 + 0.38 * stroke)
end

function SmithyWork.update(snapshot: any, details: { [string]: Model }, userId: number, now: () -> number)
	local kingdom = snapshot and snapshot.kingdom
	local job = kingdom and snapshot.researchJobs and snapshot.researchJobs[1]
	if not job or job.kingdomId ~= kingdom.id or not snapshot.world then clear(); return end
	local started = TimeUtil.isoToEpoch(job.startedAt)
	local finish = TimeUtil.isoToEpoch(job.completesAt)
	local detail = details[job.villageId]
	if not started or not finish or finish <= started or not detail or not detail.Parent
		or detail:GetAttribute("VisibilityLayer") ~= "OwnerDetail"
		or detail:GetAttribute("OwnerUserId") ~= userId or detail:GetAttribute("VillageId") ~= job.villageId then
		clear()
		return
	end
	local owned = false
	for _, village in snapshot.world.villages or {} do
		if village.id == job.villageId and village.kingdomId == kingdom.id and village.buildings and village.buildings.smithy > 0 then
			owned = true
			break
		end
	end
	local model = owned and detail:FindFirstChild("B_smithy")
	local bellows = model and model:FindFirstChild("Bellows")
	local hearth = model and model:FindFirstChild("ForgeHearth")
	if not model or model:GetAttribute("VillageId") ~= job.villageId
		or not bellows or not bellows:IsA("BasePart") or not hearth or not hearth:IsA("BasePart") then
		clear()
		return
	end
	local old = active
	if old and old.bellows == bellows and old.hearth == hearth then
		old.now, old.started, old.finish = now, started, finish
		pose(old)
		return
	end
	clear()
	local work: Work = {
		detail = detail, bellows = bellows, hearth = hearth, rest = bellows.CFrame, cold = hearth.Color,
		started = started, finish = finish, now = now, connection = nil,
	}
	active = work
	pose(work)
	if active ~= work then return end
	local elapsed = 0
	work.connection = RunService.Heartbeat:Connect(function(dt)
		if active ~= work then return end
		elapsed += dt
		if elapsed < 1 / 12 then return end
		elapsed %= 1 / 12
		pose(work)
	end)
end

return SmithyWork
