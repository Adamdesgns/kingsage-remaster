--!strict
-- Simulate native mesh IDs, memory limits, delayed completions and changes
-- of herd. No Studio APIs, upload, network, accounts or performance claims.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local spec = require("../src/shared/PaddockSpec")
local v, cf = r.Vector3.new, r.CFrame.new
local source = fs.readFile("roblox/src/client/PaddockGallery.luau")
local courser = luau.load(fs.readFile("roblox/src/client/Courser.luau"), {
	environment={Vector3=r.Vector3, Color3=r.Color3},
})()
local function fixture(mode)
	local scene, service, module = {}, {}, {}
	local live, cooked, edits, jobs = 0, 0, 0, 0
	local called, warnings, released, errors = 0, 0, 0, 0
	local folder: any = {Name="PaddockHerd", Parent=scene, visible=0}
	local ancestry
	folder.AncestryChanged = {Connect=function(_, callback)
		assert(not ancestry)
		ancestry = callback
		return {Disconnect=function() ancestry=nil end}
	end}
	function folder:GetChildren() return table.create(self.visible, true) end
	function folder:GetAttribute(key) return if key == "VisualPartCount" or key == "VisualPartBudget" then 80 else nil end
	local sourceParts, parts, frames, offsets = {}, {}, {}, {}
	local function instance(editor)
		local part = {editor=editor, dead=false, isMesh=editor ~= nil}
		if editor then
			live += 1
			editor.users += 1
		end
		function part:IsA(kind) return kind == (if self.isMesh then "MeshPart" else "Part") end
		function part:Clone()
			if mode == "clone" then error("cannot clone") end
			local copy = instance(editor)
			copy.Size = self.Size
			return copy
		end
		function part:Destroy()
			if self.dead then errors += 1; return end
			self.dead, self.Parent = true, nil
			if editor then
				live -= 1
				editor.users -= 1
			end
		end
		return setmetatable(part, {
			__index = function(t,key) if key == "Parent" then return rawget(t,"host") end end,
			__newindex = function(t,key,value)
				if key ~= "Parent" then rawset(t,key,value); return end
				if value and t.isMesh then
					called += 1
					if mode == "parent" and called == 49 then error("refused") end
				end
				local prior = rawget(t,"host")
				if prior then prior.visible -= 1 end
				if value then value.visible += 1; assert(value.visible <= 80) end
				rawset(t,"host",value)
			end,
		})
	end
	for n=1,8 do
		for _, data in spec.horseSpecs(n) do
			local part = instance(nil)
			part.Name, part.Color, part.Material = data.name, r.Color3.fromRGB(data.r,data.g,data.b), r.Enum.Material.Fabric
			part.Anchored, part.CanTouch, part.CanQuery, part.CanCollide = true, false, false, false
			part.CFrame = cf(n, data.oy, data.oz)
			part.Parent = folder
			table.insert(sourceParts,part)
			table.insert(parts,part)
			table.insert(frames,part.CFrame)
		end
	end
	local palette = {r.Color3.new(1,1,1),r.Color3.new(0.62,0.7,0.8)}
	local expected, midpoint
	local totalPoints, totalFaces = 0, 0
	local function shape(name)
		local data = if mode == "sculpt" or mode == "integrated" then courser.mesh(name) else {vertices={v(-0.5,0,0),v(2,0,0),v(0,1,0),v(0,0,1)},
			faces={{1,2,3},{2,4,3},{4,1,3},{4,2,1}},colors={1,2,1,2},palette=palette}
		local lo, hi = data.vertices[1], data.vertices[1]
		for _, point in data.vertices do
			lo, hi = lo:Min(point), hi:Max(point)
		end
		midpoint, expected = (lo + hi)/2, data
		totalPoints += #data.vertices
		totalFaces += #data.faces
		if mode == "vertex" then data.vertices[1]=v(0/0,0,0) end
		if mode == "face" then data.faces[1][3]=10 end
		if mode == "color" then data.colors[3]=3 end
		if mode == "large" then data.vertices=table.create(4097,v(0,0,0)) end
		return data
	end
	function service:CreateEditableMesh()
		if mode == "memory" and edits == 3 then return nil end
		edits += 1
		local edit = {data=expected, midpoint=midpoint, localPoints={}, vertices=0, normals=0, colors=0, triangles=0, painted=0, smoothed=0, users=0}
		function edit:AddVertex(point)
			self.vertices += 1
			assert((point + midpoint - expected.vertices[self.vertices]).Magnitude < 0.00001)
			self.localPoints[self.vertices] = point
			return 500 + 3*self.vertices
		end
		function edit:AddNormal(n)
			assert(n == nil)
			self.normals += 1
			return 70 + 9*self.normals
		end
		function edit:AddColor(color,alpha)
			self.colors += 1
			assert(color == expected.palette[self.colors] and alpha == 1)
			return 800 + self.colors
		end
		function edit:AddTriangle(a,b,c)
			self.triangles += 1
			local sourceFace = expected.faces[self.triangles]
			for i,k in {a,b,c} do assert(k == 500 + 3*sourceFace[i]) end
			return 1700 + self.triangles
		end
		function edit:SetFaceColors(id,colors)
			for _, color in colors do assert(color==800+expected.colors[id-1700]) end
			self.painted += 1
		end
		function edit:SetFaceNormals(id,normals)
			for i,n in normals do assert(n==70+9*expected.faces[id-1700][i]) end
			self.smoothed += 1
		end
		function edit:Destroy()
			if self.dead or self.users ~= 0 then errors += 1 end
			self.dead = true
			released += 1
		end
		return edit
	end
	function service:CreateMeshPartAsync(editor,options)
		assert(options.CollisionFidelity == r.Enum.CollisionFidelity.Box)
		assert(editor.vertices == #expected.vertices and editor.normals == #expected.vertices and editor.colors == #expected.palette)
		assert(editor.painted == #expected.faces and editor.smoothed == #expected.faces)
		cooked += 1
		coroutine.yield("engine")
		if mode == "denied" and cooked == 4 then error("permission") end
		return instance(editor)
	end
	local worker, engineCalls = nil, 0
	local env: any = {
		workspace=scene, CFrame=r.CFrame, Vector3=r.Vector3, Enum=r.Enum,
		script={Parent={FindFirstChild=function(_,key)
			assert(key == "Courser")
			return if mode ~= "missing" then module else nil
		end}},
		require=function(item) assert(item==module); return {mesh=shape} end,
		game={GetService=function(_,key)
			if key == "RunService" then return {IsStudio=function() return mode~="live" end} end
			assert(key == "AssetService")
			engineCalls += 1
			return service
		end},
		task={defer=function(fn) jobs += 1; worker = coroutine.create(fn) end},
		warn=function() warnings += 1 end,
		Content={fromObject=function(editor) return editor end},
	}
	local gallery = luau.load(source,{environment=env})()
	local function advance()
		local ok, result = coroutine.resume(worker)
		assert(ok,tostring(result))
	end
	if mode == "integrated" then
		-- Run the real Paddock and SoldierBuild against the actual gallery.
		-- The first bake returns after a replacement using the same arrays.
		local tick, town, displayed, poses
		local busy = table.clone(env)
		local run = { IsStudio=function() return true end, Heartbeat={Connect=function(_,f)
			assert(not tick)
			tick = f
			return {Disconnect=function() tick=nil end}
		end}}
		local container = {WaitForChild=function(self,k) return if k=="WorldShared" then self else k end,
			FindFirstChild=function(_,k) return k end}
		busy.game = {GetService=function(_,k) return if k=="RunService" then run else container end}
		busy.Color3 = r.Color3
		busy.task = {defer=function(f) f() end}
		busy.script = {Parent=container}
		busy.Instance = {new=function(kind)
			if kind=="Part" then return instance(nil) end
			assert(kind=="Folder")
			local model = {visible=0, GetChildren=folder.GetChildren, AncestryChanged=folder.AncestryChanged}
			function model:GetAttribute(k) return self[k] end
			function model:SetAttribute(k,value) self[k]=value end
			function model:Destroy() self.Parent=nil end
			town = model
			return model
		end}
		local modules = {PaddockGallery=gallery, PaddockSpec=spec, Config={TILE_STUDS=220}}
		busy.require = function(name) return assert(modules[name]) end
		local function load(key)
			return luau.load(fs.readFile("roblox/src/"..key..".luau"), {environment=busy})()
		end
		modules.SoldierBuild = load("shared/SoldierBuild")
		function scene:BulkMoveTo(list, targets)
			assert(#targets==80 and #list==80)
			for i, p in list do
				assert(not p.dead and p.Parent==town)
				p.CFrame = targets[i]
			end
			displayed, poses = list, targets
		end
		local paddock = load("client/Paddock")
		local home = {id="home",x=19,y=33,horses=96,kingdomId="ours",isCapital=true}
		local state = {world={id="valley",villages={home}},kingdom={id="ours"}}
		paddock.update(state)
		tick(0.15)
		for _=1,3 do advance() end
		local stale = worker
		assert(cooked==3 and not displayed[1].isMesh)
		home.kingdomId = "other"
		paddock.update(state)
		assert(not tick and not ancestry and live==0)
		home.kingdomId = "ours"
		paddock.update(state)
		assert(worker ~= stale and tick)
		tick(0.25)
		local raw = table.clone(poses)
		while coroutine.status(worker)~="dead" do
			tick(0.1)
			raw = table.clone(poses)
			advance()
		end
		assert(displayed[1].isMesh and town.visible == 80 and live == 80)
		worker = stale
		advance()
		for _=1,3 do
			tick(0)
			for i, part in displayed do
				assert(part.CFrame == raw[i] * cf(part.editor.midpoint), "late cleanup or doubled offset")
			end
		end
		assert(warnings == 0 and live==80 and cooked==13)
		town.Parent = nil
		ancestry()
		tick(0.1)
		assert(not tick and live==0 and not ancestry)
		paddock.update(state)
		assert(tick)
		paddock.update(nil)
		advance()
		assert(not tick and live==0 and edits==released and errors==0 and not ancestry)
		print("PASS  real Paddock and Courser, newer login wins a late bake, no double transform, folder loss, early stop")
		return
	end
	local stop = gallery.start(folder,parts,frames,offsets)
	local function unchanged()
		assert(folder.visible == 80 and next(offsets)==nil)
		for i, part in parts do assert(part == sourceParts[i] and part.Parent == folder and not part.dead) end
	end
	if mode == "live" then
		assert(not worker and jobs==0 and engineCalls==0)
	elseif mode == "cancel" then
		stop()
		advance()
		assert(engineCalls == 0 and cooked == 0)
	else
		assert(jobs==1 and engineCalls==0)
		advance()
		while coroutine.status(worker) ~= "dead" do
			unchanged()
			assert(cooked <= 10)
			if cooked == 5 then
				if mode == "stop" then stop()
				elseif mode == "detach" then folder.Parent=nil; ancestry()
				elseif mode == "reuse" then
					-- Same table reused under a new snapshot while the
					-- original completion remains suspended in the engine.
					local old = parts[15]
					local fresh = instance(nil)
					fresh.Name, fresh.Anchored = old.Name,true
					old.Parent = nil
					fresh.Parent = folder
					parts[15], sourceParts[15] = fresh, fresh
				end
			end
			for i, part in parts do
				frames[i] = cf(i, cooked, -i) * r.CFrame.Angles(-0.3,0.63,0.2)
				part.CFrame = frames[i]
			end
			advance()
		end
	end
	if mode == "success" or mode == "sculpt" then
		assert(live==80 and edits==10 and cooked==10 and released==0 and called==80 and warnings==0)
		assert(folder.visible == 80)
		for i, part in parts do
			local old = sourceParts[i]
			assert(old.dead and part.Parent==folder and part.Name==old.Name and part.Color==old.Color)
			assert(part.Anchored and not part.CanTouch and not part.CanQuery and not part.CanCollide and not part.CastShadow)
			local edit = part.editor
			assert(offsets[i] == cf(edit.midpoint))
			if i <= 10 then
				local lo, hi = edit.localPoints[1], edit.localPoints[1]
				for k, vertex in edit.localPoints do
					lo, hi = lo:Min(vertex), hi:Max(vertex)
					local at = part.CFrame:PointToWorldSpace(vertex)
					assert((at - frames[i]:PointToWorldSpace(edit.data.vertices[k])).Magnitude < 0.0001)
				end
				assert((hi - lo - part.Size).Magnitude < 0.0001, "template scaled")
			end
			assert(part.CFrame == frames[i]*offsets[i] and frames[i].Y == 10, "stale or double offset")
			assert(part.editor==parts[(i-1)%10+1].editor)
		end
		if mode == "sculpt" then
			assert(totalPoints > 1000 and totalPoints < 4096 and totalFaces > 2000 and totalFaces < 8192)
			print(string.format("PASS  actual Courser, %d vertices and %d triangles per horse, color IDs and every pivot", totalPoints,totalFaces))
			folder.Parent = nil
			ancestry()
			assert(not next(offsets) and live == 0 and not ancestry)
		end
	else
		unchanged()
		assert(live==0)
		if mode=="stop" or mode=="detach" or mode=="reuse" then assert(cooked==5 and warnings==0) end
	end
	stop()
	stop()
	assert(live==0 and edits==released and errors==0 and ancestry==nil and not next(offsets), "leak in "..mode)
end
for _, mode in {"live","cancel","success","sculpt","integrated","stop","detach","reuse","missing","memory","denied","clone","parent","vertex","face","color","large"} do
	fixture(mode)
end
print("PASS  Studio guard, 10 shared shapes for 80 moving slots, shared normals, palette, pivot offsets and current poses")
print("PASS  delayed stop, detach, reused arrays, bad geometry, partial allocation, engine failure, rollback and teardown")
