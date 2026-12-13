extends SceneTree

## Not part of any suite. Twelve years on twelve seeds with an engaged government:
## how busy Foreign Affairs gets, how often it is swamped, what the initiatives
## did, and whether the same seed repeats. Prints one line a seed.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SEEDS := [424242, 7, 1993, 11, 22, 33, 44, 55, 66, 77, 88, 99]
const MONTHS := 144
const MEAN_LOAD_BAND := [0.55, 1.10]
const SWAMPED_CEILING := 0.40
const STARTED_A_YEAR_BAND := [2.0, 14.0]


static func _run(seed_value: int, root: Node) -> Dictionary:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": seed_value})
	var state: GameState = game._state
	var load_sum := 0.0
	var swamped := 0
	var governed := 0
	var started := 0
	var finished := 0
	var pace_sum := 0.0
	var verbs := {}
	for m in range(MONTHS):
		if state.player.in_government:
			var before := state.foreign.initiatives.size()
			EngagedPlayer.play(state, m)
			started += state.foreign.initiatives.size() - before
			var ratio := float(MinistryGate.load_of(state, "Foreign Affairs")["load"])
			load_sum += ratio
			swamped += 1 if ratio > 1.0 else 0
			governed += 1
			pace_sum += InitiativeSim.pace(state)
		var running := state.foreign.initiatives.size()
		var month_turn := state.turn
		NativeGameScript.next_month(state)
		finished += maxi(0, running - state.foreign.initiatives.size())
		for row in state.foreign.world_moves:
			if int(row["turn"]) == month_turn:
				verbs[row["verb"]] = int(verbs.get(row["verb"], 0)) + 1
	var out := {"mean_load": load_sum / maxf(1.0, governed), "swamped": float(swamped) / maxf(1.0, governed),
		"started_a_year": float(started) * 12.0 / float(MONTHS), "finished": finished, "governed": governed,
		"mean_pace": pace_sum / maxf(1.0, governed), "verbs": verbs, "foreign": state.foreign.to_dict(),
		"valid": StateValidator.validate(state).is_empty(), "ardenia": SphereSim.classify(state.foreign.influence[state.country.id])}
	game.queue_free()
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	for seed_value in SEEDS:
		var r := _run(seed_value, root)
		print("seed %d governed %d mo, load %.2f, swamped %.0f%%, pace %.2f, started/yr %.1f, finished %d, verbs %s, Ardenia %s" % [
			seed_value, r["governed"], r["mean_load"], float(r["swamped"]) * 100.0, r["mean_pace"], r["started_a_year"], r["finished"], str(r["verbs"]), str(r["ardenia"])])
		t.truth(bool(r["valid"]), "seed %d ends valid" % seed_value)
		t.truth(float(r["mean_load"]) >= MEAN_LOAD_BAND[0] and float(r["mean_load"]) <= MEAN_LOAD_BAND[1], "seed %d: Foreign Affairs is busy but not drowned (%.2f)" % [seed_value, r["mean_load"]])
		t.truth(float(r["swamped"]) <= SWAMPED_CEILING, "seed %d: swamped no more than 40%% of the months (%.0f%%)" % [seed_value, float(r["swamped"]) * 100.0])
		t.truth(float(r["started_a_year"]) >= STARTED_A_YEAR_BAND[0] and float(r["started_a_year"]) <= STARTED_A_YEAR_BAND[1], "seed %d: a few initiatives a year (%.1f)" % [seed_value, r["started_a_year"]])
		t.truth(int(r["finished"]) > 0, "seed %d: initiatives finish" % seed_value)
	var a := _run(SEEDS[0], root)
	var b := _run(SEEDS[0], root)
	t.equal(a["foreign"], b["foreign"], "the same seed and the same choices repeat exactly")
	quit(t.finish())
