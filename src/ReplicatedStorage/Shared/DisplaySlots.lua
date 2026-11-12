--!strict
-- Showcase slots S1–S5. One pet instance may occupy at most one slot.
-- Combat squad membership is a separate list; assigning a slot does not bench a pet.

local DisplaySlots = {}

DisplaySlots.IDS = { "S1", "S2", "S3", "S4", "S5" }

local SLOT_SET: { [string]: boolean } = {
	S1 = true,
	S2 = true,
	S3 = true,
	S4 = true,
	S5 = true,
}

local function isSlot(slotId: any): boolean
	return type(slotId) == "string" and SLOT_SET[slotId] == true
end

local function findPet(profile: any, instanceId: string): any
	if type(profile.pets) ~= "table" then
		return nil
	end
	for _, pet in profile.pets do
		if pet.instance_id == instanceId then
			return pet
		end
	end
	return nil
end

function DisplaySlots.sanitize(profile: any)
	if type(profile) ~= "table" then
		return
	end
	local slots = profile.display_slots
	if type(slots) ~= "table" then
		profile.display_slots = {}
		return
	end
	local owned: { [string]: boolean } = {}
	if type(profile.pets) == "table" then
		for _, pet in profile.pets do
			if type(pet.instance_id) == "string" then
				owned[pet.instance_id] = true
			end
		end
	end
	local nextSlots: { [string]: string } = {}
	local seen: { [string]: boolean } = {}
	for _, slotId in DisplaySlots.IDS do
		local id = slots[slotId]
		if type(id) == "string" and owned[id] == true and seen[id] ~= true then
			nextSlots[slotId] = id
			seen[id] = true
		end
	end
	profile.display_slots = nextSlots
end

function DisplaySlots.release(profile: any, instanceId: string)
	if type(profile) ~= "table" or type(profile.display_slots) ~= "table" then
		return
	end
	for slotId, id in profile.display_slots do
		if id == instanceId then
			profile.display_slots[slotId] = nil
		end
	end
end

function DisplaySlots.rows(profile: any): { any }
	DisplaySlots.sanitize(profile)
	local rows = {}
	for index, slotId in DisplaySlots.IDS do
		rows[index] = {
			id = slotId,
			instanceId = profile.display_slots[slotId],
		}
	end
	return rows
end

-- instanceId nil clears the slot. The same instance on another slot is rejected.
function DisplaySlots.assign(profile: any, slotId: string, instanceId: string?): (boolean, string)
	if not isSlot(slotId) then
		return false, "bad_slot"
	end
	DisplaySlots.sanitize(profile)
	if instanceId == nil then
		profile.display_slots[slotId] = nil
		return true, "ok"
	end
	if findPet(profile, instanceId) == nil then
		return false, "missing_pet"
	end
	for _, other in DisplaySlots.IDS do
		if other ~= slotId and profile.display_slots[other] == instanceId then
			return false, "display_occupied"
		end
	end
	profile.display_slots[slotId] = instanceId
	return true, "ok"
end

return DisplaySlots
