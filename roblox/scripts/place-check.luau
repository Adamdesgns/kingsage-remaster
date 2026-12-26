--!strict
-- Check what Rojo shipped without running the game. A module name alone
-- cannot tell us which side of the network received it, or if it is current.
local fs = require("@lune/fs")
local args = require("@lune/process").args
local roblox = require("@lune/roblox")
local project, file = args[1], args[2]
assert(project == "default" or project == "demo" or project == "spike", "Expected a project and a built place")
local place = roblox.deserializePlace(fs.readFile(file))
local expected = {}
local count = 0

local function child(parent: any, name: string): any
	local instance = parent:FindFirstChild(name)
	assert(instance, "Missing " .. parent.Name .. "/" .. name)
	return instance
end

local function checkFolder(folder: any, directory: string)
	for _, filename in fs.readDir(directory) do
		local path = directory .. "/" .. filename
		if fs.isDir(path) then
			checkFolder(child(folder, filename), path)
		elseif filename:match("%.luau$") then
			local stem = filename:gsub("%.luau$", "")
			local class = if stem:match("%.client$") then "LocalScript" elseif stem:match("%.server$") then "Script" else "ModuleScript"
			local name = stem:gsub("%.client$", ""):gsub("%.server$", "")
			local scriptObject = if name == "init" then folder else child(folder, name)
			assert(scriptObject.ClassName == class, "Wrong class for " .. path)
			assert(not expected[scriptObject], "Two files share one instance at " .. path)
			expected[scriptObject] = true
			if filename ~= "SecretConfig.luau" then
				local source = fs.readFile(path):gsub("\r\n", "\n")
				assert(scriptObject.Source:gsub("\r\n", "\n") == source, "Stale source for " .. path)
				count += 1
			end
		end
	end
end

-- Validate serialized intent. Actual shadows and draw distance still
-- depend on the device. Neither flag belongs in the gameplay bootstrap.
if project ~= "spike" then
	local light = child(place, "Lighting")
	assert(light.LightingStyle == roblox.Enum.LightingStyle.Realistic, "Missing realistic light style")
	assert(not light.PrioritizeLightingQuality and light.GlobalShadows, "Keep view distance under load")
end

local client = child(child(place, "StarterPlayer"), "StarterPlayerScripts")
local server = child(place, "ServerScriptService")
checkFolder(child(child(place, "ReplicatedStorage"), "WorldShared"), "roblox/src/shared")
if project == "spike" then
	checkFolder(child(client, "SpikeClient"), "roblox/spike/client")
	checkFolder(child(server, "Spike"), "roblox/spike/server")
else
	checkFolder(child(client, "WorldClient"), "roblox/src/client")
	checkFolder(child(server, "WorldServer"), "roblox/src/server")
	if project == "demo" then
		checkFolder(child(client, "WorldDemo"), "roblox/demo")
	end
end
for _, item in place:GetDescendants() do
	if item:IsA("LuaSourceContainer") then
		assert(expected[item], "Unexpected script in " .. project .. " at " .. item:GetFullName())
	end
end
print(string.format("PASS  %s place matches %d sources, script classes and locations", project, count))
