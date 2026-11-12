--!strict
-- Field contract for runtime records (pet instances). This file only lists names
-- and notes; it holds no logic. 运行时记录的字段合同：只列字段名与说明，不含逻辑。
-- ProfileFactory creates/mutates these records and StateView reads them to build
-- the client view; both must stick to the field list below.
-- Nil optionals are omitted on the instance (Luau cannot store nil). Readers treat
-- a missing key as empty. 可选字段为 nil 时实例上不写该 key，读取方按「空」处理。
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
		"size_tier",
		"weight_norm",
	},
	-- Notes are documentation only; keys match petInstanceFields names.
	notes = {
		-- array, MVP always empty / 数组，MVP 阶段恒为空
		event_traits = "array, MVP always empty",
		-- optional 0..1 weight, default 0; feeds BaseHp only / 可选 0..1 重量，缺省 0，仅影响基地血量
		weight_norm = "optional number 0..1, default 0",
		-- reserved empty field, unset until MVP_DUAL_ELEMENT is on / 预留空字段，双元素开关打开前不写
		secondary_element = "reserved empty field",
		-- 0 none, 1 first fuse, 2 second fuse / 0 未融合，1 一次融合，2 二次融合
		fusion_generation = "0 none, 1 first fuse, 2 second fuse",
		-- map of head/body/claw to gem instance id / 部位（头/身/爪）到宝石实例 id 的映射
		sockets = "map of head/body/claw to gem instance id",
	},
}
