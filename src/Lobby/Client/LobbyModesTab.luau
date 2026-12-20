--!strict
-- Lobby MODES Tab: 4 Sub-tabs (ARENA | TOWER | DUNG | RANK) with Endless Tower & Codex Sets.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Phase5Catalog = require(Shared.Configs.Phase5Catalog)
local UITheme = require(Shared.UI.UITheme)

local Colors = UITheme.Colors

export type ModeSubTab = "ARENA" | "TOWER" | "DUNG" | "RANK"

export type ModesTabCallbacks = {
	emit: (action: string, arg: any?) -> (),
	rerender: () -> (),
	getSubTab: () -> ModeSubTab,
	setSubTab: (sub: ModeSubTab) -> (),
}

local LobbyModesTab = {}

function LobbyModesTab.Render(container: Frame, state: { [string]: any }, cb: ModesTabCallbacks)
	local profile = state.profile
	local p5 = state.phase5 or {}
	local activeModeSub = cb.getSubTab()

	local subs: { ModeSubTab } = { "ARENA", "TOWER", "DUNG", "RANK" }
	for i = 1, #subs do
		local sub = subs[i]
		local active = activeModeSub == sub
		UITheme.makeButton(
			container,
			"MSub_" .. sub,
			sub,
			10 + (i - 1) * 87,
			8,
			80,
			28,
			if active then "TabActive" else "SecondaryStone",
			9,
			function()
				cb.setSubTab(sub)
				cb.rerender()
			end
		)
	end

	if activeModeSub == "ARENA" then
		local hdr = UITheme.makePanel(container, "ArenaHdr", 10, 44, 340, 44, Colors.Gold, Colors.Card, 2)
		UITheme.makeLabel(
			hdr,
			"Info",
			string.format(
				"ELO: %d  |  Tokens: %d  |  Tickets: %d",
				profile.arenaRating,
				profile.arenaTokens,
				profile.arenaTickets
			),
			8,
			4,
			324,
			18,
			9,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			3,
			true
		)
		local lastMsg = p5.arenaLastResult or "Server-Minted Snapshots (Packed 15-20/key)"
		UITheme.makeLabel(hdr, "Sub", lastMsg, 8, 22, 324, 18, 8, Colors.Cyan, Enum.TextXAlignment.Center, 3)

		local opps = p5.arenaOpponents or {}
		for i = 1, math.min(3, #opps) do
			local opp = opps[i]
			local card = UITheme.makePanel(
				container,
				"Opp_" .. tostring(i),
				10,
				96 + (i - 1) * 64,
				340,
				56,
				Colors.Line,
				Colors.Card,
				2
			)
			UITheme.makeLabel(
				card,
				"N",
				string.format("%s [%s]", opp.displayName, opp.heroId),
				8,
				8,
				220,
				18,
				10,
				Colors.Text,
				Enum.TextXAlignment.Left,
				3
			)
			UITheme.makeLabel(
				card,
				"S",
				string.format("ELO %d  |  CP %s", opp.rating, UITheme.formatCompact(opp.cp)),
				8,
				28,
				220,
				18,
				9,
				Colors.Muted,
				Enum.TextXAlignment.Left,
				3
			)
			UITheme.makeButton(card, "Fight", "FIGHT", 244, 12, 86, 32, "PrimaryGold", 10, function()
				cb.emit("FightArena", opp.snapshotId)
			end, 4)
		end

		local shopBox = UITheme.makePanel(container, "ArenaShop", 10, 294, 340, 212, Colors.Line, Colors.BgDeep, 2)
		UITheme.makeLabel(shopBox, "T", "ARENA SHOP", 8, 4, 324, 18, 9, Colors.Gold, Enum.TextXAlignment.Left, 3, true)
		for i = 1, #Phase5Catalog.ArenaShop do
			local item = Phase5Catalog.ArenaShop[i]
			local ry = 26 + (i - 1) * 36
			UITheme.makeLabel(
				shopBox,
				"L_" .. item.id,
				item.name,
				8,
				ry + 6,
				190,
				20,
				9,
				Colors.Text,
				Enum.TextXAlignment.Left,
				3
			)
			UITheme.makeButton(
				shopBox,
				"B_" .. item.id,
				string.format("%d TOK", item.costTokens),
				224,
				ry + 2,
				106,
				28,
				"SecondaryStone",
				8,
				function()
					cb.emit("BuyArenaShop", item.id)
				end,
				4
			)
		end
	elseif activeModeSub == "TOWER" then
		local curFloor = math.min(profile.towerFloor, Phase5Catalog.TOWER_TOTAL_FLOORS)
		local floorCfg = Phase5Catalog.getFloorConfig(curFloor)
		local banner = UITheme.makePanel(container, "TowerCard", 10, 44, 340, 178, Colors.Gold, Colors.Card, 2)
		UITheme.makeLabel(
			banner,
			"Title",
			string.format("TOWER OF TRIALS  F%d / %d", profile.towerFloor - 1, Phase5Catalog.TOWER_TOTAL_FLOORS),
			10,
			8,
			320,
			22,
			12,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			3,
			true
		)
		UITheme.makeLabel(
			banner,
			"Rules",
			"RULES: NO SHOP  |  NO PET ACTIVE  |  BOSS x-10 = +10 TIX",
			10,
			32,
			320,
			16,
			8,
			Colors.Red,
			Enum.TextXAlignment.Center,
			3
		)
		UITheme.makeLabel(
			banner,
			"Foe",
			string.format(
				"Next: %s%s\nHP %s | ATK %s | BLK %s",
				floorCfg.enemyName,
				if floorCfg.isBoss then " [BOSS]" else "",
				UITheme.formatCompact(floorCfg.maxHp),
				UITheme.formatCompact(floorCfg.totalAtk),
				UITheme.formatCompact(floorCfg.initialBlock)
			),
			10,
			54,
			320,
			38,
			9,
			Colors.Text,
			Enum.TextXAlignment.Center,
			3
		)
		UITheme.makeLabel(
			banner,
			"Tix",
			string.format("Tickets: %d (Daily cap 10, overflow allowed)", profile.towerTickets),
			10,
			96,
			320,
			18,
			9,
			Colors.Cyan,
			Enum.TextXAlignment.Center,
			3
		)
		UITheme.makeButton(banner, "GoTower", "CHALLENGE FLOOR", 16, 122, 152, 42, "PrimaryGold", 10, function()
			cb.emit("ChallengeTower")
		end, 4)
		UITheme.makeButton(
			banner,
			"GoEndless",
			string.format("ENDLESS F%d", profile.endlessFloor or 1),
			176,
			122,
			148,
			42,
			"AccentPurple",
			10,
			function()
				cb.emit("ChallengeEndless")
			end,
			4
		)

		local rushBox = UITheme.makePanel(container, "RushBox", 10, 234, 340, 190, Colors.Line, Colors.BgDeep, 2)
		UITheme.makeLabel(
			rushBox,
			"RH",
			"LIMITED RUSH EVENTS",
			10,
			6,
			320,
			18,
			10,
			Colors.Green,
			Enum.TextXAlignment.Left,
			3,
			true
		)
		for i = 1, #Phase5Catalog.RushMilestones do
			local ms = Phase5Catalog.RushMilestones[i]
			local pts = profile.rushPoints[ms.rushId] or 0
			local claimed = profile.claimedRushMilestones[ms.id] == true
			local ry = 32 + (i - 1) * 50
			local card = UITheme.makePanel(rushBox, "RM_" .. ms.id, 8, ry, 324, 42, Colors.Line, Colors.Card, 3)
			UITheme.makeLabel(
				card,
				"L",
				string.format(
					"%s (%d/%d)\n+%dG +%dCG +%d Seal",
					ms.name,
					pts,
					ms.pointsRequired,
					ms.gems,
					ms.classGems,
					ms.sealStones
				),
				8,
				4,
				212,
				34,
				8,
				Colors.Text,
				Enum.TextXAlignment.Left,
				4
			)
			UITheme.makeButton(
				card,
				"C",
				if claimed then "CLAIMED" else "CLAIM",
				230,
				9,
				86,
				24,
				if claimed then "TabIdle" else "AccentPurple",
				8,
				function()
					if not claimed then
						cb.emit("ClaimRushMilestone", ms.id)
					end
				end,
				4
			)
		end
	elseif activeModeSub == "DUNG" then
		UITheme.makeLabel(
			container,
			"DH",
			"DAILY DUNGEONS (2/DAY)",
			10,
			42,
			340,
			18,
			10,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			3,
			true
		)
		for i = 1, #Phase5Catalog.DailyDungeons do
			local d = Phase5Catalog.DailyDungeons[i]
			local left = profile.dungeonEntries[d.id] or 0
			local cleared = profile.dungeonCleared[d.id] or 0
			local card =
				UITheme.makePanel(container, "DG_" .. d.id, 10, 64 + (i - 1) * 54, 340, 48, Colors.Line, Colors.Card, 2)
			UITheme.makeLabel(
				card,
				"T",
				string.format("%s (S%d)  |  Left: %d/%d", d.name, cleared, left, d.dailyAttempts),
				8,
				4,
				230,
				18,
				9,
				Colors.Text,
				Enum.TextXAlignment.Left,
				3
			)
			UITheme.makeLabel(card, "D", d.desc, 8, 24, 230, 18, 8, Colors.Muted, Enum.TextXAlignment.Left, 3)
			UITheme.makeButton(
				card,
				"Run",
				"RUN",
				252,
				10,
				78,
				28,
				if left > 0 then "PrimaryGold" else "TabIdle",
				9,
				function()
					cb.emit("RunDungeon", d.id)
				end,
				4
			)
		end

		local codexBox = UITheme.makePanel(container, "CodexSets", 10, 234, 340, 274, Colors.Line, Colors.BgDeep, 2)
		UITheme.makeLabel(
			codexBox,
			"CT",
			"CODEX SET REWARDS",
			8,
			6,
			324,
			18,
			10,
			Colors.Cyan,
			Enum.TextXAlignment.Left,
			3,
			true
		)
		for i = 1, #Phase5Catalog.CodexSets do
			local s = Phase5Catalog.CodexSets[i]
			local found = 0
			for k = 1, #s.itemIds do
				if profile.discoveredCodexIds[s.itemIds[k]] then
					found += 1
				end
			end
			local claimed = profile.claimedCodexSets[s.id] == true
			local ready = found >= #s.itemIds and not claimed
			local ry = 28 + (i - 1) * 48
			local card = UITheme.makePanel(
				codexBox,
				"CS_" .. s.id,
				8,
				ry,
				324,
				42,
				if ready then Colors.Gold else Colors.Line,
				Colors.Card,
				3
			)
			UITheme.makeLabel(
				card,
				"L",
				string.format(
					"%s (%d/%d)\n+%d Gems | +%d%% ATK +%d%% HP",
					s.name,
					found,
					#s.itemIds,
					s.rewardGems,
					s.bonusPctAtk,
					s.bonusPctHp
				),
				8,
				4,
				220,
				34,
				8,
				Colors.Text,
				Enum.TextXAlignment.Left,
				4
			)
			UITheme.makeButton(
				card,
				"Claim",
				if claimed then "CLAIMED" elseif ready then "CLAIM" else "LOCKED",
				234,
				9,
				82,
				24,
				if ready then "PrimaryGold" else "SecondaryStone",
				8,
				function()
					if ready then
						cb.emit("ClaimCodexSet", s.id)
					end
				end,
				4
			)
		end
	else
		UITheme.makeLabel(
			container,
			"RH",
			"FIRST CLEAR RANKINGS (Top 100 Inspect)",
			10,
			42,
			340,
			18,
			10,
			Colors.Gold,
			Enum.TextXAlignment.Center,
			3,
			true
		)
		local list = p5.rankings or {}
		local y = 66
		for i = 1, math.min(6, #list) do
			local r = list[i]
			local card =
				UITheme.makePanel(container, "Rk_" .. tostring(r.userId), 10, y, 340, 44, Colors.Line, Colors.Card, 2)
			UITheme.makeLabel(
				card,
				"L",
				string.format(
					"#%d %s  [%s]\nCh.%d R%d | Tower F%d | CP %s",
					i,
					r.displayName,
					r.heroId,
					r.bestChapter,
					r.bestRound,
					r.towerFloor,
					UITheme.formatCompact(r.cp)
				),
				8,
				4,
				238,
				36,
				8,
				Colors.Text,
				Enum.TextXAlignment.Left,
				3
			)
			UITheme.makeButton(card, "Insp", "INSPECT", 252, 8, 78, 28, "SecondaryStone", 8, function()
				cb.emit("InspectRanker", r.userId)
			end, 4)
			y += 48
		end

		local insp = p5.inspectedRanker
		local iBox = UITheme.makePanel(
			container,
			"InspectPanel",
			10,
			366,
			340,
			120,
			if insp ~= nil then Colors.Gold else Colors.Line,
			Colors.BgDeep,
			2
		)
		if insp == nil then
			UITheme.makeLabel(
				iBox,
				"Empty",
				"Tap INSPECT on any ranked player.",
				10,
				46,
				320,
				28,
				9,
				Colors.Muted,
				Enum.TextXAlignment.Center,
				3
			)
		else
			UITheme.makeLabel(
				iBox,
				"Name",
				string.format("INSPECT: %s", insp.displayName),
				10,
				10,
				320,
				22,
				11,
				Colors.Gold,
				Enum.TextXAlignment.Center,
				3,
				true
			)
			UITheme.makeLabel(
				iBox,
				"Detail",
				string.format(
					"Hero: %s\nBest Clear: Chapter %d - Round %d\nTower Floor: %d  |  CP: %s\n(Read-Only Snapshot)",
					insp.heroId,
					insp.bestChapter,
					insp.bestRound,
					insp.towerFloor,
					UITheme.formatCompact(insp.cp)
				),
				10,
				38,
				320,
				70,
				9,
				Colors.Text,
				Enum.TextXAlignment.Center,
				3
			)
		end
	end
end

return LobbyModesTab
