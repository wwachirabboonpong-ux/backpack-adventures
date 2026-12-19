--!strict
-- Pre-allocated pool of 32 diamond socket markers (◇ inactive / ◆ solid gold active).
-- Zero Instance Churn during drag and live rotation previews.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Constants)
local SynergySolver = require(ReplicatedStorage.Shared.Engine.SynergySolver)

type ResolvedSocket = SynergySolver.ResolvedSocket

local POOL_SIZE = 32
local MARKER_SIZE = 7

local function hexToColor3(hex: string): Color3
	local clean = string.gsub(hex, "#", "")
	local r = tonumber(string.sub(clean, 1, 2), 16) or 0
	local g = tonumber(string.sub(clean, 3, 4), 16) or 0
	local b = tonumber(string.sub(clean, 5, 6), 16) or 0
	return Color3.fromRGB(r, g, b)
end

local GOLD_COLOR = hexToColor3(Constants.PALETTE_HEX.SocketGold)
local INACTIVE_COLOR = Color3.fromRGB(203, 213, 225)
local OUTLINE_COLOR = hexToColor3(Constants.PALETTE_HEX.PixelOutline)

local SocketMarkerPool = {}

local poolFrames: { Frame } = {}

function SocketMarkerPool.Init(parent: Instance)
	SocketMarkerPool.Destroy()

	for i = 1, POOL_SIZE do
		local marker = Instance.new("Frame")
		marker.Name = "SocketMarker_" .. tostring(i)
		marker.AnchorPoint = Vector2.new(0.5, 0.5)
		marker.Size = UDim2.fromOffset(MARKER_SIZE, MARKER_SIZE)
		marker.Rotation = 45
		marker.BorderSizePixel = 0
		marker.BackgroundColor3 = INACTIVE_COLOR
		marker.BackgroundTransparency = 0.72
		marker.ZIndex = 35
		marker.Visible = false

		local stroke = Instance.new("UIStroke")
		stroke.Color = OUTLINE_COLOR
		stroke.Thickness = 1
		stroke.Parent = marker

		marker.Parent = parent
		poolFrames[i] = marker
	end
end

function SocketMarkerPool.Render(sockets: { ResolvedSocket }, gridOrigin: Vector2, cellSize: number)
	local poolIdx = 0
	for i = 1, #sockets do
		local s = sockets[i]
		if
			s.worldCol >= 1
			and s.worldCol <= Constants.GRID_MAX_COLS
			and s.worldRow >= 1
			and s.worldRow <= Constants.GRID_MAX_ROWS
		then
			poolIdx += 1
			if poolIdx > POOL_SIZE then
				break
			end
			local marker = poolFrames[poolIdx]
			local cx = math.round(gridOrigin.X + (s.worldCol - 0.5) * cellSize)
			local cy = math.round(gridOrigin.Y + (s.worldRow - 0.5) * cellSize)
			marker.Position = UDim2.fromOffset(cx, cy)
			if s.active then
				marker.BackgroundColor3 = GOLD_COLOR
				marker.BackgroundTransparency = 0
			else
				marker.BackgroundColor3 = INACTIVE_COLOR
				marker.BackgroundTransparency = 0.72
			end
			marker.Visible = true
		end
	end

	for i = poolIdx + 1, #poolFrames do
		poolFrames[i].Visible = false
	end
end

function SocketMarkerPool.Hide()
	for i = 1, #poolFrames do
		poolFrames[i].Visible = false
	end
end

function SocketMarkerPool.Destroy()
	for i = 1, #poolFrames do
		poolFrames[i]:Destroy()
	end
	table.clear(poolFrames)
end

return SocketMarkerPool
