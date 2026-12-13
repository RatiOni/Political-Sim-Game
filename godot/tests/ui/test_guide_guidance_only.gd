extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _year(guided: bool) -> String:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 31})
	if guided:
		game.update_guide({"mode": "year", "step": 6, "done": ["diplomacy"], "seen": ["first_report"], "role": "government"})
	for _m in 12:
		game.next_month(game._state)
	var d: Dictionary = game._state.to_dict()
	d["campaign_meta"].erase("guide")
	return JSON.stringify(d)


func _run() -> void:
	var t = TestSupportScript.new()
	t.truth(_year(true) == _year(false), "a guided year plays by exactly the rules of an unguided one")
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 31})
	var guide := Guide.new()
	guide.start(game.snapshot(), "government", false)
	t.equal(guide.mode(), "off", "a save without a guide record loads with the guide off")
	guide.free()
	quit(t.finish())
