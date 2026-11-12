--!strict
-- M0 incubator: server-authoritative egg slots. ready_at is ALWAYS computed here from the
-- server clock; callers never pass a duration or timestamp (SE-02 / SE-03).

local function sibling(name: string): any
	if script ~= nil then
		return require(script.Parent:WaitForChild(name))
	end
	return require("./" .. name)
end

local ProfileFactory = sibling("ProfileFactory")

local Incubator = {}

Incubator.SLOT_COUNT = 2
Incubator.HATCH_SECONDS = 60 -- placeholder duration; server-side only
Incubator.CLAIM_COINS = 25 -- placeholder small coin payout on Claim (M1)

-- egg_id -> pet_id placeholder mapping for M0 (real pool lookup lands with M1)
Incubator.EGG_PET = {
	egg_starter = "pet_01",
	egg_grass = "pet_02",
}

function Incubator.newState(): any
	return { slots = {}, slot_count = Incubator.SLOT_COUNT }
end

local function validSlot(profile: any, slot: any): number?
	if type(slot) ~= "number" or slot ~= math.floor(slot) then
		return nil
	end
	local count = profile.incubator and profile.incubator.slot_count or Incubator.SLOT_COUNT
	if slot < 1 or slot > count then
		return nil
	end
	return slot
end

-- Client-facing slice for StateView: display only (ready is decided by claim() on the server).
function Incubator.view(profile: any, now: number): any
	local rows = {}
	local count = profile.incubator and profile.incubator.slot_count or Incubator.SLOT_COUNT
	for i = 1, count do
		local e = profile.incubator and profile.incubator.slots[i]
		if e == nil then
			rows[i] = { slot = i, state = "empty" }
		else
			local left = math.max(0, math.ceil(e.ready_at - now))
			rows[i] = {
				slot = i,
				state = if now >= e.ready_at then "ready" else "incubating",
				eggId = e.egg_id,
				readyIn = left,
			}
		end
	end
	return { slots = rows, claimCoins = Incubator.CLAIM_COINS }
end

-- Only (slot, eggId) come from the client. `now` is os.time() on the server.
function Incubator.incubate(profile: any, slot: any, eggId: any, now: number, poolId: string?): (boolean, string)
	local index = validSlot(profile, slot)
	if index == nil then
		return false, "bad_slot"
	end
	if type(eggId) ~= "string" or Incubator.EGG_PET[eggId] == nil then
		return false, "bad_egg"
	end
	local slots = profile.incubator.slots
	if slots[index] ~= nil then
		return false, "slot_busy"
	end
	slots[index] = {
		egg_id = eggId,
		pool_id = poolId,
		placed_at = now,
		ready_at = now + Incubator.HATCH_SECONDS,
	}
	return true, "ok"
end

function Incubator.claim(profile: any, slot: any, now: number, level: number?): (boolean, string, any?)
	local index = validSlot(profile, slot)
	if index == nil then
		return false, "bad_slot", nil
	end
	local slots = profile.incubator.slots
	local entry = slots[index]
	if entry == nil then
		return false, "empty_slot", nil
	end
	if type(entry.ready_at) ~= "number" or now < entry.ready_at then
		return false, "not_ready", nil
	end
	local petId = Incubator.EGG_PET[entry.egg_id]
	if petId == nil then
		return false, "bad_egg", nil
	end
	slots[index] = nil
	profile.coins = (profile.coins or 0) + Incubator.CLAIM_COINS
	local pet = ProfileFactory.addPet(profile, {
		pet_id = petId,
		quality_mutation = "Normal",
		element_mutation = "grass",
		level = level or 1,
	})
	return true, "ok", pet
end

return Incubator
