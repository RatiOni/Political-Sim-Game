extends SceneTree

## The two new regions as a player meets them (2026-11-21 brief), in the
## real dashboard of a fresh campaign (seed 424242): click the region on the
## map, see its local problem; land its situation the way a drawn beat does
## (EventsSim.arrive_beat, as the decision tests do: the flood is spring-only
## at a 30% draw and the pit question waits for autumn, so a capture cannot
## wait for the dice); open it from NEEDS YOU, choose, play on two months
## through the ordinary clock, and click the region again to see who carried
## it. Every step is a screenshot; the situation landing is the staged step.
## Usage (windowed):
##   Godot --path godot --script res://tools/region_journey_capture.gd -- --out=DIR --size=1280x720

var out := ""
var size := Vector2i(1280, 720)
var app: Node
var map: ArdeniaMap


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--size="):
			var p := arg.trim_prefix("--size=").split("x")
			size = Vector2i(int(p[0]), int(p[1]))
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()


func _shot(name: String) -> void:
	for _i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "%s/journey_%s_%dx%d.png" % [out, name, size.x, size.y]
	root.get_texture().get_image().save_png(path)
	print("shot ", path)


## A real left click where the region's middle is drawn.
func _click_region(id: String) -> void:
	var centre: Vector2 = map._region_centres()[id]
	var at: Vector2 = map.get_global_transform_with_canvas() * map.map_to_local(centre)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		e.position = at
		e.global_position = at
		root.push_input(e)
		await process_frame
	print("clicked %s at %s -> map says %s, app selected %s" % [id, at, map.region_at(map.map_to_local(centre)), app.selected_region_id])


func _land(event_id: String) -> void:
	var arrived := EventsSim.arrive_beat(app._game._state, {"event_id": event_id, "target_country_id": "", "follows_on": false})
	print("STAGED: landed %s -> %s" % [event_id, arrived.get("line", "")])
	app.apply_snapshot(app._game.snapshot())


func _open(event_id: String) -> void:
	var decisions: Array = app._decisions
	for i in decisions.size():
		if String(decisions[i].get("event_id", "")) == event_id:
			await app._go_to_decision(i)
			return
	push_error("no NEEDS YOU row for " + event_id)


func _play_days(n: int) -> void:
	for _i in n:
		app._apply_day_result(app._game.advance_day())
	app.apply_snapshot(app._game.snapshot())


func _journey(region: String, event_id: String, option_id: String, tag: String) -> void:
	await _click_region(region)
	await _shot("%s_1_clicked" % tag)
	_land(event_id)
	await _shot("%s_2_needs_you" % tag)
	await _open(event_id)
	await _shot("%s_3_decision" % tag)
	app._choose_situation_option(option_id)
	await _shot("%s_4_decided" % tag)
	_play_days(61)
	await _click_region(region)
	await _shot("%s_5_two_months_on" % tag)
	var row: Dictionary = {}
	for r in app.snapshot.get("regions", []):
		if String(r.get("id", "")) == region:
			row = r
	print("%s decision_state=%s decisions=%s" % [region, row.get("decision_state", {}), row.get("decisions", [])])


func _run() -> void:
	root.get_window().size = size
	root.size = size
	var flow: Node = root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_role = "contextual"
	flow.pending_seed = 424242
	app = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.autosave_slot = ""
	root.add_child(app)
	for _i in 60:
		await process_frame
	await create_timer(2.0).timeout
	map = app.find_child("ArdeniaMap", true, false)
	map.set_process(false)
	map.set_dusk(false)
	await _journey("lower_kesla", "kesla_spring_flood", "resettle", "kesla")
	await _journey("mining_basin", "haldovo_pit_failing", "managed_closure", "basin")
	quit(0)
