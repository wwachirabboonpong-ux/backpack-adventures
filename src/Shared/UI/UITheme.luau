--!strict
-- Centralized Dark Arcane RPG UI Theme & 9-Slice/Bevel Builder (Client UI Helper).
-- NO UIGridLayout, NO CanvasGroup, math.round() pixel coordinates, ResampleMode = Pixelated.
-- Automatically upgrades to 9-Slice ImageLabel / ImageButton once AssetRegistry IDs are populated.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetRegistry = require(Shared.Configs.AssetRegistry)

export type ButtonVariant =
	"PrimaryGold"
	| "SecondaryStone"
	| "AccentPurple"
	| "DangerRed"
	| "SuccessGreen"
	| "TabActive"
	| "TabIdle"

type VariantStyle = {
	bg: Color3,
	highlight: Color3,
	shadow: Color3,
	text: Color3,
	stroke: Color3,
	assetKey: string?,
}

local Colors = table.freeze({
	BgDeep = Color3.fromRGB(18, 14, 29),
	Panel = Color3.fromRGB(27, 22, 44),
	Card = Color3.fromRGB(36, 29, 58),
	CardAlt = Color3.fromRGB(48, 39, 78),
	Line = Color3.fromRGB(54, 45, 86),
	PixelOutline = Color3.fromRGB(9, 7, 15),
	Gold = Color3.fromRGB(250, 204, 21),
	Green = Color3.fromRGB(74, 222, 128),
	Cyan = Color3.fromRGB(34, 211, 238),
	Red = Color3.fromRGB(239, 68, 68),
	Purple = Color3.fromRGB(109, 40, 217),
	Text = Color3.fromRGB(241, 245, 249),
	Muted = Color3.fromRGB(148, 163, 184),
})

local VARIANTS: { [ButtonVariant]: VariantStyle } = {
	PrimaryGold = {
		bg = Color3.fromRGB(196, 128, 22),
		highlight = Color3.fromRGB(251, 211, 77),
		shadow = Color3.fromRGB(112, 64, 8),
		text = Color3.fromRGB(255, 250, 235),
		stroke = Colors.PixelOutline,
		assetKey = "ButtonGold",
	},
	SecondaryStone = {
		bg = Color3.fromRGB(52, 44, 82),
		highlight = Color3.fromRGB(102, 88, 148),
		shadow = Color3.fromRGB(28, 22, 46),
		text = Colors.Text,
		stroke = Colors.PixelOutline,
		assetKey = "ButtonStone",
	},
	AccentPurple = {
		bg = Color3.fromRGB(102, 45, 196),
		highlight = Color3.fromRGB(168, 118, 250),
		shadow = Color3.fromRGB(54, 22, 112),
		text = Color3.fromRGB(250, 245, 255),
		stroke = Colors.PixelOutline,
		assetKey = "ButtonPurple",
	},
	DangerRed = {
		bg = Color3.fromRGB(168, 34, 46),
		highlight = Color3.fromRGB(244, 102, 114),
		shadow = Color3.fromRGB(92, 16, 24),
		text = Color3.fromRGB(255, 240, 242),
		stroke = Colors.PixelOutline,
		assetKey = "ButtonDanger",
	},
	SuccessGreen = {
		bg = Color3.fromRGB(28, 134, 78),
		highlight = Color3.fromRGB(96, 222, 152),
		shadow = Color3.fromRGB(16, 74, 42),
		text = Color3.fromRGB(238, 255, 245),
		stroke = Colors.PixelOutline,
		assetKey = "ButtonStone",
	},
	TabActive = {
		bg = Color3.fromRGB(94, 42, 184),
		highlight = Colors.Gold,
		shadow = Color3.fromRGB(48, 20, 98),
		text = Colors.Gold,
		stroke = Colors.PixelOutline,
		assetKey = nil,
	},
	TabIdle = {
		bg = Color3.fromRGB(27, 22, 44),
		highlight = Color3.fromRGB(56, 46, 86),
		shadow = Color3.fromRGB(14, 11, 24),
		text = Colors.Muted,
		stroke = Colors.PixelOutline,
		assetKey = nil,
	},
}

local UITheme = {
	Colors = Colors,
}

function UITheme.formatCompact(n: number): string
	local v = math.floor(n)
	if v >= 1000000 then
		return string.format("%.1fM", v / 1000000)
	elseif v >= 10000 then
		return string.format("%.1fK", v / 1000)
	end
	return tostring(v)
end

local function ensureBevelStrips(parent: GuiObject, style: VariantStyle, z: number)
	local top = parent:FindFirstChild("_BevelTop") :: Frame?
	if top == nil then
		top = Instance.new("Frame")
		top.Name = "_BevelTop"
		top.BorderSizePixel = 0
		top.Active = false
		top.Parent = parent
	end
	top.Position = UDim2.fromOffset(0, 0)
	top.Size = UDim2.new(1, 0, 0, 2)
	top.BackgroundColor3 = style.highlight
	top.BackgroundTransparency = 0.25
	top.ZIndex = z + 1

	local bot = parent:FindFirstChild("_BevelBot") :: Frame?
	if bot == nil then
		bot = Instance.new("Frame")
		bot.Name = "_BevelBot"
		bot.BorderSizePixel = 0
		bot.Active = false
		bot.Parent = parent
	end
	bot.AnchorPoint = Vector2.new(0, 1)
	bot.Position = UDim2.fromScale(0, 1)
	bot.Size = UDim2.new(1, 0, 0, 3)
	bot.BackgroundColor3 = style.shadow
	bot.BackgroundTransparency = 0.15
	bot.ZIndex = z + 1
end

local function ensurePixelOutline(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = parent:FindFirstChildOfClass("UIStroke")
	if stroke == nil then
		stroke = Instance.new("UIStroke")
		stroke.Parent = parent
	end
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	return stroke
end

function UITheme.styleBevel(btn: TextButton, variant: ButtonVariant)
	local style = VARIANTS[variant] or VARIANTS.SecondaryStone
	btn.BackgroundColor3 = style.bg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Font = Enum.Font.Code
	btn.TextColor3 = style.text
	btn.TextStrokeColor3 = Colors.PixelOutline
	btn.TextStrokeTransparency = 0.25

	ensurePixelOutline(btn, style.stroke, 2)
	ensureBevelStrips(btn, style, btn.ZIndex)
end

function UITheme.makePanel(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	w: number,
	h: number,
	accentColor: Color3?,
	bgColor: Color3?,
	z: number?
): Frame
	local zVal = z or 2
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = UDim2.fromOffset(math.round(x), math.round(y))
	f.Size = UDim2.fromOffset(math.round(w), math.round(h))
	f.BackgroundColor3 = bgColor or Colors.Card
	f.BorderSizePixel = 0
	f.ZIndex = zVal
	f.Parent = parent

	local panelImg = AssetRegistry.NineSlice.Panel
	if panelImg ~= "" then
		local img = Instance.new("ImageLabel")
		img.Name = "_NineSlice"
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = panelImg
		img.ScaleType = Enum.ScaleType.Slice
		local sc = AssetRegistry.NineSlice.PanelSliceCenter
		img.SliceCenter = Rect.new(sc[1], sc[2], sc[3], sc[4])
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.ZIndex = zVal
		img.Parent = f
	else
		-- Outer crisp 2px pixel outline
		ensurePixelOutline(f, Colors.PixelOutline, 2)

		-- Inner 1px colored accent rim
		local inner = Instance.new("Frame")
		inner.Name = "_InnerRim"
		inner.Position = UDim2.fromOffset(1, 1)
		inner.Size = UDim2.new(1, -2, 1, -2)
		inner.BackgroundTransparency = 1
		inner.BorderSizePixel = 0
		inner.Active = false
		inner.ZIndex = zVal
		inner.Parent = f
		local innerStroke = Instance.new("UIStroke")
		innerStroke.Color = accentColor or Colors.Line
		innerStroke.Thickness = 1
		innerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		innerStroke.Parent = inner

		-- Subtle top 1px highlight strip for Dark Arcane bevel depth
		local topHi = Instance.new("Frame")
		topHi.Name = "_TopHighlight"
		topHi.Position = UDim2.fromOffset(2, 1)
		topHi.Size = UDim2.new(1, -4, 0, 1)
		topHi.BackgroundColor3 = accentColor or Color3.fromRGB(160, 148, 210)
		topHi.BackgroundTransparency = 0.72
		topHi.BorderSizePixel = 0
		topHi.Active = false
		topHi.ZIndex = zVal
		topHi.Parent = f
	end

	return f
end

function UITheme.makeLabel(
	parent: Instance,
	name: string,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	textSize: number,
	color: Color3,
	alignX: Enum.TextXAlignment?,
	z: number?,
	withOutline: boolean?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromOffset(math.round(x), math.round(y))
	lbl.Size = UDim2.fromOffset(math.round(w), math.round(h))
	lbl.Font = Enum.Font.Code
	lbl.TextSize = textSize
	lbl.TextColor3 = color
	lbl.TextXAlignment = alignX or Enum.TextXAlignment.Left
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.TextWrapped = true
	lbl.Text = text
	lbl.ZIndex = z or 3
	if withOutline == true then
		lbl.TextStrokeColor3 = Colors.PixelOutline
		lbl.TextStrokeTransparency = 0.25
	end
	lbl.Parent = parent
	return lbl
end

function UITheme.makeButton(
	parent: Instance,
	name: string,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	variant: ButtonVariant,
	textSize: number,
	onClick: () -> (),
	z: number?
): TextButton
	local style = VARIANTS[variant] or VARIANTS.SecondaryStone
	local zVal = z or 4

	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Position = UDim2.fromOffset(math.round(x), math.round(y))
	btn.Size = UDim2.fromOffset(math.round(w), math.round(h))
	btn.BackgroundColor3 = style.bg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.Code
	btn.TextSize = textSize
	btn.TextColor3 = style.text
	btn.TextStrokeColor3 = Colors.PixelOutline
	btn.TextStrokeTransparency = 0.22
	btn.Text = text
	btn.ZIndex = zVal
	btn.Parent = parent

	local skinImg = if style.assetKey ~= nil then (AssetRegistry.NineSlice :: any)[style.assetKey] else ""
	if typeof(skinImg) == "string" and skinImg ~= "" then
		btn.BackgroundTransparency = 1
		local img = Instance.new("ImageLabel")
		img.Name = "_BtnSlice"
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.Image = skinImg
		img.ScaleType = Enum.ScaleType.Slice
		local sc = AssetRegistry.NineSlice.ButtonSliceCenter
		img.SliceCenter = Rect.new(sc[1], sc[2], sc[3], sc[4])
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.ZIndex = zVal - 1
		img.Parent = btn
	else
		ensurePixelOutline(btn, style.stroke, 2)
		ensureBevelStrips(btn, style, zVal)
	end

	btn.Activated:Connect(onClick)
	return btn
end

return UITheme
