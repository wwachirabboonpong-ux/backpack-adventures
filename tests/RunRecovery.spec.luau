--!strict
-- Exercise the production server modules with in-memory Roblox services.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local security = require("../src/Shared/Engine/HandoffSecurity")
local profile = require("../src/Shared/Engine/ProfileMigrations").createDefaultProfile(1000)
local checks = 0
local function check(value: boolean, label: string)
	assert(value, label)
	checks += 1
end

local data: any = {}
local failures, attempts = 0, 0
local saveOk = true
local store = {}
function store:GetAsync(key: string)
	return data[key]
end
function store:SetAsync(key: string, value: any)
	data[key] = table.clone(value)
end
function store:RemoveAsync(key: string)
	data[key] = nil
end
function store:UpdateAsync(key: string, fn: any)
	if key == "rew_7" then
		attempts += 1
		if failures > 0 then
			failures -= 1
			error("Injected write failure")
		end
	end
	local result = fn(data[key])
	if result ~= nil then
		self:SetAsync(key, result)
	end
	return result
end

local function sharedFolder(name: string)
	return setmetatable({}, {
		__index = function(_, module)
			return "../src/Shared/" .. name .. "/" .. module
		end,
	})
end
local engine: any = sharedFolder("Engine")
engine.HandoffSecurity = table.clone(security)
engine.HandoffSecurity.resolveBridgeMode = function()
	return "Live"
end
local shared = {
	Engine = engine,
	Types = sharedFolder("Types"),
	Configs = sharedFolder("Configs"),
	Constants = require("../src/Shared/Constants"),
}
shared.Configs.Deployment = {
	Lobby = 1,
	SubPlace = 2,
	ready = function()
		return true
	end,
	key = function(id)
		return "u_" .. id
	end,
}
local services: any = {
	ServerScriptService = {
		WaitForChild = function()
			return {
				New = function()
					return {
						MessageAsync = function(_, key, entry)
							assert(key == "u_7")
							return store:UpdateAsync("rew_7", function(list)
								list = list or {}
								if #list >= 10 then
									return nil
								end
								table.insert(list, entry)
								return list
							end) ~= nil
						end,
					}
				end,
			}
		end,
	},
	ReplicatedStorage = {
		WaitForChild = function()
			return shared
		end,
	},
	RunService = {
		IsStudio = function()
			return false
		end,
	},
	MemoryStoreService = {
		GetSortedMap = function()
			return store
		end,
	},
	DataStoreService = {
		GetDataStore = function()
			return store
		end,
	},
	HttpService = {
		GenerateGUID = function()
			return "resume"
		end,
	},
	TeleportService = { TeleportAsync = function() end },
}
local siblings = {
	SimulationQueue = {},
	AnalyticsHelper = { LogRunStart = function() end },
	KillSwitchService = {
		IsDisabled = function()
			return false
		end,
	},
	ProfileManager = {
		GetProfile = function()
			return profile
		end,
		IsReadOnly = function()
			return false
		end,
		ApplyMatchRewardMessage = function(_, id, delta)
			return security.applyMatchRewardTransactional(profile, id, delta, function()
				return saveOk
			end)
		end,
	},
}
local function loadServer(path: string): any
	return luau.load(fs.readFile("src/" .. path .. ".luau"), {
		debugName = path,
		injectGlobals = true,
		environment = {
			game = {
				GameId = 1,
				PlaceId = 2,
				GetService = function(_, name)
					return services[name]
				end,
			},
			script = { Parent = siblings },
			require = function(module)
				if type(module) == "string" then
					return require(module)
				end
				return module
			end,
			task = { wait = function() end },
			Instance = {
				new = function()
					return { SetTeleportData = function() end }
				end,
			},
		},
	})()
end
local runs = loadServer("SubPlace/Server/RunSessionService")
local tokens = loadServer("SubPlace/Server/MatchTokenHandler")
local lobby = loadServer("Lobby/Server/MatchHandoffService")
local player = {
	UserId = 7,
	GetJoinData = function()
		return { TeleportData = { MatchToken = "mt_resume" } }
	end,
}
local session = runs.StartNewRun(player, { token = "first", isPractice = true })
session.nextUidCounter = 104
session.rng:nextInt()
local cp = runs.ExportCheckpoint(player)
check(cp.isPractice == true, "practice exported")
data.run_7 = cp
local energy = profile.energy
lobby.CheckRecoveryOnJoin(player)
check(lobby.ResumeActiveRun(player), "resume accepted")
check(data.mt_resume.isPractice == true and profile.energy == energy, "practice retained at handoff")
local ok, snapshot = tokens.VerifyAndConsume(player)
check(ok, "verified resume")
local resumed = runs.StartNewRun(player, snapshot)
check(resumed.isPractice and resumed.matchToken == "first", "stable identity")
check(resumed.nextUidCounter == 104, "sold UIDs stay retired")
check(security.restoreUidCounter({ items = { { uid = "it_501" } } } :: any) == 501, "legacy high UID")
for _ = 1, 8 do
	check(session.rng:nextInt() == resumed.rng:nextInt(), "exact RNG continuation")
end
tokens.SaveFullCheckpoint(player, runs.ExportCheckpoint(player))
failures = 3
check(not tokens.FinalizeRunAndReturn(player, "Victory", 12, 0), "delivery failed")
check(attempts == 3 and data.run_7.pendingOutcome == "Victory", "retry and retain")
check(tokens.GetVerifiedSnapshot(player) ~= nil, "token retained")
local coins = profile.coins
saveOk = false
lobby.CheckRecoveryOnJoin(player)
check(data.run_7 ~= nil and profile.coins == coins, "failed lobby save retains result")
saveOk = true
lobby.CheckRecoveryOnJoin(player)
check(data.run_7 == nil and profile.coins == coins and profile.energy == energy, "practice settlement")
tokens.ReleaseInMemoryOnly(player)

for _, mode in { "practice", "legacy", "paid", "later" } do
	local run = table.clone(cp)
	run.matchId = mode
	run.isPractice = if mode == "legacy" then nil else mode == "practice"
	run.round = if mode == "later" then 2 else 1
	data.run_7 = run
	lobby.CheckRecoveryOnJoin(player)
	local before = profile.energy
	check(lobby.SettleRecovery(player), "abandon " .. mode)
	check(profile.energy == before + (if mode == "paid" then 3 else 0), "refund " .. mode)
	check(not lobby.SettleRecovery(player), "no second refund")
end

data.mt_resume = { token = "mt_resume", userId = 7, status = "PENDING", isPractice = false }
local _, paid = tokens.VerifyAndConsume(player)
runs.StartNewRun(player, paid)
tokens.SaveFullCheckpoint(player, runs.ExportCheckpoint(player))
failures = 1
check(tokens.FinalizeRunAndReturn(player, "Victory", 12, 0), "transient retry succeeds")
check(data.run_7.pendingOutcome == "Victory" and #data.rew_7 == 1, "retain until Lobby confirms")
local entry = data.rew_7[1]
saveOk = false
check(lobby.DrainRewardInbox(player) == 0 and #data.rew_7 == 1, "unsaved reward stays")
saveOk = true
check(lobby.DrainRewardInbox(player) == 1 and #data.rew_7 == 0, "persist empty inbox")
check(profile.coins == coins + entry.rewardDelta.coins, "reward credited")
data.rew_7 = { entry }
check(lobby.DrainRewardInbox(player) == 0 and #data.rew_7 == 0, "duplicate pruned")
check(profile.coins == coins + entry.rewardDelta.coins, "exactly once")
lobby.CheckRecoveryOnJoin(player)
check(data.run_7 == nil, "Lobby clears acknowledged checkpoint")
local kept = security.pruneInbox({ entry, { matchId = "new" } }, { [entry.matchId] = true })
check(kept ~= nil and #kept == 1 and kept[1].matchId == "new", "concurrent arrival preserved")

-- A paid run that ends while the inbox is full must not evict another reward.
data.mt_resume = { token = "mt_resume", userId = 7, status = "PENDING", isPractice = false }
data.mt_resume.token = "mt_resume"
local _, final = tokens.VerifyAndConsume(player)
final.token = "paid-final"
runs.StartNewRun(player, final)
tokens.SaveFullCheckpoint(player, runs.ExportCheckpoint(player))
data.rew_7 = table.create(10, { matchId = "other" })
check(not tokens.FinalizeRunAndReturn(player, "Victory", 12, 100), "full inbox retains run")
check(#data.rew_7 == 10 and data.rew_7[1].matchId == "other", "no eviction")
tokens.SaveFullCheckpoint(player, runs.ExportCheckpoint(player))
check(data.run_7.pendingOutcome == "Victory", "late checkpoint cannot reopen completed run")
data.rew_7 = {}
local before = profile.coins
local result = table.clone(data.run_7)
saveOk = false
lobby.CheckRecoveryOnJoin(player)
check(data.run_7 ~= nil and profile.coins == before, "paid rollback")
saveOk = true
lobby.CheckRecoveryOnJoin(player)
check(data.run_7 == nil and profile.coins == before + 900, "paid checkpoint settled")
data.run_7 = result
lobby.CheckRecoveryOnJoin(player)
check(data.run_7 == nil and profile.coins == before + 900, "stale checkpoint not credited twice")
-- Exercise the actual ProfileManager with a deterministic ProfileStore service double.
tokens.ReleaseInMemoryOnly(player)
runs.RemoveSession(player)
local function signal()
	local callbacks: { [any]: boolean } = {}
	return {
		Connect = function(_, fn)
			callbacks[fn] = true
			return {
				Disconnect = function()
					callbacks[fn] = nil
				end,
			}
		end,
		Fire = function(_, arg)
			for fn in callbacks do
				fn(arg)
			end
		end,
	}
end
local sessionStore: any =
	{ Data = {}, active = true, OnSave = signal(), OnAfterSave = signal(), OnSessionEnd = signal() }
function sessionStore:IsActive()
	return self.active
end
function sessionStore:AddUserId(id)
	self.owner = id
end
function sessionStore:Save()
	if self.fail then
		error("save failure")
	end
	self.OnSave:Fire()
	self.OnAfterSave:Fire(self.Data)
end
function sessionStore:MessageHandler(handler)
	self.receive = handler
end
function sessionStore:EndSession()
	self.active = false
	self.OnSessionEnd:Fire()
end
local api: any = { IsCriticalState = false }
api.New = function()
	return {
		StartSessionAsync = function(_, key)
			assert(key == "u_7")
			return sessionStore
		end,
	}
end
services.ServerScriptService.WaitForChild = function()
	return api
end
local manager = loadServer("Lobby/Server/ProfileManager")
player.Name = "Runner"
player.Parent = true
local legacy = require("../src/Shared/Engine/ProfileMigrations").createDefaultProfile(os.time())
legacy.coins = 9876
data.u_7 = { data = legacy }
local loaded = manager.LoadProfile(player)
check(loaded.coins == 9876 and sessionStore.owner == 7, "legacy profile imported")
check(manager.SaveImmediate(player, true), "acknowledged revision")
local codec = require("../src/Shared/Engine/ProfileCodec")
check(sessionStore.Data.p.c == 9876 and codec.unpack(sessionStore.Data.p).coins == 9876, "short-key round trip")
sessionStore.fail = true
check(not manager.SaveImmediate(player, true), "unconfirmed revision")
sessionStore.fail = false
api.IsCriticalState = true
check(manager.IsReadOnly(player) and not manager.SaveImmediate(player, true), "critical mode")
api.IsCriticalState = false
siblings.ProfileManager = manager
local bridge = loadServer("Lobby/Server/MatchHandoffService")
local originalEnergy = loaded.energy
local prep = require("../src/Shared/Engine/StagePrep")
local draft = prep.draft(loaded, 1)
draft.supplies = { "red_flask", "iron_dagger", "thorn_fang" }
check(not bridge.ConfirmStage(player, draft) and loaded.energy == originalEnergy, "reject over-budget before charge")
draft.supplies = { "red_flask", "iron_dagger" }
check(bridge.ConfirmStage(player, draft) and loaded.energy == originalEnergy - 5, "paid handoff")
local issued = data.mt_resume
check(issued.loadout.supplies[2] == "iron_dagger", "confirmed supplies in snapshot")
check(issued.loadout.heroId == "fighter" and issued.loadout.powers.mimic, "snapshot from Lobby")
local wrong = { UserId = 88, GetJoinData = player.GetJoinData }
check(not tokens.VerifyAndConsume(wrong), "wrong identity denied")
local accepted, verified = tokens.VerifyAndConsume(player)
check(accepted and not tokens.VerifyAndConsume(player), "one-use token")
local active = runs.StartNewRun(player, verified)
check(active.items[1].isPermanentGear and active.items[2].isPermanentGear, "gear mapped")
tokens.SaveFullCheckpoint(player, runs.ExportCheckpoint(player))
tokens.PersistAllOnClose()
check(data.run_7.loadout.totalAtk == issued.baseTotalAtk, "shutdown snapshot")
tokens.ReleaseInMemoryOnly(player)
runs.RemoveSession(player)
check(bridge.CheckRecoveryOnJoin(player) ~= nil, "disconnect recovery")
local paidEnergy = loaded.energy
check(bridge.ResumeActiveRun(player) and loaded.energy == paidEnergy, "resume free")
local success, resume = tokens.VerifyAndConsume(player)
check(success and resume.resumeState.loadout.heroId == "fighter", "verified recovery")
siblings.SimulationQueue.Enqueue = function(job)
	job()
end
siblings.AnalyticsHelper.LogBattleComplete = function() end
siblings.AnalyticsHelper.LogRunEnded = function() end
siblings.AnalyticsHelper.LogFirstMerge = function() end
active = runs.StartNewRun(player, resume)
check(
	#active.items == 8 and active.items[7].configId == "red_flask" and active.items[8].actualPaidPrice == 0,
	"supplies restored once"
)
active.loadout.powers.phoenix = true
check(runs.ArmPhoenix(player) and active.petEnergy == 2 and not runs.ArmPhoenix(player), "Phoenix cost once")
local replay: any = nil
check(
	runs.RequestBattle(player, function(payload)
		replay = payload
	end),
	"simulate round"
)
check(
	replay and replay.playerStats.totalAtk == issued.baseTotalAtk and not active.phoenixArmed,
	"snapshot drives replay"
)
check(runs.SellItem(player, active.items[1].uid) and #loaded.gearInventory == 2, "sale only changes run")
-- Boost this test fixture after verifying the unmodified opening battle.
-- Exercise the actual chapter progression and victory callback without a balance dependency.
active.baseMaxHp = 1000000
active.baseTotalAtk = 100000
active.bonusCritChance = 1
for _ = 1, 15 do
	if active.phase ~= "Prep" then
		break
	end
	check(
		runs.RequestBattle(player, function(payload)
			replay = payload
		end),
		"advance chapter"
	)
end
check(active.phase == "Victory" and active.round == 12 and replay.round == 12, "chapter victory")
tokens.SaveFullCheckpoint(player, runs.ExportCheckpoint(player))
data.rew_7 = {}
check(tokens.FinalizeRunAndReturn(player, active.phase, active.round, active.reviveGemsSpent), "ProfileStore delivery")
local delivery = data.rew_7[1]
local acknowledgements = 0
local function ack()
	acknowledgements += 1
end
sessionStore.receive({ userId = 88, matchId = "bad", rewardDelta = { coins = 1 } }, ack)
check(acknowledgements == 0, "wrong recipient")
local initialCoins = loaded.coins
sessionStore.receive(delivery, ack)
sessionStore.receive(delivery, ack)
check(
	loaded.coins == initialCoins + 900 and acknowledgements == 2,
	"redelivery acknowledged once per message, credited once"
)
data.rew_7 = {}
bridge.CheckRecoveryOnJoin(player)
check(data.run_7 == nil and loaded.coins == initialCoins + 900, "settlement reconciliation")
bridge.Forget(player)
services.HttpService.GenerateGUID = function()
	return "second"
end
local balance = loaded.energy
check(bridge.StartRun(player, 1), "second handoff")
check(bridge.CancelDeparture(player, "mt_second") and loaded.energy == balance, "failed teleport refunded")
check(not bridge.CancelDeparture(player, "mt_second") and loaded.energy == balance, "failure callback idempotent")
manager.SaveAllOnShutdown()
check(not sessionStore.active and manager.GetProfile(player) == nil, "Lobby shutdown")
print(string.format("[RunRecovery.spec] ALL %d CHECKS PASSED", checks))
