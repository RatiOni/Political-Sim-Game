class_name SaveStore
extends RefCounted


const SAVE_FORMAT_VERSION := 10
const SAVES_DIR := "user://saves"
const SLOT_PATTERN := "^[a-z0-9_-]{1,48}$"
const AUTOSAVE_SLOT := "autosave"
## Written by the app every 1 January.
const YEARLY_AUTOSAVE_SLOT := "autosave_year"
const MANUAL_SLOTS: Array[String] = ["slot_1", "slot_2", "slot_3"]
## The single slot the game used before slots existed.
const LEGACY_SLOT := "godot_slice"

static var _slot_regex: RegEx = null


static func is_valid_slot(slot: String) -> bool:
	if _slot_regex == null:
		_slot_regex = RegEx.new()
		_slot_regex.compile(SLOT_PATTERN)
	return _slot_regex.search(slot) != null


static func save_slot(slot: String, state: GameState, meta: Dictionary = {}) -> Dictionary:
	if not is_valid_slot(slot):
		return {"ok": false, "error": "invalid slot name '%s' (must match %s)" % [slot, SLOT_PATTERN]}
	if state == null:
		return {"ok": false, "error": "cannot save a null GameState"}
	# A figure whose reasons have come apart is re-matched, never a reason to refuse the save (L1).
	var warnings := CauseLedger.rebase(state)
	var invalid := StateValidator.validate(state)
	if not invalid.is_empty():
		return {"ok": false, "error": "refused to save an invalid campaign: %s" % ", ".join(invalid)}
	if DirAccess.make_dir_recursive_absolute(SAVES_DIR) != OK:
		return {"ok": false, "error": "could not create saves directory '%s'" % SAVES_DIR}
	var payload := {"version": SAVE_FORMAT_VERSION, "meta": meta, "state": state.to_dict()}
	var main_path := _path_for(slot, "")
	var tmp_path := _path_for(slot, ".tmp")
	var bak_path := _path_for(slot, ".bak")
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		return {"ok": false, "error": "could not open '%s' for writing" % tmp_path}
	file.store_var(payload)
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK:
		DirAccess.remove_absolute(tmp_path)
		return {"ok": false, "error": "could not write '%s' (error %d)" % [tmp_path, write_error]}
	# An undecodable main file is moved aside, never deleted and never rotated
	# over a good backup. Only decoding is checked: a validation or migration
	# fault is the game's, not the file's, so that file still rotates to .bak.
	if FileAccess.file_exists(main_path) and not (_read_payload(main_path) is Dictionary):
		if DirAccess.rename_absolute(main_path, _aside_path(slot)) != OK:
			DirAccess.remove_absolute(tmp_path)
			return {"ok": false, "error": "could not move the unreadable save in '%s' aside" % slot}
	if FileAccess.file_exists(main_path):
		if DirAccess.rename_absolute(main_path, bak_path) != OK:
			DirAccess.remove_absolute(tmp_path)
			return {"ok": false, "error": "could not archive previous save to '%s'" % bak_path}
	if DirAccess.rename_absolute(tmp_path, main_path) != OK:
		return {"ok": false, "error": "could not publish save to '%s'" % main_path}
	return {"ok": true, "path": main_path, "warnings": warnings}


static func load_slot(slot: String) -> Dictionary:
	if not is_valid_slot(slot):
		return {"ok": false, "error": "invalid slot name '%s' (must match %s)" % [slot, SLOT_PATTERN]}
	var main_path := _path_for(slot, "")
	var bak_path := _path_for(slot, ".bak")
	if not FileAccess.file_exists(main_path):
		if FileAccess.file_exists(bak_path):
			var bak_only := _load_file(bak_path)
			if bak_only.get("ok", false):
				bak_only["from_backup"] = true
				return bak_only
		return {"ok": false, "error": "no save found in slot '%s'" % slot}
	var main_result := _load_file(main_path)
	if main_result.get("ok", false):
		main_result["from_backup"] = false
		return main_result
	if FileAccess.file_exists(bak_path):
		var bak_result := _load_file(bak_path)
		if bak_result.get("ok", false):
			bak_result["from_backup"] = true
			return bak_result
		return {"ok": false, "error": "save in slot '%s' is unreadable (main: %s; .bak: %s)" %
			[slot, main_result.get("error", "unknown error"), bak_result.get("error", "unknown error")]}
	return {"ok": false, "error": "save in slot '%s' is unreadable (main: %s)" %
		[slot, main_result.get("error", "unknown error")]}


## Moves a damaged main file aside to <slot>.json.corrupt (the app calls this
## when a load fails, so autosave never writes over the evidence). False when
## the slot has no main file.
static func quarantine(slot: String) -> bool:
	var main_path := _path_for(slot, "")
	if not is_valid_slot(slot) or not FileAccess.file_exists(main_path):
		return false
	return DirAccess.rename_absolute(main_path, _aside_path(slot)) == OK


## <slot>.json.corrupt, or .corrupt.2, .corrupt.3 ... if earlier evidence is
## already there: nothing set aside is ever overwritten.
static func _aside_path(slot: String) -> String:
	var path := _path_for(slot, ".corrupt")
	var n := 2
	while FileAccess.file_exists(path):
		path = _path_for(slot, ".corrupt.%d" % n)
		n += 1
	return path

static func _read_payload(path: String) -> Variant:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return null
	if bytes[0] == 0x7B or bytes[0] == 0x20 or bytes[0] == 0x0A or bytes[0] == 0x0D or bytes[0] == 0x09:
		var json := JSON.new()
		if json.parse(bytes.get_string_from_utf8()) == OK:
			return json.data
	var file := FileAccess.open(path, FileAccess.READ)
	return null if file == null else file.get_var()


static func _load_file(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {"ok": false, "error": "could not open '%s'" % path}
	var parsed: Variant = _read_payload(path)
	file.close()
	if not (parsed is Dictionary):
		return {"ok": false, "error": "corrupt save in '%s'" % path}
	var migrated := migrate(parsed)
	if not migrated.get("ok", false):
		return {"ok": false, "error": "%s ('%s')" % [migrated["error"], path]}
	# Records that could not be read are left out and named here, never dropped in silence.
	var warnings: Array[String] = []
	var state := GameState.from_dict(migrated["state"], warnings)
	if state == null:
		return {"ok": false, "error": "malformed campaign state in '%s'" % path}
	SaveMigrations.finish(state, int(migrated["from_version"]))
	warnings.append_array(CauseLedger.rebase(state))
	# Validated as NativeGame.load will see it, on a copy, so a current save comes back exactly as it was written.
	var probe := GameState.from_dict(state.to_dict())
	if probe == null:
		return {"ok": false, "error": "malformed campaign state in '%s'" % path}
	BudgetSim.ensure_budget_state(probe)
	ForeignSim.ensure(probe)
	var invalid := StateValidator.validate(probe)
	if not invalid.is_empty():
		return {"ok": false, "error": "campaign in '%s' failed validation: %s" % [path, ", ".join(invalid)]}
	return {"ok": true, "state": state, "warnings": warnings}


## Stepwise save upgrades: MIGRATIONS[n] turns a version-n state dictionary into
## version n+1. When SAVE_FORMAT_VERSION goes up, add the step for the old number
## here and a frozen fixture under tests/native/fixtures/saves/. Never edit a
## shipped step: players' saves have already been read through it.
## The rule (review S10): a change a default can cover needs no step; one that
## cannot be defaulted bumps the version; a one-time upgrade lives in
## SaveMigrations, as a step here or in SaveMigrations.finish, and nowhere else.
static var MIGRATIONS: Dictionary = {1: SaveMigrations.v1_to_v2, 2: SaveMigrations.v2_to_v3, 3: SaveMigrations.v3_to_v4, 4: SaveMigrations.v4_to_v5, 5: SaveMigrations.v5_to_v6, 6: SaveMigrations.v6_to_v7, 7: SaveMigrations.v7_to_v8, 8: SaveMigrations.v8_to_v9, 9: SaveMigrations.v9_to_v10}


static func _version_of(v: Variant) -> int:
	if typeof(v) == TYPE_INT:
		return v
	if typeof(v) == TYPE_FLOAT and v == floorf(v):
		return int(v)
	return -1


## {ok, state, from_version} with the state upgraded to `target`, or {ok: false, error}.
static func migrate(payload: Dictionary, target: int = SAVE_FORMAT_VERSION, steps: Dictionary = MIGRATIONS) -> Dictionary:
	var version := _version_of(payload.get("version"))
	if version < 1:
		return {"ok": false, "error": "unreadable save version"}
	if version > target:
		return {"ok": false, "error": "this save was made by a newer version of Ardenia (format %d, this build reads up to %d)" % [version, target]}
	var state_data: Variant = payload.get("state")
	if not (state_data is Dictionary):
		return {"ok": false, "error": "missing 'state' object"}
	var state: Dictionary = state_data
	var from_version := version
	while version < target:
		if not steps.has(version):
			return {"ok": false, "error": "no migration from save format %d" % version}
		state = (steps[version] as Callable).call(state)
		version += 1
	return {"ok": true, "state": state, "from_version": from_version}


static func _path_for(slot: String, suffix: String) -> String:
	return "%s/%s.json%s" % [SAVES_DIR, slot, suffix]


## The slots a player sees: autosave, the three manual slots, and the old
## single save if one is on disk.
static func player_slots() -> Array[String]:
	var slots: Array[String] = [AUTOSAVE_SLOT]
	slots.append_array(MANUAL_SLOTS)
	slots.append(YEARLY_AUTOSAVE_SLOT)
	if FileAccess.file_exists(_path_for(LEGACY_SLOT, "")):
		slots.append(LEGACY_SLOT)
	return slots


static func slot_label(slot: String) -> String:
	if slot == AUTOSAVE_SLOT:
		return "Autosave"
	if slot == YEARLY_AUTOSAVE_SLOT:
		return "Yearly autosave"
	if slot == LEGACY_SLOT:
		return "Earlier save"
	if slot.begins_with("slot_"):
		return "Slot %s" % slot.trim_prefix("slot_")
	return slot.capitalize()


## What a slot holds, for a list: whose campaign, its date, when it was saved.
## A save written before labels existed reports empty strings, not an error.
static func slot_info(slot: String) -> Dictionary:
	var path := _path_for(slot, "")
	if not is_valid_slot(slot) or not FileAccess.file_exists(path):
		return {"slot": slot, "exists": false}
	var modified := FileAccess.get_modified_time(path)
	var cached: Dictionary = _slot_info_cache.get(path, {})
	if int(cached.get("saved_unix", -1)) == modified and int(cached.get("size", -1)) == _file_size(path):
		return (cached["info"] as Dictionary).duplicate()
	var info := {"slot": slot, "exists": true, "saved_unix": modified, "date_text": "", "leader": ""}
	var parsed: Variant = _read_payload(path)
	if parsed is Dictionary and (parsed as Dictionary).get("meta") is Dictionary:
		var meta: Dictionary = parsed["meta"]
		info["date_text"] = String(meta.get("date_text", ""))
		info["leader"] = String(meta.get("leader", ""))
	_slot_info_cache[path] = {"saved_unix": modified, "size": _file_size(path), "info": info.duplicate()}
	return info


## slot_info decodes a whole save, so the list keeps each answer until the
## file's modified time or size changes.
static var _slot_info_cache: Dictionary = {}


static func _file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	return -1 if f == null else int(f.get_length())


static func most_recent_slot(slots: Array[String]) -> String:
	var best := ""
	var best_time := -1
	for slot in slots:
		var info := slot_info(slot)
		if bool(info["exists"]) and int(info["saved_unix"]) > best_time:
			best = slot
			best_time = int(info["saved_unix"])
	return best
