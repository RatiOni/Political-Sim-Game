extends SceneTree

## The name chosen at setup reaches the game. Both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _state(name: Variant) -> GameState:
	var config := {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242}
	if name != null:
		config["player_name"] = name
	return GameFactory.new_campaign(ContentRepository.load_all(), config)


func _initialize() -> void:
	var t = TestSupportScript.new()
	var default_name := String(_state(null).player.name)
	t.truth(default_name != "", "sanity: there is a default name (%s)" % default_name)
	t.equal(_state("Ana Petrovic").player.name, "Ana Petrovic", "a chosen name reaches the player")
	t.equal(_state("  Ana   Petrovic \t").player.name, "Ana Petrovic", "trimmed, inner spaces collapsed")
	t.equal(_state("Ana\u0007 Petrovic").player.name, "Ana Petrovic", "control characters dropped")
	t.equal(_state("A".repeat(40)).player.name.length(), PlayerIdentity.MAX_LENGTH, "cut to 32 characters")
	for bad in ["", "   ", "\u0001\u0002", 7]:
		t.equal(_state(bad).player.name, default_name, "an unusable name falls back to the default (%s)" % [bad])
	var chosen := _state("Ana Petrovic")
	var back := GameState.from_dict(chosen.to_dict())
	t.equal(back.player.name, "Ana Petrovic", "a custom name round-trips through a save with no format change")
	# The header reads the snapshot's player name; a background act names the player in its line.
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "economist", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242, "player_name": "Ana Petrovic"})
	t.equal(String(game.snapshot()["player"]["name"]), "Ana Petrovic", "the header shows the chosen name")
	game._state.player.political_capital = 200.0
	var act: Dictionary = BackgroundSim.act(game._state)
	t.truth(String(act.get("message", "")).contains("Ana Petrovic"), "and a line that names the player uses it: %s" % act.get("message", act))
	game.free()
	# The front page after an election: the player leads their own party, so it
	# is their name there, and the party's leader for any other winner.
	var count := _state("Ana Petrovic")
	var result := Elections.hold(count, false)
	if count.domestic != null:
		count.domestic.pending_formation.clear()
	var own := Elections._faction(count, count.player.faction_id)
	var rivals := count.country.factions.filter(func(f: Faction) -> bool: return f.id != own.id and f.leader != "")
	t.truth(own.leader != "" and own.leader != "Ana Petrovic" and not rivals.is_empty(), "sanity: both parties have their own leaders")
	for winner: Faction in [own, rivals[0]]:
		result.ruling_faction_id = winner.id
		count.monthly_news.clear()
		Elections.report(count, result)
		var body := String(Press.front_page(count)["lead"]["body"])
		var named: String = "Ana Petrovic" if winner == own else winner.leader
		t.truth(body.contains(named) and (winner != own or not body.contains(own.leader)),
			"%s wins: the front page names %s (%s)" % [winner.name, named, body])
	quit(t.finish())
