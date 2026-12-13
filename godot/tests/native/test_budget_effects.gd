extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")


static func _state(content: Dictionary) -> GameState:
	var state: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(state)
	MinistriesSim.simulate(state)
	HouseholdsSim.ensure_households(state)
	return state


static func _group(entry: Dictionary, group_id: String) -> Dictionary:
	for g: Dictionary in entry["groups"]:
		if g["group_id"] == group_id:
			return g
	return {}


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepositoryScript.load_all()
	var catalogs: Dictionary = content["catalogs"]
	var state := _state(content)
	var b := state.active_budget

	# A new game is seeded at start; an empty ledger (old save) must still describe reach.
	var fresh: GameState = GameFactoryScript.new_campaign(content, {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	BudgetSimScript.ensure_budget_state(fresh)
	t.truth(not fresh.households.is_empty(), "a new game has seeded its households")
	t.truth(not BudgetEffects.hover(fresh, "pensions")["reaches"].is_empty(), "the seeded hover says who a line reaches")
	fresh.households.clear()
	t.truth(not BudgetEffects.hover(fresh, "pensions")["reaches"].is_empty(), "with an empty ledger the hover still says who a line reaches")

	# The wire: a move with an income effect is told, one without is not.
	var told := _state(content)
	var told_from := float(told.active_budget.shares["pensions"])
	var note := BudgetEffects.announce(told, [BudgetEffects.entry(told, "pensions", told_from, told_from - 0.02)])
	t.truth(note.contains("ensioners"), "a pensions cut names pensioners: %s" % note)
	t.equal(told.monthly_news.back()["key"], "budget_change", "and goes on the wire")
	var quiet := _state(content)
	var quiet_from := float(quiet.active_budget.shares["defence"])
	t.equal(BudgetEffects.announce(quiet, [BudgetEffects.entry(quiet, "defence", quiet_from, quiet_from - 0.02)]), "", "defence reaches no household, so nothing is said")
	t.truth(quiet.monthly_news.is_empty(), "and the wire stays quiet")

	# Nothing moved, no report.
	t.equal(BudgetEffects.report(state, b.shares.duplicate()), [], "no line moved means no report")
	var tiny := b.shares.duplicate()
	tiny["pensions"] = float(tiny["pensions"]) + 0.004
	t.equal(BudgetEffects.report(state, tiny), [], "a move under half a point is not reported")

	# A 2-point pensions cut.
	var before := b.shares.duplicate()
	before["pensions"] = float(before["pensions"]) + 0.02
	var rows := BudgetEffects.report(state, before)
	t.equal(rows.size(), 1, "one line moved, one report")
	var cut: Dictionary = rows[0]
	t.equal(cut["line_id"], "pensions", "it names the line")
	t.equal(cut["direction"], "down", "going down")
	t.near(float(cut["points"]), 2.0, 1e-9, "by two points")
	var pensioners := _group(cut, "pensioners")
	t.truth(not pensioners.is_empty(), "it names pensioners")
	var national := 0.0
	for h: HouseholdGroupState in state.households.values():
		if h.group_id == "pensioners":
			national += RegionsSim.population_weight(state, h.region_id) * h.population_share
	var reach := float(catalogs["budget"]["reach"]["pensions"]["pensioners"])
	t.equal(pensioners["people"], int(round(float(state.country.population) * national * reach)), "people is population x national share x reach")
	t.truth(float(pensioners["income_pct"]) < 0.0, "pensioners lose income")
	t.equal(float(_group(cut, "urban_workers").get("income_pct", 1.0)), 0.0, "urban workers' income does not follow welfare")
	t.truth(absf(float(pensioners["income_pct"])) < 100.0, "income is a percentage")

	# The other branch: a rise.
	var lifted := b.shares.duplicate()
	lifted["pensions"] = float(lifted["pensions"]) - 0.02
	var up: Dictionary = BudgetEffects.report(state, lifted)[0]
	t.equal(up["direction"], "up", "a rise goes up")
	t.truth(float(_group(up, "pensioners")["income_pct"]) > 0.0, "and pensioners gain")
	t.near(float(_group(up, "pensioners")["income_pct"]), -float(pensioners["income_pct"]), 1e-9, "by the mirror amount")

	# Defence reaches no one by name.
	var guns := b.shares.duplicate()
	guns["defence"] = float(guns["defence"]) + 0.02
	t.equal(BudgetEffects.report(state, guns)[0]["groups"], [], "defence names no household group")

	# Played through the monthly close, the report is kept for the month.
	var played := _state(content)
	played.active_budget.targets = BudgetSimScript.with_target(played.active_budget.targets, {}, "pensions", 0.06)
	BudgetSimScript.process_fiscal_year(played)
	var kept: Array = played.campaign_meta.get("budget_changes", [])
	t.truth(kept.any(func(r: Dictionary) -> bool: return r["line_id"] == "pensions" and r["direction"] == "down"), "the month's report is kept")
	var idle := _state(content)
	BudgetSimScript.process_fiscal_year(idle)
	t.equal(idle.campaign_meta.get("budget_changes", []), [], "hands-off months keep none")
	# The hover on a moving line shows the numbers the next month's report will.
	var seen := _state(content)
	seen.active_budget.targets = BudgetSimScript.with_target(seen.active_budget.targets, {}, "pensions", 0.06)
	var hover: Dictionary = BudgetEffects.hover(seen, "pensions")
	t.truth("Pensioners" in hover["reaches"], "pensions reach pensioners")
	t.equal(hover["does"], "Pays monthly pensions to older people.", "the hover carries the catalogue body")
	t.truth("The Parish" in hover["annoys"] or hover["annoys"].size() > 0, "and names the blocs a cut annoys")
	var rows_back: Array = BudgetEffects.hover(_state(content), "pensions")["effects"]
	t.equal(rows_back, [], "a line at rest has no effects")
	t.truth(not (hover["effects"] as Array).is_empty(), "a line on the move has effects")
	BudgetSimScript.process_fiscal_year(seen)
	var then: Dictionary = (seen.campaign_meta["budget_changes"] as Array).filter(func(r: Dictionary) -> bool: return r["line_id"] == "pensions")[0]
	for effect: Dictionary in hover["effects"]:
		t.equal(effect["tone"], "bad", "a cut reads bad for %s" % effect["label"])
	var first_group: Dictionary = then["groups"][0]
	var first_effect: Dictionary = hover["effects"][0]
	t.truth(first_effect["text"].begins_with(BudgetEffects._thousands(int(first_group["people"]))), "hover people equal the report's")
	t.truth(first_effect["text"].contains("-%.1f%%" % absf(float(first_group["income_pct"]))), "hover income equals the report's")
	var rise := _state(content)
	rise.active_budget.targets = BudgetSimScript.with_target(rise.active_budget.targets, {}, "pensions", 0.16)
	for effect: Dictionary in BudgetEffects.hover(rise, "pensions")["effects"]:
		t.equal(effect["tone"], "good", "a rise reads good for %s" % effect["label"])

	var rng_state := played.rng.to_dict()
	BudgetEffects.report(played, before)
	t.equal(played.rng.to_dict(), rng_state, "no state.rng draw")
	quit(t.finish())
