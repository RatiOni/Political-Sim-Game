extends SceneTree

## THIS MONTH was repetitive. One slot per domain, what was
## shown rests, news brings its own move, regional moves name the region.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _state() -> GameState:
	return GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})


func _domains(rows: Array) -> Array:
	return rows.map(func(o): return MonthlyMoves._domain(MonthlyMoves.definition(o["id"])))


func _initialize() -> void:
	var t = TestSupportScript.new()
	var state := _state()
	state.player.political_capital = 100.0
	var rows := MonthlyMoves.offered(state)
	var domains := _domains(rows)
	t.equal(domains.size(), rows.size(), "a row per offer")
	for d in domains:
		t.equal(domains.count(d), 1, "domain %s fills one slot" % d)

	# Rest: both branches.
	var first: String = rows[0]["id"]
	t.near(MonthlyMoves._freshness(state, first), 0.0, 1e-9, "never shown: no penalty")
	MonthlyMoves.note_shown(state)
	t.near(MonthlyMoves._freshness(state, first), MonthlyMoves.FRESHNESS, 1e-9, "just shown: full penalty")
	state.turn += int(MonthlyMoves.FRESH_MONTHS)
	t.near(MonthlyMoves._freshness(state, first), 0.0, 1e-9, "rested: penalty gone")

	# News brings moves: both branches.
	var calm := _state()
	t.near(float(MonthlyMoves.event_signals(calm)["foreign_affront"]), 0.0, 1e-9, "no affront, no signal")
	calm.foreign.hostile_log.append({"turn": calm.turn, "actor": "krasova", "relation": -0.1, "economy": 0.0, "stability": 0.0})
	t.truth(float(MonthlyMoves.event_signals(calm)["foreign_affront"]) > 0.0, "an affront raises it")
	t.truth(MonthlyMoves.label(calm, MonthlyMoves.definition("answer_affront")).contains("Krasova"), "and names the country")
	calm.turn += MonthlyMoves.EVENT_MEMORY + 1
	t.near(float(MonthlyMoves.event_signals(calm)["foreign_affront"]), 0.0, 1e-9, "old news fades")

	var hot := _state()
	var worst: RegionState = hot.regions.values()[0]
	for r in hot.regions.values():
		(r as RegionState).pressure = 0.1
	t.near(float(MonthlyMoves.event_signals(hot)["regional_flashpoint"]), 0.0, 1e-9, "no flashpoint when calm")
	worst.pressure = 0.9
	t.truth(float(MonthlyMoves.event_signals(hot)["regional_flashpoint"]) > 0.0, "a hot region is a flashpoint")
	var label := MonthlyMoves.label(hot, MonthlyMoves.definition("flashpoint_visit"))
	t.truth(label.contains(MonthlyMoves._region_name(worst.id)), "the move names it: %s" % label)
	var before := worst.pressure
	MonthlyMoves._apply_data(hot, MonthlyMoves.definition("flashpoint_visit"))
	t.near(worst.pressure, before + float(MonthlyMoves.definition("flashpoint_visit")["region"]["pressure"]), 1e-9, "and calms that region")

	for d in MonthlyMoves.DEFINITIONS:
		if d.has("result"):
			calm.foreign.hostile_log.append({"turn": calm.turn, "actor": "krasova", "relation": -0.1, "economy": 0.0, "stability": 0.0})
			t.truth(not MonthlyMoves.preview(calm, d["id"]).is_empty(), "%s has a hover" % d["id"])
	quit(t.finish())
