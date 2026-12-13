extends SceneTree

## Not part of any suite. A visible world move is a line in the wire or on the
## front page that names a country. Target: 3 to 6 a month over twelve years,
## on every one of twelve seeds, with no player input.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SEEDS := [424242, 7, 1993, 11, 22, 33, 44, 55, 66, 77, 88, 99]
const MONTHS := 144
const VISIBLE_BAND := [3.0, 6.0]
const QUIET_MONTH_BELOW := 2
const QUIET_SHARE_CEILING := 0.15
const PLAYER_MOVE_SHARE := [0.15, 0.40]
const APPROACHES_A_YEAR := [2.0, 6.0]
const STATUS_FLIPS_CEILING := 20


## The wire carries only world lines, so Ardenia counts as a country here.
static func _names_country(state: GameState, line: String) -> bool:
	return line.contains(state.country.name) or state.world.any(func(c: Country) -> bool: return line.contains(c.name))


static func _run(seed_value: int, root: Node, engaged := false) -> Dictionary:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government" if engaged else "contextual", "seed": seed_value})
	var state: GameState = game._state
	var start := {}
	for id in state.foreign.influence:
		start[id] = SphereSim.classify(state.foreign.influence[id])["status"]
	var visible := 0
	var quiet := 0
	var moves := 0
	var on_player := 0
	var verbs := {}
	var leader_changes := 0
	var names := {}
	for c in state.world:
		names[c.id] = c.leader_name
	for _m in range(MONTHS):
		if engaged:
			EngagedPlayer.play(state, _m)
		while not Calendar.advance_day(state):
			NativeGameScript.run_beats(state)
		var seen := {}
		for line in Agenda.world_lines(state):
			if _names_country(state, String(line)):
				seen[String(line)] = true
		for row in state.foreign.world_moves:
			if int(row["turn"]) == state.turn:
				moves += 1
				on_player += 1 if String(row["target"]) == state.country.id else 0
				verbs[row["verb"]] = int(verbs.get(row["verb"], 0)) + 1
		NativeGameScript.close_month(state)
		NativeGameScript.run_beats(state)
		for line in state.front_page.get("world_items", []):
			seen[String(line)] = true
		for c in state.world:
			if c.leader_name != names[c.id]:
				leader_changes += 1
				names[c.id] = c.leader_name
		visible += seen.size()
		quiet += 1 if seen.size() < QUIET_MONTH_BELOW else 0
	var approaches := state.event_history.filter(func(r: Dictionary) -> bool:
		return EventsSim.event_by_id(String(r["event_id"])).has("approach")).size()
	var flips := 0
	for id in start:
		flips += 1 if SphereSim.classify(state.foreign.influence[id])["status"] != start[id] else 0
	var out := {"state": state, "visible": float(visible) / MONTHS, "quiet": float(quiet) / MONTHS,
		"player_share": float(on_player) / maxf(1.0, moves), "moves": float(moves) / MONTHS,
		"approaches": float(approaches) * 12.0 / MONTHS, "flips": flips, "verbs": verbs, "leader_changes": leader_changes}
	game.queue_free()
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	for seed_value in SEEDS:
		var r := _run(seed_value, root)
		var state: GameState = r["state"]
		print("seed %d visible/mo %.2f quiet %.0f%% moves/mo %.2f on Ardenia %.0f%% approaches/yr %.1f status flips %d leader changes %d verbs %s Ardenia %s" % [
			seed_value, r["visible"], float(r["quiet"]) * 100.0, r["moves"], float(r["player_share"]) * 100.0, r["approaches"],
			r["flips"], r["leader_changes"], str(r["verbs"]), str(SphereSim.classify(state.foreign.influence[state.country.id]))])
		t.truth(float(r["visible"]) >= VISIBLE_BAND[0] and float(r["visible"]) <= VISIBLE_BAND[1], "seed %d: 3-6 visible moves a month (%.2f)" % [seed_value, r["visible"]])
		t.truth(float(r["quiet"]) <= QUIET_SHARE_CEILING, "seed %d: few empty months (%.0f%%)" % [seed_value, float(r["quiet"]) * 100.0])
		t.truth(float(r["player_share"]) >= PLAYER_MOVE_SHARE[0] and float(r["player_share"]) <= PLAYER_MOVE_SHARE[1], "seed %d: often but not always Ardenia (%.0f%%)" % [seed_value, float(r["player_share"]) * 100.0])
		t.truth(float(r["approaches"]) >= APPROACHES_A_YEAR[0] and float(r["approaches"]) <= APPROACHES_A_YEAR[1], "seed %d: a few approaches a year (%.1f)" % [seed_value, r["approaches"]])
		t.truth(int(r["flips"]) <= STATUS_FLIPS_CEILING, "seed %d: the map does not churn (%d)" % [seed_value, r["flips"]])
		t.truth(int(r["leader_changes"]) >= 5, "seed %d: leaders change (%d)" % [seed_value, r["leader_changes"]])
		t.truth(StateValidator.validate(state).is_empty(), "seed %d ends valid" % seed_value)
	for seed_value in SEEDS:
		var r := _run(seed_value, root, true)
		print("engaged seed %d moves/mo %.2f verbs %s" % [seed_value, r["moves"], str(r["verbs"])])
		t.truth((r["verbs"] as Dictionary).size() >= 4, "seed %d (engaged): the powers use most of their verbs (%s)" % [seed_value, str(r["verbs"])])
	quit(t.finish())
