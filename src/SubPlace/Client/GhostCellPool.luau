--!strict
-- Pre-allocated pool of 16 ghost collision frames (Zero Instance Churn during drag).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local GridMath = require(ReplicatedStorage.Shared.Engine.GridMath)

type CellCheckResult = GridMath.CellCheckResult

local POOL_SIZE = 16

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

local VALID_COLOR = Color3.new(1, 1, 1)
local INVALID_COLOR = hexToColor3(Constants.PALETTE_HEX.InvalidRed)

local GhostCellPool = {}

local poolFrames: { Frame } = {}

function GhostCellPool.Init(parent: Instance)
	GhostCellPool.Destroy()

	for i = 1, POOL_SIZE do
		local frame = Instance.new("Frame")
		frame.Name = "GhostCell_" .. tostring(i)
		frame.BorderSizePixel = 1
		frame.BorderColor3 = VALID_COLOR
		frame.BackgroundColor3 = VALID_COLOR
		frame.BackgroundTransparency = 0.6
		frame.ZIndex = 25
		frame.Visible = false
		frame.Parent = parent
		poolFrames[i] = frame
	end
end

function GhostCellPool.Show(checks: { CellCheckResult }, gridOrigin: Vector2, cellSize: number)
	local count = math.min(#checks, POOL_SIZE)
	for i = 1, POOL_SIZE do
		local frame = poolFrames[i]
		if frame ~= nil then
			if i <= count then
				local check = checks[i]
				local px = math.round(gridOrigin.X + (check.col - 1) * cellSize)
				local py = math.round(gridOrigin.Y + (check.row - 1) * cellSize)
				frame.Position = UDim2.fromOffset(px, py)
				frame.Size = UDim2.fromOffset(cellSize, cellSize)
				if check.valid then
					frame.BackgroundColor3 = VALID_COLOR
					frame.BorderColor3 = VALID_COLOR
					frame.BackgroundTransparency = 0.60
				else
					frame.BackgroundColor3 = INVALID_COLOR
					frame.BorderColor3 = INVALID_COLOR
					frame.BackgroundTransparency = 0.45
				end
				frame.Visible = true
			else
				frame.Visible = false
			end
		end
	end
end

function GhostCellPool.Hide()
	for i = 1, #poolFrames do
		poolFrames[i].Visible = false
	end
end

function GhostCellPool.Destroy()
	for i = 1, #poolFrames do
		poolFrames[i]:Destroy()
	end
	table.clear(poolFrames)
end

return GhostCellPool
