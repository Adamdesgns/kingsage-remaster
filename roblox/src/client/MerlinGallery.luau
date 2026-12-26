--!strict
-- Local Studio costume for the already validated street actor. Preparing
-- the art has no access to the live character. MerlinActing installs it
-- once, on its own heartbeat, after checking proximity and ownership.
local Gallery = {}
local portraits: {[Model]: any} = {}
local names = {"Face", "Coat", "StaffSleeve", "BookSleeve", "Forearm", "Grip", "BookHand"}
local covered: {[string]: boolean} = {
	Sleeve=true, Forearm=true, Grip=true, BookHand=true,
	Boot=true, Robe=true, Hem=true, Coat=true, Belt=true, Cloak=true, SunPin=true,
	Hood=true, Face=true, HoodFold=true, Eye=true, Brow=true, BeardLock=true, Nose=true, Whiskers=true,
}

local function asset(part: BasePart, staffSleeve: BasePart): string
	if part.Name ~= "Sleeve" then return part.Name end
	return if part == staffSleeve then "StaffSleeve" else "BookSleeve"
end

function Gallery.originals(source: Model): any
	return portraits[source]
end

local function destroy(item: any)
	item:Destroy()
end

function Gallery.start(rig: any): any
	if not game:GetService("RunService"):IsStudio() then return nil end
	local tools = script.Parent:FindFirstChild("PaddockGallery")
	local art = script.Parent:FindFirstChild("WayfarerSculpt")
	if not tools or not art then return nil end
	local model: Model = rig.model
	local mantle: BasePart = model.PrimaryPart :: BasePart
	if not mantle or mantle.Name ~= "Mantle" or #rig.whole ~= 32 or portraits[model] then return nil end
	local session: any = {ready=false}
	local hidden: {BasePart} = {}
	local shells: {[string]: MeshPart} = {}
	local centers: {[string]: CFrame} = {}
	local editors: {EditableMesh} = {}
	local stopped, swapping = false, false
	local record: any = {whole=rig.whole, rest={}, fade=mantle.LocalTransparencyModifier}
	for _, part in rig.whole do record.rest[part] = part.CFrame end

	local function restore()
		-- A destroyed publication cannot take back its detached pieces.
		if model.Parent and model.Parent ~= rig.detail then return end
		if not model.Parent and mantle.Parent ~= model then return end
		-- A missing prompt anchor or one damaged original cannot prevent
		-- the remaining costume being restored to the same publication.
		pcall(function()
			if mantle.Parent == model then mantle.LocalTransparencyModifier = record.fade end
		end)
		for _, part in hidden do
			pcall(function()
				if part.Parent == nil then
					part.CFrame = record.rest[part]
					part.Parent = model
				end
			end)
		end
	end
	local function stop()
		if stopped then return end
		stopped, session.ready = true, false
		if portraits[model] == record then portraits[model] = nil end
		for _, part in shells do pcall(destroy, part) end
		for _, editor in editors do pcall(destroy, editor) end
		if swapping then
			pcall(restore)
			for _, part in hidden do
				pcall(function()
					if part.Parent == nil then part:Destroy() end
				end)
			end
		end
		table.clear(editors)
		table.clear(shells)
		table.clear(hidden)
	end
	session.stop = stop

	-- No yields here. The same neck and clock drive one head instead of
	-- eleven pieces. Keep the prop attachments and real mantle in place.
	function session.install(): any
		if stopped or swapping or not session.ready or portraits[model]
			or model.Parent ~= rig.detail or model.PrimaryPart ~= mantle or rig.prompt.Parent ~= mantle
			or mantle.CFrame ~= rig.anchor or mantle.LocalTransparencyModifier ~= record.fade
			or #model:GetChildren() ~= 32 then return nil end
		local display: any = {whole={}, parts={}, localPose={}, frames={}, originals={}, offsets={}}
		for _, part in rig.whole do
			if part.Parent ~= model or not part.Anchored or part.CanQuery or part.CanTouch or part.CanCollide
				or not part:IsA("Part") then return nil end
			if covered[part.Name] then
				table.insert(hidden, part)
				local key = asset(part, rig.sleeve)
				local shell = shells[key]
				if shell then
					shell.CFrame = part.CFrame * centers[key]
					table.insert(display.whole, shell)
				end
			else
				table.insert(display.whole, part)
			end
		end
		for i, part in rig.parts do
			local key = asset(part, rig.sleeve)
			local shell = shells[key]
			if covered[part.Name] and not shell then continue end
			table.insert(display.parts, shell or part)
			table.insert(display.originals, part)
			table.insert(display.localPose, rig.localPose[i])
			if shell then display.offsets[#display.parts] = centers[key] end
		end
		if #hidden ~= 24 or #display.whole ~= 15 or #display.parts ~= 13 then return nil end
		swapping = true
		for _, part in hidden do part.Parent = nil end
		mantle.LocalTransparencyModifier = 1
		for _, name in names do shells[name].Parent = model end
		portraits[model] = record
		return display
	end

	local function prepare()
		local sculpt = require(tools).sculpt
		local shape = require(art).mesh
		if stopped then return end
		local assets = game:GetService("AssetService")
		for _, name in names do
			local data = shape(name)
			if stopped then return end
			local editor = assert(assets:CreateEditableMesh(), "mesh memory unavailable")
			table.insert(editors, editor)
			local center, size = sculpt(editor, data)
			local part = assets:CreateMeshPartAsync(Content.fromObject(editor), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			if stopped then pcall(destroy, part); return end
			shells[name], centers[name] = part, center
			part.Size, part.Name = size, name
			part.Color, part.Material = Color3.new(1,1,1), Enum.Material.SmoothPlastic
			part.Anchored, part.Archivable = true, false
			part.CanCollide, part.CanTouch, part.CanQuery, part.CastShadow = false, false, false, false
		end
		session.ready = true
	end
	task.defer(function()
		local ok, reason = pcall(prepare)
		if not ok and not stopped then
			stop()
			warn("[World] keeping original Merlin: " .. tostring(reason))
		end
	end)
	return session
end

return Gallery
