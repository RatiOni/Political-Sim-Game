extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const TEST_SLOT := "test_orientation_desk"

var t = TestSupportScript.new()
var app: Node = null
var game: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _frames(count: int = 2) -> void:
	for _i in range(count):
		await process_frame


func _fresh() -> void:
	if app != null:
		app.queue_free()
		await _frames()
	root.get_node("GameFlow").start_mode = "new"
	root.get_node("GameFlow").pending_seed = 424242
	app = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = TEST_SLOT
	app.autosave_slot = ""
	root.add_child(app)
	game = root.get_node("NativeGame")
	await _frames(3)


func _wipe_slot() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/%s.json%s" % [TEST_SLOT, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _run() -> void:
	_wipe_slot()
	await _test_the_desk_shows_where_ardenia_stands(t)
	_wipe_slot()
	if app != null:
		app.queue_free()
	quit(t.finish())


func _test_the_desk_shows_where_ardenia_stands(t) -> void:
	await _fresh()
	app._open_diplomacy()
	await _frames()
	var powers: GridContainer = app.find_child("OrientationPowers", true, false)
	var shown := " ".join(PackedStringArray(powers.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text) + powers.find_children("*", "Button", true, false).map(func(b: Button) -> String: return b.text)))
	t.truth(shown.contains("KRASOVA") and shown.contains("Leverage"), "the desk lists each power's hold over Ardenia")
	var decimal := RegEx.create_from_string("[0-9][.][0-9]")
	t.truth(decimal.search(shown) == null, "in words, not model decimals (%s)" % shown)
	var cells := powers.find_children("Power_*_leverage", "Label", true, false)
	t.truth(not cells.is_empty(), "each power has a leverage cell")
	var hover: Array = cells[0].get_meta("effect_hover", ["", "", []])
	t.truth(String(hover[1]) != "" and String(hover[2][0]["text"]).contains("%"), "whose hover says what it is, with the number")
	t.truth(cells[0].mouse_filter == Control.MOUSE_FILTER_STOP, "and can be pointed at")
	var reviews: Label = app.find_child("OrientationReviews", true, false)
	t.truth(reviews != null and reviews.text.contains("ISF"), "and the state of the ISF programme")
	var held: VBoxContainer = app.find_child("HeldSteps", true, false)
	t.truth(held.get_children().any(func(c: Node) -> bool: return c is Label and (c as Label).text.contains("IN PLACE")), "standing obligations are shown as in place")
