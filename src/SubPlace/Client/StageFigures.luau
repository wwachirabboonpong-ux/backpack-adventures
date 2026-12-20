--!strict
-- Small original sprites. Runs of the same color share a rectangle.
local Art = {}
local rgb = Color3.fromRGB
local palette: { [string]: Color3 } = {
	k = rgb(17, 12, 35),
	b = rgb(59, 48, 103),
	p = rgb(117, 78, 180),
	l = rgb(196, 159, 255),
	w = rgb(255, 247, 221),
	y = rgb(255, 209, 79),
	o = rgb(220, 105, 38),
	r = rgb(195, 40, 65),
	s = rgb(134, 70, 60),
	c = rgb(65, 228, 246),
	t = rgb(34, 119, 158),
	g = rgb(86, 220, 141),
	m = rgb(214, 134, 89),
	f = rgb(255, 193, 138),
	v = rgb(246, 88, 155),
}
local function rect(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, z: number)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.ZIndex = z
	f.Parent = parent
	return f
end
local knight = {
	"......rrrroo........",
	"....rrryyoorr.......",
	"...rrr...rrrro......",
	"...rr.....kk........",
	".......kkkwwkk......",
	".....kkllwwwwlkk....",
	"....kplwwllwwllk....",
	"...kkplllppwwppkk...",
	"...kyyyyyyyyyyyyk...",
	"...kbbkkkcckkkcck..w",
	"...kppkkkkckkkkck.wc",
	"..kkpplbbbbybbbk.wct",
	".rrkkkkllllyllkkwct.",
	"rrrrooyyyyyyyrooct..",
	"rrrkkppplllppkkoyy..",
	"rrkyyyyykpppbkykw...",
	"rrkyccctkyyyyk.kk...",
	".rkyctttkbbbpk......",
	"rr.kyttyk..kppk.....",
	"r...kyyk...kbbbk....",
	"...kbbbk...kkkkk....",
	"...kkkkk............",
}
local beast = {
	"....gg..............",
	"...gtg..g.......o...",
	"...kgtgg......koyk..",
	"..okggk..kkk.koyyk..",
	"..yyokkkkmmkkoyyok..",
	"..koyymffffmmyyok...",
	"...ksyfffffffmsk....",
	"..kkmwwffffwwfmk....",
	"..kfmkkkkkkkkmfk....",
	"..kfmkyykkkyykmk....",
	".kkfmkkykkkykkfkk...",
	"kmmkfmmmsmsmmfkmmk..",
	"kyymkkwfwfwfwkyyyk..",
	"koyyykkmmmmkkyyook..",
	"ksommktgtttgkmmmsk..",
	".kmmskttgtgtkmmmk...",
	".kkkkmsyyyyysmkkk...",
	"....kmmskkmsmk......",
	"...ksssk..ksssk.....",
	"...kkkkk..kkkkk.....",
}
local function sprite(parent: Instance, rows: { string }, z: number)
	for y, row in rows do
		local x = 1
		while x <= #row do
			local code = string.sub(row, x, x)
			local stop = x + 1
			while stop <= #row and string.sub(row, stop, stop) == code do
				stop += 1
			end
			local color = palette[code]
			if color then
				local f = rect(parent, 0, 0, 1, 1, color, z)
				f.Size = UDim2.fromScale((stop - x) / 20, 1 / 22)
				f.Position = UDim2.fromScale((x - 1) / 20, (y - 1) / 22)
			end
			x = stop
		end
	end
end
local function figure(parent: Frame, rows: { string })
	parent.BackgroundTransparency = 1
	local border = parent:FindFirstChildOfClass("UIStroke")
	if border then
		border.Enabled = false
	end
	local body = rect(parent, 0, 0, 100, 96, palette.k, 6)
	body.BackgroundTransparency = 1
	body.Size = UDim2.fromScale(1, 1)
	sprite(body, rows, 6)
end
function Art.hero(parent: Frame, _scale: number, _x: number, _y: number)
	figure(parent, knight)
end
function Art.foe(parent: Frame)
	figure(parent, beast)
end

function Art.forest(parent: Frame, height: number)
	local sky = rect(parent, 0, 0, 360, height, rgb(30, 19, 58), 2)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, rgb(21, 13, 48)),
		ColorSequenceKeypoint.new(0.62, rgb(81, 65, 152)),
		ColorSequenceKeypoint.new(1, rgb(24, 23, 53)),
	})
	sky.BackgroundColor3 = Color3.new(1, 1, 1)
	grad.Parent = sky
	for i = 0, 21 do
		local x = (i * 79) % 350
		rect(sky, x, (i * 37) % 85, if i % 3 == 0 then 3 else 1, 2, palette.l, 1)
	end
	for i = 0, 12 do
		local x = i * 31 - 12
		local y = height - 42 - (i * 23 % 47)
		for j = 0, 2 do
			rect(sky, x - j * 6, y + j * 11, 12 + j * 12, 18, rgb(38, 29, 80), 2)
		end
	end
	for _, x in { 0, 35, 298, 342 } do
		rect(sky, x, 0, 23, height, rgb(20, 16, 43), 3)
		for j = 0, 3 do
			rect(sky, x - 26 + j * 5, j * 12, 76 - j * 10, 15, rgb(20, 16, 43), 3)
		end
		rect(sky, x + 5, 45, 4, 55, rgb(46, 34, 82), 4)
	end
	for i = 0, 5 do
		rect(sky, 62 - i * 10, height - 49 + i * 6, 236 + 20 * i, 7, rgb(31, 27, 65), 4)
	end
end

Art.icon = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").UI.ItemPixels).icon
function Art.colorBag(panel: Frame, count: number)
	local color = if count == 48 then rgb(179, 110, 48) elseif count == 36 then rgb(66, 125, 173) else rgb(121, 72, 100)
	for _, f in panel:GetChildren() do
		if f.Name == "Seam" and f:IsA("Frame") then
			f.BackgroundColor3 = color
		end
	end
end
function Art.trim(panel: Frame, width: number, height: number)
	for _, y in { 2, height - 6 } do
		rect(panel, 9, y, width - 18, 4, rgb(121, 72, 100), 2).Name = "Seam"
		for i = 14, width - 14, 15 do
			rect(panel, i, y + 1, 6, 1, rgb(211, 135, 143), 3)
		end
	end
	for _, x in { 8, width - 14 } do
		rect(panel, x, 4, 6, height - 9, rgb(95, 54, 82), 2).Name = "Seam"
		for _, y in { 6, height - 14 } do
			rect(panel, x - 1, y, 8, 7, palette.m, 4)
		end
	end
end
return Art
