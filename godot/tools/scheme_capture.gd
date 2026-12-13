extends SceneTree

## Captures the dashboard and every desk under one colour scheme, for the
## scheme review. Windowed so text and art render. Settings are written to a
## scratch file so the player's own settings are never touched.
## Usage: --script res://tools/scheme_capture.gd -- --out=C:/path --scheme=burgundy --size=1280x720 [--role=opposition]

const SLOT := "zz_scheme_capture"
const DESKS := ["budget", "legislation", "diplomacy", "records", "world", "cabinet"]

var out := ""
var scheme := "terminal"
var role := "contextual"
var size := Vector2i(1920, 1080)


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--role="):
			role = arg.trim_prefix("--role=")
		elif arg.begins_with("--scheme="):
			scheme = arg.trim_prefix("--scheme=")
		elif arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2 and parts[0].is_valid_int() and parts[1].is_valid_int():
				size = Vector2i(int(parts[0]), int(parts[1]))
	if out == "":
		push_error("scheme_capture: pass -- --out=<directory>")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _frames(count: int) -> void:
	for _i in count:
		await process_frame


func _shot(name: String) -> void:
	await _frames(2)
	root.get_texture().get_image().save_png("%s/%s_%s_%dx%d_%s.png" % [out, role, scheme, size.x, size.y, name])


func _run() -> void:
	var settings: Node = root.get_node("Settings")
	settings.path = "user://zz_scheme_capture_settings.cfg"
	settings.set_value("display/fullscreen", false)
	settings.set_value("display/color_scheme", scheme)
	root.get_window().size = size
	root.size = size
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = role
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = SLOT
	app.autosave_slot = ""
	root.add_child(app)
	await _frames(12)
	await _shot("dashboard")
	app._select_region("vetrenka")
	await _frames(12)
	await _shot("region_vetrenka")
	app._leave_region_focus()
	for desk in DESKS:
		await app._go_to_desk(desk)
		await _frames(10)
		await _shot("desk_%s" % desk)
		if desk == "legislation":
			var choice: OptionButton = app.get_node("%LegislationPanel").find_child("BillChoice")
			if choice != null and choice.item_count > 1:
				choice.select(1)
				app._on_bill_selected(1)
				await _frames(10)
				await _shot("desk_legislation_bill")
	var game: Node = root.get_node("NativeGame")
	var pending := Situation.new()
	pending.event_id = "vetrenka_friction"
	pending.arrived_turn = game._state.turn
	pending.deadline_day_index = game._state.day_index + 60
	game._state.pending_situations.append(pending)
	app.apply_snapshot(game.snapshot())
	app._open_situation("vetrenka_friction")
	await _frames(10)
	await _shot("situation_vetrenka_friction")
	if role == "opposition":
		app._open_opposition()
		await _frames(10)
		await _shot("desk_opposition")
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/%s.json%s" % [SLOT, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings.path))
	quit(0)
