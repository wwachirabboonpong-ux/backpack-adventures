--!strict
-- Push Kill-Switch Service (MemoryStoreService initial read + MessagingService live push + 15m poll).
-- Graceful pcall fallback in offline Studio sessions.

local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local RunService = game:GetService("RunService")

local TOPIC_NAME = "GlobalKillSwitch"
local MAP_NAME = "RemoteFeatureFlags"
local FALLBACK_POLL_SEC = 900 -- 15 minutes

local flags: { [string]: boolean } = {
	gachaDisabled = false,
	shopDisabled = false,
	matchmakingDisabled = false,
	maintenanceMode = false,
}

local started = false
local KillSwitchService = {}

local function applyFlagsTable(tbl: any)
	if typeof(tbl) ~= "table" then
		return
	end
	for k, v in tbl do
		if typeof(k) == "string" and typeof(v) == "boolean" then
			flags[k] = v
		end
	end
end

local function fetchFromMemoryStore()
	if RunService:IsStudio() and game.GameId == 0 then
		return
	end
	local ok, result = pcall(function()
		local map = MemoryStoreService:GetSortedMap(MAP_NAME)
		return map:GetAsync("flags")
	end)
	if ok and result ~= nil then
		applyFlagsTable(result)
	end
end

function KillSwitchService.Start()
	if started then
		return
	end
	started = true

	-- Initial one-shot read
	fetchFromMemoryStore()

	-- Live push via MessagingService
	if not (RunService:IsStudio() and game.GameId == 0) then
		local ok, err = pcall(function()
			MessagingService:SubscribeAsync(TOPIC_NAME, function(message: any)
				if typeof(message) == "table" then
					applyFlagsTable(message.Data)
					print("[KillSwitchService] Updated flags via MessagingService push")
				end
			end)
		end)
		if not ok then
			warn("[KillSwitchService] SubscribeAsync unavailable: " .. tostring(err))
		end
	end

	-- 15-min fallback poll
	task.spawn(function()
		while started do
			task.wait(FALLBACK_POLL_SEC)
			fetchFromMemoryStore()
		end
	end)
end

function KillSwitchService.IsDisabled(flagName: string): boolean
	return flags[flagName] == true or flags.maintenanceMode == true
end

function KillSwitchService.GetFlags(): { [string]: boolean }
	return table.clone(flags)
end

return KillSwitchService
