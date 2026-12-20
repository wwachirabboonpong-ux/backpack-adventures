--!strict
-- ContentProvider:PreloadAsync() wrapper for Texture/Audio assets.
-- Automatically pulls registered IDs from AssetRegistry (graceful no-op when empty).

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetRegistry = require(Shared.Configs.AssetRegistry)

local EXTRA_ASSETS: { string } = {}

local AssetPreloader = {}

function AssetPreloader.Register(assetIds: { string })
	for i = 1, #assetIds do
		table.insert(EXTRA_ASSETS, assetIds[i])
	end
end

function AssetPreloader.PreloadAll(): number
	local list = AssetRegistry.collectPreloadIds()
	for i = 1, #EXTRA_ASSETS do
		table.insert(list, EXTRA_ASSETS[i])
	end
	if #list == 0 then
		return 0
	end
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(list)
	end)
	if not ok then
		warn("[AssetPreloader] PreloadAsync warning: " .. tostring(err))
		return 0
	end
	return #list
end

return AssetPreloader
