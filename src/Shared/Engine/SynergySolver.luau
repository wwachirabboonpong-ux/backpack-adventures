--!strict
-- Pure-Luau deterministic Socket Synergy Solver (v3.5).
-- Evaluates sockets in Row-Major order (1..48) without pairs() for Lune & Studio parity.

local Constants = require("../Constants")
local ItemSchema = require("../Types/ItemSchema")
local GridMath = require("./GridMath")

type ItemConfig = ItemSchema.ItemConfig
type ItemInstance = ItemSchema.ItemInstance
type BackpackTierId = ItemSchema.BackpackTierId
type SocketRole = ItemSchema.SocketRole

export type ResolvedSocket = {
	sourceUid: string,
	socketIndex: number,
	worldCol: number,
	worldRow: number,
	active: boolean,
	targetUid: string?,
	role: SocketRole,
}

export type EffectiveItemStats = {
	uid: string,
	bonusHastePct: number,
	bonusDmgPct: number,
	bonusCritPct: number,
	bonusBlockPct: number,
	speedMult: number,
	effectiveCooldownSec: number,
	effectiveDamageCoeff: number,
	activatedBySocket: boolean,
	hasGreenBuff: boolean,
	activeOutgoingLinks: number,
	activeIncomingLinks: number,
}

export type SynergyResult = {
	sockets: { ResolvedSocket },
	statsByUid: { [string]: EffectiveItemStats },
	activeSocketCount: number,
}

local function hasMatchingTag(targetTags: { string }, requiredTags: { string }): boolean
	if #requiredTags == 0 then
		return true
	end
	for i = 1, #requiredTags do
		local req = requiredTags[i]
		for j = 1, #targetTags do
			if targetTags[j] == req then
				return true
			end
		end
	end
	return false
end

local function makeEmptyStats(uid: string): EffectiveItemStats
	return {
		uid = uid,
		bonusHastePct = 0,
		bonusDmgPct = 0,
		bonusCritPct = 0,
		bonusBlockPct = 0,
		speedMult = 1,
		effectiveCooldownSec = 0,
		effectiveDamageCoeff = 0,
		activatedBySocket = false,
		hasGreenBuff = false,
		activeOutgoingLinks = 0,
		activeIncomingLinks = 0,
	}
end

local function applyBonuses(
	targetStats: EffectiveItemStats,
	bonusHastePct: number?,
	bonusDmgPct: number?,
	bonusCritPct: number?
)
	if bonusHastePct ~= nil then
		targetStats.bonusHastePct += bonusHastePct
	end
	if bonusDmgPct ~= nil then
		targetStats.bonusDmgPct += bonusDmgPct
	end
	if bonusCritPct ~= nil then
		targetStats.bonusCritPct += bonusCritPct
	end
end

local SynergySolver = {}

function SynergySolver.solve(
	items: { ItemInstance },
	configs: { [string]: ItemConfig },
	tierId: BackpackTierId,
	previewOverride: ItemInstance?
): SynergyResult
	-- Build candidate placed items list (never mutating caller tables).
	local activeItems: { ItemInstance } = {}
	local overrideUid: string? = if previewOverride ~= nil then previewOverride.uid else nil

	for i = 1, #items do
		local item = items[i]
		if item.uid ~= overrideUid and not item.inHoldingTray then
			table.insert(activeItems, item)
		end
	end

	-- Build baseline occupancy without the preview item to validate preview placement.
	local occupancy: { [number]: string } = {}
	local itemByUid: { [string]: ItemInstance } = {}
	for i = 1, #activeItems do
		local item = activeItems[i]
		local config = configs[item.configId]
		if config ~= nil then
			itemByUid[item.uid] = item
			local cells = GridMath.getOccupiedCells(config.footprint, item.rotation, item.gridCol, item.gridRow)
			for c = 1, #cells do
				local cell = cells[c]
				if GridMath.getCellState(tierId, cell.col, cell.row) == "Unlocked" then
					occupancy[GridMath.toRowMajorIndex(cell.col, cell.row)] = item.uid
				end
			end
		end
	end

	-- Include previewOverride only if it fits legally on the unlocked grid.
	if previewOverride ~= nil and not previewOverride.inHoldingTray then
		local previewConfig = configs[previewOverride.configId]
		if previewConfig ~= nil then
			local canPlace = GridMath.canPlaceItem(
				occupancy,
				tierId,
				previewConfig.footprint,
				previewOverride.rotation,
				previewOverride.gridCol,
				previewOverride.gridRow,
				previewOverride.uid
			)
			if canPlace then
				table.insert(activeItems, previewOverride)
				itemByUid[previewOverride.uid] = previewOverride
				local cells = GridMath.getOccupiedCells(
					previewConfig.footprint,
					previewOverride.rotation,
					previewOverride.gridCol,
					previewOverride.gridRow
				)
				for c = 1, #cells do
					local cell = cells[c]
					occupancy[GridMath.toRowMajorIndex(cell.col, cell.row)] = previewOverride.uid
				end
			end
		end
	end

	-- Deterministic Row-Major ordering (tie-break by uid).
	table.sort(activeItems, function(a: ItemInstance, b: ItemInstance): boolean
		local idxA = GridMath.toRowMajorIndex(a.gridCol, a.gridRow)
		local idxB = GridMath.toRowMajorIndex(b.gridCol, b.gridRow)
		if idxA ~= idxB then
			return idxA < idxB
		end
		return a.uid < b.uid
	end)

	local statsByUid: { [string]: EffectiveItemStats } = {}
	for i = 1, #activeItems do
		local item = activeItems[i]
		statsByUid[item.uid] = makeEmptyStats(item.uid)
	end

	local resolvedSockets: { ResolvedSocket } = {}
	local activeSocketCount = 0

	for i = 1, #activeItems do
		local item = activeItems[i]
		local config = configs[item.configId]
		local sockets = if config ~= nil then config.sockets else nil
		if config ~= nil and sockets ~= nil then
			local sourceStats = statsByUid[item.uid]
			for s = 1, #sockets do
				local socketDef = sockets[s]
				local rotOffset = GridMath.rotatePointWithFootprint(config.footprint, socketDef.offset, item.rotation)
				local worldCol = item.gridCol + rotOffset.col
				local worldRow = item.gridRow + rotOffset.row

				local targetUid: string? = nil
				local isActive = false

				if
					worldCol >= 1
					and worldCol <= Constants.GRID_MAX_COLS
					and worldRow >= 1
					and worldRow <= Constants.GRID_MAX_ROWS
				then
					local occUid = occupancy[GridMath.toRowMajorIndex(worldCol, worldRow)]
					if occUid ~= nil and occUid ~= item.uid then
						local targetItem = itemByUid[occUid]
						local targetConfig = if targetItem ~= nil then configs[targetItem.configId] else nil
						if
							targetConfig ~= nil
							and hasMatchingTag(targetConfig.tags, socketDef.requiredTags)
							and (socketDef.role ~= "ActivateTarget" or targetConfig.mode == "TriggeredOnly")
						then
							isActive = true
							targetUid = occUid
						end
					end
				end

				table.insert(resolvedSockets, {
					sourceUid = item.uid,
					socketIndex = s,
					worldCol = worldCol,
					worldRow = worldRow,
					active = isActive,
					targetUid = targetUid,
					role = socketDef.role,
				})

				if isActive and targetUid ~= nil then
					local targetStats = statsByUid[targetUid]
					sourceStats.activeOutgoingLinks += 1
					targetStats.activeIncomingLinks += 1
					activeSocketCount += 1

					local recipient = if socketDef.role == "BuffTarget" then targetStats else sourceStats
					recipient.bonusBlockPct += socketDef.bonusBlockPct or 0
					if socketDef.role == "BuffSelf" or socketDef.role == "ListenHit" then
						applyBonuses(
							sourceStats,
							socketDef.bonusHastePct,
							socketDef.bonusDmgPct,
							socketDef.bonusCritPct
						)
					elseif socketDef.role == "BuffTarget" then
						applyBonuses(
							targetStats,
							socketDef.bonusHastePct,
							socketDef.bonusDmgPct,
							socketDef.bonusCritPct
						)
					elseif socketDef.role == "ActivateTarget" then
						targetStats.activatedBySocket = true
						-- Trigger-only spells have no clock. Haste advances their casting source.
						sourceStats.bonusHastePct += socketDef.bonusHastePct or 0
						applyBonuses(targetStats, nil, socketDef.bonusDmgPct, socketDef.bonusCritPct)
					end
				end
			end
		end
	end

	-- Compute derived display/combat stats deterministically.
	for i = 1, #activeItems do
		local item = activeItems[i]
		local config = configs[item.configId]
		if config ~= nil then
			local stats = statsByUid[item.uid]
			local speedMult = math.clamp(1 + stats.bonusHastePct, 0.20, 5.00)
			stats.speedMult = speedMult
			stats.effectiveCooldownSec = if config.baseCooldownTicks > 0
				then (config.baseCooldownTicks * Constants.TICK_MS / 1000) / speedMult
				else 0
			stats.effectiveDamageCoeff = (config.damageCoeff or 0) * (1 + stats.bonusDmgPct)
			stats.hasGreenBuff = stats.bonusHastePct > 0
				or stats.bonusDmgPct > 0
				or stats.bonusCritPct > 0
				or stats.bonusBlockPct > 0
				or stats.activatedBySocket
		end
	end

	return {
		sockets = resolvedSockets,
		statsByUid = statsByUid,
		activeSocketCount = activeSocketCount,
	}
end

return table.freeze(SynergySolver)
