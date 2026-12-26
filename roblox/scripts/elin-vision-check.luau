--!strict
-- Compare real ViewportFrame parts and camera projections. Only event pairs
-- are needed. --replies also accepts the planner test's four practice reports.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local Drill = require("../src/client/DefenseDrill")
local Review = require("../src/client/PracticeReview")
local v, new = r.Vector3.new, r.Instance.new
local args = require("@lune/process").args
local replies = if args[1] == "--replies" then require("@lune/serde").decode("json",require("@lune/stdio").readToEnd()) else nil
local noCamera = false
local file = "roblox/src/client/ElinVision.luau"
local vision = luau.load(fs.readFile(file), { debugName = file, environment = {
	Vector3 = r.Vector3, Color3 = r.Color3, UDim2 = r.UDim2, Enum = r.Enum, CFrame = r.CFrame,
	Instance = { new = function(class)
		if class == "Camera" and noCamera then error("camera unavailable") end
		return new(class)
	end },
} })()
local parent = new("Frame")
local control = new("TextButton")
control.Name, control.Parent = "DefenseChange", parent

-- Both records have the same prefix. The production divergence is chosen
-- by DefenseDrill via PracticeReview, never by the miniature.
local function report(wave, post)
	if replies then return assert(replies[post .. wave]) end
	local events = {}
	local gate = wave == 2
	for i = 1, if gate then 4 else 11 do
		events[i] = { phase = "approach", code = "towerFire", text = "Same step " .. i }
	end
	local guard = post == "guardGate"
	local code = if gate then (if guard then "objectiveHeld" else "objectiveWon")
		else (if guard then "siegeWon" else "siegeLost")
	table.insert(events,{phase = if gate then "wall" else "keep", feature = if gate then "gate" else "keep", code = code, text = code})
	return {mode = "practice", validated = {defensePlan = post}, phaseEvents = events}
end
local function fixture(wave)
	local drill = Drill.new()
	drill.wave = wave
	for _, post in Drill.posts do drill.records[post.id] = report(wave,post.id) end
	drill.post = Drill.posts[1].id
	local change = assert(Drill.difference(drill, Review))
	assert(change.step == (if wave == 1 then 12 else 5))
	return drill, change.step
end

local maxParts = 0
local function check(view, width, side, feature)
	assert(view == parent:FindFirstChild("ElinVision") and control.Parent == parent and #parent:GetChildren() == 2)
	assert(view:IsA("ViewportFrame") and not view.Active and view.Size.X.Scale == 1 and view.Size.X.Offset == 0)
	local height = view.Size.Y.Offset
	assert(height >= 80 and height <= 124)
	local camera = assert(view:FindFirstChildOfClass("Camera"))
	local xml = r.serializeModel({view},true)
	assert(xml:match('<Ref name="CurrentCamera">([^<]+)</Ref>') == xml:match('<Item class="Camera" referent="([^"]+)"'))
	local focal = height / 2 / math.tan(math.rad(camera.FieldOfView/2))
	local function project(point)
		local p = camera.CFrame:PointToObjectSpace(point)
		assert(p.Z < 0)
		return width/2 - focal*p.X/p.Z, height/2 + focal*p.Y/p.Z
	end
	local count, leaves, towers, roofs = 0,0,0,0
	local left, right, top, bottom = math.huge, -math.huge, math.huge, -math.huge
	local hinge, shield, bolt = view.HingePin, view.ShieldFace, view.Drawbar
	assert(hinge.CFrame.X * side > 0 and shield.CFrame.X * side < 0 and bolt.CFrame.X * side < 0)
	assert(view.guardGate.CFrame.X < 0 and view.holdKeep.CFrame.X > 0)
	assert(math.abs(view.HingeLeaf.CFrame.XVector:Dot(view.BentHinge.CFrame.XVector) - math.cos(0.89)) < 0.001)
	for _, p in view:GetDescendants() do
		if p == camera then continue end
		assert(p:IsA("BasePart") and p.Parent == view and p.Anchored and not p.CanTouch and not p.CanQuery and not p.CanCollide)
		count += 1
		local token = p == hinge or p.Name == "BentHinge" or p.Name == "HingeLeaf"
		local low = math.huge
		for _, x in {-1,1} do for _, y in {-1,1} do for _, z in {-1,1} do
			local q = p.CFrame:PointToWorldSpace(p.Size * v(x,y,z) / 2)
			local u,w = project(q)
			assert(u>1 and u<width-1 and w>1 and w<height-1, p.Name .. " clipped at " .. width)
			assert((u-width/2)*math.sign(p.CFrame.X)>2, p.Name .. " crossed into the other report")
			if token then
				left,right,top,bottom = math.min(left,u),math.max(right,u),math.min(top,w),math.max(bottom,w)
				low = math.min(low,q.Y)
			end
			if p.Name == "OakLeaf" then
				if p.CFrame.X*side>0 then
					assert(math.abs(q.X-5.65*side)>1.65 and q.Z < 2.4, "open doors crossed the hinge or entrance")
				else
					assert(q.Z < 1.15, "barred leaf ajar")
				end
			end
		end end end
		if token and p ~= hinge then
			assert(math.abs(low)<0.002,"hinge floating above the shelf")
			local joint = p.CFrame:PointToObjectSpace(hinge.CFrame.Position)
			assert(math.abs(math.abs(joint.X)-p.Size.X/2)<0.002 and math.abs(joint.Y)<0.002 and math.abs(joint.Z)<0.002)
		end
		if p.Name == "OakLeaf" then leaves += 1 end
		if p.Name == "GateTower" then towers += 1 end
		if p.Name == "SlateRoof" then roofs += 1 end
	end
	assert(leaves == 4 and count <= 52)
	assert(if feature == "gate" then towers == 4 and roofs == 0 else roofs == 4 and towers == 0)
	assert(right-left > width*0.16 and bottom-top > height*0.16, "hinge unreadable at phone size")
	maxParts = math.max(maxParts,count)
end

for _, wave in {1,2} do
	local drill, step = fixture(wave)
	local sign = if wave == 1 then -1 else 1
	local feature = if wave == 1 then "keep" else "gate"
	for _, width in {220,252,280,292,328} do
		for _, post in Drill.posts do
			drill.post = post.id
			local previous = parent:FindFirstChild("ElinVision")
			local view = assert(vision.mount(parent,drill,step,step,width))
			if previous then assert(not previous.Parent) end
			check(view,width,sign,feature)
		end
	end
	-- A later victory, even if present, cannot override a gate event.
	-- Supply only the single permitted event and trap any look-ahead.
	local function forbidden() error("read outside the revealed event pair") end
	for _, key in {"guardGate","holdKeep"} do
		local record = drill.records[key]
		local one = setmetatable({[step]=record.phaseEvents[step]},{__index=forbidden})
		drill.records[key] = setmetatable({mode=record.mode,validated=record.validated,phaseEvents=one},{__index=forbidden})
	end
	check(assert(vision.mount(parent,drill,step,step+1,280)),280,sign,feature)
	assert(not vision.mount(parent,drill,step,step-1,280) and #parent:GetChildren()==1)
	-- Swap the actual decisions, leaving the wave and posts alone.
	local a,b = drill.records.guardGate.phaseEvents[step],drill.records.holdKeep.phaseEvents[step]
	drill.records.guardGate.phaseEvents[step],drill.records.holdKeep.phaseEvents[step] = b,a
	check(assert(vision.mount(parent,drill,step,step,280)),280,-sign,feature)
end
print(string.format("PASS  Elin, both first changes, five widths, %d parts maximum, hinged leaves and no later result reads",maxParts))

local function reject(drill,step,width)
	assert(not vision.mount(parent,drill,step,step,width or 280))
	assert(#parent:GetChildren()==1 and control.Parent==parent,"empty row or lost controls")
end
local drill, step = fixture(2)
reject(drill,step,0)
reject(drill,step,0/0)
reject(drill,step+0.1)
reject(drill,0)
reject(drill,33)
reject(Drill.new(),step)
local saved = drill.records.holdKeep
for _, bad in {false, {}, drill.records.guardGate, {mode="battle",validated=saved.validated,phaseEvents=saved.phaseEvents}} do
	drill.records.holdKeep = bad
	reject(drill,step)
end
drill.records.holdKeep = table.clone(saved)
for _, event in {false,{},drill.records.guardGate.phaseEvents[step],{feature="gate",phase="keep",code="objectiveWon"},
	{feature="westTower",phase="wall",code="objectiveWon"},{feature="gate",phase="wall",code="objectiveSkipped"}} do
	drill.records.holdKeep.phaseEvents = {[step]=event}
	reject(drill,step)
end
drill.records.holdKeep = saved
noCamera=true
reject(drill,step)
print("PASS  missing, mismatched and malformed receipts, rewind, camera failure and cleanup")
