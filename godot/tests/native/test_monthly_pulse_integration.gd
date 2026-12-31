extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const PoliticalCapitalScript = preload("res://scripts/native/sim/political_capital.gd")
const MinistriesSimScript = preload("res://scripts/native/sim/ministries_sim.gd")
const EconomySimScript = preload("res://scripts/native/sim/economy_sim.gd")
const RegionsSimScript = preload("res://scripts/native/sim/regions_sim.gd")
const HouseholdsSimScript = preload("res://scripts/native/sim/households_sim.gd")
const StabilitySimScript = preload("res://scripts/native/sim/stability_sim.gd")
const MonthlyDigestScript = preload("res://scripts/native/presentation/monthly_digest.gd")

const SAVES_DIR := "user://saves"
const SLOT_PREFIX := "t10pulse_"


func _config() -> Dictionary:
	return {"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242}


static func _slot_path(slot: String, suffix: String) -> String:
	return "%s/%s.json%s" % [SAVES_DIR, slot, suffix]


static func _wipe_slot(slot: String) -> void:
	for suffix in ["", ".tmp", ".bak"]:
		var path := _slot_path(slot, suffix)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


static func _without_calendar(state: GameState) -> Dictionary:
	var data := state.to_dict()
	for key in ["year", "month", "day", "day_index"]:
		data.erase(key)
	return data


static func _values_match(a: Variant, b: Variant) -> bool:
	var a_num := typeof(a) == TYPE_INT or typeof(a) == TYPE_FLOAT
	var b_num := typeof(b) == TYPE_INT or typeof(b) == TYPE_FLOAT
	if a_num and b_num:
		if typeof(a) == TYPE_INT and typeof(b) == TYPE_INT:
			return a == b
		var scale := maxf(1.0, maxf(absf(float(a)), absf(float(b))))
		return absf(float(a) - float(b)) <= 1e-9 * scale
	if typeof(a) != typeof(b):
		return false
	if a is Dictionary:
		if (a as Dictionary).size() != (b as Dictionary).size():
			return false
		for key in (a as Dictionary).keys():
			if not (b as Dictionary).has(key) or not _values_match(a[key], b[key]):
				return false
		return true
	if a is Array:
		if (a as Array).size() != (b as Array).size():
			return false
		for i in range((a as Array).size()):
			if not _values_match(a[i], b[i]):
				return false
		return true
	return a == b


static func _run_reference_rollover(state: GameState) -> void:
	var before: Dictionary = MonthlyDigestScript.capture(state)
	var touches_before := MonthlyTouches.capture(state)
	assert(Calendar.advance_day(state))
	state.turn += 1
	# Time and beats (spec 2026-11-06): the close flushes last month's foreign
	# acts and poll, then schedules this month's; the poll line is a beat.
	Agenda.reset_month(state)
	NativeGameScript._flush_month_beats(state)
	WorldSim.schedule_acts(state)
	PowerSim.schedule(state)
	BudgetSimScript.process_fiscal_year(state)
	PoliticalCapitalScript.regenerate(state)
	MinistriesSimScript.simulate(state)
	PolicyConsequences.monthly(state)
	var security_notes := SecuritySim.monthly(state)
	DiplomacySim.monthly(state)
	var foreign_notes := ForeignSim.monthly(state)
	var world_notes := WorldSim.monthly(state)
	world_notes.append_array(foreign_notes)
	world_notes.append_array(OppositionSim.monthly(state))
	world_notes.append_array(EscalationSim.monthly(state))
	EconomySimScript.update(state)
	SecuritySim.after_economy(state)
	RegionsSimScript.simulate(state)
	HouseholdsSimScript.simulate(state)
	MovementsSim.monthly(state)
	CabinetSim.monthly(state)
	var domestic_notes := DomesticPolitics.monthly(state)
	var trail_notes := Trail.monthly(state)
	StabilitySimScript.update_approval(state)
	StabilitySimScript.update_stability(state)
	var after: Dictionary = MonthlyDigestScript.capture(state)
	state.record_economic_sample()
	MonthlyMoves.note_shown(state)
	Agenda.schedule(state, Agenda.day_of_month(state, 15), "poll", {"label": "Poll", "line": PollsSim.monthly(state)})
	var election_notes := Elections.monthly(state)
	var formation_pending := not state.domestic.pending_formation.is_empty()
	var confidence_notes: Array[String] = []
	if not formation_pending:
		confidence_notes = ConfidenceSim.monthly(state)
	formation_pending = not state.domestic.pending_formation.is_empty()
	var close_stop := not election_notes.is_empty() or not confidence_notes.is_empty()
	election_notes.append_array(confidence_notes)
	var civil_war_before := state.civil_war
	var crisis_notes := CrisisSim.monthly(state)
	state.campaign_meta["close_stop"] = close_stop or state.civil_war != civil_war_before
	var epilogue_notes: Array[String] = []
	if not formation_pending:
		epilogue_notes = LegacySim.maybe_epilogue(state)
	epilogue_notes.append_array(ReformSim.review(state))
	Modifiers.age_all(state)
	var situation_notes := EventsSim.monthly(state)
	state.monthly_digest = election_notes
	state.monthly_digest.append_array(epilogue_notes)
	state.monthly_digest.append_array(domestic_notes)
	state.monthly_digest.append_array(trail_notes)
	state.monthly_digest.append_array(security_notes)
	state.monthly_digest.append_array(MonthlyDigestScript.build(state, before, after))
	state.monthly_digest.append_array(crisis_notes)
	if String(state.campaign_meta.get("budget_change_note", "")) != "":
		state.monthly_digest.append(String(state.campaign_meta["budget_change_note"]))
	state.monthly_digest.append_array(situation_notes)
	state.monthly_digest.append_array(world_notes)
	state.front_page = Press.front_page(state, before, MonthlyDigestScript.capture(state))
	NativeGameScript._note_world_mentions(state)
	state.campaign_meta["touches"] = MonthlyTouches.diff(touches_before, MonthlyTouches.capture(state), state)
	state.campaign_meta["touches_base"] = touches_before
	if not formation_pending:
		state.monthly_news.clear()
	# The close's last two steps: the cause ledger opens arrivals (L1), bloc leaders retune (L2).
	CauseLedger.sync(state)
	BlocLeaders.update(state)
	ReplayRecord.record(state)  # then the replay's record of the month
	if not formation_pending:
		NativeGameScript.run_beats(state)


## An ordinary day runs only the beats due that day (time and beats, 2026-11-06):
## the calendar step and the agenda, never the monthly pulse.
static func _run_reference_day(state: GameState) -> void:
	assert(not Calendar.advance_day(state))
	NativeGameScript.run_beats(state)


func _test_full_monthly_pulse(t) -> void:
	var game = NativeGameScript.new()
	t.truth(game.new_campaign(_config()).get("ok", false), "campaign starts")
	var opening: Dictionary = game.snapshot()
	t.equal(opening["date"]["turn"], 0, "campaign opens before any monthly pulses")
	t.equal(opening["digest"], [], "campaign opens with no completed report")
	var ordinary_expected := GameState.from_dict(game._state.to_dict())
	_run_reference_day(ordinary_expected)
	var households_before: Variant = game._state.to_dict()["households"]
	var ordinary: Dictionary = game.advance_day()
	t.truth(ordinary.get("ok", false) and not ordinary.get("month_rolled", true), "ordinary day advances without a monthly pulse")
	t.truth(_values_match(_without_calendar(game._state), _without_calendar(ordinary_expected)), "ordinary day has no monthly simulation side effects (only its due beats run)")
	t.equal(game._state.turn, 0, "ordinary day does not advance the turn")
	t.truth(_values_match(game._state.to_dict()["households"], households_before), "ordinary day does not simulate households")

	game._state.day = 31
	var modifier := Modifier.new()
	modifier.id = "pulse-age"
	modifier.source = "Pulse test"
	modifier.target = "approval_bias"
	modifier.magnitude = 0.01
	modifier.age = 7
	game._state.modifiers.append(modifier)
	var expected := GameState.from_dict(game._state.to_dict())
	_run_reference_rollover(expected)
	var rollover: Dictionary = game.advance_day()
	t.truth(rollover.get("ok", false) and rollover.get("month_rolled", false), "month boundary advances")
	t.truth(_values_match(game._state.to_dict(), expected.to_dict()), "rollover executes every monthly phase once in the specified order")
	var after: Dictionary = game.snapshot()
	t.equal(after["date"]["turn"], 1, "month rollover increments the turn exactly once")
	t.equal(game._state.modifiers[0].age, 8, "modifier ages exactly once at rollover")
	t.truth((after.get("budget", {}) as Dictionary).size() > 0, "snapshot exposes active budget read model")
	t.truth((after.get("ministries", {}) as Dictionary).size() > 0, "snapshot exposes committed ministries")
	t.truth((after.get("households", {}) as Dictionary).size() > 0, "snapshot exposes national household summary")
	t.equal(game._state.households.size(), 72, "monthly pulse simulated all Ardenian household records")
	t.equal(game._state.regions.size(), 12, "monthly pulse retained regional state")
	t.truth(after.has("digest"), "snapshot exposes completed digest")
	var headline: Dictionary = after.get("headline", {})
	t.truth(headline.has("value"), "snapshot headline exposes numeric stability beside its label")
	if headline.has("value"):
		t.near(float(headline["value"]), game._state.stability_value, 0.000001, "headline stability value matches live state")
	var detached := game.snapshot()
	if (detached.get("headline", {}) as Dictionary).has("value"):
		detached["headline"]["value"] = -1.0
	detached["households"].clear()
	var fresh := game.snapshot()
	t.near(float(fresh["headline"].get("value", -1.0)), game._state.stability_value, 0.000001, "snapshot stability value is detached from live state")
	t.truth(not fresh["households"].is_empty(), "nested snapshot read models are detached")
	var age_after_rollover: int = game._state.modifiers[0].age
	var turn_after_rollover: int = game._state.turn
	game.advance_day()
	t.equal(game._state.modifiers[0].age, age_after_rollover, "modifier does not age again on the next ordinary day")
	t.equal(game._state.turn, turn_after_rollover, "monthly turn does not repeat on the next ordinary day")
	game.free()


func _test_january_budget_once(t) -> void:
	var pending_game = NativeGameScript.new()
	t.truth(pending_game.new_campaign(_config()).get("ok", false), "live-level campaign starts")
	pending_game._state.year = 1993
	pending_game._state.month = 12
	pending_game._state.day = 31
	var inherited := BudgetSimScript.ensure_budget_state(pending_game._state)
	var wanted := snappedf(inherited.spending_level + 0.05, 0.01)
	t.truth(pending_game.set_budget_level(wanted).get("ok", false), "a level is set live on 31 December")
	t.truth(pending_game.advance_day().get("month_rolled", false), "the year reaches January")
	t.near(pending_game._state.active_budget.spending_level, wanted, 1e-12, "the live level is still the target on 1 January")
	t.equal(pending_game._state.budget_history.size(), 0, "nothing is recorded: there was no vote")
	pending_game.advance_day()
	t.near(pending_game._state.active_budget.spending_level, wanted, 1e-12, "and 2 January changes nothing")
	pending_game.free()

	var continuing_game = NativeGameScript.new()
	t.truth(continuing_game.new_campaign(_config()).get("ok", false), "untouched-level campaign starts")
	continuing_game._state.year = 1993
	continuing_game._state.month = 12
	continuing_game._state.day = 31
	var missed_level: float = BudgetSimScript.ensure_budget_state(continuing_game._state).spending_level
	t.truth(continuing_game.advance_day().get("month_rolled", false), "a year with the level untouched reaches January")
	t.near(continuing_game._state.active_budget.spending_level, missed_level, 1e-12, "the untouched level is unchanged")
	t.equal(continuing_game._state.budget_history.size(), 0, "and records nothing")
	continuing_game.free()


func _test_same_seed_replay(t) -> void:
	var left = NativeGameScript.new()
	var right = NativeGameScript.new()
	t.truth(left.new_campaign(_config()).get("ok", false), "left replay campaign starts")
	t.truth(right.new_campaign(_config()).get("ok", false), "right replay campaign starts")
	left._state.day = 31
	right._state.day = 31
	left.advance_day()
	right.advance_day()
	t.equal(left.snapshot(), right.snapshot(), "same seed and inputs replay the identical monthly pulse")
	left.free()
	right.free()


func _test_save_load_rollover(t) -> void:
	var before_slot := SLOT_PREFIX + "before"
	var after_slot := SLOT_PREFIX + "after"
	_wipe_slot(before_slot)
	_wipe_slot(after_slot)

	var source = NativeGameScript.new()
	t.truth(source.new_campaign(_config()).get("ok", false), "pre-rollover save campaign starts")
	source._state.day = 31
	var control = NativeGameScript.new()
	control._state = GameState.from_dict(source._state.to_dict())
	t.truth(source.save(before_slot).get("ok", false), "NativeGame saves immediately before rollover")
	var resumed = NativeGameScript.new()
	t.truth(resumed.load(before_slot).get("ok", false), "NativeGame loads the pre-rollover save")
	t.truth(resumed.advance_day().get("month_rolled", false), "loaded pre-rollover save runs one pulse")
	t.truth(control.advance_day().get("month_rolled", false), "uninterrupted control runs one pulse")
	t.equal(resumed._state.turn, 1, "loaded pre-rollover save increments turn once")
	t.truth(_values_match(resumed.snapshot(), control.snapshot()), "save/load before rollover continues to the same snapshot")

	var completed_snapshot := resumed.snapshot()
	var completed_digest: Array[String] = resumed._state.monthly_digest.duplicate()
	t.truth(resumed.save(after_slot).get("ok", false), "NativeGame saves after completed rollover")
	var reloaded = NativeGameScript.new()
	t.truth(reloaded.load(after_slot).get("ok", false), "NativeGame loads the post-rollover save")
	t.equal(reloaded._state.turn, 1, "post-rollover load preserves completed turn")
	t.equal(reloaded._state.monthly_digest, completed_digest, "post-rollover load preserves completed digest")
	t.truth(_values_match(reloaded.snapshot(), completed_snapshot), "post-rollover load preserves the full snapshot")
	var next_expected := GameState.from_dict(reloaded._state.to_dict())
	_run_reference_day(next_expected)
	var next_day := reloaded.advance_day()
	t.truth(not next_day.get("month_rolled", true), "first day after loaded rollover is ordinary")
	t.truth(_values_match(_without_calendar(reloaded._state), _without_calendar(next_expected)), "post-rollover load does not run a second pulse")
	t.equal(reloaded._state.turn, 1, "post-rollover load keeps the turn on the next day")

	for game in [source, control, resumed, reloaded]:
		game.free()
	_wipe_slot(before_slot)
	_wipe_slot(after_slot)


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_full_monthly_pulse(t)
	_test_january_budget_once(t)
	_test_same_seed_replay(t)
	_test_save_load_rollover(t)
	quit(t.finish())