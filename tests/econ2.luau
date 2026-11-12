--!strict
-- Base upgrade prices, first-buy discounts, offline settlement (spec 7.1b).
--   lune run tests/econ2.luau

local function shared(name: string): any
	return require("../src/ReplicatedStorage/Shared/" .. name)
end

local constants = shared("Constants")
local Economy = shared("Economy")
local ProfileFactory = shared("ProfileFactory")
local BaseService = require("../src/Server/BaseService")

local function fail(message: string)
	error(message, 2)
end

local function eq(actual: any, expected: any, label: string)
	if actual ~= expected then
		fail(label .. ": expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

local function near(actual: number, expected: number, label: string)
	if math.abs(actual - expected) > 1e-6 then
		fail(label .. ": expected " .. tostring(expected) .. " got " .. tostring(actual))
	end
end

local function fresh(matches: number, coins: number): any
	local profile = ProfileFactory.new(constants)
	profile.stats.matches = matches
	profile.coins = coins
	return profile
end

-- list prices by target level
eq(constants.baseUpgradeListPrice(2), 800, "Lv2")
eq(constants.baseUpgradeListPrice(3), 1300, "Lv3")
eq(constants.baseUpgradeListPrice(4), 2000, "Lv4")
eq(constants.baseUpgradeListPrice(5), 3200, "Lv5")
if pcall(constants.baseUpgradeListPrice, 1) then
	fail("Lv1 has no upgrade price")
end

-- before the unlock: full price, nothing hidden
do
	local p = fresh(13, 5000)
	local q = Economy.baseUpgradeQuote(p, constants)
	eq(q.payPrice, 800, "m13 base pay")
	eq(q.listPrice, 800, "m13 base list")
	eq(q.usingDiscount, false, "m13 base discount")
	local f = Economy.traitFuseQuote(p, constants)
	eq(f.payPrice, 600, "m13 fuse pay")
	eq(f.usingDiscount, false, "m13 fuse discount")
end

-- at 14 matches: both discounted, separately, once each
do
	local p = fresh(14, 5000)
	local q = Economy.baseUpgradeQuote(p, constants)
	eq(q.payPrice, 300, "m14 base pay")
	eq(q.listPrice, 800, "m14 base list")
	eq(q.usingDiscount, true, "m14 base discount")
	eq(Economy.traitFuseQuote(p, constants).payPrice, 300, "m14 fuse pay")
	eq(Economy.traitFuseQuote(p, constants).listPrice, 600, "m14 fuse list")

	local ok, _, paid = Economy.tryBaseUpgrade(p, constants)
	eq(ok, true, "discounted upgrade ok")
	eq(paid, 300, "discounted upgrade paid")
	eq(p.coins, 4700, "coins after discounted upgrade")
	eq(p.base_level, 2, "base level after upgrade")
	eq(p.flags.base_first_discount_used, true, "base flag set")
	eq(p.flags.trait_first_discount_used, false, "trait flag untouched")
	local q2 = Economy.baseUpgradeQuote(p, constants)
	eq(q2.payPrice, 1300, "second upgrade list")
	eq(q2.usingDiscount, false, "second upgrade no discount")
	eq(Economy.traitFuseQuote(p, constants).payPrice, 300, "fuse still discounted")

	p.flags.trait_first_discount_used = true
	eq(Economy.traitFuseQuote(p, constants).payPrice, 600, "fuse full after flag")
end

-- flag already used at 14+ matches
do
	local p = fresh(20, 5000)
	p.flags.base_first_discount_used = true
	eq(Economy.baseUpgradeQuote(p, constants).payPrice, 800, "used flag base full")
end

-- plain upgrade, insufficient coins, max level
do
	local p = fresh(0, 800)
	local ok = Economy.tryBaseUpgrade(p, constants)
	eq(ok, true, "Lv1->2 ok")
	eq(p.coins, 0, "Lv1->2 coins")
	eq(p.base_level, 2, "Lv1->2 level")
	local ok2, reason = Economy.tryBaseUpgrade(p, constants)
	eq(ok2, false, "poor upgrade refused")
	eq(reason, "not_enough_coins", "poor reason")
	eq(p.base_level, 2, "level unchanged")

	local rich = fresh(0, 100000)
	for _ = 1, 4 do
		eq((Economy.tryBaseUpgrade(rich, constants)), true, "climb")
	end
	eq(rich.base_level, 5, "max level")
	eq(rich.coins, 100000 - 800 - 1300 - 2000 - 3200, "total spent")
	local ok3, reason3 = Economy.tryBaseUpgrade(rich, constants)
	eq(ok3, false, "past max refused")
	eq(reason3, "max_level", "max reason")
	local q = Economy.baseUpgradeQuote(rich, constants)
	eq(q.lockedReason, "max_level", "quote locked")
	eq(q.payPrice, 0, "quote locked price")
end

-- ensureFlags on a legacy profile
do
	local legacy: any = { coins = 0, stats = { matches = 0 } }
	Economy.ensureFlags(legacy)
	eq(legacy.base_level, 1, "legacy base_level")
	eq(legacy.flags.base_first_discount_used, false, "legacy base flag")
	eq(legacy.flags.trait_first_discount_used, false, "legacy trait flag")
end

-- BaseService wrappers
do
	local locked = fresh(13, 5000)
	eq(BaseService.quote(locked, constants).payPrice, 800, "svc m13 quote")

	local p = fresh(14, 2500)
	local r = BaseService.upgrade(p, constants)
	eq(r.ok, true, "svc first ok")
	eq(r.paid, 300, "svc first paid")
	eq(r.baseLevel, 2, "svc first level")
	eq(p.base_level, 2, "svc base_level")
	eq(p.flags.base_first_discount_used, true, "svc flag")
	eq(p.coins, 2200, "svc coins deducted")

	local r2 = BaseService.upgrade(p, constants)
	eq(r2.ok, true, "svc second ok")
	eq(r2.paid, 1300, "svc second list price")
	eq(p.coins, 900, "svc second coins")

	local poor = fresh(14, 299)
	local rp = BaseService.upgrade(poor, constants)
	eq(rp.ok, false, "svc poor not ok")
	eq(rp.reason, "not_enough_coins", "svc poor reason")
	eq(poor.coins, 299, "svc poor coins unchanged")
	eq(poor.base_level, 1, "svc poor level unchanged")
	eq(poor.flags.base_first_discount_used, false, "svc poor flag unchanged")

	local rich = fresh(14, 1e9)
	for _ = 1, constants.BASE_MAX_LEVEL - 1 do
		eq(BaseService.upgrade(rich, constants).ok, true, "svc climb")
	end
	local coinsAtMax = rich.coins
	local rm = BaseService.upgrade(rich, constants)
	eq(rm.ok, false, "svc max not ok")
	eq(rm.reason, "max_level", "svc max reason")
	eq(rich.coins, coinsAtMax, "svc max coins unchanged")
end

-- offline caps by base level
eq(constants.offlineCapMinutes(1), 120, "cap Lv1")
eq(constants.offlineCapMinutes(3), 120, "cap Lv3")
eq(constants.offlineCapMinutes(4), 180, "cap Lv4")
eq(constants.offlineCapMinutes(5), 180, "cap Lv5")
eq(constants.OFFLINE_E, 0.45, "offline e")

-- offline settlement (§7.2b: hard cap = 3 × fixed online-30min earnings, not same-duration ×3)
do
	local rate, a = 66.3, 94.5
	local online30 = (a + rate) * 30
	local hard = 3 * online30
	local r = Economy.offlinePay({ rate = rate, activePerMin = a, tOffMinutes = 180, baseLevel = 5 }, constants)
	eq(r.minutes, 180, "minutes")
	near(r.formula, 66.3 * 0.45 * 180, "formula")
	near(r.cap, hard, "cap fixed 30min×3")
	near(r.pay, math.min(r.formula, r.cap), "pay is min")
	if r.pay > hard + 1e-9 then
		fail("pay exceeds hard cap")
	end
	near(r.pay, r.formula, "formula binds when below hard cap")

	-- time beyond the base cap is clamped
	local long = Economy.offlinePay({ rate = rate, activePerMin = a, tOffMinutes = 1000, baseLevel = 2 }, constants)
	eq(long.minutes, 120, "clamped to 120")
	near(long.cap, hard, "cap unchanged by longer offline")

	-- short vs long offline: hard cap identical (does not scale with t)
	local short = Economy.offlinePay({ rate = rate, activePerMin = a, tOffMinutes = 60, baseLevel = 5 }, constants)
	near(short.cap, r.cap, "cap equal for t=60 and t=180")

	-- Lv5 rate: hard cap still fixed 30min×3
	local hi = rate * 1.6
	local r5 = Economy.offlinePay({ rate = hi, activePerMin = a, tOffMinutes = 180, baseLevel = 5 }, constants)
	near(r5.cap, 3 * (a + hi) * 30, "Lv5 hard cap value")
	near(r5.pay, math.min(r5.formula, r5.cap), "Lv5 pay is min")

	-- e override so formula exceeds fixed hard cap
	local over =
		Economy.offlinePay({ rate = rate, activePerMin = a, tOffMinutes = 180, baseLevel = 5, e = 10 }, constants)
	near(over.pay, hard, "hard cap binds")

	-- rollback and zero
	eq(
		Economy.offlinePay({ rate = rate, activePerMin = a, tOffMinutes = -5, baseLevel = 1 }, constants).pay,
		0,
		"rollback"
	)
	eq(
		Economy.offlinePay({ rate = 0, activePerMin = a, tOffMinutes = 60, baseLevel = 1 }, constants).pay,
		0,
		"zero rate"
	)
end

print("econ2 ok")
