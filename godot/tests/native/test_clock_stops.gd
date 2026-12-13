extends SceneTree
## Quiet years of a steady government with no player input: the clock stops
## only for urgent beats (NativeGame.answer_owed's rule). Prints a
## kind -> stop-count table, and checks an urgent beat still stops.

const T = preload("res://scripts/native/testing/test_support.gd")
const NG = preload("res://scripts/native/native_game.gd")
const YEARS := 3

func _campaign(seed: int) -> GameState:
	var s := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "seed": seed})
	s.rng = SimRng.from_seed(seed)
	return s

## advance_day's sim side, beat by beat, so each stop is charged to its beat.
func _quiet(s: GameState, stops: Dictionary, t) -> void:
	for _day in range(365 * YEARS):
		if not s.domestic.pending_formation.is_empty():
			return
		if Calendar.advance_day(s):
			NG.close_month(s)
			if bool(s.campaign_meta.get("close_stop", false)):
				stops["close_stop"] = int(stops.get("close_stop", 0)) + 1
		for line in EventsSim.lapse_due(s):
			Agenda.note(s, line)
		for beat in Agenda.take_due(s):
			var kind := String(beat["kind"])
			var owed := NG.answer_owed(s)
			var out := {"ran": false, "stop": false, "situation_arrived": false}
			NG._run_beat(s, beat, out)
			if kind == "power_moves":
				t.equal(bool(out["stop"]), NG.opens_answer(owed, NG.answer_owed(s)), "a power's move stops the clock iff it opens an incident or clash")
			if kind == "foreign_acts":
				var opened := NG.opens_answer(owed, NG.answer_owed(s))
				kind += ":incident" if opened else ":news"
				t.equal(bool(out["stop"]), opened, "a country's act stops the clock iff it opens an incident or clash")
			if bool(out["stop"]):
				stops[kind] = int(stops.get(kind, 0)) + 1

func _initialize() -> void:
	var t := T.new()
	var total := {}
	for seed in [11, 23, 47, 91]:
		var stops := {}
		_quiet(_campaign(seed), stops, t)
		print("seed %d stops over %d years: %s" % [seed, YEARS, stops])
		for k in stops:
			total[k] = int(total.get(k, 0)) + int(stops[k])
	print("STOP TABLE (4 seeds x %d quiet years): %s" % [YEARS, total])
	t.truth(not total.has("foreign_acts:news"), "a condemnation or pressure line never stops the clock")
	t.truth(not total.has("power_moves"), "a power's sanction or destabilisation line alone never stops the clock")
	t.truth(int(total.get("foreign_acts:incident", 0)) > 0, "an incident opened by a country still stops the clock")

	# Both branches of the rule itself.
	var none := {"incident": null, "clash": false}
	var open := {"incident": {"actor": "x", "turn": 3}, "clash": false}
	t.truth(NG.opens_answer(none, open), "a new incident is urgent")
	t.truth(NG.opens_answer(open, {"incident": open["incident"], "clash": true}), "a clash breaking out is urgent")
	t.truth(not NG.opens_answer(open, open), "an incident already on the desk does not stop again")
	t.truth(not NG.opens_answer(none, none), "nothing new owed, no stop")

	# A major situation arriving needs an answer and still stops; a minor one does not.
	var major_id := ""
	var minor_id := ""
	for e in EventsSim.catalog():
		if not EventsSim.is_playable(e) or String(e["id"]).begins_with("vetrenka_"):
			continue
		if EventsSim.is_major(e) and major_id == "":
			major_id = String(e["id"])
		elif not EventsSim.is_major(e) and not e.has("approach") and minor_id == "":
			minor_id = String(e["id"])
	var s := _campaign(5)
	Agenda.schedule(s, s.day_index, "situation_arrives", {"event_id": major_id, "target_country_id": "", "follows_on": false})
	var r := NG.run_beats(s)
	t.truth(bool(r["situation_arrived"]) and bool(r["stop"]), "a major situation arriving stops the clock (%s)" % major_id)
	var s2 := _campaign(6)
	Agenda.schedule(s2, s2.day_index, "situation_arrives", {"event_id": minor_id, "target_country_id": "", "follows_on": false})
	var r2 := NG.run_beats(s2)
	t.truth(bool(r2["situation_arrived"]) and not bool(r2["stop"]), "a minor situation arriving does not (%s)" % minor_id)
	quit(t.finish())
