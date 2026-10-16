--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileFactory = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProfileFactory"))
local MarketplaceStub = require(script.Parent.MarketplaceStub)

local ProfileService = {}
local cache: { [Player]: any } = {}
local bundleRef: any = nil
local store: any = nil
local storeKnown = false

local function getStore(): any
	if storeKnown then
		return store
	end
	storeKnown = true
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore("CutePetsVsBrainrot_Profile_v1")
	end)
	if ok then
		store = result
	end
	return store
end

local function pack(data: any): any
	return {
		coins = data.coins,
		egg_tokens = data.egg_tokens,
		vip = data.vip == true,
		pets = data.pets,
		materials = data.materials,
		gems = data.gems,
		pity = data.pity,
		seq = data.seq,
		stats = data.stats,
	}
end

local function starter(bundle: any): any
	local profile = ProfileFactory.new(bundle.constants)
	ProfileFactory.addPet(profile, {
		pet_id = "pet_01",
		quality_mutation = "Normal",
		element_mutation = "grass",
		level = 3,
	})
	ProfileFactory.addMaterial(profile, {
		id = "mat_shard",
		count = bundle.constants.STARTER_SHARDS,
		kind = "mat",
		display_name = "宝石胚料",
	})
	ProfileFactory.pushLog(profile, "棉花羊已入队。可以抽蛋、推草地关隘、再合成。")
	return profile
end

local function hydrate(saved: any): any
	saved.log = {}
	saved.coins = saved.coins or 0
	saved.egg_tokens = saved.egg_tokens or 0
	saved.pets = saved.pets or {}
	saved.materials = saved.materials or {}
	saved.gems = saved.gems or {}
	saved.pity = saved.pity or {}
	saved.seq = saved.seq or 1
	saved.stats = saved.stats or { matches = 0, hatches = 0, fuses = 0, combines = 0 }
	return saved
end

function ProfileService.start(bundle: any)
	bundleRef = bundle
end

function ProfileService.get(player: Player): any
	return cache[player]
end

function ProfileService.load(player: Player): any
	local existing = cache[player]
	if existing then
		return existing
	end
	local data = nil
	local ds = getStore()
	if ds then
		local ok, result = pcall(function()
			return ds:GetAsync("p_" .. tostring(player.UserId))
		end)
		if ok and type(result) == "table" and type(result.pets) == "table" then
			data = hydrate(result)
		end
	end
	if data == nil then
		data = starter(bundleRef)
	end
	if data.vip == true then
		MarketplaceStub.grantVip(data, bundleRef.products.byId.vip)
	end
	cache[player] = data
	return data
end

function ProfileService.save(player: Player)
	local data = cache[player]
	local ds = getStore()
	if data == nil or ds == nil then
		return
	end
	pcall(function()
		ds:SetAsync("p_" .. tostring(player.UserId), pack(data))
	end)
end

function ProfileService.forget(player: Player)
	cache[player] = nil
end

function ProfileService.saveAll()
	for _, player in Players:GetPlayers() do
		ProfileService.save(player)
	end
end

return ProfileService
