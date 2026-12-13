extends SceneTree

## On the two maps only the music plays. A desk or a region
## still brings its own room or street.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var flow := root.get_node("GameFlow")
	flow.start_mode = "new"
	flow.pending_seed = 424242
	var app: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	app.save_slot = "test_map_audio"
	app.autosave_slot = ""
	root.add_child(app)
	for _i in 3:
		await process_frame
	var ambience := root.get_node("Ambience")
	app._update_ambience()
	t.equal(ambience.audible_scenes(), [], "the Ardenia map has no bed")
	app._budget_open = true
	app._update_ambience()
	t.equal(ambience.audible_scenes(), ["treasury"], "a desk keeps its room")
	app._budget_open = false
	app._update_ambience()
	t.equal(ambience.audible_scenes(), [], "closing the desk leaves only the music")
	# The Cabinet has its own room (Audio, e83f5d03), not Parliament's.
	app._cabinet_open = true
	app._update_ambience()
	t.equal(ambience._scene, "cabinet", "the cabinet asks for its own bed")
	t.truth(not ambience.audible_scenes().has("parliament"), "and never Parliament's")
	app._cabinet_open = false
	app._update_ambience()
	t.truth(ambience._scene != "cabinet" and ambience.audible_scenes().is_empty(), "closing the cabinet leaves only the music")
	app._world_map.visible = true
	app._update_ambience()
	t.equal(ambience.audible_scenes(), [], "the world map has no bed")
	var row: Dictionary = app.snapshot["regions"][0]
	app.selected_region_id = String(row["id"])
	app._region_panel_open = true
	app._update_ambience()
	var street: Dictionary = RegionCity.data_from(row)
	var expected: String = ambience.scene_for_region(float(street["population"]), RegionCity.is_harbour(String(street["id"])))
	t.equal(ambience.audible_scenes(), [expected], "a region keeps its street")
	app._region_panel_open = false
	app._update_ambience()
	t.equal(ambience.audible_scenes(), [], "closing the region leaves only the music")
	quit(t.finish())
