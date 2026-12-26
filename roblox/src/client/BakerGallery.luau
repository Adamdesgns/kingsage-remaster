--!strict
-- Optional Studio art for the single local baker. Keep the same actor,
-- pivots and one town-wide batch, even while the seven pieces are loading.
local Gallery = {}
local detail: {[string]: boolean} = {
	Apron=true, Headwear=true, LeftSleeve=true, RightSleeve=true,
	BreadBoard=true, LoafOne=true, LoafTwo=true,
}
type Actor = {archetype: string, parts: {BasePart}, offsets: {CFrame}}
type Slot = {index: number, batch: number, name: string, old: BasePart, rest: CFrame}

local function destroy(item: any)
	item:Destroy()
end

function Gallery.start(folder: Folder, parts: {BasePart}, actor: Actor): (() -> ())?
	if not game:GetService("RunService"):IsStudio() or actor.archetype ~= "baker" then return nil end
	local tools = script.Parent:FindFirstChild("PaddockGallery")
	local art = script.Parent:FindFirstChild("BakerSculpt")
	if not tools or not art then return nil end
	local count = #parts
	local slots: {Slot} = {}
	local seen: {[string]: boolean} = {}
	for i, part in actor.parts do
		local name = part.Name
		if not detail[name] then continue end
		local batch = table.find(parts, part)
		if not batch or seen[name] or not actor.offsets[i] then return nil end
		seen[name] = true
		table.insert(slots, {index=i, batch=batch, name=name, old=part, rest=actor.offsets[i]})
	end
	if #slots ~= 7 then return nil end

	local stopped, swapping = false, false
	local shells: {MeshPart} = {}
	local centers: {CFrame} = {}
	local editors: {EditableMesh} = {}
	local function current(): boolean
		if stopped or folder.Parent ~= workspace or folder.Name ~= "VillageFolk"
			or #parts ~= count or folder:GetAttribute("VisualPartCount") ~= count
			or count > folder:GetAttribute("VisualPartBudget") or #folder:GetChildren() ~= count then return false end
		for _, s in slots do
			local old = s.old
			if old.Parent ~= folder or old.Name ~= s.name or not old:IsA("Part") or not old.Anchored
				or old.CanCollide or old.CanQuery or old.CanTouch or parts[s.batch] ~= old
				or actor.parts[s.index] ~= old or actor.offsets[s.index] ~= s.rest then return false end
		end
		return true
	end
	local function stop()
		if stopped then return end
		stopped = true
		for _, shell in shells do pcall(destroy, shell) end
		for _, editor in editors do pcall(destroy, editor) end
		table.clear(shells)
		table.clear(editors)
	end
	local function prepare(): boolean
		if not current() then return false end
		local sculpt = require(tools).sculpt
		local shape = require(art).mesh
		if not current() then return false end
		local assets = game:GetService("AssetService")
		local vertices, faces = 0, 0
		for i, s in slots do
			local data = shape(s.name)
			if not current() then return false end
			vertices += #data.vertices
			faces += #data.faces
			assert(#data.vertices <= 1024 and #data.faces <= 2048 and #data.palette <= 32)
			assert(vertices <= 4096 and faces <= 8192)
			local editor = assert(assets:CreateEditableMesh(), "mesh memory unavailable")
			editors[i] = editor
			local center, size = sculpt(editor, data)
			local shell = assets:CreateMeshPartAsync(Content.fromObject(editor), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			if stopped then pcall(destroy, shell); return false end
			shells[i], centers[i] = shell, center
			shell.Name, shell.Size = s.name, size
			shell.Color, shell.Material = Color3.new(1,1,1), Enum.Material.SmoothPlastic
			shell.Anchored, shell.Archivable = true, false
			shell.CanCollide, shell.CanTouch, shell.CanQuery, shell.CastShadow = false, false, false, false
		end
		if not current() then return false end
		-- The actor may already have walked, turned or taken shelter. Use
		-- the latest frames now and bake each centre into its own pivot once.
		swapping = true
		for i, s in slots do
			local shell = shells[i]
			shell.CFrame = s.old.CFrame * centers[i]
			s.old.Parent = nil
			shell.Parent = folder
		end
		for i, s in slots do
			parts[s.batch], actor.parts[s.index] = shells[i], shells[i]
			actor.offsets[s.index] = s.rest * centers[i]
		end
		swapping = false
		for _, s in slots do pcall(destroy, s.old) end
		return true
	end

	task.defer(function()
		local ok, built = pcall(prepare)
		if ok and built then return end
		local failed = not ok and not stopped
		stop()
		-- On a parenting failure the batch still points at the originals.
		if swapping and folder.Parent == workspace then
			for _, s in slots do
				if s.old.Parent == nil and parts[s.batch] == s.old then s.old.Parent = folder end
			end
		end
		if failed then warn("[World] keeping original baker: " .. tostring(built)) end
	end)
	return stop
end

return Gallery
