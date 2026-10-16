--!strict
-- Field contract for runtime records. Nil optionals are omitted on the instance
-- (Luau cannot store nil). Readers treat a missing key as empty.
-- event_traits stays an empty array in the MVP. secondary_element stays unset
-- until MVP_DUAL_ELEMENT is turned on.

return {
	schema_version = 1,
	petInstanceFields = {
		"instance_id",
		"pet_id",
		"quality_mutation",
		"element_mutation",
		"secondary_element",
		"event_traits",
		"equip_slots",
		"sockets",
		"fusion_id",
		"fusion_generation",
		"level",
		"xp",
	},
	notes = {
		event_traits = "array, MVP always empty",
		secondary_element = "reserved empty field",
		fusion_generation = "0 none, 1 first fuse, 2 second fuse",
		sockets = "map of head/body/claw to gem instance id",
	},
}
