extends SceneTree

## The region dossier lists what the player did there (slice 2a V1) and still
## fits 720 high with those lines in it; a region nobody acted on adds none.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	_run.call_deferred()


func _texts(app: Node) -> Array:
	var out: Array = []
	for child in app.find_child("RegionBody", true, false).get_children():
		if child is Label:
			out.append((child as Label).text)
	return out


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_dossier_history")
	var app: Node = await h.fresh("government")
	root.size = Vector2i(1280, 720)
	app._resize_layout()
	await h.frames(3)
	app._select_region("darev")
	app._open_region_panel()
	await h.frames(3)
	var quiet := _texts(app)
	t.truth(not quiet.any(func(s: String) -> bool: return s.contains("You promised")), "a region nobody acted on lists nothing done (%s)" % [quiet])
	app._close_region_panel()
	var result: Dictionary = app._game.start_regional_program("anera", "public_works")
	t.truth(bool(result.get("ok", false)), "a programme starts in Anera (%s)" % result.get("error", ""))
	app._flush_snapshot()
	app._select_region("anera")
	app._open_region_panel()
	await h.frames(3)
	var lines := _texts(app).filter(func(s: String) -> bool: return s.contains("You promised"))
	t.equal(lines.size(), 1, "the Anera dossier lists the programme (%s)" % [lines])
	t.truth(app.get_combined_minimum_size().y <= 720.0, "and still fits 720 high (%.0f)" % app.get_combined_minimum_size().y)
	quit(t.finish())
