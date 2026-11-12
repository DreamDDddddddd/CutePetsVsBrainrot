--!strict
-- VIP Gamepass wiring. id 0 means the producer has not created the pass yet.
-- Studio can grant it locally. Live servers only trust MarketplaceService.

local MarketplaceStub = {}

function MarketplaceStub.coinMultiplier(profile: any, product: any, flags: { [string]: any }): number
	if profile.vip == true and flags.MVP_VIP == true and product and product.grants then
		return product.grants.coin_multiplier or 1
	end
	return 1
end

function MarketplaceStub.tokenMultiplier(profile: any, product: any, flags: { [string]: any }): number
	if profile.vip == true and flags.MVP_VIP == true and product and product.grants then
		return product.grants.egg_token_multiplier or 1
	end
	return 1
end

function MarketplaceStub.grantVip(profile: any, product: any)
	profile.vip = true
	if profile.vip_session_egg ~= true then
		profile.vip_session_egg = true
		local extra = 0
		if product and product.grants then
			extra = product.grants.daily_extra_egg or 0
		end
		profile.egg_tokens += extra
	end
end

function MarketplaceStub.devGrant(
	profile: any,
	product: any,
	isStudio: boolean,
	flags: { [string]: any }
): (boolean, string)
	if not isStudio or flags.MVP_VIP ~= true then
		return false, "dev_grant_refused"
	end
	MarketplaceStub.grantVip(profile, product)
	return true, "ok"
end

function MarketplaceStub.attach(deps: any)
	local MarketplaceService = game:GetService("MarketplaceService")
	local product = deps.products.byId.vip
	local passId = product.roblox_gamepass_id

	if passId ~= 0 and deps.flags.MVP_VIP == true then
		MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, id, purchased)
			if purchased ~= true or id ~= passId then
				return
			end
			local profile = deps.getProfile(player)
			if profile == nil then
				return
			end
			MarketplaceStub.grantVip(profile, product)
			player:SetAttribute("CutePetsVsBrainrotVip", true)
			player:SetAttribute("ChatTag", product.grants.chat_tag)
			deps.push(player)
			deps.analytics("vip_purchased", passId)
		end)
	end

	pcall(function()
		MarketplaceService.ProcessReceipt = function(receipt)
			deps.analytics("process_receipt", receipt.ProductId)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end)
end

function MarketplaceStub.syncOwnership(player: any, profile: any, deps: any)
	local product = deps.products.byId.vip
	local passId = product.roblox_gamepass_id
	if passId == 0 or deps.flags.MVP_VIP ~= true then
		if profile.vip == true then
			player:SetAttribute("CutePetsVsBrainrotVip", true)
			player:SetAttribute("ChatTag", product.grants.chat_tag)
		end
		return
	end
	task.spawn(function()
		local ok, owns = pcall(function()
			return game:GetService("MarketplaceService"):UserOwnsGamePassAsync(player.UserId, passId)
		end)
		if ok and owns == true then
			MarketplaceStub.grantVip(profile, product)
			player:SetAttribute("CutePetsVsBrainrotVip", true)
			player:SetAttribute("ChatTag", product.grants.chat_tag)
			deps.push(player)
		end
	end)
end

return MarketplaceStub
