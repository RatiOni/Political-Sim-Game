extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _game() -> Variant:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	return game


func _test_an_ordinary_day_reuses_the_snapshot(t) -> void:
	var game = _game()
	var first: Dictionary = game.advance_day()["snapshot"]
	var second: Dictionary = game.advance_day()["snapshot"]
	# diplomacy is rebuilt after a silent world beat (review ruling, 21 Nov), so it is not checked here.
	t.truth(is_same(first["legislation"], second["legislation"]) and is_same(first["spheres"], second["spheres"]),
		"an ordinary day reuses the last snapshot's sections")
	t.equal(int(second["date"]["day"]), int(first["date"]["day"]) + 1, "but the date moves on")
	t.equal(second["date"]["text"], NativeGameScript._date_text(game._state), "and its text with it")
	var started := Time.get_ticks_usec()
	for i in 20:
		if game.advance_day()["month_rolled"]:
			break
	var per_day := (Time.get_ticks_usec() - started) / 20.0 / 1000.0
	t.truth(per_day < 2.0, "an ordinary day costs well under a frame (%.2f ms)" % per_day)
	game.free()


func _test_a_month_roll_rebuilds(t) -> void:
	var game = _game()
	var before: Dictionary = game.snapshot()
	var rolled: Dictionary = {}
	for i in 40:
		var r: Dictionary = game.advance_day()
		if r["month_rolled"]:
			rolled = r["snapshot"]
			break
	t.truth(not rolled.is_empty() and not is_same(rolled["legislation"], before["legislation"]), "a month roll rebuilds the snapshot")
	t.equal(rolled["date"]["turn"], 1, "and shows the new turn")
	game.free()


func _test_a_public_change_shows_on_later_days(t) -> void:
	var game = _game()
	game.advance_day()
	var adopted: Dictionary = game.adopt_reform_objective("restore_fiscal_room")
	t.truth(adopted.get("ok", false), "a reform is adopted through the public API")
	var next: Dictionary = game.advance_day()
	t.truth(next["month_rolled"] or (next["snapshot"]["reform"]["active"] is Dictionary), "the next day's snapshot shows the change")
	game._state.player.political_capital = 7.0
	game.invalidate_snapshot()
	var after: Dictionary = game.advance_day()["snapshot"]
	t.equal(after["player"]["political_capital"], 7.0, "a direct state change is seen once the snapshot is invalidated")
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_an_ordinary_day_reuses_the_snapshot(t)
	_test_a_month_roll_rebuilds(t)
	_test_a_public_change_shows_on_later_days(t)
	quit(t.finish())
