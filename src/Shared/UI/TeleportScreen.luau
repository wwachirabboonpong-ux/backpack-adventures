--!strict
local TeleportService = game:GetService("TeleportService")
local function install(caption: string)
	local screen = Instance.new("ScreenGui")
	screen.Name = "Journey"
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.ResetOnSpawn = false
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(18, 14, 29)
	bg.BorderSizePixel = 0
	bg.Parent = screen
	local function label(text: string, offset: number, size: number, color: Color3)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.new(0.5, 0, 0.5, offset)
		l.Size = UDim2.new(1, 0, 0, size + 8)
		l.Font = Enum.Font.Arcade
		l.TextSize = size
		l.TextColor3 = color
		l.Text = text
		l.Parent = bg
	end
	label("OVERGEARED HERO", -27, 18, Color3.fromRGB(255, 207, 101))
	label("+  +  +", 0, 10, Color3.fromRGB(160, 124, 241))
	label(caption, 28, 12, Color3.fromRGB(236, 225, 255))
	TeleportService:SetTeleportGui(screen)
end
return install
