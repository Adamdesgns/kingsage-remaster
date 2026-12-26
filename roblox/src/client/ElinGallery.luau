--!strict
-- A Studio-only fitting on the local captain. No extra motion loop.
-- ElinActing still owns the 17 moving slots and all the original poses.
local Gallery = {}
local names = {"Face", "Pauldrons", "ShieldRim", "Sleeve", "Vambrace", "Glove"}
local covered: {[string]: boolean} = {
	Helm=true, Brim=true, Eye=true, Nose=true, Braid=true, ShieldFace=true, ShieldBoss=true,
}

local function destroy(item: any)
	item:Destroy()
end

function Gallery.start(model: Model): any
	if not game:GetService("RunService"):IsStudio() then return nil end
	local art = script.Parent:FindFirstChild("ElinSculpt")
	local tools = script.Parent:FindFirstChild("PaddockGallery")
	local detail, chest = model.Parent, model.PrimaryPart
	if not art or not tools or not detail or not chest or chest.Name ~= "Breastplate" then return nil end
	local prompt = chest:FindFirstChild("TrainDefense")
	if not prompt or not prompt:IsA("ProximityPrompt") then return nil end
	local anchor = chest.CFrame
	local player = game:GetService("Players").LocalPlayer
	local stopped, swapped = false, false
	local session: any = {ready=false}
	local shells: {[string]: MeshPart} = {}
	local pivots: {[string]: CFrame} = {}
	local original: {[string]: BasePart} = {}
	local faded: {[BasePart]: number} = {}
	local editors: {EditableMesh} = {}

	local function current(): boolean
		return not stopped and model.Parent == detail and model:IsDescendantOf(workspace)
			and detail:GetAttribute("OwnerUserId") == player.UserId and not detail:GetAttribute("PrivatePlayerGuiSource")
			and detail:GetAttribute("Foreign") == false and detail:GetAttribute("VisibilityLayer") == "OwnerDetail"
			and model.Name == "CaptainElin" and model.PrimaryPart == chest and chest.Parent == model
			and chest.CFrame == anchor and prompt.Parent == chest and #model:GetChildren() == 26
			and model:GetAttribute("VisualPartCount") == 26 and model:GetAttribute("VisualPartBudget") == 26
	end
	if not current() then return nil end
	for _, name in names do
		local part = model:FindFirstChild(name)
		if not part or not part:IsA("Part") then return nil end
		original[name] = part
	end

	local function restore(part: BasePart)
		if part.Parent == nil then
			if chest.Parent == model and (model.Parent == detail or not model.Parent) then
				part.Parent = model
			else
				part:Destroy()
			end
		end
	end
	local function stop()
		if stopped then return end
		stopped, session.ready, session.pauldrons = true, false, nil
		for _, shell in shells do pcall(destroy, shell) end
		for _, editor in editors do pcall(destroy, editor) end
		if swapped then
			for part, value in faded do
				if part.Parent == model then part.LocalTransparencyModifier = value end
			end
			for _, part in original do pcall(restore, part) end
		end
		table.clear(editors)
		table.clear(shells)
		table.clear(faded)
	end
	session.stop = stop

	-- Called without yielding, on the acting heartbeat after its fresh
	-- ownership, distance and warning checks. Offsets are applied once.
	function session.install(parts: {BasePart}): ({BasePart}?, {CFrame}?)
		if swapped or not session.ready or not current() or #parts ~= 17 then return nil, nil end
		local display: {BasePart} = {}
		local offsets: {CFrame} = {}
		local replaced, hidden = 0, 0
		local seen: {[BasePart]: boolean} = {}
		for i, part in parts do
			if seen[part] or part.Parent ~= model or part == chest or not part:IsA("Part")
				or not part.Anchored or part.CanCollide or part.CanQuery or part.CanTouch then return nil, nil end
			seen[part] = true
			local key = part.Name
			local shell = shells[key]
			display[i] = shell or part
			if shell then
				if part ~= original[key] then return nil, nil end
				offsets[i] = pivots[key]
				shell.CFrame = part.CFrame * pivots[key]
				replaced += 1
			elseif covered[key] then
				faded[part] = part.LocalTransparencyModifier
				hidden += 1
			end
		end
		local shoulder=original.Pauldrons
		if hidden ~= 8 or replaced ~= #names-1 or shoulder.Parent ~= model or not shoulder.Anchored
			or shoulder.CanCollide or shoulder.CanQuery or shoulder.CanTouch then return nil, nil end
		shells.Pauldrons.CFrame = shoulder.CFrame * pivots.Pauldrons
		session.pauldrons = shells.Pauldrons
		swapped = true
		for part in faded do part.LocalTransparencyModifier = 1 end
		for _, name in names do
			original[name].Parent = nil
			shells[name].Parent = model
		end
		return display, offsets
	end

	local function prepare()
		if not current() then return false end
		local sculpt, shape = require(tools).sculpt, require(art).mesh
		if not current() then return false end
		local assets = game:GetService("AssetService")
		local points, triangles = 0, 0
		for _, name in names do
			if not current() then return false end
			local data = shape(name)
			points += #data.vertices
			triangles += #data.faces
			assert(points <= 7168 and triangles <= 14336 and #data.palette <= 32)
			local editor = assert(assets:CreateEditableMesh(), "mesh memory unavailable")
			table.insert(editors,editor)
			local center, size = sculpt(editor,data)
			local shell = assets:CreateMeshPartAsync(Content.fromObject(editor), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			if stopped then pcall(destroy,shell); return false end
			shells[name], pivots[name] = shell, center
			shell.Size, shell.Name = size, name
			shell.Color, shell.Material = Color3.new(1,1,1), Enum.Material.SmoothPlastic
			shell.CanCollide, shell.CanTouch, shell.CanQuery, shell.CastShadow = false, false, false, false
			shell.Anchored, shell.Archivable = true, false
		end
		if not current() then return false end
		session.ready = true
		return true
	end
	task.defer(function()
		local ok, built = pcall(prepare)
		if ok and built then return end
		local failed = not ok and not stopped
		stop()
		if failed then warn("[World] keeping original captain: " .. tostring(built)) end
	end)
	return session
end

return Gallery
