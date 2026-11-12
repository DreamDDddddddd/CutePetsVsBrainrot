--!strict
-- Base upgrade, first-buy discount quotes and offline settlement (spec 7.1b).
-- Pure functions: no Roblox services. Quote functions expose listPrice vs payPrice
-- so budget sims can use listPrice and ignore the one-time discounts.

local Economy = {}

function Economy.ensureFlags(profile: any)
	if type(profile.flags) ~= "table" then
		profile.flags = {}
	end
	profile.flags.base_first_discount_used = profile.flags.base_first_discount_used == true
	profile.flags.trait_first_discount_used = profile.flags.trait_first_discount_used == true
	if type(profile.base_level) ~= "number" then
		profile.base_level = 1
	end
end

local function discountUnlocked(profile: any, constants: any): boolean
	local stats = profile.stats
	local matches = if type(stats) == "table" and type(stats.matches) == "number" then stats.matches else 0
	return matches >= constants.FIRST_DISCOUNT_MATCHES
end

function Economy.baseUpgradeQuote(profile: any, constants: any): any
	Economy.ensureFlags(profile)
	if profile.base_level >= constants.BASE_MAX_LEVEL then
		return {
			listPrice = 0,
			payPrice = 0,
			usingDiscount = false,
			targetLevel = profile.base_level,
			lockedReason = "max_level",
		}
	end
	local target = profile.base_level + 1
	local listPrice = constants.baseUpgradeListPrice(target)
	local usingDiscount = discountUnlocked(profile, constants) and profile.flags.base_first_discount_used ~= true
	return {
		listPrice = listPrice,
		payPrice = if usingDiscount then constants.FIRST_DISCOUNT_COINS else listPrice,
		usingDiscount = usingDiscount,
		targetLevel = target,
	}
end

function Economy.tryBaseUpgrade(profile: any, constants: any): (boolean, string, number?)
	local quote = Economy.baseUpgradeQuote(profile, constants)
	if quote.lockedReason ~= nil then
		return false, quote.lockedReason, nil
	end
	if profile.coins < quote.payPrice then
		return false, "not_enough_coins", nil
	end
	profile.coins -= quote.payPrice
	profile.base_level = quote.targetLevel
	if quote.usingDiscount then
		profile.flags.base_first_discount_used = true
	end
	return true, "ok", quote.payPrice
end

function Economy.traitFuseQuote(profile: any, constants: any): any
	Economy.ensureFlags(profile)
	local listPrice = constants.TRAIT_FUSE_COINS
	local usingDiscount = discountUnlocked(profile, constants) and profile.flags.trait_first_discount_used ~= true
	return {
		listPrice = listPrice,
		payPrice = if usingDiscount then constants.FIRST_DISCOUNT_COINS else listPrice,
		usingDiscount = usingDiscount,
		materialCost = constants.TRAIT_FUSE_MATERIALS,
	}
end

-- E-SIZE-VALUE-01 (大即贵): sell / dismantle value of one pet instance.
-- baseSell * raritySell * qualitySell * value_mult(size_tier). Economy only:
-- size scale and value_mult never feed BaseHp / DPS / shield / offline.
-- Missing tables or unknown ids fall back to 1.0; legacy pets with no size_tier = mid tier.
function Economy.petSellValue(instance: any, template: any, bundle: any): number
	local sell = bundle.petSell
	local base = if sell and type(sell.base_sell) == "number" then sell.base_sell else 10
	local rarityMult = 1
	if sell and type(template) == "table" and sell.rarity_sell then
		local v = sell.rarity_sell[template.rarity]
		if type(v) == "number" then
			rarityMult = v
		end
	end
	local qualityMult = 1
	if sell and type(instance) == "table" and sell.quality_sell then
		local v = sell.quality_sell[instance.quality_mutation]
		if type(v) == "number" then
			qualityMult = v
		end
	end
	local valueMult = 1
	local tiers = bundle.sizeTiers
	if tiers then
		valueMult = tiers.rowOf(if type(instance) == "table" then instance.size_tier else nil).value_mult
	end
	return math.max(1, math.floor(base * rarityMult * qualityMult * valueMult + 0.5))
end

export type OfflineArgs = {
	rate: number,
	activePerMin: number,
	tOffMinutes: number,
	baseLevel: number,
	e: number?,
}

-- §7.2b: pay = min(rate * e * t, 3 * online_30min), t = min(tOff, cap).
-- online_30min = (activePerMin + rate) * 30 — FIXED 30min online earnings, does NOT scale with t.
-- Rollback (tOff < 0) pays 0.
function Economy.offlinePay(args: OfflineArgs, constants: any): any
	local cap = constants.offlineCapMinutes(args.baseLevel)
	local e = args.e or constants.OFFLINE_E
	local minutes = math.min(math.max(args.tOffMinutes, 0), cap)
	local formula = args.rate * e * minutes
	local online30 = (args.activePerMin + args.rate) * 30
	local hardCap = 3 * online30
	return {
		minutes = minutes,
		formula = formula,
		cap = hardCap,
		pay = math.max(math.min(formula, hardCap), 0),
	}
end

return Economy
