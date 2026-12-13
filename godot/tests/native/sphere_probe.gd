extends SceneTree

## Not part of any suite: prints how far the spheres move over a real campaign,
## with invariants checked so a broken state cannot read as a good number.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SEEDS := [424242, 7, 1993]
const MONTHS := 144


func _initialize() -> void:
	var t = TestSupportScript.new()
	for seed_value in SEEDS:
		var game = NativeGameScript.new()
		root.add_child(game)
		var made: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none",
			"difficulty_id": "normal", "opening_role": "contextual", "seed": seed_value})
		t.truth(made.get("ok", false), "seed %d starts" % seed_value)
		var state: GameState = game._state
		for _month in range(MONTHS):
			NativeGameScript.next_month(state)
		var errors: Array[String] = []
		StateValidator._validate_influence(state, errors)
		t.equal(errors, [] as Array[String], "seed %d ends with valid influence" % seed_value)
		var now := SphereSim.balance(state)
		var flips := 0
		for id in state.foreign.influence:
			var start := SphereSim.classify(_anchor_start(state, String(id)))
			flips += 1 if start["status"] != SphereSim.classify(state.foreign.influence[id])["status"] else 0
		print("seed %d" % seed_value, " ardenia ", SphereSim.classify(state.foreign.influence[state.country.id]), " status changes ", flips)
		for key in now:
			print("  %-12s %.3f (%+.3f)" % [key, now[key], float(now[key]) - float(state.foreign.balance_start[key])])
	quit(t.finish())


static func _anchor_start(state: GameState, id: String) -> Dictionary:
	return SphereSim.starting_shares(state, WorldSim.country_by_id(state, id))
