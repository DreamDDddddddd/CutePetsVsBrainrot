--!strict
-- Structural checks. Content of pet_01..pet_08 is pinned by tests/mvp_slice.luau.

local REQUIRED_FLAGS = {
	"MVP_PETS",
	"MVP_EGGS",
	"MVP_EGG_STARTER",
	"MVP_QUALITY_NORMAL_GOLD",
	"MVP_QUALITY_SHINY",
	"MVP_QUALITY_DIAMOND",
	"MVP_QUALITY_RAINBOW",
	"MVP_COMBINE_GOLD",
	"MVP_COMBINE_DIAMOND",
	"MVP_ELEMENTS_MAIN4",
	"MVP_ELEMENTS_LIGHT_DARK",
	"MVP_DUAL_ELEMENT",
	"MVP_GEMS",
	"MVP_GEM_MORPHS",
	"MVP_GEM_SETS",
	"MVP_GEM_REROLL",
	"MVP_FUSE_SINGLE",
	"MVP_FUSE_SECOND",
	"MVP_FUSE_CODEX",
	"MVP_DROPS",
	"MVP_CAPTURE",
	"MVP_WAVES",
	"MVP_ROGUE",
	"MVP_COSMETICS",
	"MVP_COSMETIC_STATS",
	"MVP_WORLD_EVENTS",
	"MVP_SEASON",
	"MVP_SOCIAL",
	"MVP_TRADE",
	"MVP_VIP",
	"MVP_PASS_SPEED",
	"MVP_PASS_EXTRA_FUSE",
}

local QUALITY_LADDER = { "Normal", "Shiny", "Gold", "Diamond", "Rainbow", "Galaxy", "Mirage" }

local ValidateConfig = {}

function ValidateConfig.check(bundle: any): { ok: boolean, errors: { string } }
	local errors = {}
	local function push(message: string)
		table.insert(errors, message)
	end

	local flags = bundle.flags
	for _, key in REQUIRED_FLAGS do
		if type(flags[key]) ~= "boolean" then
			push("FeatureFlags." .. key .. " must be a boolean")
		end
	end

	local pets = bundle.pets
	if #pets.list < 36 then
		push("pets table has " .. tostring(#pets.list) .. " rows; need >= 36")
	end
	if (pets.sixMonthCapacity or 0) < 80 then
		push("pets.sixMonthCapacity must be >= 80")
	end
	if bundle.rarityHpMult ~= nil then
		for _, rarityId in { "Common", "Rare", "Epic", "Legendary", "Mythic" } do
			local row = bundle.rarityHpMult.byId and bundle.rarityHpMult.byId[rarityId]
			if row == nil then
				push("rarityHpMult missing " .. rarityId)
			elseif type(row.rarity_mult) ~= "number" or row.rarity_mult <= 0 or row.rarity_mult > 10 then
				push("rarityHpMult " .. rarityId .. " rarity_mult must be a number in (0,10]")
			end
		end
	end
	if bundle.weightHp ~= nil then
		local k = bundle.weightHp.weight_k
		if type(k) ~= "number" or k < 0 or k > 5 then
			push("weightHp.weight_k must be a number in [0,5]")
		end
	end
	local seen: { [string]: boolean } = {}
	local playable = 0
	for index, pet in pets.list do
		if seen[pet.id] then
			push("duplicate pet " .. tostring(pet.id))
		end
		seen[pet.id] = true
		local expectedId = string.format("pet_%02d", index)
		if pet.id ~= expectedId then
			push("pet row " .. tostring(index) .. " id is " .. tostring(pet.id))
		end
		if bundle.rarities.byId[pet.rarity] == nil then
			push("pet " .. pet.id .. " rarity " .. tostring(pet.rarity))
		end
		local multipliers = if bundle.constants then bundle.constants.RARITY_UPGRADE_MULT else nil
		if multipliers ~= nil and multipliers[pet.rarity] == nil then
			push("pet " .. pet.id .. " rarity " .. tostring(pet.rarity) .. " has no upgrade cost multiplier")
		end
		if
			pet.weight_norm ~= nil and (type(pet.weight_norm) ~= "number" or pet.weight_norm < 0 or pet.weight_norm > 1)
		then
			push("pet " .. pet.id .. " weight_norm must be a number in [0,1]")
		end
		if bundle.elements.byId[pet.element_default] == nil then
			push("pet " .. pet.id .. " element " .. tostring(pet.element_default))
		end
		if type(pet.base_skill) ~= "string" or type(pet.egg_pool) ~= "string" then
			push("pet " .. pet.id .. " missing base_skill or egg_pool")
		end
		if pet.secondary_element ~= nil then
			push("pet " .. pet.id .. " secondary_element must stay empty in the template")
		end
		if index <= 8 then
			if pet.enabled ~= true or pet.reserved == true then
				push(pet.id .. " should be a playable MVP pet")
			else
				playable += 1
			end
		else
			if pet.enabled ~= false or pet.reserved ~= true then
				push(pet.id .. " should be a reserved slot")
			end
		end
	end
	if playable ~= 8 then
		push("expected 8 playable pets, got " .. tostring(playable))
	end

	for _, qualityId in QUALITY_LADDER do
		local row = bundle.qualities.byId[qualityId]
		if row == nil or type(row.stat_multiplier) ~= "number" then
			push("quality ladder missing " .. qualityId)
		end
	end

	for _, element in bundle.elements.list do
		if type(element.beats) ~= "table" or type(element.beaten_by) ~= "table" then
			push("element " .. tostring(element.id) .. " needs beats and beaten_by")
		end
	end
	if bundle.elements.secondary_element ~= nil then
		push("elements.secondary_element placeholder must stay nil")
	end

	for _, gem in bundle.gems.list do
		if gem.morph_id ~= nil and bundle.morphs.byId[gem.morph_id] == nil then
			push("gem " .. gem.id .. " morph_id missing")
		end
		for _, other in gem.exclusive_with do
			if bundle.morphs.byId[other] == nil then
				push("gem " .. gem.id .. " exclusive_with " .. tostring(other))
			end
		end
		if type(gem.slot) ~= "string" or type(gem.tags) ~= "table" then
			push("gem " .. gem.id .. " needs slot and tags")
		end
		if gem.enabled and (type(gem.desc) ~= "string" or gem.desc == "") then
			push("gem " .. gem.id .. " needs a kids-readable desc")
		end
		if gem.desc and (string.find(gem.desc, "索敌", 1, true) or string.find(gem.desc, "First", 1, true)) then
			push("gem " .. gem.id .. " desc must not teach target switching")
		end
		if gem.stats and gem.stats.warp_proc_chance and gem.elite_note == nil then
			push("gem " .. gem.id .. " control needs elite_note")
		end
	end
	if bundle.gems.traits == nil or bundle.gems.traits.targeting_player_menu ~= false then
		push("gems.traits.targeting_player_menu must be false")
	end

	for _, setRow in bundle.gemSets.list do
		if setRow.flag ~= "MVP_GEM_SETS" then
			push("gem set " .. setRow.id .. " must be flag-gated")
		end
		for _, piece in setRow.pieces do
			if bundle.gems.byId[piece] == nil then
				push("gem set piece missing " .. tostring(piece))
			end
		end
	end

	for _, recipe in bundle.fusions.list do
		if type(recipe.generation) ~= "number" then
			push("fusion " .. tostring(recipe.id) .. " needs generation")
		end
		if type(recipe.brainrot_tag) ~= "string" or type(recipe.vfx) ~= "string" then
			push("fusion " .. tostring(recipe.id) .. " needs tag and vfx")
		end
	end

	for _, rule in bundle.combine.list do
		if rule.count ~= 4 or type(rule.from_quality) ~= "table" or type(rule.to_quality) ~= "string" then
			push("combine rule " .. tostring(rule.id) .. " shape")
		end
		if bundle.qualities.byId[rule.to_quality] == nil then
			push("combine output quality missing " .. tostring(rule.to_quality))
		end
	end

	for _, event in bundle.worldEvents.list do
		if
			type(event.combat_modifiers) ~= "table"
			or type(event.drop_modifiers) ~= "table"
			or type(event.egg_weight_modifiers) ~= "table"
		then
			push("world event " .. tostring(event.id) .. " modifier arrays")
		end
		if event.flag ~= "MVP_WORLD_EVENTS" then
			push("world event " .. tostring(event.id) .. " must use MVP_WORLD_EVENTS")
		end
	end

	local map = bundle.waves.byId.map_01
	if map == nil or #map.waves ~= 10 then
		push("map_01 must have 10 waves")
	else
		for _, wave in map.waves do
			for _, spawn in wave.enemies do
				if bundle.enemies.byId[spawn.enemy_id] == nil then
					push("wave enemy missing " .. tostring(spawn.enemy_id))
				end
			end
		end
	end

	local capturable = 0
	for _, enemy in bundle.enemies.list do
		if enemy.capturable then
			capturable += 1
			if bundle.enemies.byCapture[enemy.capture_id] == nil then
				push("capture index missing " .. tostring(enemy.capture_id))
			end
		end
		local summary = bundle.drops.byEnemy[enemy.id]
		local loot = bundle.loot.bySource[enemy.id]
		if summary == nil or loot == nil then
			push("missing drop or loot for " .. enemy.id)
		else
			if summary.loot_table_id ~= loot.id then
				push("loot id mismatch " .. enemy.id)
			end
			local coinRoll = nil
			local captureRoll = nil
			for _, roll in loot.rolls do
				if roll.kind == "currency" and roll.id == "coin" then
					coinRoll = roll
				elseif roll.kind == "capture" then
					captureRoll = roll
				end
				if roll.kind == "item" and bundle.materials.byId[roll.id] == nil then
					push("loot item missing " .. tostring(roll.id))
				end
			end
			if coinRoll == nil or coinRoll.min ~= summary.coin then
				push("coin summary mismatch " .. enemy.id)
			end
			if enemy.capturable then
				if
					captureRoll == nil
					or captureRoll.id ~= enemy.capture_id
					or summary.capture_id ~= enemy.capture_id
				then
					push("capture mismatch " .. enemy.id)
				end
			elseif captureRoll ~= nil or summary.capture_id ~= nil then
				push("non-capturable enemy has a capture " .. enemy.id)
			end
		end
	end
	if capturable < 4 or capturable > 6 then
		push("expected 4 to 6 capturable enemies, got " .. tostring(capturable))
	end

	local starter = bundle.eggPools.byId.starter
	if starter == nil or #starter.entries < 6 then
		push("starter egg pool")
	else
		for _, entry in starter.entries do
			local pet = pets.byId[entry.pet_id]
			if pet == nil or pet.reserved == true or pet.enabled ~= true then
				push("starter egg lists unavailable pet " .. tostring(entry.pet_id))
			end
		end
	end
	if bundle.eggPools.byId.event_rainbow == nil then
		push("event_rainbow pool row missing")
	end

	if #bundle.rogue.list < 12 then
		push("rogue deck needs at least 12 cards")
	end

	local vip = bundle.products.byId.vip
	if vip == nil or vip.kind ~= "gamepass" or type(vip.roblox_gamepass_id) ~= "number" then
		push("vip product row")
	end

	for _, cosmetic in bundle.cosmetics.list do
		if
			type(cosmetic.slot) ~= "string"
			or type(cosmetic.stat_tiny) ~= "table"
			or type(cosmetic.tradeable) ~= "boolean"
		then
			push("cosmetic " .. tostring(cosmetic.id) .. " shape")
		end
	end

	local sizeTiers = bundle.sizeTiers
	if sizeTiers == nil then
		push("sizeTiers missing")
	else
		if #sizeTiers.list < 3 then
			push("sizeTiers need >= 3 visual bands (placeholder; daily-egg 2-band TBD)")
		end
		for _, row in sizeTiers.list do
			if type(row.id) ~= "number" or type(row.weight) ~= "number" or row.weight <= 0 then
				push("sizeTier " .. tostring(row.id) .. " weight")
			end
			if type(row.value_mult) ~= "number" or row.value_mult <= 0 then
				push("sizeTier " .. tostring(row.id) .. " value_mult must be > 0")
			end
			local b = row.battle_scale
			local d = row.display_scale
			if type(b) ~= "number" or b < 0.6 - 1e-9 or b > 1.8 + 1e-9 then
				push("sizeTier " .. tostring(row.id) .. " battle_scale out of 0.6..1.8")
			end
			if type(d) ~= "number" or d < 0.6 - 1e-9 or d > 1.8 + 1e-9 then
				push("sizeTier " .. tostring(row.id) .. " display_scale out of 0.6..1.8")
			end
		end
	end

	return {
		ok = #errors == 0,
		errors = errors,
	}
end

return ValidateConfig
