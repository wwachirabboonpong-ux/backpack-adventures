--!strict
-- Configure both IDs from the same experience. Set public SubPlace capacity to 20 in Creator Dashboard.
local Deployment = {
	Lobby = 102715763235942,
	SubPlace = 129166287070487,
	TargetPlayers = 20,
	Store = "OvergearedHero_ProfileStore_v1",
}
function Deployment.key(userId: number): string
	return "u_" .. tostring(userId)
end
function Deployment.ready(): boolean
	return Deployment.Lobby > 0 and Deployment.SubPlace > 0 and Deployment.Lobby ~= Deployment.SubPlace
end
return table.freeze(Deployment)
