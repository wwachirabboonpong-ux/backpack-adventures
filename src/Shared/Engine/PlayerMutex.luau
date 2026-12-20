--!strict
-- One owner per player, including callbacks which yield during saves.
local owners: { [any]: boolean } = {}
local PlayerMutex = {}
function PlayerMutex.run(player: any, callback: () -> any): any
	if owners[player] then
		return false
	end
	owners[player] = true
	local ok, result = pcall(callback)
	owners[player] = nil
	if not ok then
		warn("[PlayerMutex]", result)
		return false
	end
	return if result == nil then true else result
end
return table.freeze(PlayerMutex)
