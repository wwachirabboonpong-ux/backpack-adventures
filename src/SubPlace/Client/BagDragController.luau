--!strict
-- Custom Pointer State Machine (UserInputService + ScreenToVirtual) for Phase 3.
-- Supports:
--   - Tap vs Drag (movement threshold), Touch Lift Offset (+52 Virtual px upward)
--   - 4-way rotation (R / Right-Click / 2nd Touch / Rotate button)
--   - Live Gold locked merge lines updating dynamically during drag
--   - Thin Cyan dashed preview lines & Synergy Sockets shown ONLY while pressing/dragging
--   - Drag-to-Sell over Shop Panel OR Footer button
--   - Drag-to-Buy directly from Shop slots (1..4) onto Grid or Side Storage

local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Constants)
local BackpackTiers = require(Shared.Configs.BackpackTiers)
local ItemCatalog = require(Shared.Configs.ItemCatalog)
local Geometry = require(Shared.Engine.BagGeometry)
local GridMath = require(Shared.Engine.GridMath)
local SynergySolver = require(Shared.Engine.SynergySolver)
local MergeEngine = require(Shared.Engine.MergeEngine)
local ItemSchema = require(Shared.Types.ItemSchema)

local UILayoutController = require(script.Parent.UILayoutController)
local HeroBagPanel = require(script.Parent.HeroBagPanel)
local GhostCellPool = require(script.Parent.GhostCellPool)
local SocketMarkerPool = require(script.Parent.SocketMarkerPool)
local MergeLinePool = require(script.Parent.MergeLinePool)
local AudioController = require(script.Parent.AudioController)

type ItemInstance = ItemSchema.ItemInstance
type BackpackTierId = ItemSchema.BackpackTierId

type DragState = "Idle" | "Pressed" | "Dragging"
type DragSource = "Board" | "Shop"

type SavedPlacement = {
	gridCol: number,
	gridRow: number,
	rotation: number,
	inHoldingTray: boolean,
	storageX: number?,
	storageY: number?,
}

export type DragCallbacks = {
	onSyncBoard: (items: { ItemInstance }) -> (),
	onSellItem: (uid: string) -> (),
	onBuyShopSlot: (payload: any) -> (),
	onCycleTier: (nextTier: BackpackTierId) -> (),
}

local BagDragController = {}

local itemsRef: { ItemInstance } = {}
local shopSlotsRef: { any } = {}
local currentGold = 0
local serverPairs: { MergeEngine.LockedMergePair }? = nil
local callbacksRef: DragCallbacks? = nil
local connections: { RBXScriptConnection } = {}
local dragState: DragState = "Idle"
local dragSource: DragSource = "Board"
local activeInput: InputObject? = nil
local isTouchDrag = false
local inspectedSlot: number? = nil
local shopPreview: ItemInstance? = nil
local pressStartVirtual = Vector2.new(0, 0)
local dragVirtualPos = Vector2.new(0, 0)
local activeItem: ItemInstance? = nil
local draggingShopSlot: number? = nil
local selectedUid: string? = nil
local workingRotation = 0
local lastValid: SavedPlacement? = nil
local tierOrder = BackpackTiers.getAllTierIds()
local tierLimit = 1
local inputEnabled = true

local SHOP_PREVIEW_UID = "__shop_drag_preview__"

local function buildGridOccupancy(ignoreUid: string?): { [number]: string }
	local gridOcc: { [number]: string } = {}
	local tierId = HeroBagPanel.GetBackpackTier()
	for i = 1, #itemsRef do
		local item = itemsRef[i]
		if item.uid ~= ignoreUid and not item.inHoldingTray then
			local config = ItemCatalog.get(item.configId)
			local cells = GridMath.getOccupiedCells(config.footprint, item.rotation, item.gridCol, item.gridRow)
			for c = 1, #cells do
				local cell = cells[c]
				if GridMath.getCellState(tierId, cell.col, cell.row) == "Unlocked" then
					gridOcc[GridMath.toRowMajorIndex(cell.col, cell.row)] = item.uid
				end
			end
		end
	end
	return gridOcc
end

local function findItemByUid(uid: string?, list: { ItemInstance }?): ItemInstance?
	if uid == nil then
		return nil
	end
	local arr = list or itemsRef
	for i = 1, #arr do
		if arr[i].uid == uid then
			return arr[i]
		end
	end
	return nil
end

local function getItemCenterVirtual(item: ItemInstance): Vector2
	local cfg = ItemCatalog.get(item.configId)
	local rot = GridMath.rotateOffsets(cfg.footprint, item.rotation)
	local bw, bh = GridMath.getBoundingSize(rot)
	if item.inHoldingTray then
		local origin = HeroBagPanel.GetStorageRectVirtual()
		local sc = HeroBagPanel.GetStorageCellSize()
		return Vector2.new(
			origin.X + (item.storageX or 8) + bw * sc * 0.5,
			origin.Y + (item.storageY or 8) + bh * sc * 0.5
		)
	end
	local origin = HeroBagPanel.GetGridOriginVirtual()
	local cs = HeroBagPanel.GetCellSize()
	return Vector2.new(
		origin.X + (item.gridCol - 1) * cs + bw * cs * 0.5,
		origin.Y + (item.gridRow - 1) * cs + bh * cs * 0.5
	)
end

local function buildPreviewItems(excludeUid: string, previewItem: ItemInstance?): { ItemInstance }
	local out: { ItemInstance } = {}
	for i = 1, #itemsRef do
		if itemsRef[i].uid ~= excludeUid then
			table.insert(out, itemsRef[i])
		end
	end
	if previewItem ~= nil then
		table.insert(out, previewItem)
	end
	return out
end

local function updateMergeLines(boardItems: { ItemInstance }, focusItem: ItemInstance?, overrideFocusCenter: Vector2?)
	local lines: { MergeLinePool.LineSpec } = {}
	local lockedPairs = if boardItems == itemsRef and serverPairs
		then serverPairs
		else MergeEngine.findLockedPairs(
			boardItems,
			ItemCatalog.ById,
			if focusItem ~= nil then focusItem.uid else nil
		)
	for i = 1, #lockedPairs do
		local pair = lockedPairs[i]
		local itemA = findItemByUid(pair.uidA, boardItems)
		local itemB = findItemByUid(pair.uidB, boardItems)
		if itemA ~= nil and itemB ~= nil then
			local ca, cb = Geometry.contact(
				GridMath.getOccupiedCells(
					ItemCatalog.get(itemA.configId).footprint,
					itemA.rotation,
					itemA.gridCol,
					itemA.gridRow
				),
				GridMath.getOccupiedCells(
					ItemCatalog.get(itemB.configId).footprint,
					itemB.rotation,
					itemB.gridCol,
					itemB.gridRow
				)
			)
			if ca and cb then
				local origin, cs = HeroBagPanel.GetGridOriginVirtual(), HeroBagPanel.GetCellSize()
				local posA = origin + Vector2.new((ca.col - 0.5) * cs, (ca.row - 0.5) * cs)
				local posB = origin + Vector2.new((cb.col - 0.5) * cs, (cb.row - 0.5) * cs)
				table.insert(lines, { fromPos = posA, toPos = posB, kind = "Gold" })
			end
		end
	end

	-- Cyan dashed preview links ONLY when focusItem is actively pressed/dragged
	if focusItem ~= nil then
		local shopLite: { MergeEngine.ShopSlotLite } = {}
		for i = 1, #shopSlotsRef do
			local s = shopSlotsRef[i]
			if
				s ~= nil
				and not s.sold
				and s.configId ~= nil
				and (dragSource ~= "Shop" or s.index ~= draggingShopSlot)
			then
				table.insert(shopLite, { index = s.index, configId = s.configId })
			end
		end
		local previews =
			MergeEngine.findPreviewLinks(focusItem.configId, focusItem.uid, boardItems, shopLite, ItemCatalog.ById)
		local srcPos = overrideFocusCenter or getItemCenterVirtual(focusItem)
		for i = 1, #previews do
			local p = previews[i]
			if p.partnerUid ~= nil then
				local partner = findItemByUid(p.partnerUid, boardItems)
				if partner ~= nil then
					table.insert(lines, { fromPos = srcPos, toPos = getItemCenterVirtual(partner), kind = "Cyan" })
				end
			elseif p.shopSlotIndex ~= nil then
				table.insert(lines, {
					fromPos = srcPos,
					toPos = HeroBagPanel.GetShopSlotCenterVirtual(p.shopSlotIndex),
					kind = "Cyan",
				})
			end
		end
	end

	MergeLinePool.Render(lines)
end

local function filterSocketsForItem(
	sockets: { SynergySolver.ResolvedSocket },
	uid: string
): { SynergySolver.ResolvedSocket }
	local out: { SynergySolver.ResolvedSocket } = {}
	for i = 1, #sockets do
		local s = sockets[i]
		if s.sourceUid == uid or s.targetUid == uid then
			table.insert(out, s)
		end
	end
	return out
end

local function hitTestItem(virtualPos: Vector2): ItemInstance?
	local cellSize = HeroBagPanel.GetCellSize()
	local gridOrigin = HeroBagPanel.GetGridOriginVirtual()
	local storageOrigin, storageSize = HeroBagPanel.GetStorageRectVirtual()
	local storageCell = HeroBagPanel.GetStorageCellSize()

	local gridCol, gridRow = UILayoutController.VirtualToCell(virtualPos, gridOrigin, cellSize)
	if gridCol >= 1 and gridCol <= Constants.GRID_MAX_COLS and gridRow >= 1 and gridRow <= Constants.GRID_MAX_ROWS then
		local gridOcc = buildGridOccupancy(nil)
		return findItemByUid(gridOcc[GridMath.toRowMajorIndex(gridCol, gridRow)])
	end

	if
		virtualPos.X >= storageOrigin.X
		and virtualPos.X <= storageOrigin.X + storageSize.X
		and virtualPos.Y >= storageOrigin.Y
		and virtualPos.Y <= storageOrigin.Y + storageSize.Y
	then
		for i = #itemsRef, 1, -1 do
			local item = itemsRef[i]
			if item.inHoldingTray then
				local cfg = ItemCatalog.get(item.configId)
				local bw, bh = GridMath.getBoundingSize(GridMath.rotateOffsets(cfg.footprint, item.rotation))
				local sx = storageOrigin.X + (item.storageX or 8)
				local sy = storageOrigin.Y + (item.storageY or 8)
				if
					virtualPos.X >= sx
					and virtualPos.X <= sx + bw * storageCell
					and virtualPos.Y >= sy
					and virtualPos.Y <= sy + bh * storageCell
				then
					return item
				end
			end
		end
	end

	return nil
end

local function getLiftedVirtual(rawVirtual: Vector2): Vector2
	if isTouchDrag then
		return Vector2.new(rawVirtual.X, rawVirtual.Y - Constants.TOUCH_LIFT_OFFSET_VIRTUAL_Y)
	end
	return rawVirtual
end

local function isOverStorage(liftedVirtual: Vector2): boolean
	local storageOrigin, storageSize = HeroBagPanel.GetStorageRectVirtual()
	return liftedVirtual.X >= storageOrigin.X - 8
		and liftedVirtual.X <= storageOrigin.X + storageSize.X + 24
		and liftedVirtual.Y >= storageOrigin.Y - 12
		and liftedVirtual.Y <= storageOrigin.Y + storageSize.Y + 12
end

local function isOverBagArea(liftedVirtual: Vector2): boolean
	local gridOrigin = HeroBagPanel.GetGridOriginVirtual()
	local cs = HeroBagPanel.GetCellSize()
	return liftedVirtual.X >= gridOrigin.X - 16
		and liftedVirtual.X <= gridOrigin.X + Constants.GRID_MAX_COLS * cs + 8
		and liftedVirtual.Y >= gridOrigin.Y - 16
		and liftedVirtual.Y <= gridOrigin.Y + Constants.GRID_MAX_ROWS * cs + 16
end

local function isOverSellZone(rawVirtual: Vector2): boolean
	local shopPos, shopSize = HeroBagPanel.GetShopPanelRectVirtual()
	if
		rawVirtual.X >= shopPos.X
		and rawVirtual.X <= shopPos.X + shopSize.X
		and rawVirtual.Y >= shopPos.Y
		and rawVirtual.Y <= shopPos.Y + shopSize.Y
	then
		return true
	end
	local btnPos, btnSize = HeroBagPanel.GetSellZoneRectVirtual()
	return rawVirtual.X >= btnPos.X
		and rawVirtual.X <= btnPos.X + btnSize.X
		and rawVirtual.Y >= btnPos.Y
		and rawVirtual.Y <= btnPos.Y + btnSize.Y
end

local function clampToStorage(liftedVirtual: Vector2, bw: number, bh: number): (number, number)
	local storageOrigin, storageSize = HeroBagPanel.GetStorageRectVirtual()
	local storageCell = HeroBagPanel.GetStorageCellSize()
	local itemW = bw * storageCell
	local itemH = bh * storageCell
	local maxLocalX = math.max(2, storageSize.X - itemW - 2)
	local maxLocalY = math.max(2, storageSize.Y - itemH - 2)
	return math.clamp(math.round(liftedVirtual.X - storageOrigin.X - itemW / 2), 2, maxLocalX),
		math.clamp(math.round(liftedVirtual.Y - storageOrigin.Y - itemH / 2), 2, maxLocalY)
end

local function computeAnchorCell(
	liftedVirtual: Vector2,
	origin: Vector2,
	cellSize: number,
	bw: number,
	bh: number
): (number, number)
	local topLeftX = liftedVirtual.X - (bw * cellSize) / 2
	local topLeftY = liftedVirtual.Y - (bh * cellSize) / 2
	return math.round((topLeftX - origin.X) / cellSize) + 1, math.round((topLeftY - origin.Y) / cellSize) + 1
end

local function refreshStaticBoard()
	local tierId = HeroBagPanel.GetBackpackTier()
	local synergy = SynergySolver.solve(itemsRef, ItemCatalog.ById, tierId, nil)
	HeroBagPanel.RenderAll(itemsRef, synergy, selectedUid, nil)
	HeroBagPanel.HideShopGhost()
	SocketMarkerPool.Hide()
	updateMergeLines(itemsRef, nil, nil)

	local sel = findItemByUid(selectedUid)
	if shopPreview and inspectedSlot then
		local slot = shopSlotsRef[inspectedSlot]
		if slot and not slot.sold and slot.configId == shopPreview.configId then
			shopPreview.actualPaidPrice = slot.price
			HeroBagPanel.UpdateInspector(shopPreview, ItemCatalog.get(shopPreview.configId), nil)
			return
		end
		inspectedSlot = nil
		shopPreview = nil
	end
	if sel ~= nil then
		HeroBagPanel.UpdateInspector(sel, ItemCatalog.get(sel.configId), synergy.statsByUid[sel.uid])
	else
		HeroBagPanel.UpdateInspector(nil, nil, nil)
	end
end

local function closeInspector()
	if dragState ~= "Idle" then
		return
	end
	selectedUid = nil
	shopPreview = nil
	inspectedSlot = nil
	refreshStaticBoard()
end

local function updateDragPreview()
	local item = activeItem
	if item == nil then
		return
	end

	local config = ItemCatalog.get(item.configId)
	local bw, bh = GridMath.getBoundingSize(GridMath.rotateOffsets(config.footprint, workingRotation))
	local cellSize = HeroBagPanel.GetCellSize()
	local gridOrigin = HeroBagPanel.GetGridOriginVirtual()
	local tierId = HeroBagPanel.GetBackpackTier()
	local lifted = getLiftedVirtual(dragVirtualPos)
	local overStorage = isOverStorage(lifted)
	local overSell = dragSource == "Board" and isOverSellZone(dragVirtualPos)

	local visualScale = if overStorage then HeroBagPanel.GetStorageCellSize() else cellSize
	local visualX = math.round(lifted.X - (bw * visualScale) / 2)
	local visualY = math.round(lifted.Y - (bh * visualScale) / 2)
	if dragSource == "Shop" then
		HeroBagPanel.RenderShopGhost(item.configId, visualX, visualY, workingRotation, visualScale)
	else
		HeroBagPanel.RenderItemAtVirtual(item, visualX, visualY, workingRotation, visualScale, true, true)
	end

	local gridOcc = buildGridOccupancy(if dragSource == "Board" then item.uid else nil)
	local previewItem: ItemInstance? = nil

	if overSell or overStorage or (dragSource == "Shop" and not isOverBagArea(lifted)) then
		GhostCellPool.Hide()
		HeroBagPanel.SetStorageHighlight(overStorage and not overSell)
	else
		HeroBagPanel.SetStorageHighlight(false)
		local gCol, gRow = computeAnchorCell(lifted, gridOrigin, cellSize, bw, bh)
		local canPlace, checks = GridMath.canPlaceItem(
			gridOcc,
			tierId,
			config.footprint,
			workingRotation,
			gCol,
			gRow,
			if dragSource == "Board" then item.uid else nil
		)
		GhostCellPool.Show(checks, gridOrigin, cellSize)
		if canPlace then
			previewItem = {
				uid = item.uid,
				configId = item.configId,
				gridCol = gCol,
				gridRow = gRow,
				rotation = workingRotation,
				actualPaidPrice = item.actualPaidPrice,
				isPermanentGear = item.isPermanentGear,
				activeSkillTier = item.activeSkillTier,
				inHoldingTray = false,
			}
		end
	end

	local synergy = SynergySolver.solve(itemsRef, ItemCatalog.ById, tierId, previewItem)
	SocketMarkerPool.Render(filterSocketsForItem(synergy.sockets, item.uid), gridOrigin, cellSize)
	HeroBagPanel.UpdateInspector(previewItem or item, config, synergy.statsByUid[item.uid])

	-- Live Gold merge lines + Cyan dashed preview lines anchored to current dragged item center!
	local liveBoard = buildPreviewItems(item.uid, previewItem)
	updateMergeLines(liveBoard, previewItem or item, lifted)
end

local function clearDragState()
	dragState = "Idle"
	dragSource = "Board"
	activeInput = nil
	activeItem = nil
	draggingShopSlot = nil
	lastValid = nil
	isTouchDrag = false
	GhostCellPool.Hide()
	SocketMarkerPool.Hide()
	HeroBagPanel.HideShopGhost()
	HeroBagPanel.SetStorageHighlight(false)
	HeroBagPanel.SetDraggingMode(false, nil, false)
end

local function rotateActiveItem()
	if dragState == "Dragging" and activeItem ~= nil then
		workingRotation = GridMath.nextRotation(workingRotation)
		AudioController.PlaySFX("ui_rotate", false, 1)
		updateDragPreview()
		return
	end
	local sel = findItemByUid(selectedUid)
	if sel == nil then
		return
	end
	local config = ItemCatalog.get(sel.configId)
	local nextRot = GridMath.nextRotation(sel.rotation)
	if sel.inHoldingTray then
		sel.rotation = nextRot
		local bw, bh = GridMath.getBoundingSize(GridMath.rotateOffsets(config.footprint, nextRot))
		local _, storageSize = HeroBagPanel.GetStorageRectVirtual()
		local sc = HeroBagPanel.GetStorageCellSize()
		sel.storageX = math.clamp(sel.storageX or 4, 2, math.max(2, storageSize.X - bw * sc - 2))
		sel.storageY = math.clamp(sel.storageY or 4, 2, math.max(2, storageSize.Y - bh * sc - 2))
		AudioController.PlaySFX("ui_rotate", false, 1)
		refreshStaticBoard()
		if callbacksRef ~= nil then
			callbacksRef.onSyncBoard(itemsRef)
		end
		return
	end
	local gridOcc = buildGridOccupancy(sel.uid)
	if
		GridMath.canPlaceItem(
			gridOcc,
			HeroBagPanel.GetBackpackTier(),
			config.footprint,
			nextRot,
			sel.gridCol,
			sel.gridRow,
			sel.uid
		)
	then
		sel.rotation = nextRot
		AudioController.PlaySFX("ui_rotate", false, 1)
		refreshStaticBoard()
		if callbacksRef ~= nil then
			callbacksRef.onSyncBoard(itemsRef)
		end
	end
end

local function endDrag()
	local item = activeItem
	if item == nil then
		clearDragState()
		return
	end

	-- Handle Shop Drag-to-Buy release
	if dragSource == "Shop" then
		local slotIdx = draggingShopSlot
		local wasDragging = dragState == "Dragging"
		local lifted = getLiftedVirtual(dragVirtualPos)
		local config = ItemCatalog.get(item.configId)
		local bw, bh = GridMath.getBoundingSize(GridMath.rotateOffsets(config.footprint, workingRotation))
		local cellSize = HeroBagPanel.GetCellSize()
		local gridOrigin = HeroBagPanel.GetGridOriginVirtual()
		local tierId = HeroBagPanel.GetBackpackTier()
		local rotToUse = workingRotation
		clearDragState()

		if not wasDragging then
			selectedUid = nil
			if inspectedSlot == slotIdx then
				closeInspector()
				return
			end
			inspectedSlot = slotIdx
			shopPreview = item
			refreshStaticBoard()
			return
		end
		if slotIdx ~= nil and callbacksRef ~= nil then
			if isOverStorage(lifted) then
				local sx, sy = clampToStorage(lifted, bw, bh)
				AudioController.PlaySFX("ui_buy", false, 1)
				callbacksRef.onBuyShopSlot({
					slotIndex = slotIdx,
					inHoldingTray = true,
					storageX = sx,
					storageY = sy,
					rotation = rotToUse,
				})
			elseif isOverBagArea(lifted) then
				local gCol, gRow = computeAnchorCell(lifted, gridOrigin, cellSize, bw, bh)
				local gridOcc = buildGridOccupancy(nil)
				AudioController.PlaySFX("ui_buy", false, 1)
				if GridMath.canPlaceItem(gridOcc, tierId, config.footprint, rotToUse, gCol, gRow, nil) then
					callbacksRef.onBuyShopSlot({
						slotIndex = slotIdx,
						gridCol = gCol,
						gridRow = gRow,
						rotation = rotToUse,
						inHoldingTray = false,
					})
				else
					-- A red or locked drop target must never charge for a different placement.
					HeroBagPanel.UpdateInspector(nil, nil, nil)
				end
			end
		end
		refreshStaticBoard()
		return
	end

	-- Board / Storage item release
	local saved = lastValid
	if saved == nil then
		clearDragState()
		return
	end

	if dragState == "Pressed" then
		selectedUid = if selectedUid == item.uid then nil else item.uid
		clearDragState()
		refreshStaticBoard()
		return
	end

	-- Drag-to-Sell over Shop Panel OR Footer button
	if isOverSellZone(dragVirtualPos) then
		local sellUid = item.uid
		selectedUid = nil
		clearDragState()
		AudioController.PlaySFX("ui_sell", false, 1)
		if callbacksRef ~= nil then
			callbacksRef.onSellItem(sellUid)
		end
		return
	end

	local config = ItemCatalog.get(item.configId)
	local bw, bh = GridMath.getBoundingSize(GridMath.rotateOffsets(config.footprint, workingRotation))
	local cellSize = HeroBagPanel.GetCellSize()
	local gridOrigin = HeroBagPanel.GetGridOriginVirtual()
	local tierId = HeroBagPanel.GetBackpackTier()
	local lifted = getLiftedVirtual(dragVirtualPos)
	local gridOcc = buildGridOccupancy(item.uid)

	local committed = false
	if isOverStorage(lifted) then
		local sx, sy = clampToStorage(lifted, bw, bh)
		item.gridCol = 0
		item.gridRow = 0
		item.rotation = workingRotation
		item.inHoldingTray = true
		item.storageX = sx
		item.storageY = sy
		committed = true
	else
		local gCol, gRow = computeAnchorCell(lifted, gridOrigin, cellSize, bw, bh)
		if GridMath.canPlaceItem(gridOcc, tierId, config.footprint, workingRotation, gCol, gRow, item.uid) then
			item.gridCol = gCol
			item.gridRow = gRow
			item.rotation = workingRotation
			item.inHoldingTray = false
			item.storageX = nil
			item.storageY = nil
			committed = true
		end
	end

	if not committed then
		item.gridCol = saved.gridCol
		item.gridRow = saved.gridRow
		item.rotation = saved.rotation
		item.inHoldingTray = saved.inHoldingTray
		item.storageX = saved.storageX
		item.storageY = saved.storageY
		AudioController.PlaySFX("ui_drop_err", false, 1)
	else
		AudioController.PlaySFX("ui_drop_ok", false, 1)
	end

	selectedUid = item.uid
	clearDragState()
	refreshStaticBoard()

	if committed and callbacksRef ~= nil then
		callbacksRef.onSyncBoard(itemsRef)
	end
end

function BagDragController.Init(callbacks: DragCallbacks)
	BagDragController.Destroy()
	callbacksRef = callbacks

	HeroBagPanel.OnCloseInspector(closeInspector)
	HeroBagPanel.OnRotateButtonActivated(rotateActiveItem)
	HeroBagPanel.OnTierCycleActivated(function()
		if dragState ~= "Idle" or not inputEnabled then
			return
		end
		local current = HeroBagPanel.GetBackpackTier()
		local nextIndex = 1
		for i = 1, #tierOrder do
			if tierOrder[i] == current then
				nextIndex = (i % tierLimit) + 1
				break
			end
		end
		if callbacksRef ~= nil and tierOrder[nextIndex] ~= current then
			callbacksRef.onCycleTier(tierOrder[nextIndex])
		end
	end)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if not inputEnabled then
				return
			end
			if input.KeyCode == Enum.KeyCode.ButtonB and not gameProcessed then
				closeInspector()
				return
			end
			if input.KeyCode == Enum.KeyCode.R then
				rotateActiveItem()
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseButton2 then
				if dragState == "Dragging" then
					rotateActiveItem()
				end
				return
			end
			if input.UserInputType == Enum.UserInputType.Touch and dragState == "Dragging" and input ~= activeInput then
				rotateActiveItem()
				return
			end
			if gameProcessed then
				return
			end
			if
				input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch
			then
				return
			end
			if dragState ~= "Idle" then
				return
			end

			local virtualPos = UILayoutController.ScreenToVirtual(Vector2.new(input.Position.X, input.Position.Y))
			local hitItem = hitTestItem(virtualPos)

			if hitItem ~= nil then
				inspectedSlot = nil
				shopPreview = nil
				dragState = "Pressed"
				dragSource = "Board"
				activeInput = input
				isTouchDrag = input.UserInputType == Enum.UserInputType.Touch
				pressStartVirtual = virtualPos
				dragVirtualPos = virtualPos
				activeItem = hitItem
				workingRotation = hitItem.rotation
				lastValid = {
					gridCol = hitItem.gridCol,
					gridRow = hitItem.gridRow,
					rotation = hitItem.rotation,
					inHoldingTray = hitItem.inHoldingTray,
					storageX = hitItem.storageX,
					storageY = hitItem.storageY,
				}
				updateMergeLines(itemsRef, hitItem, nil)
				local pressSynergy =
					SynergySolver.solve(itemsRef, ItemCatalog.ById, HeroBagPanel.GetBackpackTier(), nil)
				SocketMarkerPool.Render(
					filterSocketsForItem(pressSynergy.sockets, hitItem.uid),
					HeroBagPanel.GetGridOriginVirtual(),
					HeroBagPanel.GetCellSize()
				)
				return
			end

			-- Check Shop Card Drag-to-Buy (upper area above Buy/Lock buttons)
			local shopIdx = HeroBagPanel.HitTestShopSlot(virtualPos)
			if shopIdx == nil and virtualPos.Y >= 188 and virtualPos.Y < 412 then
				closeInspector()
				return
			end
			if shopIdx ~= nil then
				local slot = shopSlotsRef[shopIdx]
				if slot ~= nil and not slot.sold and slot.configId ~= nil then
					local fakeItem: ItemInstance = {
						uid = SHOP_PREVIEW_UID,
						configId = slot.configId,
						gridCol = 0,
						gridRow = 0,
						rotation = 0,
						actualPaidPrice = slot.price,
						isPermanentGear = false,
						inHoldingTray = true,
					}
					dragState = "Pressed"
					dragSource = "Shop"
					draggingShopSlot = shopIdx
					activeInput = input
					isTouchDrag = input.UserInputType == Enum.UserInputType.Touch
					pressStartVirtual = virtualPos
					dragVirtualPos = virtualPos
					activeItem = fakeItem
					workingRotation = 0
					lastValid = nil
					updateMergeLines(itemsRef, fakeItem, virtualPos)
					HeroBagPanel.UpdateInspector(fakeItem, ItemCatalog.get(slot.configId), nil)
				end
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			if dragState == "Idle" or not inputEnabled then
				return
			end
			if isTouchDrag then
				if input ~= activeInput then
					return
				end
			else
				if input.UserInputType ~= Enum.UserInputType.MouseMovement then
					return
				end
			end

			local virtualPos = UILayoutController.ScreenToVirtual(Vector2.new(input.Position.X, input.Position.Y))
			dragVirtualPos = virtualPos

			if dragState == "Pressed" then
				local dist = (virtualPos - pressStartVirtual).Magnitude
				if
					Geometry.canDrag(
						dist,
						Constants.TAP_MAX_MOVE_PX,
						if dragSource == "Shop" and activeItem then activeItem.actualPaidPrice else nil,
						currentGold
					)
				then
					shopPreview = nil
					inspectedSlot = nil
					selectedUid = nil
					dragState = "Dragging"
					if dragSource == "Shop" then
						HeroBagPanel.SetDraggingMode(true, nil, true)
					else
						local sellVal = if activeItem ~= nil
							then (if activeItem.isPermanentGear
								then 1
								else math.max(1, math.floor(activeItem.actualPaidPrice * 0.5)))
							else nil
						HeroBagPanel.SetDraggingMode(true, sellVal, false)
					end
					AudioController.PlaySFX("ui_pick", false, 1)
					updateDragPreview()
				end
			elseif dragState == "Dragging" then
				updateDragPreview()
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if dragState == "Idle" then
				return
			end
			if isTouchDrag then
				if input ~= activeInput then
					return
				end
			else
				if input.UserInputType ~= Enum.UserInputType.MouseButton1 then
					return
				end
			end
			endDrag()
		end)
	)
end

function BagDragController.ApplyServerState(
	items: { ItemInstance },
	shopSlots: { any },
	tierId: BackpackTierId,
	gold: number?,
	unlockedTier: BackpackTierId?,
	lockedPairs: { MergeEngine.LockedMergePair }?
)
	if dragState ~= "Idle" then
		return
	end
	itemsRef = items
	serverPairs = lockedPairs
	shopSlotsRef = shopSlots or {}
	if gold ~= nil then
		currentGold = gold
	end
	tierLimit = table.find(tierOrder, unlockedTier or tierId) or 1
	HeroBagPanel.SetBackpackTier(tierId)
	if selectedUid ~= nil and findItemByUid(selectedUid) == nil then
		selectedUid = nil
	end
	refreshStaticBoard()
end

function BagDragController.SetEnabled(enabled: boolean)
	inputEnabled = enabled
	if not enabled then
		if dragState ~= "Idle" then
			clearDragState()
		end
		closeInspector()
	end
end

function BagDragController.Destroy()
	for i = 1, #connections do
		connections[i]:Disconnect()
	end
	table.clear(connections)
	shopPreview = nil
	inspectedSlot = nil
	clearDragState()
	selectedUid = nil
end

return BagDragController
