--!strict
-- Admin QA Console (strictly gated to AdminUserIds or RunService:IsStudio()).
-- Commands via chat:
--   /giveitem <configId>
--   /setgold <amount>
--   /skipround <1..12>

local RunService = game:GetService("RunService")

local ADMIN_USER_IDS: { [number]: boolean } = {}

local AdminQAConsole = {}

local function isAuthorized(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	return ADMIN_USER_IDS[player.UserId] == true
end

function AdminQAConsole.BindPlayer(
	player: Player,
	handlers: {
		giveItem: (Player, string) -> (boolean, string?),
		setGold: (Player, number) -> (boolean, string?),
		skipRound: (Player, number) -> (boolean, string?),
		onSync: (Player) -> (),
	}
)
	if not isAuthorized(player) then
		return
	end
	player.Chatted:Connect(function(rawMsg: string)
		local msg = string.gsub(rawMsg, "^%s+", "")
		if string.sub(msg, 1, 1) ~= "/" then
			return
		end
		local parts = string.split(msg, " ")
		local cmd = string.lower(parts[1] or "")
		local arg = parts[2]

		if cmd == "/giveitem" and arg ~= nil and arg ~= "" then
			local ok, err = handlers.giveItem(player, arg)
			print(string.format("[AdminQA] /giveitem %s -> ok=%s err=%s", arg, tostring(ok), tostring(err)))
			handlers.onSync(player)
		elseif cmd == "/setgold" and arg ~= nil then
			local val = tonumber(arg)
			if val ~= nil then
				local ok, err = handlers.setGold(player, math.floor(val))
				print(
					string.format("[AdminQA] /setgold %d -> ok=%s err=%s", math.floor(val), tostring(ok), tostring(err))
				)
				handlers.onSync(player)
			end
		elseif cmd == "/skipround" and arg ~= nil then
			local r = tonumber(arg)
			if r ~= nil then
				local ok, err = handlers.skipRound(player, math.floor(r))
				print(
					string.format("[AdminQA] /skipround %d -> ok=%s err=%s", math.floor(r), tostring(ok), tostring(err))
				)
				handlers.onSync(player)
			end
		end
	end)
end

return AdminQAConsole
