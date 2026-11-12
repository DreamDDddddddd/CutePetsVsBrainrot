--!strict
-- E-GACHA-SHOW-02: neutral copy + the paid-random path census (GS2-05/06).
-- Census rows are data only. tests/gacha_show_02 re-reads every `evidence` pattern from the named file.
-- No row here grants, sells or prices anything.

local PaidRandom = {}

PaidRandom.NOTICE = "当前不可进行付费随机"
PaidRandom.SOURCE_PAID = "paid"
PaidRandom.SOURCE_GAMEPLAY = "gameplay"

-- status: "none" (no such path in tree) | "off" (wired but closed) | "mixed" (existing multiplier, 未决)
PaidRandom.census = {
	{
		id = "egg_token_pack_small",
		chain = "Robux developer product -> 蛋币 -> 开蛋",
		status = "off",
		note = "行 enabled=false、product id 0；ProcessReceipt 不发币。未拍：蛋币能否 Robux 购。",
		evidence = {
			{ file = "src/ReplicatedStorage/Config/Products.lua", pattern = "enabled = false" },
			{ file = "src/ReplicatedStorage/Config/Products.lua", pattern = "grants = { egg_token = 50 }" },
			{ file = "src/Server/MarketplaceStub.lua", pattern = "NotProcessedYet" },
		},
	},
	{
		id = "gem_reroll",
		chain = "宝石洗练（随机改词条）",
		status = "off",
		note = "MVP_GEM_REROLL=false；reroll 只返回 disabled/unconfigured，无 Net 入口。",
		evidence = {
			{ file = "src/ReplicatedStorage/Config/FeatureFlags.lua", pattern = "MVP_GEM_REROLL = false" },
			{ file = "src/Server/GemService.lua", pattern = "reroll_unconfigured" },
		},
	},
	{
		id = "key_or_ticket",
		chain = "钥匙 / 重抽券 -> 随机奖励",
		status = "none",
		note = "全树无钥匙/券/代币道具；不发明。未拍：钥匙重抽定价。",
		scan = { "egg_key", "hatch_key", "reroll_ticket", "voucher", "PromptProductPurchase", "PromptPurchase(" },
	},
	{
		id = "robux_currency_to_hatch",
		chain = "Robux 购买货币 -> 蛋币/开蛋",
		status = "none",
		note = "除上面的关闭行外，无 Robux->蛋币 发放；蛋币只来自 DropService / WaveRunner。",
		evidence = {
			{ file = "src/Server/DropService.lua", pattern = "profile.egg_tokens +=" },
			{ file = "src/Server/WaveRunner.lua", pattern = "MATCH_CLEAR_TOKENS" },
		},
	},
	{
		id = "vip_token_bonus",
		chain = "VIP gamepass -> 蛋币倍率/每日额外蛋 -> 开蛋（混合来源）",
		status = "mixed",
		note = "已有 VIP 经济，本刀不改；蛋币不分来源记账。是否算付费随机属制作人未决。当前付费入口未接通（gamepass id=0）；将来填真 id 前必须先由制作人定此条，测试会拦。",
		evidence = {
			-- Unwired purchase entry: id 0 -> attach() never connects the purchase event, syncOwnership() never grants.
			{
				file = "src/ReplicatedStorage/Config/Products.lua",
				pattern = "roblox_gamepass_id = 0,\n\t\troblox_product_id = 0,\n\t\tprice_hint_robux = 249,",
			},
			{ file = "src/Server/MarketplaceStub.lua", pattern = "if passId ~= 0 and deps.flags.MVP_VIP == true then" },
			{ file = "src/Server/MarketplaceStub.lua", pattern = "if passId == 0 or deps.flags.MVP_VIP ~= true then" },
			{ file = "src/Server/MarketplaceStub.lua", pattern = "if not isStudio or flags.MVP_VIP ~= true then" },
			{ file = "src/Server/MarketplaceStub.lua", pattern = "egg_token_multiplier" },
			{ file = "src/Server/MarketplaceStub.lua", pattern = "daily_extra_egg" },
		},
	},
}

return PaidRandom
