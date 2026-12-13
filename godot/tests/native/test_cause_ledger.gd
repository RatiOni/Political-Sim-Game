extends SceneTree

## Lesson L1: the cause ledger. Every change to a loyalty or support figure is
## recorded with its cause, and the list under a figure adds up to the figure.
## Each case asserts both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NG = preload("res://scripts/native/native_game.gd")

const SLOT := "l1test-ledger"


static func _state() -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	BudgetSim.ensure_budget_state(state)
	return state


static func _faction(state: GameState, id: String) -> Faction:
	for f in state.country.factions:
		if f.id == id:
			return f
	return null


static func _entry(state: GameState, target: Object, field := "loyalty") -> Dictionary:
	return state.cause_ledger.get(CauseLedger.key_of(target), {}).get(field, {})


static func _rows(state: GameState, target: Object, field := "loyalty") -> Array:
	return _entry(state, target, field).get("rows", [])


static func _shown_sum(e: Dictionary) -> int:
	var total := int(e["start"]["value"]) + int(e["drift"]) + int(e["earlier"])
	for c in e["causes"]:
		total += int(c["amount"])
	return total


static func _why(ref: String, kind := "event", label_id := "situation_choice", what := "") -> Dictionary:
	return CauseLedger.cause(kind, label_id, ref, what)


## Moves a figure outside the ledger and re-bases, so a case can start from a chosen value.
static func _start_at(state: GameState, target: Object, field: String, value: float) -> void:
	target.set(field, value)
	CauseLedger.rebase(state)


func _test_a_new_campaign_opens_every_figure(t) -> void:
	var state := _state()
	var opened := true
	var count := 0
	for row in CauseLedger.actors(state):
		for field in row[2]:
			count += 1
			var e := _entry(state, row[1], String(field))
			opened = opened and not e.is_empty() and float(e["opening"]) == float((row[1] as Object).get(field)) \
				and (e["rows"] as Array).is_empty()
	t.truth(count > 20 and opened, "every party, bloc and minister starts with its opening value and no causes (%d figures)" % count)
	t.equal(CauseLedger.gaps(state), [], "and every figure adds up")
	var f := _faction(state, "social_democrats")
	var e := CauseLedger.explain(state, f, "loyalty")
	t.equal(int(e["start"]["value"]), int(e["now"]), "an untouched figure starts where it stands")
	t.truth((e["causes"] as Array).is_empty() and int(e["drift"]) == 0 and int(e["earlier"]) == 0, "with nothing under it")
	t.equal(int(e["now"]), roundi(f.loyalty * 100.0), "and now is the figure in whole points")
	var stranger := Minister.new()
	stranger.id = "nobody"
	stranger.loyalty = 0.37
	var bare := CauseLedger.explain(state, stranger, "loyalty")
	t.truth(int(bare["start"]["value"]) == 37 and int(bare["now"]) == 37 and (bare["causes"] as Array).is_empty(),
		"someone the ledger has not met yet still explains: start is now")


func _test_the_applied_change_is_recorded(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	_start_at(state, f, "loyalty", 0.95)
	var applied := CauseLedger.shift(state, f, "loyalty", 0.10, _why("a"))
	t.near(f.loyalty, 1.0, 1e-12, "sanity: the shift is clamped at the cap")
	t.near(applied, 0.05, 1e-12, "a clamped shift returns what was applied")
	t.near(float(_rows(state, f)[-1]["delta"]), 0.05, 1e-12, "and records that, not the 0.10 asked for")
	var g := _faction(state, "agrarian_union")
	var before := g.loyalty
	var free := CauseLedger.shift(state, g, "loyalty", 0.02, _why("a"))
	t.near(free, 0.02, 1e-12, "an unclamped shift applies what was asked")
	t.near(g.loyalty, before + 0.02, 1e-12, "and the figure moved by it")
	var h := _faction(state, "workers_front")
	var set_applied := CauseLedger.set_value(state, h, "loyalty", maxf(-1.0, h.loyalty - 0.03), _why("b"))
	t.near(float(_rows(state, h)[-1]["delta"]), set_applied, 0.0, "set_value records the change the caller computed")
	var low := CauseLedger.shift(state, h, "support", -5.0, _why("c"), 0.0, 1.0)
	t.near(h.support, 0.0, 0.0, "a shift uses the caller's own bounds")
	t.near(float(_rows(state, h, "support")[-1]["delta"]), low, 0.0, "on the support figure too")
	t.equal(CauseLedger.gaps(state), [], "every figure still adds up")


func _test_zero_changes(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	_start_at(state, f, "loyalty", 1.0)
	var rows := _rows(state, f).size()
	CauseLedger.shift(state, f, "loyalty", 0.10, _why("a"))
	t.equal(_rows(state, f).size(), rows, "an event that moved nothing writes no row")
	CauseLedger.shift(state, f, "loyalty", 0.10, _why("a", "promised", "promise_made"))
	t.equal(_rows(state, f).size(), rows + 1, "a promise that moved nothing is still remembered")
	t.near(float(_rows(state, f)[-1]["delta"]), 0.0, 0.0, "with no change against it")
	var value := f.loyalty
	CauseLedger.note(state, f, "loyalty", _why("b", "withdrew", "bill_withdrawn"))
	t.truth(_rows(state, f).size() == rows + 2 and f.loyalty == value, "a note is remembered and touches no figure")
	CauseLedger.note(state, f, "loyalty", _why("c"))
	t.equal(_rows(state, f).size(), rows + 2, "a note of an ordinary kind is not written")


func _test_drift_stays_out_of_the_rows(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	var first := CauseLedger.shift(state, f, "support", 0.01, CauseLedger.cause("drift", "polls_drift"), 0.0, 1.0)
	t.truth(first != 0.0, "sanity: the drift applied")
	t.truth(_rows(state, f, "support").is_empty(), "drift writes no row")
	t.near(float(_entry(state, f, "support")["drift"]), first, 0.0, "it joins the drift sum")
	t.near(float(_entry(state, f, "support")["drift_months"][0]), first, 0.0, "in this month's slot")
	state.turn += 2
	var second := CauseLedger.shift(state, f, "support", -0.004, CauseLedger.cause("drift", "polls_drift"), 0.0, 1.0)
	var months: Array = _entry(state, f, "support")["drift_months"]
	t.truth(float(months[0]) == second and float(months[2]) == first and float(months[1]) == 0.0, "the monthly slots move on with the months")
	t.near(float(_entry(state, f, "support")["drift"]), first + second, 1e-15, "and the sum holds them all")
	t.equal(months.size(), CauseLedger.DRIFT_MONTHS, "twelve slots, no more")
	t.equal(CauseLedger.gaps(state), [], "the figure still adds up")
	var e := CauseLedger.explain(state, f, "support")
	t.truth((e["causes"] as Array).is_empty() and _shown_sum(e) == int(e["now"]), "and drift shows on its own line")


func _test_merging(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	var a := CauseLedger.shift(state, f, "loyalty", 0.02, _why("land_reform_act", "vote", "law_effect"))
	var b := CauseLedger.shift(state, f, "loyalty", 0.03, _why("land_reform_act", "vote", "law_effect"))
	t.equal(_rows(state, f).size(), 1, "the same cause in one month is one row")
	t.near(float(_rows(state, f)[0]["delta"]), a + b, 1e-15, "holding both changes")
	CauseLedger.shift(state, f, "loyalty", 0.01, _why("minimum_wage_act", "vote", "law_effect"))
	t.equal(_rows(state, f).size(), 2, "a different thing makes a new row")
	CauseLedger.shift(state, f, "loyalty", 0.01, _why("minimum_wage_act", "event", "situation_choice"))
	t.equal(_rows(state, f).size(), 3, "so does a different kind of cause about the same thing")
	state.turn += 1
	CauseLedger.shift(state, f, "loyalty", 0.01, _why("land_reform_act", "vote", "law_effect"))
	t.equal(_rows(state, f).size(), 4, "and the same cause in a later month")


func _test_the_bound(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	_start_at(state, f, "loyalty", 0.0)
	var first := CauseLedger.shift(state, f, "loyalty", 0.011, _why("r0", "gave", "programme_started"))
	var second := CauseLedger.shift(state, f, "loyalty", 0.012, _why("r1"))
	for i in range(2, CauseLedger.MAX_ROWS):
		CauseLedger.shift(state, f, "loyalty", 0.01, _why("r%d" % i))
	t.equal(_rows(state, f).size(), CauseLedger.MAX_ROWS, "sanity: the rows are full")
	t.near(float(_entry(state, f)["earlier"]), 0.0, 0.0, "and nothing has folded yet")
	var dealings := int(state.cause_ledger[CauseLedger.key_of(f)]["dealings"])
	t.equal(dealings, 1, "one thing to remember so far")
	CauseLedger.shift(state, f, "loyalty", 0.01, _why("r16"))
	t.equal(_rows(state, f).size(), CauseLedger.MAX_ROWS, "one more keeps the rows at the bound")
	t.near(float(_entry(state, f)["earlier"]), first, 0.0, "the oldest change joins earlier")
	var kept: Array = state.cause_ledger[CauseLedger.key_of(f)]["memory"]
	t.truth(kept.size() == 1 and String(kept[0]["kind"]) == "gave" and String(kept[0]["ref"]) == "r0" and not (kept[0] as Dictionary).has("delta"),
		"a remembered cause is kept, without its figure")
	CauseLedger.shift(state, f, "loyalty", 0.01, _why("r17"))
	t.near(float(_entry(state, f)["earlier"]), first + second, 1e-15, "the next oldest joins it")
	t.equal(kept.size(), 1, "an ordinary cause is not kept once folded")
	t.equal(int(state.cause_ledger[CauseLedger.key_of(f)]["dealings"]), dealings, "folding does not change the count of dealings")
	t.equal(CauseLedger.gaps(state), [], "and the figure still adds up")
	var e := CauseLedger.explain(state, f, "loyalty")
	t.equal((e["causes"] as Array).size(), CauseLedger.SHOWN, "the list shows the newest six")
	t.equal(_shown_sum(e), int(e["now"]), "and its lines sum to the figure")
	t.truth(int(e["earlier"]) > 0, "the older causes read as earlier (%d)" % int(e["earlier"]))
	for i in range(CauseLedger.MAX_MEMORY + 3):
		CauseLedger.shift(state, f, "loyalty", 0.0, _why("m%d" % i, "promised", "promise_made"))
	for i in range(CauseLedger.MAX_ROWS):
		CauseLedger.shift(state, f, "loyalty", 0.001, _why("z%d" % i))
	t.equal(kept.size(), CauseLedger.MAX_MEMORY, "the kept memory is bounded too")


func _test_small_causes_join_drift(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	_start_at(state, f, "loyalty", 0.50)
	for ref in ["a", "b", "c"]:
		CauseLedger.shift(state, f, "loyalty", 0.004, _why(ref))
	var e := CauseLedger.explain(state, f, "loyalty")
	t.equal(_rows(state, f).size(), 3, "sanity: three causes are recorded")
	t.truth((e["causes"] as Array).is_empty(), "three causes too small to show a point show no row")
	t.equal(int(e["drift"]), int(e["now"]) - int(e["start"]["value"]), "the drift line takes them")
	t.equal(_shown_sum(e), int(e["now"]), "so the lines sum to the figure")
	t.equal(int(e["now"]), roundi(f.loyalty * 100.0), "which is the figure in whole points")
	CauseLedger.shift(state, f, "loyalty", 0.04, _why("d"))
	var bigger := CauseLedger.explain(state, f, "loyalty")
	t.truth((bigger["causes"] as Array).size() == 1 and int(bigger["causes"][0]["amount"]) == 4, "a cause worth four points shows as its own row")
	t.equal(_shown_sum(bigger), int(bigger["now"]), "and the lines still sum")


func _test_the_lines_always_sum(t) -> void:
	var state := _state()
	var f := _faction(state, "national_conservatives")
	var rng := SimRng.from_seed(7)
	var kinds := ["event", "vote", "drift", "gave", "broke"]
	var sound := true
	var whole := true
	for step in range(240):
		if step % 8 == 0:
			state.turn += 1
		var kind: String = kinds[step % kinds.size()]
		var field := "support" if step % 3 == 0 else "loyalty"
		var delta := (rng.next_float() - 0.5) * (0.2 if step % 5 == 0 else 0.012)
		CauseLedger.shift(state, f, field, delta, _why("ref%d" % (step % 11), kind, "law_effect"),
			0.0 if field == "support" else -1.0, 1.0)
		for figure in ["loyalty", "support"]:
			var e := CauseLedger.explain(state, f, figure)
			sound = sound and _shown_sum(e) == int(e["now"]) and int(e["now"]) == roundi(float(f.get(figure)) * 100.0)
			whole = whole and (e["causes"] as Array).size() <= CauseLedger.SHOWN \
				and (e["causes"] as Array).all(func(c: Dictionary) -> bool: return int(c["amount"]) != 0)
	t.truth(sound, "through 240 mixed changes the lines sum to the figure every time")
	t.truth(whole, "never more than six causes, never a row of zero")
	t.equal(CauseLedger.gaps(state), [], "and the ledger itself adds up within 1e-6")
	t.truth(not _rows(state, f).is_empty() and _rows(state, f).size() <= CauseLedger.MAX_ROWS
		and _rows(state, f, "support").size() <= CauseLedger.MAX_ROWS, "inside its bound")


func _test_labels_and_months(t) -> void:
	var state := _state()
	var catalog: Dictionary = ContentRepository.load_all()["catalogs"]["causes"]
	var f := _faction(state, "social_democrats")
	var opened := "%04d-%02d" % [state.year, state.month]
	CauseLedger.shift(state, f, "loyalty", 0.04, _why("m9", "gave", "minister_appointed", "Finance"))
	NG.next_month(state)
	CauseLedger.shift(state, f, "loyalty", -0.05, _why("x", "event", "no_such_label"))
	CauseLedger.shift(state, f, "loyalty", 0.03, _why("y", "gave", "minister_appointed"))
	var e := CauseLedger.explain(state, f, "loyalty")
	var causes: Array = e["causes"]
	var named := causes.filter(func(c: Dictionary) -> bool: return String(c["day"]) == opened)
	t.truth(named.size() == 1 and String(named[0]["label"]) == String(catalog["labels"]["minister_appointed"]).format({"what": "Finance"}),
		"a cause reads its own line, with the thing it names (%s)" % [causes])
	t.equal(String(e["start"]["day"]), opened, "the start line carries the month the figure was opened")
	var later := causes.filter(func(c: Dictionary) -> bool: return String(c["day"]) == "%04d-%02d" % [state.year, state.month])
	var labels := later.map(func(c: Dictionary) -> String: return String(c["label"]))
	t.truth(labels.has(String(catalog["causes"]["event"])), "a cause with no line of its own reads its kind's line")
	t.truth(labels.has(String(catalog["causes"]["gave"])), "and so does a line that names a thing when no name was given")
	t.truth(int(causes[0]["amount"]) == 3 and int(causes[1]["amount"]) == -5, "the newest causes come first (%s)" % [causes])
	t.truth(causes.all(func(c: Dictionary) -> bool: return String(c["label"]).length() <= 30 and not String(c["label"]).contains("{")),
		"every label is filled in and within thirty characters")
	t.equal(_shown_sum(e), int(e["now"]), "and the lines sum")


func _test_memory_and_dealings(t) -> void:
	var state := _state()
	var f := _faction(state, "social_democrats")
	var wing: Faction.Wing = f.wings[0]
	t.equal(CauseLedger.memory(state, wing), [], "a bloc never dealt with remembers nothing")
	t.equal(CauseLedger.most_dealt(state, 3), [], "and nobody has been dealt with")
	CauseLedger.note(state, wing, "loyalty", _why("land_reform_act", "promised", "promise_made"))
	state.turn += 1
	CauseLedger.shift(state, wing, "loyalty", 0.08, _why("land_reform_act", "kept", "promise_kept"))
	CauseLedger.shift(state, wing, "loyalty", -0.01, _why("strike_wave"))
	var memory := CauseLedger.memory(state, wing)
	t.equal(memory.map(func(m: Dictionary) -> String: return String(m["kind"])), ["kept", "promised"], "it remembers what was promised and kept, newest first")
	t.truth(memory.all(func(m: Dictionary) -> bool: return String(m["label"]) != "" and String(m["day"]).length() == 7 and String(m["ref"]) == "land_reform_act"),
		"each with its line, its month and the thing it was about")
	t.equal(int(state.cause_ledger[CauseLedger.key_of(wing)]["dealings"]), 2, "an ordinary event is not a dealing")
	CauseLedger.shift(state, f, "loyalty", -0.04, _why("press_freedom_act", "withdrew", "law_repealed"))
	CauseLedger.shift(state, f, "support", -0.012, _why("press_freedom_act", "withdrew", "law_repealed"), 0.0, 1.0)
	t.equal(CauseLedger.memory(state, f).size(), 1, "one cause that moved two figures is remembered once")
	var other: Faction.Wing = f.wings[1]
	var third: Faction.Wing = _faction(state, "agrarian_union").wings[0]
	CauseLedger.note(state, other, "loyalty", _why("a", "promised", "promise_made"))
	CauseLedger.note(state, third, "loyalty", _why("a", "promised", "promise_made"))
	var ranked := CauseLedger.most_dealt(state, 3)
	t.equal(String(ranked[0]["wing_id"]), wing.id, "the bloc dealt with most comes first")
	var tied := [other.id, third.id]
	tied.sort()
	t.equal([String(ranked[1]["wing_id"]), String(ranked[2]["wing_id"])], tied, "ties go by id")
	t.equal(CauseLedger.most_dealt(state, 1).size(), 1, "and the list is cut to the number asked for")


func _test_sync_opens_and_forgets(t) -> void:
	var state := _state()
	var gone: Minister = state.ministers[0]
	CauseLedger.shift(state, gone, "loyalty", -0.02, _why("a"))
	state.ministers.remove_at(0)
	var arrival := Minister.new()
	arrival.id = "arrival"
	arrival.name = "New Arrival"
	arrival.loyalty = 0.61
	arrival.portfolio = gone.portfolio
	arrival.faction_id = gone.faction_id
	state.ministers.append(arrival)
	t.truth(state.cause_ledger.has(CauseLedger.key_of(gone)) and not state.cause_ledger.has(CauseLedger.key_of(arrival)), "sanity: before the month turns")
	var figures := state.country.factions.map(func(f: Faction) -> float: return f.loyalty)
	CauseLedger.sync(state)
	t.truth(not state.cause_ledger.has(CauseLedger.key_of(gone)), "a minister who has left is forgotten")
	t.near(float(_entry(state, arrival)["opening"]), 0.61, 0.0, "one who has arrived opens at their own value")
	t.equal(state.country.factions.map(func(f: Faction) -> float: return f.loyalty), figures, "and no figure moved")


func _test_a_broken_ledger_never_costs_a_save(t) -> void:
	var state := _state()
	ForeignSim.ensure(state)
	var f := _faction(state, "social_democrats")
	CauseLedger.shift(state, f, "loyalty", 0.02, _why("a"))
	t.equal(CauseLedger.rebase(state), [] as Array[String], "a sound ledger is left alone")
	f.loyalty += 0.07
	t.equal(CauseLedger.gaps(state).size(), 1, "sanity: a change made behind its back shows as a gap")
	var saved := SaveStore.save_slot(SLOT, state)
	t.truth(saved.get("ok", false), "the save succeeds all the same (%s)" % saved.get("error", "ok"))
	var said: Array = saved.get("warnings", [])
	t.truth(said.size() == 1 and String(said[0]).contains(f.name), "and says in plain words whose reasons were reset: %s" % [said])
	t.equal(CauseLedger.gaps(state), [], "the figure adds up again")
	t.near(float(_rows(state, f)[0]["delta"]), 0.02, 1e-12, "its recorded causes are untouched")
	var loaded := SaveStore.load_slot(SLOT)
	t.truth(loaded.get("ok", false) and (loaded.get("warnings", ["missing"]) as Array).is_empty(), "what was written loads with nothing to report")
	if loaded.get("ok", false):
		t.equal((loaded["state"] as GameState).cause_ledger, state.cause_ledger, "and the ledger comes back as it was saved")
	# A file whose ledger is already out of step is re-based when it is read.
	g_break(state)
	var path := "user://l1_broken_ledger.json"
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": SaveStore.SAVE_FORMAT_VERSION, "meta": {}, "state": state.to_dict()}))
	file.close()
	var read := SaveStore._load_file(path)
	DirAccess.remove_absolute(path)
	t.truth(read.get("ok", false), "a file with a ledger out of step still loads (%s)" % read.get("error", "ok"))
	if read.get("ok", false):
		t.truth((read["warnings"] as Array).size() == 1 and CauseLedger.gaps(read["state"]).is_empty(), "re-based, with one plain line")
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists("user://saves/%s.json%s" % [SLOT, suffix]):
			DirAccess.remove_absolute("user://saves/%s.json%s" % [SLOT, suffix])


static func g_break(state: GameState) -> void:
	_faction(state, "agrarian_union").support += 0.05


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_new_campaign_opens_every_figure(t)
	_test_the_applied_change_is_recorded(t)
	_test_zero_changes(t)
	_test_drift_stays_out_of_the_rows(t)
	_test_merging(t)
	_test_the_bound(t)
	_test_small_causes_join_drift(t)
	_test_the_lines_always_sum(t)
	_test_labels_and_months(t)
	_test_memory_and_dealings(t)
	_test_sync_opens_and_forgets(t)
	_test_a_broken_ledger_never_costs_a_save(t)
	quit(t.finish())
