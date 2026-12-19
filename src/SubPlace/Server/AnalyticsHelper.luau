--!strict
-- pcall-safe AnalyticsService wrapper for the 4 MVP Funnels.
-- Logs safely in live servers and skips gracefully in offline Studio.

local AnalyticsService = game:GetService("AnalyticsService")
local RunService = game:GetService("RunService")

local AnalyticsHelper = {}

local function isAvailable(): boolean
	return not (RunService:IsStudio() and game.GameId == 0)
end

local function logCustom(player: Player, eventName: string, value: number, fields: { [string]: any }?)
	if not isAvailable() then
		return
	end
	pcall(function()
		AnalyticsService:LogCustomEvent(player, eventName, value, fields)
	end)
end

function AnalyticsHelper.LogRunStart(player: Player, chapterId: number)
	logCustom(player, "RunStart", chapterId, { chapter = chapterId })
end

function AnalyticsHelper.LogFirstMerge(player: Player, round: number, mergedCount: number)
	logCustom(player, "FirstMerge", round, { count = mergedCount })
end

function AnalyticsHelper.LogBattleComplete(player: Player, round: number, didWin: boolean)
	logCustom(player, "BattleComplete", round, { win = if didWin then 1 else 0 })
end

function AnalyticsHelper.LogRunEnded(player: Player, round: number, outcome: string)
	logCustom(player, "RunEnded", round, { outcome = outcome })
end

return AnalyticsHelper
