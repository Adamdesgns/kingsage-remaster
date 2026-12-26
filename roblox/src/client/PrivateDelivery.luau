--!strict
-- PlayerGui sources are immutable publications, one per town revision.
-- A ChildAdded event can arrive before the last prompt or building. Keep
-- the public shell until the whole publication can be installed together.
local PrivateDelivery = {}

function PrivateDelivery.new(userId: number, gui: PlayerGui, install: (Model) -> (), revoke: (string) -> ())
	local live: { [string]: Model } = {}
	local newest: { [string]: number } = {}
	local bound: { [Folder]: boolean } = {}

	local function bind(folder: Folder)
		if bound[folder] or folder.Parent ~= gui or folder.Name ~= "SettlementDetailsPrivate" then return end
		bound[folder] = true
		local sources: { [Model]: () -> () } = {}
		local function remove(child: Instance)
			if not child:IsA("Model") then return end
			local stop = sources[child]
			if stop then
				sources[child] = nil
				stop()
			end
		end
		local function observe(child: Instance)
			if not child:IsA("Model") or child.Parent ~= folder or sources[child] then return end
			local source = child :: Model
			local queued = false
			local connections: { RBXScriptConnection } = {}
			local installed: string? = nil
			local function disconnect()
				for _, connection in connections do connection:Disconnect() end
				table.clear(connections)
			end
			local function stop()
				disconnect()
				local id = installed
				if id and live[id] == source then
					live[id] = nil
					revoke(id)
				end
			end
			sources[source] = stop
			local function tryInstall()
				queued = false
				if sources[source] ~= stop or source.Parent ~= folder or folder.Parent ~= gui then return end
				local id = source:GetAttribute("VillageId")
				local revision = source:GetAttribute("Publication")
				local expected = source:GetAttribute("PublishedDescendants")
				if type(id) ~= "string" or id == "" or source.Name ~= "SettlementDetail_" .. id
					or source:GetAttribute("OwnerUserId") ~= userId or source:GetAttribute("Foreign") ~= false
					or source:GetAttribute("VisibilityLayer") ~= "OwnerDetail"
					or source:GetAttribute("PrivatePlayerGuiSource") ~= true
					or type(revision) ~= "number" or type(expected) ~= "number" or expected < 1 then return end
				if revision <= (newest[id] or 0) then disconnect() return end
				if #source:GetDescendants() ~= expected then return end
				disconnect()
				install(source)
				installed = id
				live[id], newest[id] = source, revision
			end
			-- Batch a burst of many hundreds of children into one size check.
			local function queue()
				if queued or installed or sources[source] ~= stop then return end
				queued = true
				task.defer(tryInstall)
			end
			table.insert(connections, source.DescendantAdded:Connect(queue))
			table.insert(connections, source.AttributeChanged:Connect(queue))
			table.insert(connections, source:GetPropertyChangedSignal("Name"):Connect(queue))
			queue()
		end
		local add = folder.ChildAdded:Connect(observe)
		local gone = folder.ChildRemoved:Connect(remove)
		local changed: RBXScriptConnection
		changed = folder.AncestryChanged:Connect(function()
			if folder.Parent == gui then return end
			add:Disconnect()
			gone:Disconnect()
			changed:Disconnect()
			bound[folder] = nil
			for source in sources do remove(source) end
		end)
		for _, child in folder:GetChildren() do observe(child) end
	end
	return bind
end
return PrivateDelivery
