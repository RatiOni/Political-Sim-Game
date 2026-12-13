extends SceneTree

## The left panel, the records and the budget desk must agree on what the
## treasury did: the books that move the debt.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const RoomTreasuryScript = preload("res://scripts/ui/desk/room_treasury.gd")
const BigFiguresScript = preload("res://scripts/ui/header/big_figures.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	var state: GameState = game._state
	var by_year := {}
	for _i in range(40):
		NativeGameScript.next_month(state)
		var snap: Dictionary = NativeGameScript._build_snapshot(state)
		var left: float = float(snap["economy"]["revenue"]) - float(snap["economy"]["expenditure"])
		(by_year.get_or_add(state.economic_history.back().year, []) as Array).append(left)
	var rows: Array = NativeGameScript._build_snapshot(state)["history"]["budgets"]
	t.equal(rows.size(), by_year.size(), "one row per year")
	for row: Dictionary in rows:
		var months: Array = by_year[row["year"]]
		var mean: float = months.reduce(func(a: float, b: float) -> float: return a + b, 0.0) / months.size()
		t.near(row["balance"], mean, 1e-6, "%d reads the mean of the left panel" % row["year"])

	# A plan's stated revenue must not reach the records: both directions.
	var row_before: float = (NativeGameScript._build_snapshot(state)["history"]["budgets"] as Array).back()["balance"]
	for b: AnnualBudget in state.budget_history:
		b.forecast_revenue *= 10.0
	t.near((NativeGameScript._build_snapshot(state)["history"]["budgets"] as Array).back()["balance"], row_before, 1e-9, "a plan's inflated forecast leaves the records alone")
	state.country.economy.budget.revenue += 500.0
	state.record_economic_sample()
	t.truth((NativeGameScript._build_snapshot(state)["history"]["budgets"] as Array).back()["balance"] > row_before, "higher real revenue lifts the records")

	# The desk and the left panel are one figure.
	var model: Dictionary = NativeGameScript._build_snapshot(state)["budget"]
	var snap: Dictionary = NativeGameScript._build_snapshot(state)
	t.near(float(model["money"]["balance"]), float(snap["economy"]["revenue"]) - float(snap["economy"]["expenditure"]), 1e-9, "the desk balance is the left panel")
	var econ := state.country.economy
	econ.debt_service += 100.0
	econ.budget.expenditure += 100.0
	var after: Dictionary = NativeGameScript._build_snapshot(state)["budget"]
	t.near(float(after["money"]["balance"]), float(model["money"]["balance"]) - 100.0, 1e-9, "more interest lowers it")
	var preview := BudgetActions.preview_level(state, snappedf(state.active_budget.spending_level + 0.05, 0.01))
	t.near(float(preview["preview"]["balance_at_level"]),
		econ.budget.revenue * (1.0 - float(preview["preview"]["level"])) - econ.law_expenditure
			- (econ.budget.expenditure - econ.structural_expenditure - econ.debt_service), 1e-6, "a tabled level shows where the books will settle")
	_test_five_readers_for_24_months(t)
	quit(t.finish())


## Every place that shows the treasury reads one balance, month after month:
## the left panel's revenue less spending, the desk's money block, the newest
## history sample, and the treasury room. BigFigures shows no treasury figure,
## so it must not offer one to disagree with.
func _test_five_readers_for_24_months(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	var state: GameState = game._state
	var worst := 0.0
	var months := 0
	for _i in range(24):
		NativeGameScript.next_month(state)
		var snap: Dictionary = NativeGameScript._build_snapshot(state)
		var left: float = float(snap["economy"]["revenue"]) - float(snap["economy"]["expenditure"])
		var desk: float = float(snap["budget"]["money"]["balance"])
		var sample: Dictionary = (snap["history"]["economy"] as Array).back()
		var logged: float = float(sample["revenue"]) - float(sample["expenditure"])
		var room: Dictionary = RoomTreasuryScript.data_from(snap)
		for other: float in [desk, logged, float(room["balance"]), float(room["revenue"]) - float(room["spending"])]:
			worst = maxf(worst, absf(other - left))
		months += 1
		for figure: Array in BigFiguresScript.figures_for(snap):
			t.truth(not String(figure[0]).contains("balance") and not String(figure[1]).contains("deficit"), "BigFigures offers no second balance (%s)" % figure[0])
	t.equal(months, 24, "twenty-four months were read")
	t.truth(worst <= 1e-9, "left panel, desk, history and treasury room agree on the balance to 1e-9 (worst %s)" % str(worst))
	var snap: Dictionary = NativeGameScript._build_snapshot(state)
	var skewed: Dictionary = snap.duplicate(true)
	skewed["budget"]["money"]["balance"] = float(skewed["budget"]["money"]["balance"]) + 1.0
	t.near(float(RoomTreasuryScript.data_from(skewed)["balance"]) - float(RoomTreasuryScript.data_from(snap)["balance"]), 1.0, 1e-9, "the room reads the desk's balance, so a skew would show")
