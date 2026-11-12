--!strict
-- Constants: runtime constants facade shared by server and client.
--
-- From DesignTables (design/tables/*.csv, overridable by the design sheets):
--   MAX_LEVEL, LEVEL_GROWTH_MULT, GOLD_MULT  <- MVP-成长公式-给工程.csv
--   LEVEL_COST_FACTOR, upgradeCost, upgradeCumulative <- MVP-upgrade-costs.csv
--   Level cap and per-level attack multiplier come from the growth csv.
--   The old linear +8% step is gone.
-- Hardcoded in this file (economy figures, NOT read from csv; change in code):
--   base upgrade/display tables (§7.1b), rarity upgrade multipliers,
--   stage/clear gold (G1+S1), first-time discount, offline caps, starter
--   resources, match/wave tuning, and debug flags.

local DesignTables
if script ~= nil then
	DesignTables = require(script.Parent.DesignTables)
else
	DesignTables = require("./DesignTables")
end

local growth = DesignTables.growth()
local upgrade = DesignTables.upgrade()
if upgrade.max_level ~= growth.max_level then
	error(
		"upgrade csv covers level "
			.. tostring(upgrade.max_level)
			.. " but the growth csv max_level is "
			.. tostring(growth.max_level)
	)
end

-- Upgrade cost multiplier by pet rarity (hardcoded), applied before the round-to-10 step.
local RARITY_UPGRADE_MULT: { [string]: number } = {
	Common = 1.0,
	Rare = 1.2,
	Epic = 1.5,
	Legendary = 2.0,
}

-- Gold for clearing stage n: base * (1 + growth * (n - 1)). Coins; hardcoded G1+S1 口径.
local STAGE_GOLD_BASE = 189
local STAGE_GOLD_GROWTH = 0.15

-- Base upgrade price by TARGET level (spec 7.1b). Old 500/800/1280/2050 abandoned.
local BASE_UPGRADE_COST: { [number]: number } = { [2] = 800, [3] = 1300, [4] = 2000, [5] = 3200 }
local BASE_MAX_LEVEL = 5
-- Display multipliers for Lv1..5. Offline settlement uses the caller-supplied rate, not this table.
local BASE_DISPLAY_MULT: { [number]: number } = { [1] = 1.0, [2] = 1.10, [3] = 1.25, [4] = 1.40, [5] = 1.60 }

-- E-PACE-B-01 (节奏 B'): short early waves, longer back half. No forced settle.
-- Each row is { fromWave, value }; the last row whose fromWave <= wave wins.
local SPAWN_INTERVAL_BY_WAVE: { { number } } = { { 1, 1.0 }, { 4, 1.2 } }
local WAVE_GAP_SEC: { { number } } = { { 1, 10 }, { 3, 15 }, { 4, 30 } }
local CLEAR_MIN_SEC: { { number } } = { { 1, 8 }, { 3, 12 }, { 4, 24 } }

local function lookupByWave(rows: { { number } }, wave: number): number
	local value = rows[1][2]
	for _, row in rows do
		if wave >= row[1] then
			value = row[2]
		end
	end
	return value
end

return {
	-- Base upgrade price in coins by target level, §7.1b. Hardcoded.
	BASE_UPGRADE_COST = BASE_UPGRADE_COST,
	-- Base level cap. Hardcoded.
	BASE_MAX_LEVEL = BASE_MAX_LEVEL,
	-- Base display multiplier by level (unitless), §7.1b. Hardcoded.
	BASE_DISPLAY_MULT = BASE_DISPLAY_MULT,
	-- First base upgrade and first trait fuse each cost this once stats.matches reaches the threshold.
	FIRST_DISCOUNT_COINS = 300,
	FIRST_DISCOUNT_MATCHES = 14,
	-- Original trait fuse coin cost.
	TRAIT_FUSE_COINS = 600,
	TRAIT_FUSE_MATERIALS = 1, -- materials one trait fuse consumes (E-TRAIT-FUSE-02: named, value unchanged)
	-- Offline settlement efficiency coefficient (unitless). Hardcoded.
	OFFLINE_E = 0.45,
	-- Offline minutes that count: Lv1..3 = 120, Lv4..5 = 180.
	offlineCapMinutes = function(baseLevel: number): number
		if baseLevel >= 4 then
			return 180
		end
		return 120
	end,
	-- Coins list price to upgrade the base to targetLevel (2..5); errors otherwise. Reads BASE_UPGRADE_COST.
	baseUpgradeListPrice = function(targetLevel: number): number
		local price = BASE_UPGRADE_COST[targetLevel]
		if price == nil then
			error("no base upgrade price for target level " .. tostring(targetLevel))
		end
		return price
	end,
	-- Pet upgrade cost multiplier by rarity (unitless). Hardcoded.
	RARITY_UPGRADE_MULT = RARITY_UPGRADE_MULT,
	-- Stage gold base (coins) and per-stage growth rate, G1+S1. Hardcoded.
	STAGE_GOLD_BASE = STAGE_GOLD_BASE,
	STAGE_GOLD_GROWTH = STAGE_GOLD_GROWTH,
	-- Coins for clearing stage n (1-based, not clamped).
	stageGold = function(stage: number): number
		return STAGE_GOLD_BASE * (1 + STAGE_GOLD_GROWTH * (stage - 1))
	end,
	-- Coins for the n-th cleared stage (n = lifetime clears + 1). Replaces the old flat MATCH_CLEAR_COINS.
	clearGold = function(clearIndex: number): number
		return STAGE_GOLD_BASE * (1 + STAGE_GOLD_GROWTH * (math.max(clearIndex, 1) - 1))
	end,
	-- Pet level cap. From growth csv (design table).
	MAX_LEVEL = growth.max_level,
	-- Per-level cost factor. From upgrade csv (design table).
	LEVEL_COST_FACTOR = upgrade.level_cost_factor,
	-- upgradeCost(level, rarity?): rarity defaults to Common (x1.0).
	upgradeCost = function(level: number, rarity: string?): number
		local mult = 1.0
		if rarity ~= nil then
			local found = RARITY_UPGRADE_MULT[rarity]
			if found == nil then
				error("no upgrade cost multiplier for rarity " .. tostring(rarity))
			end
			mult = found
		end
		return upgrade.costWithMult(level, mult)
	end,
	-- Cumulative upgrade cost, delegated to the upgrade csv (design table).
	upgradeCumulative = upgrade.cumulative,
	-- Per-level attack multiplier. From growth csv (design table).
	LEVEL_GROWTH_MULT = growth.level_growth_mult,
	-- Per-level gold multiplier. From growth csv (design table).
	GOLD_MULT = growth.gold_mult,
	-- Extra damage fraction on crit (0.5 = +50%). Hardcoded.
	CRIT_BONUS = 0.5,
	-- Pets per squad. Hardcoded.
	SQUAD_SIZE = 6,
	-- Starting base HP. Hardcoded; combat core owns the HP formula.
	BASE_HP = 160,
	-- Seconds per match tick. Hardcoded.
	MATCH_TICK = 0.2,
	-- E-ATK-02 placeholder. Rows have base_damage and no attack_interval column.
	ENEMY_ATK_INTERVAL = 1.2,
	-- Seconds between enemies in one wave, by wave. WaveRunner counts this in ticks.
	-- w1-3 = 1.0, w4+ = 1.2.
	SPAWN_INTERVAL_BY_WAVE = SPAWN_INTERVAL_BY_WAVE,
	-- Seconds before a wave starts: w1-2 = 10, w3 = 15, w4+ = 30.
	WAVE_GAP_SEC = WAVE_GAP_SEC,
	-- Minimum seconds a wave occupies once cleared (pad, then gap): w1-2 = 8, w3 = 12, w4+ = 24.
	CLEAR_MIN_SEC = CLEAR_MIN_SEC,
	spawnIntervalFor = function(wave: number): number
		return lookupByWave(SPAWN_INTERVAL_BY_WAVE, wave)
	end,
	waveGapFor = function(wave: number): number
		return lookupByWave(WAVE_GAP_SEC, wave)
	end,
	clearMinFor = function(wave: number): number
		return lookupByWave(CLEAR_MIN_SEC, wave)
	end,
	-- Studio output only. WaveRunner prints when a flag is true.
	DEBUG_WAVE_TIMING = false,
	DEBUG_MELEE_CONTACT = false,
	-- Kills between rogue (roguelike) picks. Hardcoded.
	ROGUE_EVERY_KILLS = 4,
	-- Elite/Boss cadence (E-BOSS-01/02/03). Placeholder values, hardcoded.
	-- Waves before BOSS_MIN_WAVE never spawn elites or bosses.
	BOSS_MIN_WAVE = 5,
	-- Elite on waves min, min+2, ... (w5, w7, w9).
	ELITE_EVERY_WAVES = 2,
	-- Boss on waves min, min+5, ... (w5, w10).
	BOSS_EVERY_WAVES = 5,
	ELITE_HP_MULT = 2.5, -- 占位
	ELITE_SIZE_MULT = 1.6, -- 占位
	-- Boss kill grants 1..4 run-only skill cards, weights per count.
	BOSS_SKILL_COUNT_WEIGHTS = { 40, 35, 20, 5 },
	-- Pet roster size targets: soft launch / six months post launch. Planning figures.
	SOFT_LAUNCH_PETS = 36,
	SIX_MONTH_PETS = 80,
	-- Tokens awarded per cleared match. Hardcoded.
	MATCH_CLEAR_TOKENS = 4,
	-- Coins awarded for a failed match. Hardcoded.
	MATCH_FAIL_COINS = 12,
	-- Gem socket slot names, in display order. Hardcoded.
	SOCKET_SLOTS = { "head", "body", "claw" },
	-- Starting coins / tokens / shards for a new profile. Hardcoded.
	STARTER_COINS = 80,
	STARTER_TOKENS = 80,
	STARTER_SHARDS = 12,
	-- E-BASE-04 shield pets (id whitelist; Pets.lua has no shield column yet).
	SHIELD_REDUCE_BASIC = 0.15,
	SHIELD_REDUCE_ADVANCED = 0.25,
	SHIELD_PETS_BASIC = { pet_05 = true }, -- 蘑菇卫 Tank
	SHIELD_PETS_ADVANCED = { pet_01 = true }, -- 棉花羊 Support placeholder
	INVULN_PETS = { pet_08 = true }, -- 星云鸦 Legendary placeholder
	INVULN_CD = 20,
	INVULN_DURATION = 2,
}
