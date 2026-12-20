--!strict
local Geometry = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Engine.BagGeometry)
local Skin = {}
local rgb = Color3.fromRGB
local function edge(parent: Frame, side: number, thickness: number, offset: number, color: Color3)
	local line = Instance.new("Frame")
	line.Name = "Edge" .. side
	line.BorderSizePixel = 0
	line.BackgroundColor3 = color
	line.ZIndex = 7
	local horizontal = side == 1 or side == 3
	line.Size = if horizontal then UDim2.new(1, offset * 2, 0, thickness) else UDim2.new(0, thickness, 1, offset * 2)
	line.Position = if side == 1
		then UDim2.fromOffset(-offset, -offset)
		elseif side == 2 then UDim2.new(1, offset - thickness, 0, -offset)
		elseif side == 3 then UDim2.new(0, -offset, 1, offset - thickness)
		else UDim2.fromOffset(-offset, -offset)
	line.Parent = parent
	return line
end
function Skin.grid(cell: Frame)
	for side = 1, 4 do
		edge(cell, side, 3, 3, rgb(153, 110, 187))
	end
end
function Skin.apply(cell: Frame, index: number, mask: { [number]: boolean }, count: number)
	cell.Visible = mask[index] == true
	if not cell.Visible then
		return
	end
	local color = if count == 48 then rgb(213, 146, 66) elseif count == 36 then rgb(96, 177, 218) else rgb(169, 124, 220)
	for side = 1, 4 do
		local strip = cell:FindFirstChild("Edge" .. side) :: Frame
		strip.Visible = Geometry.openSide(mask, index, side)
		strip.BackgroundColor3 = color
	end
end
function Skin.item(block: Frame)
	for side = 1, 4 do
		edge(block, side, 1, 0, rgb(144, 136, 172))
	end
end
function Skin.outline(
	block: Frame,
	shape: { { col: number, row: number } },
	i: number,
	color: Color3,
	selected: boolean
)
	local key = if selected then 2 else 1
	local flags = 0
	for side = 1, 4 do
		if Geometry.exposed(shape, i, side) then
			flags += 2 ^ (side - 1)
		end
	end
	if block:GetAttribute("Contour") == flags * 4 + key and block.BackgroundColor3 == color then
		return
	end
	block:SetAttribute("Contour", flags * 4 + key)
	block.BackgroundColor3 = color
	block.BackgroundTransparency = if selected then 0.42 else 0.70
	local thickness = if selected then 2 else 1
	for side = 1, 4 do
		local strip = block:FindFirstChild("Edge" .. side) :: Frame
		strip.Visible = bit32.btest(flags, 2 ^ (side - 1))
		strip.BackgroundColor3 = if selected then rgb(235, 252, 255) else color:Lerp(rgb(152, 139, 197), 0.32)
		if side == 1 or side == 3 then
			strip.Size = UDim2.new(1, 0, 0, thickness)
		else
			strip.Size = UDim2.new(0, thickness, 1, 0)
		end
		if side == 2 then
			strip.Position = UDim2.new(1, -thickness, 0, 0)
		elseif side == 3 then
			strip.Position = UDim2.new(0, 0, 1, -thickness)
		end
	end
end
-- Stretch a single sprite to fit straight pieces. For bent footprints keep it in an occupied cell.
function Skin.art(
	icon: GuiObject,
	shape: { { col: number, row: number } },
	cell: number,
	rotation: number,
	relative: boolean
)
	local w, h = 1, 1
	for _, v in shape do
		w = math.max(w, v.col + 1)
		h = math.max(h, v.row + 1)
	end
	local x, y = 0, 0
	if w * h ~= #shape then
		w, h = 1, 1
		x, y = shape[1].col, shape[1].row
	end
	if relative then
		x -= shape[1].col
		y -= shape[1].row
	end
	local width, height = w * cell - 2, h * cell - 2
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromOffset(math.round((x + w / 2) * cell), math.round((y + h / 2) * cell))
	icon.Size = if rotation % 180 == 0 then UDim2.fromOffset(width, height) else UDim2.fromOffset(height, width)
	icon.Rotation = rotation
end
return Skin
