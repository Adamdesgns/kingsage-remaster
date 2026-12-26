--!strict
-- Studio art review of the existing client-only herd. Prepare the ten
-- shapes offstage, then exchange the existing slots without yielding.
-- No asset IDs, uploads, replicated models or independent motion loop.
local Gallery = {}
local run = game:GetService("RunService")
local function noop() end

type Sculpture = {
	vertices: {Vector3}, faces: {{number}}, colors: {number}, palette: {Color3},
}

-- The author works around anatomical pivots. MeshPart uses the bounds
-- centre instead. Subtract it here and return exactly one local offset
-- to the same joint frame that already carries the block representation.
local function sculpt(mesh: EditableMesh, data: Sculpture): (CFrame, Vector3)
	local vertices, palette, faces = data.vertices, data.palette, data.faces
	assert(#vertices >= 3 and #vertices <= 4096 and #palette > 0 and #palette <= 64)
	assert(#faces > 0 and #faces <= 8192 and #faces == #data.colors)
	local lo, hi = vertices[1], vertices[1]
	for i = 1, #vertices do
		local point = vertices[i]
		assert(point.Magnitude < 16)
		lo, hi = lo:Min(point), hi:Max(point)
	end
	local middle, size = (lo + hi)/2, hi - lo
	assert(math.min(size.X, size.Y, size.Z) >= 0.01)
	local points, normals, colors = {}, {}, {}
	for i = 1, #vertices do
		points[i] = mesh:AddVertex(vertices[i] - middle)
		normals[i] = mesh:AddNormal()
	end
	for i = 1, #palette do colors[i] = mesh:AddColor(palette[i], 1) end
	for i = 1, #faces do
		local face = faces[i]
		local a, b, c = face[1], face[2], face[3]
		local color = assert(colors[data.colors[i]])
		assert(#face == 3 and points[a] and points[b] and points[c] and a ~= b and b ~= c and c ~= a)
		local id = mesh:AddTriangle(points[a], points[b], points[c])
		mesh:SetFaceNormals(id, {normals[a], normals[b], normals[c]})
		mesh:SetFaceColors(id, {color, color, color})
	end
	return CFrame.new(middle), size
end

-- Shared local conversion only. No herd, animation or asset lookup.
Gallery.sculpt = sculpt

local function destroy(item: any)
	item:Destroy()
end

-- The owner calls stop before clearing its parts and offsets or replacing
-- its folder. A delayed engine completion retains no rights to a later herd.
function Gallery.start(folder: Folder, parts: {BasePart}, frames: {CFrame}, offsets: {CFrame}): () -> ()
	if not run:IsStudio() then return noop end
	local count = #parts
	if count < 10 or count > 80 or count % 10 ~= 0 then return noop end
	local originals = table.clone(parts)
	local replacements: {MeshPart} = {}
	local centers: {CFrame} = {}
	local editors: {EditableMesh} = {}
	local names: {string} = {}
	local unique: {[string]: boolean} = {}
	for i = 1, 10 do
		local name = originals[i].Name
		if unique[name] then return noop end
		names[i], unique[name] = name, true
	end
	local stopped, swapping = false, false
	local connection: RBXScriptConnection? = nil
	local function stop()
		if stopped then return end
		stopped = true
		if connection then connection:Disconnect(); connection = nil end
		for i, replacement in replacements do
			if parts[i] == replacement then offsets[i] = nil end
			pcall(destroy, replacement)
		end
		-- Live MeshParts share their editable source. Retain it until the
		-- last local instance has gone, including on an interrupted bake.
		for _, editor in editors do pcall(destroy, editor) end
		table.clear(editors)
		table.clear(replacements)
	end
	local function current(): boolean
		if stopped or folder.Parent ~= workspace or folder.Name ~= "PaddockHerd"
			or folder:GetAttribute("VisualPartCount") ~= count or folder:GetAttribute("VisualPartBudget") ~= 80
			or #parts ~= count or #frames ~= count or next(offsets) or #folder:GetChildren() ~= count then return false end
		for i, old in originals do
			if parts[i] ~= old or old.Parent ~= folder or old.Name ~= names[(i-1)%10 + 1]
				or not old:IsA("Part") or not old.Anchored or old.CanCollide or old.CanQuery or old.CanTouch then return false end
		end
		return true
	end
	if not current() then return noop end
	connection = folder.AncestryChanged:Connect(function()
		if folder.Parent ~= workspace then stop() end
	end)

	local function prepare(): boolean
		if not current() then return false end
		local module = script.Parent:FindFirstChild("Courser")
		if not module then return false end
		local courser = require(module)
		local assets = game:GetService("AssetService")
		for i, name in names do
			if not current() then return false end
			local data = courser.mesh(name)
			if stopped then return false end
			local editor = assert(assets:CreateEditableMesh(), "mesh memory unavailable")
			editors[i] = editor
			local center, size = sculpt(editor, data)
			local result = assets:CreateMeshPartAsync(Content.fromObject(editor), {
				CollisionFidelity = Enum.CollisionFidelity.Box,
			})
			-- Never discard an unparented result that arrived after stop.
			if stopped then pcall(destroy, result); return false end
			replacements[i] = result
			result.Size, centers[i] = size, center
		end
		if not current() then return false end
		for i, old in originals do
			local slot = (i-1)%10 + 1
			if i > 10 then replacements[i] = replacements[slot]:Clone() end
			local part = replacements[i]
			part.Name, part.Color, part.Material = old.Name, old.Color, old.Material
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = false
			part.CastShadow = false
			part.CFrame = frames[i] * centers[slot]
		end
		if not current() then return false end
		swapping = true
		for i, old in originals do
			old.Parent = nil
			replacements[i].Parent = folder
			parts[i], offsets[i] = replacements[i], centers[(i-1)%10 + 1]
		end
		swapping = false
		for _, old in originals do pcall(destroy, old) end
		table.clear(originals)
		return true
	end

	task.defer(function()
		local ok, built = pcall(prepare)
		if ok and built then return end
		if swapping and not stopped then
			-- Retire replacements before putting the original blocks back.
			for _, replacement in replacements do replacement.Parent = nil end
			for i, old in originals do
				if parts[i] == replacements[i] then parts[i], offsets[i] = old, nil end
				if not old.Parent then old.Parent = folder end
			end
		end
		local failed = not ok and not stopped
		stop()
		if failed then warn("[World] keeping simple paddock: " .. tostring(built)) end
	end)
	return stop
end

return Gallery
