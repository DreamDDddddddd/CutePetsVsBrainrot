--!strict
-- Authoritative drop rolls. Boss and activity rewards are other table ids, not special code.
-- Each entry rolls on its own chance. Amount is an integer in [min, max].

local function tableFor(
	enemyId: string,
	coinMin: number,
	coinMax: number,
	tokenChance: number,
	tokenMin: number,
	tokenMax: number,
	shardChance: number,
	shardMin: number,
	shardMax: number,
	captureId: string?,
	captureChance: number
)
	local rolls = {
		{ kind = "currency", id = "coin", min = coinMin, max = coinMax, chance = 1 },
		{ kind = "currency", id = "egg_token", min = tokenMin, max = tokenMax, chance = tokenChance },
		{ kind = "item", id = "mat_shard", min = shardMin, max = shardMax, chance = shardChance },
	}
	if captureId ~= nil then
		table.insert(rolls, {
			kind = "capture",
			id = captureId,
			min = 1,
			max = 1,
			chance = captureChance,
		})
	end
	return {
		id = "loot_" .. enemyId,
		source_kind = "enemy",
		source_id = enemyId,
		rolls = rolls,
	}
end

local list = {
	tableFor("br_sprout_lump", 8, 12, 0.30, 1, 1, 0.50, 1, 2, "cap_sprout_lump", 0.20),
	tableFor("br_moss_blob", 6, 10, 0.25, 1, 1, 0.45, 1, 1, nil, 0),
	tableFor("br_puddle_hop", 8, 12, 0.30, 1, 1, 0.50, 1, 2, "cap_puddle_hop", 0.20),
	tableFor("br_bubble_drum", 9, 13, 0.30, 1, 1, 0.50, 1, 2, "cap_bubble_drum", 0.18),
	tableFor("br_cinder_tot", 10, 14, 0.35, 1, 1, 0.55, 1, 2, "cap_cinder_tot", 0.22),
	tableFor("br_pepper_roll", 6, 9, 0.20, 1, 1, 0.40, 1, 1, nil, 0),
	tableFor("br_static_puff", 8, 12, 0.30, 1, 1, 0.50, 1, 2, "cap_static_puff", 0.20),
	tableFor("br_zap_mite", 5, 8, 0.15, 1, 1, 0.35, 1, 1, nil, 0),
	tableFor("br_mud_skip", 7, 11, 0.20, 1, 1, 0.40, 1, 2, nil, 0),
	tableFor("br_kiln_king", 40, 60, 1, 2, 4, 1, 4, 6, "cap_kiln_king", 0.50),
}

local byId = {}
local bySource = {}
for _, row in list do
	byId[row.id] = row
	bySource[row.source_id] = row
end

return {
	schema_version = 1,
	list = list,
	byId = byId,
	bySource = bySource,
}
