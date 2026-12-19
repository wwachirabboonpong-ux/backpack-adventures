--!strict
-- Pre-allocated pool of 20 white item hit-flash overlays (0.06s, Zero Instance Churn).

local POOL_SIZE = 20
local FLASH_DURATION = 0.06

type FlashEntry = {
	frame: Frame,
	active: boolean,
	remaining: number,
}

local ItemFlashPool = {}

local entries: { FlashEntry } = {}
local nextIndex = 1

function ItemFlashPool.Init(parent: Instance)
	ItemFlashPool.Destroy()

	for i = 1, POOL_SIZE do
		local f = Instance.new("Frame")
		f.Name = "ItemFlash_" .. tostring(i)
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.new(1, 1, 1)
		f.BackgroundTransparency = 0.25
		f.ZIndex = 40
		f.Visible = false
		f.Parent = parent

		entries[i] = {
			frame = f,
			active = false,
			remaining = 0,
		}
	end
end

function ItemFlashPool.Flash(virtualPos: Vector2, sizePx: Vector2)
	if #entries == 0 then
		return
	end
	local entry = entries[nextIndex]
	nextIndex = (nextIndex % POOL_SIZE) + 1

	entry.active = true
	entry.remaining = FLASH_DURATION
	entry.frame.Position = UDim2.fromOffset(math.round(virtualPos.X), math.round(virtualPos.Y))
	entry.frame.Size = UDim2.fromOffset(math.round(sizePx.X), math.round(sizePx.Y))
	entry.frame.BackgroundTransparency = 0.25
	entry.frame.Visible = true
end

function ItemFlashPool.Step(dt: number)
	for i = 1, #entries do
		local entry = entries[i]
		if entry.active then
			entry.remaining -= dt
			if entry.remaining <= 0 then
				entry.active = false
				entry.frame.Visible = false
			else
				entry.frame.BackgroundTransparency = 0.25 + (1 - entry.remaining / FLASH_DURATION) * 0.65
			end
		end
	end
end

function ItemFlashPool.Clear()
	for i = 1, #entries do
		entries[i].active = false
		entries[i].frame.Visible = false
	end
end

function ItemFlashPool.Destroy()
	for i = 1, #entries do
		entries[i].frame:Destroy()
	end
	table.clear(entries)
	nextIndex = 1
end

return ItemFlashPool
