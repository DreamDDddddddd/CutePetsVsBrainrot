--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local function config(name: string): any
	return require(Config:WaitForChild(name))
end

return {
	flags = config("FeatureFlags"),
	pets = config("Pets"),
	rarities = config("Rarities"),
	qualities = config("Qualities"),
	elements = config("Elements"),
	gems = config("Gems"),
	morphs = config("GemMorphs"),
	gemSets = config("GemSets"),
	cosmetics = config("Cosmetics"),
	materials = config("Materials"),
	enemies = config("Enemies"),
	drops = config("BrainrotDrops"),
	fusions = config("Fusions"),
	waves = config("Waves"),
	validationLevels = config("ValidationLevels"),
	validationWaves = config("ValidationWaves"),
	eggPools = config("EggPools"),
	sizeTiers = config("SizeTiers"),
	rarityHpMult = config("RarityHpMult"),
	weightHp = config("WeightHp"),
	petSell = config("PetSell"),
	loot = config("LootTables"),
	combine = config("PetCombine"),
	worldEvents = config("WorldEvents"),
	rogue = config("RogueCards"),
	products = config("Products"),
	constants = require(Shared:WaitForChild("Constants")),
}
