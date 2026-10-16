--!strict

local ImportShared
if script ~= nil then
	ImportShared = require(script.Parent.ImportShared)
else
	ImportShared = require("./ImportShared")
end

local Gate = ImportShared("Gate")
local ProfileFactory = ImportShared("ProfileFactory")

local DropService = {}

local function scale(amount: number, multiplier: number): number
	return math.max(0, math.floor(amount * multiplier + 0.5))
end

function DropService.roll(loot: any, rng: () -> number, flags: { [string]: any }, worldEvent: any): { any }
	if not Gate.on(flags, "MVP_DROPS") or loot == nil then
		return {}
	end
	local grants = {}
	for _, entry in loot.rolls do
		if entry.kind == "capture" and not Gate.on(flags, "MVP_CAPTURE") then
			continue
		end
		local chance = entry.chance
		if Gate.on(flags, "MVP_WORLD_EVENTS") and worldEvent then
			for _, modifier in worldEvent.drop_modifiers do
				local idMatch = modifier.id ~= nil and modifier.id == entry.id
				local kindMatch = modifier.kind ~= nil and modifier.kind == entry.kind
				if (idMatch or kindMatch) and modifier.chance_mult then
					chance = math.clamp(chance * modifier.chance_mult, 0, 1)
				end
			end
		end
		if rng() <= chance then
			local amount = entry.min
			if entry.max > entry.min then
				amount = entry.min + math.floor(rng() * (entry.max - entry.min + 1))
			end
			table.insert(grants, {
				kind = entry.kind,
				id = entry.id,
				amount = amount,
			})
		end
	end
	return grants
end

function DropService.apply(profile: any, grants: { any }, opts: any)
	local coinMult = if opts then opts.coinMult or 1 else 1
	local tokenMult = if opts then opts.tokenMult or 1 else 1
	for _, grant in grants do
		if grant.id == "coin" then
			profile.coins += scale(grant.amount, coinMult)
		elseif grant.id == "egg_token" then
			profile.egg_tokens += scale(grant.amount, tokenMult)
		elseif grant.kind == "capture" then
			local names = if opts then opts.captureNames else nil
			local tags = if opts then opts.captureTags else nil
			ProfileFactory.addMaterial(profile, {
				id = grant.id,
				count = grant.amount,
				kind = "capture",
				tag = if tags then tags[grant.id] else nil,
				display_name = if names then names[grant.id] else grant.id,
			})
		else
			local names = if opts then opts.itemNames else nil
			ProfileFactory.addMaterial(profile, {
				id = grant.id,
				count = grant.amount,
				kind = "mat",
				display_name = if names then names[grant.id] else grant.id,
			})
		end
	end
end

return DropService
