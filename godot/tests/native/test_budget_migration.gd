extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const FIXTURE := "res://tests/native/fixtures/saves/v1_government.json"
const OLD_ENVELOPES := {"Finance": ["education", "health_and_welfare"], "Interior": ["state_administration"],
	"Foreign Affairs": ["foreign_affairs"], "Defense": ["national_defense"],
	"Economy": ["infrastructure", "industry_and_jobs"], "Justice": ["justice_and_policing"]}


func _initialize() -> void:
	var t = TestSupportScript.new()
	# The current format comes from SaveStore; every older version has its step.
	for v in range(1, SaveStore.SAVE_FORMAT_VERSION):
		t.truth(SaveStore.MIGRATIONS.has(v), "a migration step leads from save format %d toward %d" % [v, SaveStore.SAVE_FORMAT_VERSION])
	t.truth(not SaveStore.MIGRATIONS.has(SaveStore.SAVE_FORMAT_VERSION), "no step leads past the current format %d" % SaveStore.SAVE_FORMAT_VERSION)
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var old: Dictionary = raw["state"]["active_budget"]["allocations"]
	var old_total := 0.0
	for v in old.values():
		old_total += float(v)

	var result := SaveStore._load_file(FIXTURE)
	t.truth(result.get("ok", false), "the version-1 save loads (%s)" % result.get("error", "ok"))
	var state: GameState = result["state"]
	var b := state.active_budget
	t.equal(b.allocations.size(), 12, "its eight envelopes became twelve lines")
	t.near(b.expenditure(), old_total, 1e-6, "with the total unchanged")
	t.near(BudgetSim.pool(state, b.spending_level), old_total, 0.5, "and the pool reproduces it")
	var target_ids: Array = b.targets.keys()
	target_ids.sort()
	var line_ids: Array = BudgetSim.line_ids()
	line_ids.sort()
	t.equal(target_ids, line_ids, "targets exist for every line")
	t.near(float(b.shares["healthcare"]), float(old["health_and_welfare"]) * 130.0 / 290.0 / old_total, 1e-9, "Health and Welfare split by the opening ratio")
	t.near(float(b.allocations["courts"]) + float(b.allocations["police"]), float(old["justice_and_policing"]), 1e-6, "Justice and Policing kept whole")
	t.near(float(b.allocations["regional_development"]),
		float(old["infrastructure"]) * 28.0 / 120.0 + float(old["industry_and_jobs"]) * 22.0 / 90.0, 1e-6, "Regional Development was carved from both")
	t.equal(b.source, "inherited", "an inherited budget stays inherited")
	t.equal(Array(StateValidator.validate(state)), [], "and validates")
	for portfolio in OLD_ENVELOPES:
		var before := 0.0
		for id in OLD_ENVELOPES[portfolio]:
			before += float(old[id])
		t.near(MinistriesSim.portfolio_funding(state, portfolio), before, 1e-6, "%s is funded as its old envelopes were" % portfolio)

	# An emergency budget becomes an ordinary one; a passed plan becomes the live level.
	var emergency: Dictionary = raw.duplicate(true)
	emergency["state"]["active_budget"]["source"] = "continuing"
	emergency["state"]["active_budget"]["emergency_months"] = 9
	var tabled: Dictionary = raw["state"]["active_budget"].duplicate(true)
	tabled["year"] = int(raw["state"]["year"]) + 1
	tabled["status"] = "approved"
	tabled["source"] = "player"
	tabled["votes_for"] = 61
	for k in tabled["allocations"]:
		tabled["allocations"][k] = float(tabled["allocations"][k]) * 1.05
	emergency["state"]["pending_budget"] = tabled
	var migrated := SaveStore.migrate(emergency)
	t.truth(migrated.get("ok", false), "the emergency save migrates")
	var s: Dictionary = migrated["state"]
	t.equal(SaveMigrations.v1_to_v2(emergency["state"])["active_budget"]["source"], "inherited", "the emergency is over")
	t.equal(s["active_budget"]["source"], "player", "and the passed plan makes the level the player's")
	t.truth(not s["active_budget"].has("emergency_months"), "its counter is gone")
	var plain: Dictionary = SaveStore.migrate(raw)["state"]
	t.truth(not s.has("pending_budget"), "a passed plan leaves no pending budget (format 3)")
	t.truth(not s["active_budget"].has("votes_for"), "nor its vote")
	t.truth(float(s["active_budget"]["spending_level"]) > float(plain["active_budget"]["spending_level"]), "it is now the live level, above today's")
	t.near(float(s["active_budget"]["level_actual"]), float(plain["active_budget"]["level_actual"]), 1e-9, "which the money still eases toward")
	t.truth(float(s["active_budget"]["spending_level"]) <= BudgetSim.MAX_TOTAL_FACTOR, "inside the range")

	# A total the level range cannot carry is kept as law spending.
	var heavy: Dictionary = raw.duplicate(true)
	heavy["state"]["country"]["economy"]["budget"]["revenue"] = old_total * 0.25
	var heavy_state: Dictionary = SaveStore.migrate(heavy)["state"]
	var econ: Dictionary = heavy_state["country"]["economy"]
	t.near(float(heavy_state["active_budget"]["spending_level"]), BudgetSim.MAX_TOTAL_FACTOR, 1e-9, "a huge deficit clamps to the top of the range")
	t.near(BudgetSim.MAX_TOTAL_FACTOR * float(econ["budget"]["revenue"]) - float(econ["debt_service"]) + float(econ["law_expenditure"]),
		old_total, 1e-6, "and the pool still reproduces the saved total")
	t.near(float(raw["state"]["country"]["economy"].get("law_expenditure", 0.0)), 0.0, 1e-9, "the input save is not touched")
	quit(t.finish())
