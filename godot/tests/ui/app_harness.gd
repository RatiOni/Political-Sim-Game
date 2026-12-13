extends RefCounted

## Boots the real dashboard for a UI test: a seeded campaign in the test's own
## save slot, with autosave off, so a test never writes the player's files.

const MAIN := "res://scenes/main.tscn"
const TEST_SETTINGS := "user://test_harness_settings.cfg"

var tree: SceneTree
var slot: String
var app: Node
## Leave the guided first year on in fresh campaigns.
var guided := false
## A test that never reaches quit() (a script error ends the async _run early)
## fails here instead of hanging. Raise it with allow() for a long scenario.
const DEFAULT_TIMEOUT := 300.0
var _watch := 0


func _init(scene_tree: SceneTree, test_slot: String) -> void:
	tree = scene_tree
	slot = test_slot
	allow(DEFAULT_TIMEOUT)


## Give this test `seconds` from now before it is failed as hung.
func allow(seconds: float) -> void:
	_watch += 1
	var mine := _watch
	tree.create_timer(seconds, true, false, true).timeout.connect(func() -> void:
		if mine == _watch:
			_timed_out(seconds))


func _timed_out(seconds: float) -> void:
	printerr("TEST TIMED OUT: %s did not finish within %.0f s" % [slot, seconds])
	tree.quit(1)


func fresh(role: String = "contextual") -> Node:
	var s = tree.root.get_node_or_null("Settings")
	if s != null and s.path != TEST_SETTINGS:
		s.path = TEST_SETTINGS
		s.load_from_disk()
		s.apply_all()
	if app != null and is_instance_valid(app):
		app.queue_free()
		await frames()
	var flow: Node = tree.root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = role
	flow.pending_seed = 424242
	app = (load(MAIN) as PackedScene).instantiate()
	app.save_slot = slot
	if "autosave_slot" in app:
		app.autosave_slot = ""
	tree.root.add_child(app)
	await frames(3)
	# The guided first year is its own test's business; elsewhere it is off.
	if not guided and app.get("_guide") != null:
		app._guide.turn_off()
	return app


func frames(count: int = 2) -> void:
	for _i in range(count):
		await tree.process_frame


func tick(days: int) -> void:
	app._paused = false
	for _i in range(days):
		app._clock_elapsed = 999.0
		app._process(0.0)
		await frames(1)


func wipe_slot() -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/%s.json%s" % [slot, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func finish() -> void:
	wipe_slot()
	var s = tree.root.get_node_or_null("Settings")
	if s != null and s.path == TEST_SETTINGS:
		if FileAccess.file_exists(TEST_SETTINGS):
			DirAccess.remove_absolute(TEST_SETTINGS)
		s.path = s.get_script().PATH
		s.load_from_disk()
	if app != null and is_instance_valid(app):
		app.queue_free()
