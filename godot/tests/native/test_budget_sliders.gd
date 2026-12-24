extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const SLOT := "test_budget_small_cut"


static func _sum(d: Dictionary) -> float:
	var total := 0.0
	for v in d.values():
		total += float(v)
	return total


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	return state


func _test_a_drag_keeps_the_pie_whole(t) -> void:
	var targets := BudgetSimScript.start_shares()
	for id in targets:
		var moved := BudgetSimScript.with_target(targets, {}, id, 0.20)
		t.near(_sum(moved), 1.0, 1e-9, "dragging %s leaves 100%%" % id)
		t.near(float(moved[id]), 0.20, 1e-9, "%s lands where it was dragged" % id)
	t.near(float(targets["defence"]), 0.15, 1e-12, "and the input is not mutated")


func _test_the_others_give_way_in_proportion(t) -> void:
	var targets := BudgetSimScript.start_shares()
	var moved := BudgetSimScript.with_target(targets, {}, "education", 0.26)
	var defence := float(moved["defence"]) / float(targets["defence"])
	var healthcare := float(moved["healthcare"]) / float(targets["healthcare"])
	t.near(defence, healthcare, 1e-9, "every other line shrinks by the same factor")
	t.truth(defence < 1.0, "and shrinks")
	var cut := BudgetSimScript.with_target(targets, {}, "education", 0.10)
	t.truth(float(cut["defence"]) > float(targets["defence"]), "cutting a line gives the others more")


func _test_locks_are_left_out(t) -> void:
	var targets := BudgetSimScript.start_shares()
	var locks := {"defence": true, "pensions": true}
	var moved := BudgetSimScript.with_target(targets, locks, "education", 0.30)
	t.equal(moved["defence"], targets["defence"], "a locked line does not move")
	t.equal(moved["pensions"], targets["pensions"], "nor the other locked line")
	t.near(_sum(moved), 1.0, 1e-9, "and the pie is still whole")
	t.equal(BudgetSimScript.with_target(targets, locks, "defence", 0.30), targets, "a locked line cannot be dragged")
	var all_locked := {}
	for id in targets:
		all_locked[id] = true
	all_locked.erase("police")
	t.equal(BudgetSimScript.with_target(targets, all_locked, "police", 0.30), targets,
		"with nothing left to give way, nothing moves")


func _test_the_bounds(t) -> void:
	var targets := BudgetSimScript.start_shares()
	t.near(float(BudgetSimScript.with_target(targets, {}, "police", 0.9)["police"]),
		BudgetSimScript.MAX_LINE_SHARE, 1e-9, "no line takes more than the cap")
	t.near(float(BudgetSimScript.with_target(targets, {}, "police", -0.2)["police"]), 0.0, 1e-9, "no line goes negative")
	var locks := {}
	for id in ["education", "healthcare", "pensions", "defence", "infrastructure", "state_administration", "industry_and_jobs"]:
		locks[id] = true
	var held := 0.0
	for id in locks:
		held += float(targets[id])
	var squeezed := BudgetSimScript.with_target(targets, locks, "police", 0.40)
	t.near(float(squeezed["police"]), minf(BudgetSimScript.MAX_LINE_SHARE, 1.0 - held), 1e-9,
		"a line can take only what locks leave free")


func _test_give_way_respects_the_cap(t) -> void:
	var cap: float = BudgetSimScript.MAX_LINE_SHARE
	var targets := {"a": 0.35, "b": 0.35, "c": 0.2, "d": 0.1}
	var moved := BudgetSimScript.with_target(targets, {}, "c", 0.0)
	t.near(float(moved["a"]), cap, 1e-9, "a gaining line stops at the cap")
	t.near(float(moved["d"]), 1.0 - cap * 2.0, 1e-9, "and the excess goes to the others")
	t.near(_sum(moved), 1.0, 1e-9, "the pie stays whole")
	var roomy := BudgetSimScript.with_target(targets, {}, "c", 0.15)
	t.truth(float(roomy["a"]) < cap, "below the cap the split stays proportional")
	t.near(float(roomy["a"]) / float(roomy["d"]), 3.5, 1e-9, "at the same ratio")
	var full := {"a": 0.4, "b": 0.4, "c": 0.2}
	t.near(float(BudgetSimScript.with_target(full, {}, "c", 0.0)["c"]), 1.0 - cap * 2.0, 1e-9, "a line cannot be cut if the others have no room")


func _test_a_new_year_keeps_the_live_level(t, content: Dictionary) -> void:
	var kept := _state(content)
	var level := kept.active_budget.spending_level
	var approval: float = kept.player.approval
	var stability: float = kept.stability_value
	kept.year += 1
	kept.month = 1
	BudgetSimScript.process_fiscal_year(kept)
	t.near(kept.active_budget.spending_level, level, 1e-12, "an untouched level stays through January")
	t.near(kept.player.approval, approval, 1e-12, "and costs no approval: nothing lapses")
	t.near(kept.stability_value, stability, 1e-12, "nor stability")
	t.equal(kept.budget_history.size(), 0, "and nothing is recorded")
	var moved := _state(content)
	BudgetActions.set_level(moved, 1.05)
	moved.year += 1
	moved.month = 1
	BudgetSimScript.process_fiscal_year(moved)
	t.near(moved.active_budget.spending_level, 1.05, 1e-9, "a level set live stays the target through January")
	t.equal(moved.active_budget.year, moved.year, "the running budget is this year's")


func _test_easing_speeds(t) -> void:
	var a := 0.10
	var months := 0
	while absf(0.15 - a) > 0.25 * 0.05 + 1e-12:
		a = BudgetSimScript.ease_toward(a, 0.15, BudgetSimScript.SNAP_SHARE)
		months += 1
	t.equal(months, BudgetSimScript.months_to_show(true), "a rise shows in the planned number of months")
	t.truth(months >= 4 and months <= 6, "which is four to six (%d)" % months)
	a = 0.10
	months = 0
	while absf(0.05 - a) > 0.25 * 0.05 + 1e-12:
		a = BudgetSimScript.ease_toward(a, 0.05, BudgetSimScript.SNAP_SHARE)
		months += 1
	t.equal(months, BudgetSimScript.months_to_show(false), "a cut shows in the planned number of months")
	t.truth(BudgetSimScript.months_to_show(false) < BudgetSimScript.months_to_show(true), "cuts are faster than rises")
	for gap in [0.05, -0.05, 0.002]:
		var x := 0.10
		var target: float = 0.10 + gap
		var n := 0
		while x != target and n < 200:
			x = BudgetSimScript.ease_toward(x, target, BudgetSimScript.SNAP_SHARE)
			n += 1
		t.equal(n, BudgetSimScript.months_to_settle(gap), "months_to_settle(%.3f) predicts the real count" % gap)
	t.equal(BudgetSimScript.months_to_settle(0.0001), 0, "a gap inside the snap is already settled")


func _test_the_opening_budget_is_todays(t, content: Dictionary) -> void:
	var state := _state(content)
	var b := state.active_budget
	var econ := state.country.economy
	t.near(b.expenditure(), econ.structural_expenditure, 0.01, "the sliders carry exactly today's programme spending")
	t.near(_sum(b.targets), 1.0, 1e-9, "targets add to 100%")
	t.equal(b.targets, b.shares, "and nothing is moving at the start")
	t.near(BudgetSimScript.pool(state, b.spending_level), econ.structural_expenditure, 0.01, "the pool at the opening level is that spending")
	t.near(b.spending_level, (econ.structural_expenditure + econ.debt_service) / econ.budget.revenue, 1e-9, "the level is books spending over revenue")
	t.near(float(b.allocations["healthcare"]), econ.structural_expenditure * float(BudgetSimScript.start_shares()["healthcare"]), 0.01, "healthcare opens at its starting share of the pool")


func _test_a_month_closes_a_quarter_of_a_rise(t, content: Dictionary) -> void:
	var state := _state(content)
	var b := state.active_budget
	b.targets = BudgetSimScript.with_target(b.targets, {}, "healthcare", 0.18)
	var start := float(b.shares["healthcare"])
	var rng_before := state.rng.to_dict()
	BudgetSimScript.monthly(state)
	t.near(float(b.shares["healthcare"]), start + (0.18 - start) * BudgetSimScript.EASE_UP, 1e-12, "a quarter of the gap closes in a month")
	t.truth(_sum(b.shares) <= 1.0 + 1e-12, "actual shares never add to more than 100%")
	t.near(b.expenditure(), BudgetSimScript.pool(state, b.level_actual) * _sum(b.shares), 1e-6, "money is share times pool")
	t.equal(state.rng.to_dict(), rng_before, "the budget draws no random numbers")


func _test_a_cut_arrives_before_a_rise(t, content: Dictionary) -> void:
	var state := _state(content)
	var b := state.active_budget
	b.targets = BudgetSimScript.with_target(b.targets, {}, "defence", 0.10)
	for _i in 2:
		BudgetSimScript.monthly(state)
	var cut_done := (0.15 - float(b.shares["defence"])) / (0.15 - 0.10)
	t.truth(cut_done >= 0.74, "after two months a cut is three quarters done (%.2f)" % cut_done)
	t.truth(_sum(b.shares) < 1.0, "the money not yet handed to the lines that gain is unspent")


## The smallest cuts leave the gaining lines inside the snap: they arrive at once
## while the cut line is half way, and the month must still save.
func _test_a_small_cut_never_overspends(t, content: Dictionary) -> void:
	var over: Array[String] = []
	for cut: float in [0.001, 0.003, 0.005, 0.007, 0.009]:
		for id: String in BudgetSimScript.start_shares():
			var state := _state(content)
			var b := state.active_budget
			b.targets = BudgetSimScript.with_target(b.targets, {}, id, float(b.targets[id]) - cut)
			var worst := 0.0
			for _i in 12:
				BudgetSimScript.monthly(state)
				worst = maxf(worst, _sum(b.shares))
			if worst > 1.0 + 1e-6:
				over.append("%s -%.3f: %.6f" % [id, cut, worst])
	t.equal(over, [] as Array[String], "no small cut spends more than the pool")
	var saving := _state(content)
	var line := saving.active_budget
	line.targets = BudgetSimScript.with_target(line.targets, {}, "defence", float(line.targets["defence"]) - 0.001)
	BudgetSimScript.monthly(saving)
	var saved := SaveStore.save_slot(SLOT, saving)
	t.truth(saved.get("ok", false), "a one-step cut still saves %s" % saved.get("error", ""))
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists("user://saves/%s.json%s" % [SLOT, suffix]):
			DirAccess.remove_absolute("user://saves/%s.json%s" % [SLOT, suffix])


## Cutting a line to nothing must not leave it a rounding error below zero,
## which a save also refuses.
func _test_a_cut_to_nothing_stays_at_zero(t, content: Dictionary) -> void:
	var below: Array[String] = []
	for id: String in BudgetSimScript.start_shares():
		for from: float in [0.001, 0.002, 0.003, 0.004]:
			var state := _state(content)
			var b := state.active_budget
			b.targets = BudgetSimScript.with_target(b.targets, {}, id, from)
			for _i in 14:
				BudgetSimScript.monthly(state)
			b.targets = BudgetSimScript.with_target(b.targets, {}, id, 0.0)
			BudgetSimScript.monthly(state)
			for key: String in b.shares:
				if float(b.shares[key]) < 0.0:
					below.append("%s from %.3f: %s %s" % [id, from, key, str(b.shares[key])])
	t.equal(below, [] as Array[String], "no line ends below zero")


func _test_the_level_eases_too(t, content: Dictionary) -> void:
	var state := _state(content)
	var b := state.active_budget
	var level := b.spending_level
	b.spending_level = 1.00
	BudgetSimScript.monthly(state)
	t.near(b.level_actual, level + (1.00 - level) * BudgetSimScript.EASE_DOWN, 1e-12, "a lower level arrives at the cut speed")
	t.truth(b.level_actual > 1.00, "and is not instant")


func _test_interest_comes_off_the_top(t, content: Dictionary) -> void:
	var state := _state(content)
	var before := BudgetSimScript.pool(state, 1.0)
	state.country.economy.debt_service += 100.0
	t.near(BudgetSimScript.pool(state, 1.0), before - 100.0, 1e-9, "100 M more interest is 100 M less for the lines")
	state.country.economy.law_expenditure += 50.0
	t.near(BudgetSimScript.pool(state, 1.0), before - 50.0, 1e-9, "and law spending adds to what the lines divide")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	_test_a_drag_keeps_the_pie_whole(t)
	_test_the_others_give_way_in_proportion(t)
	_test_locks_are_left_out(t)
	_test_the_bounds(t)
	_test_give_way_respects_the_cap(t)
	_test_a_new_year_keeps_the_live_level(t, content)
	_test_easing_speeds(t)
	_test_the_opening_budget_is_todays(t, content)
	_test_a_month_closes_a_quarter_of_a_rise(t, content)
	_test_a_cut_arrives_before_a_rise(t, content)
	_test_a_small_cut_never_overspends(t, content)
	_test_a_cut_to_nothing_stays_at_zero(t, content)
	_test_the_level_eases_too(t, content)
	_test_interest_comes_off_the_top(t, content)
	quit(t.finish())
