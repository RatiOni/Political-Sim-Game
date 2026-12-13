extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var b := AnnualBudget.new()
	b.year = 1994
	b.spending_level = 1.05
	b.level_actual = 1.08
	b.targets = {"defence": 0.6, "police": 0.4}
	b.shares = {"defence": 0.55, "police": 0.4}
	b.locks = {"defence": true}
	b.allocations = {"defence": 550.0, "police": 400.0}
	var back := AnnualBudget.from_dict(b.to_dict())
	t.equal(back.to_dict(), b.to_dict(), "every new field survives a round trip")
	t.equal(back.locks, {"defence": true}, "locks survive")

	var legacy := AnnualBudget.from_dict({"year": 1993, "allocations": {"education": 5.0},
		"emergency_months": 7, "economy_basis": 99.0, "status": "active", "source": "continuing"})
	t.equal(legacy.year, 1993, "a pre-live budget still reads")
	t.equal(legacy.targets, {}, "with empty targets, for the migration to fill")
	t.truth(not legacy.to_dict().has("emergency_months"), "the emergency counter is gone")

	var econ := Economy.new()
	econ.law_expenditure = 120.0
	econ.budget = Economy.Budget.from_json({"revenue": 1, "expenditure": 1})
	var again := Economy.from_dict(econ.to_dict())
	t.near(again.law_expenditure, 120.0, 1e-9, "law spending is saved")
	var bare := econ.to_dict()
	bare.erase("law_expenditure")
	t.near(Economy.from_dict(bare).law_expenditure, 0.0, 1e-9, "and defaults to zero")
	quit(t.finish())
