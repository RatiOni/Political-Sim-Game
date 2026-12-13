extends SceneTree

## Review S1: a save never publishes an invalid state, never rotates an
## unreadable main file over a good backup, and a main file that parses but
## fails validation loads the backup instead (and says so).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const SaveStoreScript = preload("res://scripts/native/state/save_store.gd")

const SLOT := "s1test-safety"


func _campaign(content: Dictionary) -> GameState:
	return GameFactoryScript.new_campaign(content, {"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})


func _path(suffix: String) -> String:
	return "user://saves/%s.json%s" % [SLOT, suffix]


func _clean() -> void:
	for suffix in ["", ".bak", ".tmp", ".corrupt", ".corrupt.2"]:
		if FileAccess.file_exists(_path(suffix)):
			DirAccess.remove_absolute(_path(suffix))


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	_clean()

	# Two good saves: main holds the later day, .bak the earlier.
	var good := _campaign(content)
	t.truth(SaveStoreScript.save_slot(SLOT, good).ok, "a valid state saves")
	good.day += 1
	t.truth(SaveStoreScript.save_slot(SLOT, good).ok, "a second valid save rotates the first to .bak")
	var good_main := FileAccess.get_file_as_bytes(_path(""))
	var good_bak := FileAccess.get_file_as_bytes(_path(".bak"))
	var loaded := SaveStoreScript.load_slot(SLOT)
	t.truth(loaded.ok and not bool(loaded.get("from_backup", true)), "a good main file loads, not from the backup")

	# An invalid state is refused and nothing on disk changes.
	var bad := _campaign(content)
	bad.insurgency_pressure = 5.0
	var refused := SaveStoreScript.save_slot(SLOT, bad)
	t.truth(not refused.ok, "an invalid state is not written: %s" % refused.get("error", ""))
	t.equal(FileAccess.get_file_as_bytes(_path("")), good_main, "the main file is untouched")
	t.equal(FileAccess.get_file_as_bytes(_path(".bak")), good_bak, "the backup is untouched")

	# A main file that parses but fails validation loads the backup.
	var f := FileAccess.open(_path(""), FileAccess.WRITE)
	f.store_var({"version": SaveStoreScript.SAVE_FORMAT_VERSION, "meta": {}, "state": bad.to_dict()})
	f.close()
	var fell_back := SaveStoreScript.load_slot(SLOT)
	t.truth(fell_back.ok, "an invalid main file falls back: %s" % fell_back.get("error", ""))
	t.truth(bool(fell_back.get("from_backup", false)), "and the result says it came from the backup")

	# A corrupt main file is not rotated over the good backup by the next save.
	var junk := FileAccess.open(_path(""), FileAccess.WRITE)
	junk.store_string("not a save")
	junk.close()
	good.day += 1
	t.truth(SaveStoreScript.save_slot(SLOT, good).ok, "saving over a corrupt main file succeeds")
	t.equal(FileAccess.get_file_as_bytes(_path(".bak")), good_bak, "the good backup survives a corrupt main file")
	t.equal(FileAccess.get_file_as_string(_path(".corrupt")), "not a save", "and the unreadable main file is kept aside as .corrupt, never deleted")
	var after := SaveStoreScript.load_slot(SLOT)
	t.truth(after.ok and not bool(after.get("from_backup", true)) and (after.state as GameState).day == good.day,
		"the new save is the main file")

	# Quarantine keeps a damaged main file aside as .corrupt (for the app, U1).
	var junk2 := FileAccess.open(_path(""), FileAccess.WRITE)
	junk2.store_string("damaged")
	junk2.close()
	t.truth(SaveStoreScript.quarantine(SLOT), "quarantine moves the damaged file")
	t.truth(FileAccess.file_exists(_path(".corrupt.2")) and not FileAccess.file_exists(_path("")), "it now sits at .corrupt.2")
	t.equal(FileAccess.get_file_as_string(_path(".corrupt")), "not a save", "and the earlier evidence at .corrupt is not overwritten")
	t.truth(not SaveStoreScript.quarantine(SLOT), "nothing to quarantine on an empty slot")

	# NativeGame.load reports where the campaign came from.
	var game = preload("res://scripts/native/native_game.gd").new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": 424242})
	t.truth(game.save(SLOT).ok and game.save(SLOT).ok, "the game saves twice")
	t.equal(bool(game.load(SLOT).get("from_backup", true)), false, "a clean load is not from the backup")
	var bad_main := FileAccess.open(_path(""), FileAccess.WRITE)
	bad_main.store_var({"version": SaveStoreScript.SAVE_FORMAT_VERSION, "meta": {}, "state": bad.to_dict()})
	bad_main.close()
	var via_game: Dictionary = game.load(SLOT)
	t.truth(via_game.ok and bool(via_game.get("from_backup", false)), "NativeGame.load says it came from the backup")
	game.free()

	_clean()
	quit(t.finish())
