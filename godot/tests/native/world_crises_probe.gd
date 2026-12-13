extends SceneTree

## Not part of any suite. Twelve years on twelve seeds with a passive government:
## how many crises between others, how many defections, whether every crisis had
## a face (a wire line and a leader's statement), whether crises that touch
## Ardenia asked the player, how far the spheres moved, and whether the same
## seed repeats. Prints one line a seed.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const SEEDS := [424242, 7, 1993, 11, 22, 33, 44, 55, 66, 77, 88, 99]
const MONTHS := 144
const CRISES_BAND := [6, 10]
const DEFECTIONS_BAND := [2, 5]
const SPHERE_MOVE := 0.10
const SPHERE_MOVE_SEEDS := 8
const APPROACH_SHARE := 0.8
const SITUATION_GAP_MONTHS := 9.0
const VISIBLE_BAND := [3.0, 6.0]


static func _names_country(state: GameState, line: String) -> bool:
	return line.contains(state.country.name) or state.world.any(func(c: Country) -> bool: return line.contains(c.name))


static func _run(seed_value: int, root: Node) -> Dictionary:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": seed_value})
	var state: GameState = game._state
	var visible := 0
	var kinds := {}
	for _m in range(MONTHS):
		while not Calendar.advance_day(state):
			NativeGameScript.run_beats(state)
		var seen := {}
		for line in Agenda.world_lines(state):
			if _names_country(state, String(line)):
				seen[String(line)] = true
		NativeGameScript.close_month(state)
		NativeGameScript.run_beats(state)
		for line in state.front_page.get("world_items", []):
			seen[String(line)] = true
		visible += seen.size()
	var f := state.foreign
	var rows: Array = f.crisis_log.duplicate()
	rows.append_array(f.crises)
	var unvoiced := 0
	var touched := 0
	var asked := 0
	var wars := 0
	for row in rows:
		for key in ["wire", "statement"]:
			unvoiced += 0 if (row["voiced"] as Array).has(key) else 1
		touched += 1 if bool(row["touched"]) else 0
		asked += 1 if bool(row["touched"]) and String(row["approach"]) == "sent" else 0
		wars += 1 if (row["path"] as Array).has("war") else 0
		kinds[String(row["path"][0])] = int(kinds.get(String(row["path"][0]), 0)) + 1
	var fires := {}
	for r in state.event_history:
		var id := String(r["event_id"])
		fires[id] = int(fires.get(id, 0)) + 1
	var worst_gap := 0.0
	for id in fires:
		worst_gap = maxf(worst_gap, float(MONTHS) / float(fires[id]))
	var crisis_events := 0
	for id in CrisisApproach.EVENTS.values():
		crisis_events += int(fires.get(id, 0))
	var now := SphereSim.balance(state)
	var moved := 0.0
	for key in now:
		moved = maxf(moved, absf(float(now[key]) - float(f.balance_start.get(key, now[key]))))
	var out := {"state": state, "crises": f.crisis_seq, "kinds": kinds, "wars": wars, "defections": f.defection_count,
		"causes": f.defections.map(func(d: Dictionary) -> String: return "%s:%s" % [d["country_id"], d["cause"]]),
		"unvoiced": unvoiced, "touched": touched, "asked": asked, "moved": moved, "visible": float(visible) / MONTHS,
		"crisis_events": crisis_events, "fastest_repeat_months": worst_gap,
		"valid": StateValidator.validate(state).is_empty(), "foreign": JSON.stringify(f.to_dict())}
	game.queue_free()
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var moved_seeds := 0
	for seed_value in SEEDS:
		var r := _run(seed_value, root)
		print("seed %d crises %d %s wars %d defections %d %s touched %d asked %d unvoiced %d sphere move %.3f visible/mo %.2f crisis approaches %d" % [
			seed_value, r["crises"], str(r["kinds"]), r["wars"], r["defections"], str(r["causes"]), r["touched"], r["asked"],
			r["unvoiced"], r["moved"], r["visible"], r["crisis_events"]])
		t.truth(int(r["crises"]) >= CRISES_BAND[0] and int(r["crises"]) <= CRISES_BAND[1], "seed %d: 6 to 10 crises between others (%d)" % [seed_value, r["crises"]])
		t.truth(int(r["defections"]) >= DEFECTIONS_BAND[0] and int(r["defections"]) <= DEFECTIONS_BAND[1], "seed %d: 2 to 5 defections (%d)" % [seed_value, r["defections"]])
		t.equal(int(r["unvoiced"]), 0, "seed %d: every crisis had a wire line and a leader's statement" % seed_value)
		t.truth(int(r["touched"]) == 0 or float(r["asked"]) >= APPROACH_SHARE * float(r["touched"]), "seed %d: crises that touch Ardenia asked the player (%d of %d)" % [seed_value, r["asked"], r["touched"]])
		t.truth(float(r["visible"]) >= VISIBLE_BAND[0] and float(r["visible"]) <= VISIBLE_BAND[1], "seed %d: 3 to 6 visible world moves a month still hold (%.2f)" % [seed_value, r["visible"]])
		t.truth(float(r["fastest_repeat_months"]) >= SITUATION_GAP_MONTHS or int(r["crisis_events"]) == 0, "seed %d: no situation more than once in nine months on average (%.1f)" % [seed_value, r["fastest_repeat_months"]])
		t.truth(bool(r["valid"]), "seed %d ends valid" % seed_value)
		moved_seeds += 1 if float(r["moved"]) >= SPHERE_MOVE else 0
	t.truth(moved_seeds >= SPHERE_MOVE_SEEDS, "one sphere's share moves 10 points or more on at least 8 of 12 seeds (%d)" % moved_seeds)
	var again := _run(SEEDS[0], root)
	var first := _run(SEEDS[0], root)
	t.equal(again["foreign"], first["foreign"], "the same seed replays identically, crises and defections included")
	quit(t.finish())
