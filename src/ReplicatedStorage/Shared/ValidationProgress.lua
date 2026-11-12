--!strict
-- E-VALID-SKIN + E-VALID-FUSE + E-VALID-SHIELD + E-VALID-BOOST: validation-level break-complete progress.
-- Schema (nailed):
--   profile.validProgress.done_skin / done_fuse / done_trait / done_shield / done_boost : boolean
-- Active context: profile.validationLevelId : string?
-- Failures / cancel / wrong levelId never write. Shared done_skin for h_skin_pve+h_skin_pvp.

local ValidationProgress = {}

ValidationProgress.SKIN_LEVEL_IDS = { "h_skin_pve", "h_skin_pvp" }
ValidationProgress.FUSE_LEVEL_IDS = { "h_fuse41" }
ValidationProgress.TRAIT_LEVEL_IDS = { "h_trait" }
ValidationProgress.SHIELD_LEVEL_IDS = { "h_shield" }
ValidationProgress.BOOST_LEVEL_IDS = { "h_boost" }

function ValidationProgress.isSkinLevel(levelId: any): boolean
	return levelId == "h_skin_pve" or levelId == "h_skin_pvp"
end

function ValidationProgress.isFuse41Level(levelId: any): boolean
	return levelId == "h_fuse41"
end

function ValidationProgress.isTraitLevel(levelId: any): boolean
	return levelId == "h_trait"
end

function ValidationProgress.isShieldLevel(levelId: any): boolean
	return levelId == "h_shield"
end

function ValidationProgress.isBoostLevel(levelId: any): boolean
	return levelId == "h_boost"
end

function ValidationProgress.ensure(profile: any): any
	if type(profile.validProgress) ~= "table" then
		profile.validProgress = {
			done_skin = false,
			done_fuse = false,
			done_trait = false,
			done_shield = false,
			done_boost = false,
		}
	end
	local progress = profile.validProgress
	if progress.done_skin ~= true then
		progress.done_skin = false
	end
	if progress.done_fuse ~= true then
		progress.done_fuse = false
	end
	if progress.done_trait ~= true then
		progress.done_trait = false
	end
	if progress.done_shield ~= true then
		progress.done_shield = false
	end
	if progress.done_boost ~= true then
		progress.done_boost = false
	end
	return progress
end

-- Call from WaveRunner.start when a level begins.
-- Same-id retry keeps that feature's done_*; formal clears active context (no mis-write).
function ValidationProgress.prime(profile: any, levelId: any)
	local id = if type(levelId) == "string" then levelId else nil
	if id == nil or id == "" or id == "map_01" then
		profile.validationLevelId = nil
		return
	end
	local prevId = profile.validationLevelId
	local prev = ValidationProgress.ensure(profile)
	profile.validationLevelId = id
	if ValidationProgress.isSkinLevel(id) then
		if prevId ~= id then
			prev.done_skin = false
		end
	elseif ValidationProgress.isFuse41Level(id) then
		if prevId ~= id then
			prev.done_fuse = false
		end
	elseif ValidationProgress.isTraitLevel(id) then
		if prevId ~= id then
			prev.done_trait = false
		end
	elseif ValidationProgress.isShieldLevel(id) then
		if prevId ~= id then
			prev.done_shield = false
		end
	elseif ValidationProgress.isBoostLevel(id) then
		if prevId ~= id then
			prev.done_boost = false
		end
	end
end

function ValidationProgress.clearActive(profile: any)
	profile.validationLevelId = nil
end

-- VH-01: steal→incubate success → done_skin. Only when active validationLevelId is a skin level.
function ValidationProgress.onIncubateSuccess(profile: any): boolean
	local levelId = profile.validationLevelId
	if not ValidationProgress.isSkinLevel(levelId) then
		return false
	end
	local progress = ValidationProgress.ensure(profile)
	progress.done_skin = true
	return true
end

-- VH-05: CombinePets success → done_fuse. Only when active validationLevelId is h_fuse41.
function ValidationProgress.onCombineSuccess(profile: any): boolean
	local levelId = profile.validationLevelId
	if not ValidationProgress.isFuse41Level(levelId) then
		return false
	end
	local progress = ValidationProgress.ensure(profile)
	progress.done_fuse = true
	return true
end

-- VH-08: FusePet confirm success → done_trait. Only when active validationLevelId is h_trait.
function ValidationProgress.onTraitFuseSuccess(profile: any): boolean
	local levelId = profile.validationLevelId
	if not ValidationProgress.isTraitLevel(levelId) then
		return false
	end
	local progress = ValidationProgress.ensure(profile)
	progress.done_trait = true
	return true
end

-- VH-11: invuln window open (≥1) → done_shield. Only when active validationLevelId is h_shield.
-- No skin-tier / paid-skin gate: T0 DEFAULT_ID auto window is enough (VH-12).
function ValidationProgress.onShieldWindowOpen(profile: any): boolean
	local levelId = profile.validationLevelId
	if not ValidationProgress.isShieldLevel(levelId) then
		return false
	end
	local progress = ValidationProgress.ensure(profile)
	progress.done_shield = true
	return true
end

-- VH-14: FrontlineBoost.request ok (speed window open) → done_boost.
-- Only when active validationLevelId is h_boost. Failures / not-ready / wrong level never write.
function ValidationProgress.onBoostActivated(profile: any): boolean
	local levelId = profile.validationLevelId
	if not ValidationProgress.isBoostLevel(levelId) then
		return false
	end
	local progress = ValidationProgress.ensure(profile)
	progress.done_boost = true
	return true
end

-- Read-model for StateView / session.public / gray-box.
function ValidationProgress.view(profile: any): any
	local progress = if type(profile) == "table" and type(profile.validProgress) == "table"
		then profile.validProgress
		else nil
	local levelId = if type(profile) == "table" then profile.validationLevelId else nil
	return {
		done_skin = progress ~= nil and progress.done_skin == true,
		done_fuse = progress ~= nil and progress.done_fuse == true,
		done_trait = progress ~= nil and progress.done_trait == true,
		done_shield = progress ~= nil and progress.done_shield == true,
		done_boost = progress ~= nil and progress.done_boost == true,
		levelId = levelId,
		activeSkin = ValidationProgress.isSkinLevel(levelId),
		activeFuse = ValidationProgress.isFuse41Level(levelId),
		activeTrait = ValidationProgress.isTraitLevel(levelId),
		activeShield = ValidationProgress.isShieldLevel(levelId),
		activeBoost = ValidationProgress.isBoostLevel(levelId),
	}
end

return ValidationProgress
