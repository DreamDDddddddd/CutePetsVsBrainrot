--!strict
-- Pure save layer (no `game`): pack/hydrate + UpdateAsync session lock. Testable with a fake store.
--
-- Record: { schema = 2, session = <token>, saved_at = <os.time>, data = pack(profile) }
-- Lock: load() takes the session over (last login wins); any later save() from a session that no
-- longer owns the record is rejected, so two live servers can never both write the same eggs.
-- Unpublished build: schema 2 lives under a NEW store key; v1 saves are ignored (not migrated).

local SaveStore = {}

SaveStore.SCHEMA = 2
SaveStore.STORE_NAME = "CutePetsVsBrainrot_Profile_v2"

local function copyIncubator(raw: any): any
	local state = { slots = {}, slot_count = 2 }
	if type(raw) == "table" and type(raw.slots) == "table" then
		for i = 1, 2 do
			local e = raw.slots[i] or raw.slots[tostring(i)]
			if type(e) == "table" and type(e.egg_id) == "string" and type(e.ready_at) == "number" then
				state.slots[i] = {
					egg_id = e.egg_id,
					pool_id = type(e.pool_id) == "string" and e.pool_id or nil,
					placed_at = type(e.placed_at) == "number" and e.placed_at or 0,
					ready_at = e.ready_at,
				}
			end
		end
	end
	return state
end

function SaveStore.pack(data: any): any
	return {
		coins = data.coins,
		egg_tokens = data.egg_tokens,
		vip = data.vip == true,
		pets = data.pets,
		formation = data.formation,
		materials = data.materials,
		gems = data.gems,
		pity = data.pity,
		size_pity = data.size_pity,
		seq = data.seq,
		stats = data.stats,
		flags = data.flags,
		base_level = data.base_level,
		equipped_base_skin = data.equipped_base_skin,
		best_wave = data.best_wave,
		display_slots = data.display_slots or {},
		incubator = copyIncubator(data.incubator),
		carrying_egg = data.carrying_egg,
	}
end

function SaveStore.hydrate(saved: any): any
	saved.log = {}
	saved.hatchSeq = 0
	saved.hatchReceipts = {}
	saved.coins = saved.coins or 0
	saved.egg_tokens = saved.egg_tokens or 0
	saved.pets = saved.pets or {}
	if type(saved.formation) ~= "table" then
		saved.formation = nil
	end
	saved.materials = saved.materials or {}
	saved.gems = saved.gems or {}
	saved.pity = saved.pity or {}
	if type(saved.size_pity) ~= "number" or saved.size_pity ~= saved.size_pity then
		saved.size_pity = 0
	end
	saved.size_pity = math.clamp(math.floor(saved.size_pity), 0, 14)
	saved.seq = saved.seq or 1
	saved.stats = saved.stats or { matches = 0, hatches = 0, fuses = 0, combines = 0 }
	if type(saved.flags) ~= "table" then
		saved.flags = {}
	end
	saved.flags.base_first_discount_used = saved.flags.base_first_discount_used == true
	saved.flags.trait_first_discount_used = saved.flags.trait_first_discount_used == true
	saved.flags.pvp_allow_be_stolen = saved.flags.pvp_allow_be_stolen == true
	saved.flags.pvp_participate = saved.flags.pvp_participate == true
	saved.flags.kids_mode = saved.flags.kids_mode == true
	saved.flags.unlock_steal_pve = saved.flags.unlock_steal_pve == true
	saved.flags.steal_guide_seen = saved.flags.steal_guide_seen == true
	if type(saved.base_level) ~= "number" then
		saved.base_level = 1
	end
	if type(saved.equipped_base_skin) ~= "string" then
		saved.equipped_base_skin = "BaseSkin_Default"
	end
	if type(saved.best_wave) ~= "number" then
		saved.best_wave = 0
	end
	if type(saved.display_slots) ~= "table" then
		saved.display_slots = {}
	end
	saved.incubator = copyIncubator(saved.incubator)
	if type(saved.carrying_egg) ~= "table" then
		saved.carrying_egg = nil
	end
	return saved
end

-- ds: nil (Studio w/o API) or { GetAsync, UpdateAsync }. clock: os.time-like.
function SaveStore.new(ds: any, session: string, clock: () -> number)
	local self = {}
	local held: { [string]: boolean } = {}

	-- Returns (data|nil, ok). ok=false means the store errored: caller must not treat as a fresh
	-- profile that is safe to overwrite (save() stays refused until a load succeeds).
	function self.load(key: string): (any, boolean)
		if ds == nil then
			return nil, false
		end
		local loaded = nil
		local okCall = pcall(function()
			ds:UpdateAsync(key, function(old)
				local rec = old
				if type(rec) ~= "table" or rec.schema ~= SaveStore.SCHEMA or type(rec.data) ~= "table" then
					rec = { schema = SaveStore.SCHEMA, data = nil }
				end
				rec.session = session
				rec.saved_at = clock()
				loaded = rec.data
				return rec
			end)
		end)
		if not okCall then
			return nil, false
		end
		held[key] = true
		if type(loaded) == "table" and type(loaded.pets) == "table" then
			return SaveStore.hydrate(loaded), true
		end
		return nil, true
	end

	function self.save(key: string, data: any): boolean
		if ds == nil or not held[key] then
			return false
		end
		local wrote = false
		local okCall = pcall(function()
			ds:UpdateAsync(key, function(old)
				if type(old) ~= "table" or old.session ~= session then
					return nil -- another session owns it: refuse, never merge a second copy
				end
				wrote = true
				return { schema = SaveStore.SCHEMA, session = session, saved_at = clock(), data = SaveStore.pack(data) }
			end)
		end)
		if okCall and not wrote then
			held[key] = nil
		end
		return okCall and wrote
	end

	function self.release(key: string)
		held[key] = nil
	end

	return self
end

return SaveStore
