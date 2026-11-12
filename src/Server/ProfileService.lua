--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileFactory = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ProfileFactory"))
local DisplaySlots = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DisplaySlots"))
local SaveStore = require(script.Parent.SaveStore)
local MarketplaceStub = require(script.Parent.MarketplaceStub)

local ProfileService = {}
local cache: { [Player]: any } = {}
local bundleRef: any = nil
local store: any = nil
local storeKnown = false
local saverObj: any = nil

local function getStore(): any
	if storeKnown then
		return store
	end
	storeKnown = true
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(SaveStore.STORE_NAME)
	end)
	if ok then
		store = result
	end
	return store
end

local function saver(): any
	if saverObj == nil then
		saverObj = SaveStore.new(getStore(), HttpService:GenerateGUID(false), os.time)
	end
	return saverObj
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

local function userKey(player: Player): string
	return "p_" .. tostring(player.UserId)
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
	-- Unpublished build: only schema 2 (key CutePetsVsBrainrot_Profile_v2) is read; old v1 ignored.
	data = saver().load(userKey(player))
	if data == nil then
		data = starter(bundleRef)
	end
	if data.vip == true then
		MarketplaceStub.grantVip(data, bundleRef.products.byId.vip)
	end
	DisplaySlots.sanitize(data)
	cache[player] = data
	return data
end

function ProfileService.save(player: Player)
	local data = cache[player]
	if data == nil then
		return
	end
	saver().save(userKey(player), data)
end

function ProfileService.forget(player: Player)
	saver().release(userKey(player))
	cache[player] = nil
end

function ProfileService.saveAll()
	for _, player in Players:GetPlayers() do
		ProfileService.save(player)
	end
end

return ProfileService
