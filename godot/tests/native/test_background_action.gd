extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


static func _state(background: String) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": background, "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	state.player.political_capital = 60.0
	state.turn = 20
	return state


func _test_cards(t) -> void:
	var none := _state("none")
	t.truth(not BackgroundSim.act(none)["ok"], "no background, no card")
	var econ := _state("economist")
	var mods := econ.modifiers.size()
	t.truth(BackgroundSim.act(econ)["ok"], "the economist can steady the markets")
	t.equal(econ.modifiers.size(), mods + 1, "the card attaches a lingering modifier")
	t.equal(econ.modifiers[-1].target, "inflation", "it works on inflation")
	t.truth(not BackgroundSim.act(econ)["ok"], "the card is on cooldown after use")
	econ.turn += 10
	t.truth(BackgroundSim.act(econ)["ok"], "the card returns after its cooldown")
	var general := _state("former_general")
	var stability := general.stability_value
	BackgroundSim.act(general)
	t.truth(general.stability_value > stability, "the general firms up stability")
	var career := _state("career_politician")
	var capital := career.player.political_capital
	BackgroundSim.act(career)
	t.truth(career.player.political_capital > capital, "the career politician calls in favours")


func _test_guards(t) -> void:
	var lawyer := _state("lawyer")
	var before := lawyer.to_dict()
	t.truth(not BackgroundSim.act(lawyer)["ok"] and lawyer.to_dict() == before, "the lawyer needs a pending bill, refused atomically")
	var poor := _state("academic")
	poor.player.political_capital = 0.0
	before = poor.to_dict()
	t.truth(not BackgroundSim.act(poor)["ok"] and poor.to_dict() == before, "an unaffordable card is atomic")
	t.truth(not BackgroundSim.read_model(poor)["eligible"] and BackgroundSim.read_model(poor)["label"] != "", "the read model explains why")
	var snap: Dictionary = load("res://scripts/native/native_game.gd")._build_snapshot(poor)
	t.equal(snap["background_action"]["label"], "Publish the Argument", "the snapshot exposes the card")


## The hover preview names exactly the parties the card moved, in the
## direction it moved them, and colours each row by its effect on the player.
func _test_preview_matches_the_card(t) -> void:
	t.equal(BackgroundSim.read_model(_state("none"))["effects_preview"], [], "no background, nothing to preview")
	for id in ["economist", "former_general", "union_leader", "business_executive", "academic", "career_politician"]:
		var state := _state(id)
		var rows: Array = BackgroundSim.read_model(state)["effects_preview"]
		var texts: Array = rows.map(func(r: Dictionary) -> String: return String(r["text"]))
		t.truth(not rows.is_empty() and not texts.any(func(s: String) -> bool: return s.begins_with("Political capital -")),
			"%s: the preview lists effects; the cost has its own field" % id)
		var before := {}
		for f in state.country.factions:
			before[f.id] = f.loyalty
		BackgroundSim.act(state)
		for f in state.country.factions:
			var moved: float = f.loyalty - float(before[f.id])
			var named := texts.any(func(s: String) -> bool: return s.begins_with("%s loyalty" % f.name))
			t.equal(named, not is_zero_approx(moved), "%s: %s is in the preview only if the card moves it" % [id, f.name])
			if named:
				var row: Dictionary = rows[texts.find(texts.filter(func(s: String) -> bool: return s.begins_with("%s loyalty" % f.name))[0])]
				t.equal(int(row["tone"]), int(signf(moved)), "%s: %s's row is coloured the way it moves" % [id, f.name])
	var econ: Array = BackgroundSim.read_model(_state("economist"))["effects_preview"]
	t.equal(econ[0], {"text": "Inflation -0.8 pts for 9 months", "tone": 1}, "falling inflation reads as good news")
	var academic: Array = BackgroundSim.read_model(_state("academic"))["effects_preview"]
	t.equal(academic[0], {"text": "Approval +1.5 pts for 11 months, from next month", "tone": 1}, "a delayed effect says when it starts")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_cards(t)
	_test_guards(t)
	_test_preview_matches_the_card(t)
	quit(t.finish())
