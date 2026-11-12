--!strict
-- E-TRAIT-FUSE-02: developer-only reconciliation table (tip vs. breakdown placeholders).
-- NOT read by any player-facing view. Placeholder columns are NOT decided values:
-- 900 coins / 2 materials await a producer ruling and a separate cut.

local TraitFuseRecon = {}

TraitFuseRecon.PLACEHOLDER_STATUS = "final value undecided (producer must rule; separate cut)"

TraitFuseRecon.rows = {
	{
		branch = "first",
		tip = { listFrom = "TRAIT_FUSE_COINS", payFrom = "traitFuseQuote.payPrice", materials = 1 },
		placeholder = { coins = 600, materials = 2 },
	},
	{
		branch = "replace",
		tip = { listFrom = "TRAIT_FUSE_COINS", payFrom = "traitFuseQuote.payPrice", materials = 1 },
		placeholder = { coins = 900, materials = 2 },
	},
	{
		branch = "first_discount",
		tip = { payFrom = "traitFuseQuote.payPrice (FIRST_DISCOUNT_COINS once)", materials = 1 },
		placeholder = { coins = nil, materials = nil, note = "discount x 900 combination undecided" },
	},
	{
		branch = "same_trait",
		tip = { reason = "same_trait", coins = 0, materials = 0 },
		placeholder = { coins = 0, materials = 0 },
	},
}

return TraitFuseRecon
