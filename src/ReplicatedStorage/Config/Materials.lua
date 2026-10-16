--!strict

local list = {
	{
		id = "coin",
		display_name = "金币",
		display_name_en = "Coins",
		kind = "currency",
	},
	{
		id = "egg_token",
		display_name = "蛋币",
		display_name_en = "Egg Tokens",
		kind = "currency",
	},
	{
		id = "mat_shard",
		display_name = "宝石胚料",
		display_name_en = "Gem Shard",
		kind = "mat",
	},
	{
		id = "mat_dust",
		display_name = "融合粉尘",
		display_name_en = "Fuse Dust",
		kind = "mat",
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
