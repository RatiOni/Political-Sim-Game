extends SceneTree

## Writes a real budget snapshot (opening + after 6 months of a raised line) for UI tests.
func _initialize() -> void:
	var game_script = preload("res://scripts/native/native_game.gd")
	var game = game_script.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": 424242})
	var out := {"opening": game.snapshot()["budget"]}
	game.set_budget_target("healthcare", 0.18)
	for _i in 6:
		game_script.next_month(game._state)
	out["six_months_after_raising_healthcare"] = game.snapshot()["budget"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/ui/fixtures"))
	var file := FileAccess.open("res://tests/ui/fixtures/budget_snapshot.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(out, "  "))
	file.close()
	game.free()
	quit(0)
