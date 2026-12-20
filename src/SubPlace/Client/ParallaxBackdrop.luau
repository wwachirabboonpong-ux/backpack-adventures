--!strict
-- 4-Layer Code-Driven Dark Arcane Parallax Backdrop (Zero Instance Churn).
-- Speed ratios from v3.5 Section 6.3: Sky 0.05x, Far 0.25x, Mid 0.55x, Ground 1.00x.

local ParallaxBackdrop = {}

type LayerEntry = {
	stripA: Frame,
	stripB: Frame,
	ratio: number,
	offsetX: number,
	width: number,
}

local rootFrame: Frame? = nil
local layers: { LayerEntry } = {}
local enabled = true

local function makeLayerStrip(
	parent: Frame,
	name: string,
	y: number,
	h: number,
	width: number,
	color: Color3,
	accentColor: Color3,
	z: number,
	patternCount: number
): Frame
	local strip = Instance.new("Frame")
	strip.Name = name
	strip.Position = UDim2.fromOffset(0, y)
	strip.Size = UDim2.fromOffset(width, h)
	strip.BackgroundColor3 = color
	strip.BackgroundTransparency = 0.87
	strip.BorderSizePixel = 0
	strip.ZIndex = z
	strip.Parent = parent

	local spacing = math.floor(width / math.max(1, patternCount))
	for i = 0, patternCount - 1 do
		local pillar = Instance.new("Frame")
		pillar.Name = "P_" .. tostring(i)
		pillar.Position = UDim2.fromOffset(i * spacing + 4, 2)
		pillar.Size = UDim2.fromOffset(math.max(6, math.floor(spacing * 0.45)), math.max(6, h - 4))
		pillar.BackgroundColor3 = accentColor
		pillar.BackgroundTransparency = 0.55
		pillar.BorderSizePixel = 0
		pillar.ZIndex = z
		pillar.BackgroundTransparency = 0.84
		pillar.Parent = strip
	end

	return strip
end

function ParallaxBackdrop.Init(parent: Frame, width: number, height: number)
	ParallaxBackdrop.Destroy()

	local root = Instance.new("Frame")
	root.Name = "ParallaxBackdrop"
	root.Size = UDim2.fromOffset(width, height)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.ZIndex = 4
	root.Parent = parent
	rootFrame = root

	local specs = {
		{
			name = "Sky",
			y = 0,
			h = math.floor(height * 0.45),
			ratio = 0.05,
			bg = Color3.fromRGB(16, 12, 28),
			acc = Color3.fromRGB(36, 26, 62),
			count = 4,
		},
		{
			name = "Far",
			y = math.floor(height * 0.35),
			h = math.floor(height * 0.35),
			ratio = 0.25,
			bg = Color3.fromRGB(22, 18, 40),
			acc = Color3.fromRGB(44, 34, 74),
			count = 6,
		},
		{
			name = "Mid",
			y = math.floor(height * 0.62),
			h = math.floor(height * 0.22),
			ratio = 0.55,
			bg = Color3.fromRGB(28, 22, 48),
			acc = Color3.fromRGB(52, 40, 86),
			count = 8,
		},
		{
			name = "Ground",
			y = math.floor(height * 0.82),
			h = height - math.floor(height * 0.82),
			ratio = 1.00,
			bg = Color3.fromRGB(24, 18, 38),
			acc = Color3.fromRGB(62, 48, 96),
			count = 10,
		},
	}

	for i = 1, #specs do
		local s = specs[i]
		local stripA = makeLayerStrip(root, s.name .. "_A", s.y, s.h, width, s.bg, s.acc, 4, s.count)
		local stripB = makeLayerStrip(root, s.name .. "_B", s.y, s.h, width, s.bg, s.acc, 4, s.count)
		stripB.Position = UDim2.fromOffset(width, s.y)
		table.insert(layers, {
			stripA = stripA,
			stripB = stripB,
			ratio = s.ratio,
			offsetX = 0,
			width = width,
		})
	end
end

function ParallaxBackdrop.Step(dt: number, baseSpeedPxPerSec: number)
	if not enabled or rootFrame == nil then
		return
	end
	for i = 1, #layers do
		local l = layers[i]
		l.offsetX = (l.offsetX + dt * baseSpeedPxPerSec * l.ratio) % l.width
		local xA = math.round(-l.offsetX)
		l.stripA.Position = UDim2.fromOffset(xA, l.stripA.Position.Y.Offset)
		l.stripB.Position = UDim2.fromOffset(xA + l.width, l.stripB.Position.Y.Offset)
	end
end

function ParallaxBackdrop.SetEnabled(isEnabled: boolean)
	enabled = isEnabled
	if rootFrame ~= nil then
		rootFrame.Visible = isEnabled
	end
end

function ParallaxBackdrop.Destroy()
	table.clear(layers)
	if rootFrame ~= nil then
		rootFrame:Destroy()
	end
	rootFrame = nil
end

return ParallaxBackdrop
