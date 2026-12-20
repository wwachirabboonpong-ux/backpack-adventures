--!strict
-- Deterministic Xorshift32 PRNG using bit32 (Server-only, Lune & Studio identical).

export type Rng = {
	getState: (self: Rng) -> number,
	nextInt: (self: Rng) -> number,
	nextFloat: (self: Rng) -> number,
	chance: (self: Rng, probability: number) -> boolean,
}

local DeterministicRng = {}

function DeterministicRng.new(seed: number): Rng
	local state = bit32.band(math.floor(seed), 0xFFFFFFFF)
	if state == 0 then
		state = 0x9E3779B9
	end

	local self = {} :: Rng

	function self.getState(_self: Rng): number
		return state
	end

	function self.nextInt(_self: Rng): number
		local x = state
		x = bit32.bxor(x, bit32.lshift(x, 13))
		x = bit32.bxor(x, bit32.rshift(x, 17))
		x = bit32.bxor(x, bit32.lshift(x, 5))
		state = bit32.band(x, 0xFFFFFFFF)
		return state
	end

	function self.nextFloat(s: Rng): number
		return s:nextInt() / 4294967296
	end

	function self.chance(s: Rng, probability: number): boolean
		if probability <= 0 then
			return false
		end
		if probability >= 1 then
			return true
		end
		return s:nextFloat() < probability
	end

	return self
end

return table.freeze(DeterministicRng)
