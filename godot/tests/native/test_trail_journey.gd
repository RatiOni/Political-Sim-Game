extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


## Tabled, passed (by giving the player's party the seats), then 9 real months.
static func _play(seed: int) -> GameState:
	var s: GameState = Fixtures._state("government", seed)
	Fixtures._make_landslide(s, s.player.faction_id)
	s.player.political_capital = 120.0
	HouseholdsSim.ensure_households(s)
	LawActions.propose(s, "minimum_wage_act")
	s.campaign_meta["journey_passed"] = bool(LawActions.vote(s).get("passed", false))
	for i in 9:
		NativeGameScript.close_month(s)
	return s


func _initialize() -> void:
	var t := T.new()
	for seed in [818181, 424242]:
		var a := _play(seed)
		var b := _play(seed)
		t.equal(a.trail.to_dict(), b.trail.to_dict(), "seed %d: the same play gives the same trail" % seed)
		t.equal(a.to_dict()["rng"], b.to_dict()["rng"], "seed %d: and the same random stream" % seed)
		t.equal(Array(StateValidator.validate(a)).size(), 0, "seed %d: the played state validates" % seed)
		var row: Dictionary = a.trail.records[0]
		var passed := bool(a.campaign_meta.get("journey_passed", false))
		t.truth(passed, "seed %d: the landslide passes the bill" % seed)
		if passed:
			t.truth(String(row.status) in ["delivering", "on_track", "lagging", "kept", "partly_kept", "broken"], "seed %d: the clock ran (status %s)" % [seed, row.status])
		else:
			t.equal(String(row.status), "abandoned", "seed %d: a defeated bill is dropped" % seed)
		t.truth(float(row.reading.share) >= 0.0, "seed %d: delivery was read from the real month" % seed)
		var back := GameState.from_dict(JSON.parse_string(JSON.stringify(a.to_dict())))
		t.equal(back.trail.records.size(), a.trail.records.size(), "seed %d: the trail survives a JSON save" % seed)
		t.equal(Array(StateValidator.validate(back)).size(), 0, "seed %d: and the loaded state validates" % seed)
		var snapshot := NativeGameScript._build_snapshot(a)
		t.equal(snapshot["trail"]["open"].size() + snapshot["trail"]["settled"].size(), 1, "seed %d: the snapshot carries it" % seed)
	# The trail never moves the stream the rest of the game draws from: the
	# same play with the trail wiped at every step ends on the same stream.
	var wiped: GameState = Fixtures._state("government", 818181)
	var plain: GameState = Fixtures._state("government", 818181)
	for state in [wiped, plain]:
		HouseholdsSim.ensure_households(state)
		for i in 6:
			NativeGameScript.close_month(state)
			if state == wiped:
				wiped.trail = TrailState.new()
	t.equal(wiped.to_dict()["rng"], plain.to_dict()["rng"], "clearing the trail every month does not change the random stream")
	quit(t.finish())
