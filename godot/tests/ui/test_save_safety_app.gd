extends SceneTree

## The app's side of save safety:
## a slot that failed to load is never autosaved over in that session, and the
## damaged file is kept as .corrupt; a load from the backup says so, in a line
## that fits at 720; and a second autosave is written each 1 January.

const T = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")
const SLOT := "test_save_safety_app"
const AUTO := "test_save_safety_auto"
const YEARLY := SaveStore.YEARLY_AUTOSAVE_SLOT


func _initialize() -> void:
	_run.call_deferred()


func _path(slot: String, suffix := "") -> String:
	return "%s/%s.json%s" % [SaveStore.SAVES_DIR, slot, suffix]


func _wipe() -> void:
	for slot in [SLOT, AUTO, YEARLY]:
		for suffix in ["", ".tmp", ".bak", ".corrupt"]:
			if FileAccess.file_exists(_path(slot, suffix)):
				DirAccess.remove_absolute(_path(slot, suffix))


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _header(app: Node) -> Label:
	return app._notice._header


func _fits(label: Label) -> bool:
	var font := label.get_theme_font("font")
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, label.get_theme_font_size("font_size")).x <= label.size.x + 0.5


func _run() -> void:
	var t = T.new()
	var h = AppHarness.new(self, SLOT)
	_wipe()
	var app: Node = await h.fresh("government")
	var game: Node = root.get_node("NativeGame")
	app.autosave_slot = AUTO

	# 1. A damaged slot: the load fails, the file is kept as .corrupt, and the
	#    autosave never writes over that slot this session.
	DirAccess.make_dir_recursive_absolute(SaveStore.SAVES_DIR)
	_write(_path(AUTO), "{ not a save")
	app.save_slot = AUTO
	t.truth(not app._do_load(), "sanity: a damaged slot does not load")
	t.truth(FileAccess.file_exists(_path(AUTO, ".corrupt")), "the damaged file is kept as .corrupt")
	t.equal(FileAccess.get_file_as_string(_path(AUTO, ".corrupt")), "{ not a save", "unchanged")
	app._autosave()
	t.truth(not FileAccess.file_exists(_path(AUTO)), "the autosave does not write over the slot that failed")
	# U21: the header gives the short form, the footer the reason.
	t.equal(_header(app).text, "NOT SAVED", "the header says it was not saved")
	t.truth(app._notice._footer.text.to_lower().contains("not autosaved"), "and the footer says why (%s)" % app._notice._footer.text)

	# The other branch: a slot that has not failed autosaves as before.
	app.autosave_slot = SLOT
	app._autosave()
	t.truth(FileAccess.file_exists(_path(SLOT)), "a sound slot still autosaves")

	# 2. A damaged main file over a good backup: the load comes from the backup
	#    and says so, whole at 720.
	app.save_slot = SLOT
	app._do_save()
	app._do_save()  # the second save rotates the first to .bak
	t.truth(FileAccess.file_exists(_path(SLOT, ".bak")), "sanity: the slot has a backup")
	_write(_path(SLOT), "{ damaged")
	t.truth(app._do_load(), "a damaged main file over a good backup still loads")
	t.equal(_header(app).text, "LOADED", "the header says it loaded")
	t.truth(app._notice._footer.text.contains("backup"), "and the footer says it came from the backup (%s)" % app._notice._footer.text)
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		app._resize_layout()
		await h.frames(3)
		# The header holds the short form (U21); the footer keeps the line whole.
		var footer: Label = app._notice._footer
		t.truth(footer.text.contains("backup") and _fits(footer), "%d: the backup notice reads whole in the footer (%s, %.0f px)" % [size.y, footer.text, footer.size.x])
	_wipe()
	app._do_save()
	t.truth(app._do_load(), "sanity: a sound load")
	t.truth(not _header(app).text.contains("backup"), "a normal load does not mention the backup (%s)" % _header(app).text)

	# 3. The yearly autosave: written when the month rolls into January, not otherwise.
	app.autosave_slot = SLOT
	var state: GameState = game._state
	state.month = 11
	app._apply_day_result({"ok": true, "month_rolled": true})
	t.truth(not FileAccess.file_exists(_path(YEARLY)), "an ordinary month writes no yearly autosave")
	state.month = 1
	app._apply_day_result({"ok": true, "month_rolled": true})
	t.truth(FileAccess.file_exists(_path(YEARLY)), "1 January writes the yearly autosave")

	_wipe()
	h.finish()
	quit(t.finish())
