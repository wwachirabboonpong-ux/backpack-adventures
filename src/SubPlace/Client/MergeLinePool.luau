--!strict
-- Pre-allocated pools for merge lines (Zero Instance Churn during drag):
--   - 24 Solid Gold bars (locked orthogonal merge pairs)
--   - 72 Thin Cyan dashes (preview links shown ONLY while pressing/dragging)

local GOLD_POOL_SIZE = 24
local CYAN_DASH_POOL_SIZE = 72
local DASH_LEN = 4
local DASH_STEP = 9 -- 4 px dash + 5 px gap

local GOLD_COLOR = Color3.fromRGB(250, 204, 21)
local CYAN_COLOR = Color3.fromRGB(34, 211, 238)

export type LineSpec = {
	fromPos: Vector2,
	toPos: Vector2,
	kind: "Gold" | "Cyan",
}

local MergeLinePool = {}

local goldFrames: { Frame } = {}
local cyanDashes: { Frame } = {}

function MergeLinePool.Init(parent: Instance)
	MergeLinePool.Destroy()

	for i = 1, GOLD_POOL_SIZE do
		local line = Instance.new("Frame")
		line.Name = "MergeGold_" .. tostring(i)
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.Size = UDim2.fromOffset(10, 4)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = GOLD_COLOR
		line.BackgroundTransparency = 0.05
		line.ZIndex = 32
		line.Visible = false

		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(9, 7, 15)
		stroke.Thickness = 1
		stroke.Parent = line

		local core = Instance.new("Frame")
		core.Name = "Joint"
		core.Size = UDim2.fromOffset(5, 5)
		core.AnchorPoint = Vector2.new(0.5, 0.5)
		core.Position = UDim2.fromScale(0.5, 0.5)
		core.BackgroundColor3 = Color3.fromRGB(255, 248, 181)
		core.BorderSizePixel = 0
		core.Rotation = 45
		core.ZIndex = 33
		core.Parent = line
		line.Parent = parent
		goldFrames[i] = line
	end

	for i = 1, CYAN_DASH_POOL_SIZE do
		local dash = Instance.new("Frame")
		dash.Name = "MergeCyanDash_" .. tostring(i)
		dash.AnchorPoint = Vector2.new(0.5, 0.5)
		dash.Size = UDim2.fromOffset(DASH_LEN, 2)
		dash.BorderSizePixel = 0
		dash.BackgroundColor3 = CYAN_COLOR
		dash.BackgroundTransparency = 0.15
		dash.ZIndex = 29
		dash.Visible = false
		dash.Parent = parent
		cyanDashes[i] = dash
	end
end

function MergeLinePool.Render(lines: { LineSpec })
	local goldUsed = 0
	local cyanUsed = 0

	for i = 1, #lines do
		local spec = lines[i]
		local dx = spec.toPos.X - spec.fromPos.X
		local dy = spec.toPos.Y - spec.fromPos.Y
		local length = math.sqrt(dx * dx + dy * dy)
		local angleDeg = math.deg(math.atan2(dy, dx))

		if spec.kind == "Gold" then
			if goldUsed < GOLD_POOL_SIZE then
				goldUsed += 1
				local frame = goldFrames[goldUsed]
				local midX = math.round((spec.fromPos.X + spec.toPos.X) / 2)
				local midY = math.round((spec.fromPos.Y + spec.toPos.Y) / 2)
				frame.Position = UDim2.fromOffset(midX, midY)
				frame.Size = UDim2.fromOffset(math.max(6, math.round(length - 16)), 3)
				frame.Rotation = angleDeg
				frame.Visible = true
			end
		else
			if length > 2 then
				local ux = dx / length
				local uy = dy / length
				local dist = 10
				while dist < length - 9 and cyanUsed < CYAN_DASH_POOL_SIZE do
					cyanUsed += 1
					local dash = cyanDashes[cyanUsed]
					local px = math.round(spec.fromPos.X + ux * dist)
					local py = math.round(spec.fromPos.Y + uy * dist)
					dash.Position = UDim2.fromOffset(px, py)
					dash.Size = UDim2.fromOffset(DASH_LEN, 2)
					dash.Rotation = angleDeg
					dash.Visible = true
					dist += DASH_STEP
				end
			end
		end
	end

	for i = goldUsed + 1, #goldFrames do
		goldFrames[i].Visible = false
	end
	for i = cyanUsed + 1, #cyanDashes do
		cyanDashes[i].Visible = false
	end
end

function MergeLinePool.Hide()
	for i = 1, #goldFrames do
		goldFrames[i].Visible = false
	end
	for i = 1, #cyanDashes do
		cyanDashes[i].Visible = false
	end
end

function MergeLinePool.Destroy()
	for i = 1, #goldFrames do
		goldFrames[i]:Destroy()
	end
	for i = 1, #cyanDashes do
		cyanDashes[i]:Destroy()
	end
	table.clear(goldFrames)
	table.clear(cyanDashes)
end

return MergeLinePool
