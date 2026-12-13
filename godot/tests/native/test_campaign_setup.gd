extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state(difficulty: String, background: String = "none", role: String = "government") -> GameState:
	return GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": background, "difficulty_id": difficulty, "opening_role": role, "seed": 424242})


func _test_difficulty_moves_the_start(t) -> void:
	var easy := _state("easy")
	var normal := _state("normal")
	var hard := _state("hard")
	t.truth(easy.player.political_capital > normal.player.political_capital, "easy starts with more capital")
	t.truth(hard.player.political_capital < normal.player.political_capital, "hard starts with less capital")
	t.truth(hard.stability_value < normal.stability_value, "hard starts less stable")
	t.truth(hard.country.economy.public_debt_pct > normal.country.economy.public_debt_pct, "hard starts with more debt")
	t.truth(easy.country.economy.inflation < normal.country.economy.inflation, "easy starts with lower inflation")
	t.equal(_state("normal").to_dict(), normal.to_dict(), "setup is deterministic")


func _test_background_moves_the_start(t) -> void:
	var none := _state("normal")
	var union := _state("normal", "union_leader")
	var labour := EffectBundle.resolve_faction(union, "@labour")
	var labour_none := EffectBundle.resolve_faction(none, "@labour")
	t.truth(labour.loyalty > labour_none.loyalty, "union leader starts with a friendlier labour bloc")
	t.truth(_state("normal", "lawyer").country.bureaucratic_capacity > none.country.bureaucratic_capacity, "lawyer improves the civil service")
	t.truth(_state("normal", "academic").player.political_capital > none.player.political_capital, "academic starts with more capital")


func _test_bounds(t) -> void:
	var hard := _state("hard", "none", "opposition")
	t.truth(hard.stability_value >= 0.0 and hard.player.approval >= 0.0 and hard.player.political_capital >= 0.0, "hard never drives starts negative")
	for f in hard.country.factions:
		t.truth(f.loyalty >= -1.0 and f.loyalty <= 1.0 and f.power >= 0.0 and f.power <= 1.0, "%s stays bounded" % f.id)


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_difficulty_moves_the_start(t)
	_test_background_moves_the_start(t)
	_test_bounds(t)
	var options: Dictionary = load("res://scripts/native/native_game.gd").campaign_options()
	t.truth(options["ok"] and options["difficulties"].size() == 3 and options["backgrounds"].size() >= 8, "wizard options list the catalogs")
	quit(t.finish())
