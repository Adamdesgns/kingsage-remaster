--!strict
-- Use real Roblox GUI properties and datatypes. Lune has no input service,
-- so only Activated is supplied by a stand-in. This is not a device render.
local fs, luau, r = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
return function(name)
	local handlers, proxies, originals = {}, {}, {}
	local function instance(kind)
		local item = r.Instance.new(kind)
		local node = setmetatable({}, {
			__index = function(_, key)
				if key == "Activated" then
					assert(kind == "TextButton" and not handlers[item])
					return { Connect = function(_, callback) handlers[item] = callback end }
				end
				local value = item[key]
				return proxies[value] or value
			end,
			__newindex = function(_, key, value) item[key] = originals[value] or value end,
		})
		proxies[item], originals[node] = node, item
		return node
	end
	local map = luau.load(fs.readFile("roblox/src/client/" .. name .. ".luau"), { environment = {
		Instance = { new = instance }, Vector2 = r.Vector2, UDim = r.UDim, UDim2 = r.UDim2,
		Color3 = r.Color3, ColorSequence = r.ColorSequence, Enum = r.Enum,
	} })()
	return map, handlers
end
