--!strict
-- Monetization ids. 0 means the producer has not created the Roblox product yet.
-- VIP is a Gamepass. ProcessReceipt does not grant it.

local list = {
	{
		id = "vip",
		kind = "gamepass",
		roblox_gamepass_id = 0,
		roblox_product_id = 0,
		price_hint_robux = 249,
		display_name = "VIP",
		display_name_zh = "贵宾",
		grants = {
			coin_multiplier = 1.5,
			egg_token_multiplier = 1.5,
			daily_extra_egg = 1,
			chat_tag = "VIP",
		},
		enabled = true,
		flag = "MVP_VIP",
		notes = "Paste the real Gamepass id over the 0 before shipping.",
	},
	{
		id = "speed",
		kind = "gamepass",
		roblox_gamepass_id = 0,
		roblox_product_id = 0,
		price_hint_robux = 149,
		display_name = "Speed",
		display_name_zh = "战斗加速",
		grants = { battle_speed = 1.5 },
		enabled = true,
		flag = "MVP_PASS_SPEED",
		notes = "Later convenience pass. Not implemented beyond this row.",
	},
	{
		id = "extra_fuse",
		kind = "gamepass",
		roblox_gamepass_id = 0,
		roblox_product_id = 0,
		price_hint_robux = 199,
		display_name = "Extra Fuse Slot",
		display_name_zh = "额外融合位",
		grants = { fuse_slots = 1 },
		enabled = true,
		flag = "MVP_PASS_EXTRA_FUSE",
		notes = "Later convenience pass. Not implemented beyond this row.",
	},
	{
		id = "egg_token_pack_small",
		kind = "developer_product",
		roblox_gamepass_id = 0,
		roblox_product_id = 0,
		price_hint_robux = 49,
		display_name = "Egg Token Pack",
		display_name_zh = "蛋币小包",
		grants = { egg_token = 50 },
		enabled = false,
		notes = "Wire ProcessReceipt only after the id is real and the pack is reviewed.",
	},
}

local byId = {}
for _, row in list do
	byId[row.id] = row
end

return {
	schema_version = 1,
	list = list,
	byId = byId,
}
