--!strict
-- Dynamic-growth binary EventLogCodec (x2 capacity + buffer.copy).
-- Header: 16 bytes. Event record: 20 bytes (stores hpAfter + blockAfter for drift-free replay).

local HEADER_SIZE = 16
local EVENT_SIZE = 20
local INITIAL_CAPACITY = 1024
local CODEC_VERSION = 1

local EventType = table.freeze({
	ItemFire = 1,
	Damage = 2,
	BlockGain = 3,
	Heal = 4,
	Miss = 5,
	StatusApply = 6,
	BerserkEnter = 7,
	LethalSave = 8,
	BattleEnd = 9,
})

local EndReasonCode = table.freeze({
	KO = 1,
	SurviveToWin = 2,
	CompareHPPercent = 3,
	HardCap = 4,
	TimeoutLoss = 5,
})

local EndReasonName: { [number]: "KO" | "SurviveToWin" | "CompareHPPercent" | "HardCap" | "TimeoutLoss" } = {
	[1] = "KO",
	[2] = "SurviveToWin",
	[3] = "CompareHPPercent",
	[4] = "HardCap",
	[5] = "TimeoutLoss",
}

local StatusId = table.freeze({
	Poison = 1,
	Burn = 2,
	Spike = 3,
	Vamp = 4,
	Regen = 5,
	Swift = 6,
	Freeze = 7,
	Dodge = 8,
	Focus = 9,
	Agility = 10,
	HealReduce = 11,
	Seal = 12,
	Stun = 13,
	Bleed = 14,
})

local StatusNameById: { [number]: string } = {
	[1] = "Poison",
	[2] = "Burn",
	[3] = "Spike",
	[4] = "Vamp",
	[5] = "Regen",
	[6] = "Swift",
	[7] = "Freeze",
	[8] = "Dodge",
	[9] = "Focus",
	[10] = "Agility",
	[11] = "HealReduce",
	[12] = "Seal",
	[13] = "Stun",
	[14] = "Bleed",
}

export type DecodedEvent = {
	tick: number,
	eventType: number,
	actorSide: number, -- 1 = Player, 2 = Enemy
	sourceSlot: number, -- 0..48
	flags: number, -- bit0 = crit, bit1 = piercing, bit2 = statusProc
	meta: number, -- StatusId or secondary tag
	value: number,
	hpAfter: number,
	blockAfter: number,
}

export type DecodedReplay = {
	version: number,
	winner: "Player" | "Enemy",
	endReason: "KO" | "SurviveToWin" | "CompareHPPercent" | "HardCap" | "TimeoutLoss",
	berserkEntered: boolean,
	endTick: number,
	seed: number,
	events: { DecodedEvent },
}

export type EventWriter = {
	push: (
		self: EventWriter,
		tick: number,
		eventType: number,
		actorSide: number,
		sourceSlot: number,
		flags: number,
		meta: number,
		value: number,
		hpAfter: number,
		blockAfter: number
	) -> (),
	finalize: (
		self: EventWriter,
		winner: "Player" | "Enemy",
		endTick: number,
		endReason: "KO" | "SurviveToWin" | "CompareHPPercent" | "HardCap" | "TimeoutLoss",
		berserkEntered: boolean
	) -> buffer,
	getEventCount: (self: EventWriter) -> number,
}

local function clampU32(n: number): number
	if n ~= n or n <= 0 then
		return 0
	end
	if n >= 4294967295 then
		return 4294967295
	end
	return math.floor(n)
end

local function clampI32(n: number): number
	if n ~= n then
		return 0
	end
	if n >= 2147483647 then
		return 2147483647
	end
	if n <= -2147483648 then
		return -2147483648
	end
	return math.round(n)
end

local EventLogCodec = {
	EventType = EventType,
	StatusId = StatusId,
	StatusNameById = table.freeze(StatusNameById),
	HEADER_SIZE = HEADER_SIZE,
	EVENT_SIZE = EVENT_SIZE,
}

function EventLogCodec.createWriter(seed: number): EventWriter
	local buf = buffer.create(INITIAL_CAPACITY)
	local capacity = INITIAL_CAPACITY
	local writeOffset = HEADER_SIZE
	local eventCount = 0

	local function ensureCapacity(extraBytes: number)
		if writeOffset + extraBytes <= capacity then
			return
		end
		local newCap = capacity
		while writeOffset + extraBytes > newCap do
			newCap *= 2
		end
		local newBuf = buffer.create(newCap)
		buffer.copy(newBuf, 0, buf, 0, writeOffset)
		buf = newBuf
		capacity = newCap
	end

	local writer = {} :: EventWriter

	function writer.push(
		_self: EventWriter,
		tick: number,
		eventType: number,
		actorSide: number,
		sourceSlot: number,
		flags: number,
		meta: number,
		value: number,
		hpAfter: number,
		blockAfter: number
	)
		ensureCapacity(EVENT_SIZE)
		buffer.writeu16(buf, writeOffset, math.clamp(math.floor(tick), 0, 65535))
		buffer.writeu8(buf, writeOffset + 2, bit32.band(eventType, 0xFF))
		buffer.writeu8(buf, writeOffset + 3, bit32.band(actorSide, 0xFF))
		buffer.writeu8(buf, writeOffset + 4, bit32.band(sourceSlot, 0xFF))
		buffer.writeu8(buf, writeOffset + 5, bit32.band(flags, 0xFF))
		buffer.writeu16(buf, writeOffset + 6, math.clamp(math.floor(meta), 0, 65535))
		buffer.writei32(buf, writeOffset + 8, clampI32(value))
		buffer.writeu32(buf, writeOffset + 12, clampU32(hpAfter))
		buffer.writeu32(buf, writeOffset + 16, clampU32(blockAfter))
		writeOffset += EVENT_SIZE
		eventCount += 1
	end

	function writer.finalize(
		_self: EventWriter,
		winner: "Player" | "Enemy",
		endTick: number,
		endReason: "KO" | "SurviveToWin" | "CompareHPPercent" | "HardCap" | "TimeoutLoss",
		berserkEntered: boolean
	): buffer
		buffer.writeu8(buf, 0, CODEC_VERSION)
		buffer.writeu8(buf, 1, if winner == "Player" then 1 else 2)
		buffer.writeu8(buf, 2, EndReasonCode[endReason] or 1)
		buffer.writeu8(buf, 3, if berserkEntered then 1 else 0)
		buffer.writeu16(buf, 4, math.clamp(math.floor(endTick), 0, 65535))
		buffer.writeu16(buf, 6, 0)
		buffer.writeu32(buf, 8, eventCount)
		buffer.writeu32(buf, 12, bit32.band(math.floor(seed), 0xFFFFFFFF))

		local trimmed = buffer.create(writeOffset)
		buffer.copy(trimmed, 0, buf, 0, writeOffset)
		return trimmed
	end

	function writer.getEventCount(_self: EventWriter): number
		return eventCount
	end

	return writer
end

function EventLogCodec.decode(buf: buffer): DecodedReplay
	local bufLen = buffer.len(buf)
	assert(bufLen >= HEADER_SIZE, "EventLogCodec buffer too small for header")

	local version = buffer.readu8(buf, 0)
	local winnerByte = buffer.readu8(buf, 1)
	local reasonByte = buffer.readu8(buf, 2)
	local headerFlags = buffer.readu8(buf, 3)
	local endTick = buffer.readu16(buf, 4)
	local eventCount = buffer.readu32(buf, 8)
	local seed = buffer.readu32(buf, 12)

	local expectedLen = HEADER_SIZE + eventCount * EVENT_SIZE
	assert(bufLen >= expectedLen, "EventLogCodec buffer truncated")

	local events: { DecodedEvent } = table.create(eventCount)
	local offset = HEADER_SIZE
	for i = 1, eventCount do
		events[i] = {
			tick = buffer.readu16(buf, offset),
			eventType = buffer.readu8(buf, offset + 2),
			actorSide = buffer.readu8(buf, offset + 3),
			sourceSlot = buffer.readu8(buf, offset + 4),
			flags = buffer.readu8(buf, offset + 5),
			meta = buffer.readu16(buf, offset + 6),
			value = buffer.readi32(buf, offset + 8),
			hpAfter = buffer.readu32(buf, offset + 12),
			blockAfter = buffer.readu32(buf, offset + 16),
		}
		offset += EVENT_SIZE
	end

	return {
		version = version,
		winner = if winnerByte == 1 then "Player" else "Enemy",
		endReason = EndReasonName[reasonByte] or "KO",
		berserkEntered = bit32.band(headerFlags, 1) ~= 0,
		endTick = endTick,
		seed = seed,
		events = events,
	}
end

return table.freeze(EventLogCodec)
