extends SceneTree
## The live budget over twelve years and twelve seeds, scripted governments paired by seed.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetActionsScript = preload("res://scripts/native/actions/budget_actions.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const HouseholdsSimScript = preload("res://scripts/native/sim/households_sim.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")

const SEEDS := 12
const MONTHS := 144


static func _new(seed: int, content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": seed})
	state.rng = SimRng.from_seed(seed)
	BudgetSimScript.ensure_budget_state(state)
	return state


## Twelve years, month by month. `hook` runs on the state before each month closes.
static func _run(seed: int, content: Dictionary, hook: Callable) -> GameState:
	var state := _new(seed, content)
	var start_year := state.year
	for _i in range(MONTHS):
		hook.call(state, start_year)
		NativeGameScript.next_month(state)
	return state


static func _nothing(_state: GameState, _start_year: int) -> void:
	pass


## Move `points` of share from `from_id` to `to_id` through the real drag: every
## other line locked, so the one line left free gives way exactly.
static func _move(state: GameState, from_id: String, to_id: String, points: float) -> void:
	for id: String in state.active_budget.targets:
		BudgetActionsScript.set_lock(state, id, id != from_id and id != to_id)
	BudgetActionsScript.set_target(state, to_id, float(state.active_budget.targets[to_id]) + points)
	for id: String in state.active_budget.targets:
		BudgetActionsScript.set_lock(state, id, false)


static func _force_level(state: GameState, level: float) -> bool:
	return bool(BudgetActionsScript.set_level(state, level).get("ok", false))


# --- 1. funding pays -----------------------------------------------------------

func _test_funding_pays(t, content: Dictionary) -> void:
	var favours_access := 0
	var favours_hardship := 0
	var gap_access := 0.0
	var gap_hardship := 0.0
	var moved := 0
	for seed in range(1, SEEDS + 1):
		var a := _run(seed, content, func(state: GameState, start_year: int) -> void:
			if state.year == start_year and state.month == 3:
				_move(state, "defence", "healthcare", 0.03)
				_move(state, "state_administration", "education", 0.03))
		var b := _run(seed, content, func(state: GameState, start_year: int) -> void:
			if state.year == start_year and state.month == 3:
				_move(state, "healthcare", "defence", 0.03)
				_move(state, "education", "defence", 0.03))
		if a.active_budget.targets["healthcare"] > b.active_budget.targets["healthcare"] \
				and a.active_budget.targets["defence"] < b.active_budget.targets["defence"]:
			moved += 1
		var da := HouseholdsSimScript.national_service_access(a) - HouseholdsSimScript.national_service_access(b)
		var dh := HouseholdsSimScript.national_hardship(b) - HouseholdsSimScript.national_hardship(a)
		gap_access += da
		gap_hardship += dh
		if da > 0.0:
			favours_access += 1
		if dh > 0.0:
			favours_hardship += 1
	gap_access /= SEEDS
	gap_hardship /= SEEDS
	print("OUTCOME funding: access favours A in %d/12, mean gap %.4f; hardship favours A in %d/12, mean gap %.4f" \
		% [favours_access, gap_access, favours_hardship, gap_hardship])
	t.equal(moved, SEEDS, "A ends with more on Healthcare and less on Defence than B in every seed")
	t.truth(favours_access >= 10, "service access favours funding in at least 10 of 12 seeds (%d)" % favours_access)
	t.truth(gap_access >= 0.01, "and the mean access gap is at least 0.01 (%.4f)" % gap_access)
	t.truth(favours_hardship >= 10, "hardship favours funding in at least 10 of 12 seeds (%d)" % favours_hardship)
	t.truth(gap_hardship >= 0.01, "and the mean hardship gap is at least 0.01 (%.4f)" % gap_hardship)


# --- 2. deficits cost ----------------------------------------------------------

func _test_deficits_cost(t, content: Dictionary) -> void:
	var passed := 0
	var held := 0
	var worse_debt := 0
	var worse_service := 0
	var worse_inflation := 0
	for seed in range(1, SEEDS + 1):
		var results := {}
		for arm in ["A", "B"]:
			var level := 1.30 if arm == "A" else 1.00
			var arm_passed := [false]
			results[arm] = _run(seed, content, func(state: GameState, start_year: int) -> void:
				if state.year == start_year and state.month == 9:
					arm_passed[0] = _force_level(state, level))
			if arm_passed[0]:
				passed += 1
			if absf(results[arm].active_budget.spending_level - level) < 1e-9:
				held += 1
		var ea: Economy = results["A"].country.economy
		var eb: Economy = results["B"].country.economy
		if ea.public_debt_pct > eb.public_debt_pct:
			worse_debt += 1
		if ea.debt_service > eb.debt_service:
			worse_service += 1
		if ea.inflation > eb.inflation:
			worse_inflation += 1
	print("OUTCOME deficits: debt %d/12, service %d/12, inflation %d/12 higher under 1.30" % [worse_debt, worse_service, worse_inflation])
	t.equal(passed, SEEDS * 2, "both levels are set live the first September")
	t.equal(held, SEEDS * 2, "and both are still held after twelve years")
	t.equal(worse_debt, SEEDS, "the 1.30 government ends with higher public debt in every seed")
	t.equal(worse_service, SEEDS, "and higher debt service in every seed")
	t.equal(worse_inflation, SEEDS, "and higher inflation in every seed")


# --- 3. easing speeds hold -------------------------------------------------------

## Months until `line` has covered 75% of the move from `start` to its target.
static func _months_to_75(seed: int, content: Dictionary, line: String, from_id: String, points: float) -> int:
	var state := _new(seed, content)
	while state.month != 3:
		NativeGameScript.next_month(state)
	var start := float(state.active_budget.shares[line])
	_move(state, from_id, line, points)
	var target := float(state.active_budget.targets[line])
	for month in range(1, 9):
		NativeGameScript.next_month(state)
		if absf(float(state.active_budget.shares[line]) - start) >= 0.75 * absf(target - start) - 1e-12:
			return month
	return -1


func _test_easing(t, content: Dictionary) -> void:
	var worst_up := 99
	var best_up := 0
	var worst_down := 99
	var best_down := 0
	for seed in range(1, 4):
		var up := _months_to_75(seed, content, "healthcare", "defence", 0.05)
		var down := _months_to_75(seed, content, "defence", "healthcare", -0.05)
		worst_up = mini(worst_up, up)
		best_up = maxi(best_up, up)
		worst_down = mini(worst_down, down)
		best_down = maxi(best_down, down)
	print("OUTCOME easing: rise shows in %d-%d months, cut in %d-%d" % [worst_up, best_up, worst_down, best_down])
	t.truth(worst_up >= 4 and best_up <= 6, "a 5-point rise is 75%% done in 4-6 months (%d-%d)" % [worst_up, best_up])
	t.truth(worst_down >= 2 and best_down <= 3, "a 5-point cut is 75%% done in 2-3 months (%d-%d)" % [worst_down, best_down])


# --- 4. the sliders always add to 100% -------------------------------------------

func _test_sliders_add_to_one(t, content: Dictionary) -> void:
	var s := {"drags": 0, "applied": 0, "worst_sum": 0.0, "moved_locked": 0, "gov_months": 0}
	for seed in range(1, SEEDS + 1):
		var rng := RandomNumberGenerator.new()
		rng.seed = seed * 7919
		var month := [0]
		_run(seed, content, func(state: GameState, _y: int) -> void:
			var budget := state.active_budget
			var ids: Array = budget.targets.keys()
			# 200 drags spread evenly over the 144 months.
			s["gov_months"] += 1 if state.player.in_government else 0
			var today: int = (month[0] + 1) * 200 / MONTHS - month[0] * 200 / MONTHS
			month[0] += 1
			for _d in range(today):
				s["drags"] += 1
				for id: String in ids:
					var lock := rng.randf() < 0.4
					if state.player.in_government:
						BudgetActionsScript.set_lock(state, id, lock)
					else:
						budget.locks[id] = lock
				var before: Dictionary = budget.targets.duplicate()
				var locked: Array = ids.filter(func(k: String) -> bool: return budget.locks.get(k, false))
				var line: String = ids[rng.randi() % ids.size()]
				var share := rng.randf_range(0.0, 0.5)
				# In office the drag goes through the action; out of office the same pure function.
				if state.player.in_government:
					BudgetActionsScript.set_target(state, line, share)
				else:
					budget.targets = BudgetSimScript.with_target(budget.targets, budget.locks, line, share)
				if budget.targets != before:
					s["applied"] += 1
				var sum := 0.0
				for id: String in budget.targets:
					sum += float(budget.targets[id])
				s["worst_sum"] = maxf(s["worst_sum"], absf(sum - 1.0))
				for id: String in locked:
					if float(budget.targets[id]) != float(before[id]):
						s["moved_locked"] += 1)
	print("OUTCOME sliders: %d drags, %d applied, worst sum error %s, locked lines moved %d, government months %d" % [s["drags"], s["applied"], str(s["worst_sum"]), s["moved_locked"], s["gov_months"]])
	t.equal(s["drags"], SEEDS * 200, "200 drags in each of twelve runs")
	t.truth(s["applied"] >= s["drags"] / 3, "a good share of the drags move something (%d of %d)" % [s["applied"], s["drags"]])
	t.truth(s["worst_sum"] <= 1e-9, "targets add to 1 within 1e-9 after every drag (%s)" % str(s["worst_sum"]))
	t.equal(s["moved_locked"], 0, "a locked line never moves")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	_test_easing(t, content)
	_test_sliders_add_to_one(t, content)
	_test_funding_pays(t, content)
	_test_deficits_cost(t, content)
	quit(t.finish())
