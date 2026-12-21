--!strict
-- Chapter 1. Block is an independent starting resource, never a progression penalty.
local Balance = {}
local function stage(
	role: string,
	hp: number,
	atk: number,
	block: number,
	dr: number,
	recommendedAtk: number,
	low: number,
	high: number
)
	return table.freeze({
		role = role,
		hp = hp,
		atk = atk,
		block = block,
		dr = dr,
		recommendedAtk = recommendedAtk,
		low = low,
		high = high,
	})
end
Balance.stages = table.freeze({
	stage("Normal", 1050, 100, 90, 0, 70, 5, 8),
	stage("Counter", 1800, 115, 103, 0, 75, 5, 8),
	stage("Assassin", 2450, 145, 115, 0, 80, 5, 8),
	stage("Swarm", 4800, 110, 128, 0, 85, 8, 12),
	stage("Debuffer", 6000, 130, 140, 0, 90, 8, 12),
	stage("Mini Boss", 14900, 111, 237, 0.04, 96, 15, 20),
	stage("Debuffer", 17300, 205, 166, 0.03, 98, 12, 15),
	stage("Caster", 19600, 155, 178, 0.04, 102, 12, 15),
	stage("Tank", 25800, 12, 191, 0.06, 106, 15, 20),
	stage("Assassin", 31000, 125, 203, 0.07, 110, 15, 20),
	stage("Berserker", 43800, 123, 216, 0.09, 115, 18, 23),
	stage("Boss", 48000, 139, 537, 0.12, 120, 25, 30),
})
function Balance.reduction(round: number, attack: number): number
	local s = Balance.stages[round]
	local gap = math.clamp(1 - attack / s.recommendedAtk, 0, 1)
	return math.min(0.75, s.dr + gap * 1.5)
end
return table.freeze(Balance)
