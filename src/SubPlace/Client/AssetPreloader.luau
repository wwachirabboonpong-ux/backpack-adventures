--!strict
-- ContentProvider:PreloadAsync() wrapper for Texture/Audio assets.
-- Graceful no-op while asset registry is empty during prototype stage.

local ContentProvider = game:GetService("ContentProvider")

local REGISTERED_ASSETS: { string } = {}

local AssetPreloader = {}

function AssetPreloader.Register(assetIds: { string })
	for i = 1, #assetIds do
		table.insert(REGISTERED_ASSETS, assetIds[i])
	end
end

function AssetPreloader.PreloadAll(): number
	if #REGISTERED_ASSETS == 0 then
		return 0
	end
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(REGISTERED_ASSETS)
	end)
	if not ok then
		warn("[AssetPreloader] PreloadAsync warning: " .. tostring(err))
		return 0
	end
	return #REGISTERED_ASSETS
end

return AssetPreloader
