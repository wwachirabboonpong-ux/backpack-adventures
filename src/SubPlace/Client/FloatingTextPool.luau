--!strict
-- Pre-allocated pool of 40 floating combat text labels (Zero Instance Churn during battle).

local POOL_SIZE = 40
local LIFETIME = 0.65
local RISE_SPEED = 26

type TextEntry = {
	label: TextLabel,
	active: boolean,
	age: number,
	startX: number,
	startY: number,
}

local FloatingTextPool = {}

local entries: { TextEntry } = {}
local nextIndex = 1
local enabled = true

function FloatingTextPool.SetEnabled(isEnabled: boolean)
	enabled = isEnabled
	if not isEnabled then
		FloatingTextPool.Clear()
	end
end

function FloatingTextPool.Init(parent: Instance)
	FloatingTextPool.Destroy()

	for i = 1, POOL_SIZE do
		local lbl = Instance.new("TextLabel")
		lbl.Name = "FloatText_" .. tostring(i)
		lbl.AnchorPoint = Vector2.new(0.5, 0.5)
		lbl.Size = UDim2.fromOffset(72, 16)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.Code
		lbl.TextSize = 11
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.TextStrokeColor3 = Color3.fromRGB(9, 7, 15)
		lbl.TextStrokeTransparency = 0
		lbl.ZIndex = 45
		lbl.Visible = false
		lbl.Parent = parent

		entries[i] = {
			label = lbl,
			active = false,
			age = 0,
			startX = 0,
			startY = 0,
		}
	end
end

function FloatingTextPool.Spawn(virtualPos: Vector2, text: string, color: Color3)
	if not enabled or #entries == 0 then
		return
	end
	local entry = entries[nextIndex]
	nextIndex = (nextIndex % POOL_SIZE) + 1

	entry.active = true
	entry.age = 0
	entry.startX = math.round(virtualPos.X)
	entry.startY = math.round(virtualPos.Y)
	entry.label.Text = text
	entry.label.TextColor3 = color
	entry.label.TextTransparency = 0
	entry.label.TextStrokeTransparency = 0
	entry.label.Position = UDim2.fromOffset(entry.startX, entry.startY)
	entry.label.Visible = true
end

function FloatingTextPool.Step(dt: number)
	for i = 1, #entries do
		local entry = entries[i]
		if entry.active then
			entry.age += dt
			if entry.age >= LIFETIME then
				entry.active = false
				entry.label.Visible = false
			else
				local t = entry.age / LIFETIME
				local y = math.round(entry.startY - entry.age * RISE_SPEED)
				entry.label.Position = UDim2.fromOffset(entry.startX, y)
				if t > 0.6 then
					local fade = (t - 0.6) / 0.4
					entry.label.TextTransparency = fade
					entry.label.TextStrokeTransparency = fade
				end
			end
		end
	end
end

function FloatingTextPool.Clear()
	for i = 1, #entries do
		entries[i].active = false
		entries[i].label.Visible = false
	end
end

function FloatingTextPool.Destroy()
	for i = 1, #entries do
		entries[i].label:Destroy()
	end
	table.clear(entries)
	nextIndex = 1
end

return FloatingTextPool
