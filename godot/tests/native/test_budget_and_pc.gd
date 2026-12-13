extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")
const GameFactoryScript = preload("res://scripts/native/state/game_factory.gd")
const BudgetSimScript = preload("res://scripts/native/sim/budget_sim.gd")
const PoliticalCapitalScript = preload("res://scripts/native/sim/political_capital.gd")

const FIXED_SEED := 424242


static func _base_config() -> Dictionary:
	return {
		"country_id": "ardenia",
		"background_id": "none",
		"difficulty_id": "normal",
		"opening_role": "contextual",
		"seed": FIXED_SEED,
	}


static func _sum(allocations: Dictionary) -> float:
	var total := 0.0
	for v in allocations.values():
		total += float(v)
	return total


func _test_fresh_campaign_has_no_active_budget(t, content: Dictionary) -> void:
	var state: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(state != null, "campaign builds")
	if state == null:
		return
	t.equal(state.active_budget, null,
		"GameFactory leaves active_budget unset (Phase 1 Task 2's documented scope)")


func _test_process_fiscal_year_seeds_fresh_budget(t, content: Dictionary) -> void:
	var state: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(state != null, "campaign builds")
	if state == null:
		return
	t.equal(state.active_budget, null, "no active_budget before the first call")

	t.equal(state.month, 3, "sanity: campaign opens in March, not January")
	BudgetSimScript.process_fiscal_year(state)

	t.truth(state.active_budget != null, "process_fiscal_year seeds active_budget when absent")
	if state.active_budget == null:
		return
	t.equal(state.active_budget.year, state.year, "seeded budget is for the current year")
	t.equal(state.active_budget.status, "active", "seeded budget is immediately active")
	t.equal(state.active_budget.source, "inherited", "seeded budget is marked inherited")
	t.near(_sum(state.active_budget.allocations), state.country.economy.structural_expenditure,
		0.5, "seeded allocations sum to the structural expenditure baseline")
	t.near(state.active_budget.forecast_revenue, state.country.economy.structural_revenue,
		0.0001, "seeded forecast_revenue matches the structural revenue baseline")

	t.equal(state.budget_history.size(), 0, "seeding alone does not activate/append history")


func _test_january_keeps_the_live_level(t, content: Dictionary) -> void:
	var state: GameState = GameFactoryScript.new_campaign(content, _base_config())
	BudgetSimScript.process_fiscal_year(state)
	state.active_budget.spending_level = 1.05
	state.year += 1
	state.month = 1
	var approval_before: float = state.player.approval
	var stability_before: float = state.stability_value
	var history_before := state.budget_history.size()
	BudgetSimScript.process_fiscal_year(state)
	t.equal(state.active_budget.year, state.year, "the running budget is for the new year")
	t.near(state.active_budget.spending_level, 1.05, 1e-9, "the level set live carries over")
	t.near(state.player.approval, approval_before, 1e-9, "no lapse costs approval: there is no vote to miss")
	t.near(state.stability_value, stability_before, 1e-9, "nor stability")
	t.equal(state.budget_history.size(), history_before, "and nothing is appended to the history")


func _test_opposition_player_gets_government_ai_budget(t, content: Dictionary) -> void:
	var config := _base_config()
	config["opening_role"] = "opposition"
	var state: GameState = GameFactoryScript.new_campaign(content, config)
	t.truth(state != null, "opposition campaign builds")
	if state == null:
		return
	t.truth(not state.player.in_government, "sanity: opposition role leaves the player out of government")

	BudgetSimScript.process_fiscal_year(state)
	state.year += 1
	state.month = 1

	var approval_before: float = state.player.approval
	BudgetSimScript.process_fiscal_year(state)

	t.truth(state.active_budget != null, "active_budget still set for an opposition player")
	if state.active_budget != null:
		t.equal(state.active_budget.status, "active", "the sitting government's own budget is enacted, not a continuation")
		t.equal(state.active_budget.source, "government_ai", "an opposition player does not author the enacted budget")
	t.near(state.player.approval, approval_before, 0.0001,
		"an opposition player is not punished for a budget they don't control (engine/budget.py process_fiscal_year)")


func _test_upkeep_zero_on_a_fresh_campaign(t, content: Dictionary) -> void:
	var state: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(state != null, "campaign builds")
	if state == null:
		return
	var breakdown: Dictionary = PoliticalCapitalScript.upkeep(state)
	t.equal(float(breakdown.get("laws", -1.0)), 0.0,
		"a fresh campaign has no enacted native laws")
	t.equal(breakdown.size(), 1, "political capital upkeep has only the law term")


func _test_upkeep_counts_enacted_laws(t, content: Dictionary) -> void:
	var state: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(state != null, "campaign builds for law upkeep")
	if state == null:
		return
	for id in ["minimum_wage_act", "press_freedom_act"]:
		var law := Law.new()
		law.id = id
		law.status = "enacted"
		law.proposed_by = state.player.faction_id
		state.enacted_laws.append(law)
	var breakdown: Dictionary = PoliticalCapitalScript.upkeep(state)
	t.near(float(breakdown.get("laws", -1.0)), 2.0 * PoliticalCapitalScript.PC_UPKEEP_LAW, 0.0001,
		"each law the government enacted consumes monthly governing capacity")

func _test_upkeep_counts_sanctions_and_treaties(t, content: Dictionary) -> void:
	var state: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(state != null, "campaign builds")
	if state == null:
		return

	var relation_ids: Array = state.country.relations.keys()
	t.truth(relation_ids.size() >= 3, "sanity: the player country has at least 3 relations")
	if relation_ids.size() < 3:
		return
	relation_ids.sort()

	var rel_a: Country.BilateralRelation = state.country.relations[relation_ids[0]]
	var rel_b: Country.BilateralRelation = state.country.relations[relation_ids[1]]
	var rel_c: Country.BilateralRelation = state.country.relations[relation_ids[2]]
	rel_a.sanctioned = true
	rel_b.sanctioned = true
	rel_c.treaties = [{"type": "trade"}, {"type": "defense"}]

	var breakdown: Dictionary = PoliticalCapitalScript.upkeep(state)
	t.equal(float(breakdown.get("laws", -1.0)), 0.0, "law upkeep remains zero until a law is enacted")
	t.truth(not breakdown.has("sanctions") and not breakdown.has("treaties"),
		"treaties and sanctions are paid in diplomatic standing, not political capital")


func _test_regen_tracks_mandate_and_commitments(t, content: Dictionary) -> void:
	var strong: GameState = GameFactoryScript.new_campaign(content, _base_config())
	var fragile: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(strong != null and fragile != null, "campaigns build for political-capital comparison")
	if strong == null or fragile == null:
		return
	strong.player.political_capital = 40.0
	fragile.player.political_capital = 40.0
	strong.player.approval = 0.75
	strong.stability_value = 0.70
	fragile.player.approval = 0.25
	fragile.stability_value = 0.30
	var strong_preview := PoliticalCapitalScript.regeneration_preview(strong)
	var fragile_preview := PoliticalCapitalScript.regeneration_preview(fragile)
	t.truth(float(strong_preview["regen"]) > float(fragile_preview["regen"]),
		"stronger mandate and stability create more governing room")
	for i in 2:
		var fresh := Law.new()
		fresh.proposed_by = fragile.player.faction_id
		fresh.enacted_turn = fragile.turn
		fragile.enacted_laws.append(fresh)
	var burdened := PoliticalCapitalScript.regeneration_preview(fragile)
	t.truth(float(burdened["commitments"]) > float(fragile_preview["commitments"]),
		"commitments create visible governing overhead")
	t.truth(float(burdened["regen"]) >= PoliticalCapitalScript.MIN_REGEN,
		"heavy commitments reduce room to act without creating a political-capital soft lock")

func _test_regen_uses_a_soft_limit_not_a_hard_one_hundred(t, content: Dictionary) -> void:
	var below: GameState = GameFactoryScript.new_campaign(content, _base_config())
	var above: GameState = GameFactoryScript.new_campaign(content, _base_config())
	t.truth(below != null and above != null, "campaigns build for soft-limit comparison")
	if below == null or above == null:
		return
	for state in [below, above]:
		state.player.approval = 0.70
		state.stability_value = 0.65
	below.player.political_capital = PoliticalCapitalScript.SOFT_LIMIT - 1.0
	above.player.political_capital = 101.0
	var below_gain := float(PoliticalCapitalScript.regeneration_preview(below)["regen"])
	var above_preview := PoliticalCapitalScript.regeneration_preview(above)
	t.truth(not bool(PoliticalCapitalScript.regeneration_preview(below)["soft_limited"]),
		"political capital below the reserve limit receives normal regeneration")
	t.truth(bool(above_preview["soft_limited"]) and float(above_preview["regen"]) < below_gain,
		"hoarding above the reserve limit slows regeneration instead of pinning at 100")
	PoliticalCapitalScript.regenerate(above)
	t.truth(above.player.political_capital > 101.0,
		"political capital can cross 100 when the government retains momentum")
	above.player.political_capital = PoliticalCapitalScript.ABSOLUTE_LIMIT - 0.1
	PoliticalCapitalScript.regenerate(above)
	t.truth(above.player.political_capital <= PoliticalCapitalScript.ABSOLUTE_LIMIT,
		"the extreme-state safety bound prevents unbounded accumulation")

func _initialize() -> void:
	var t = TestSupportScript.new()

	var content: Dictionary = ContentRepositoryScript.load_all()
	t.truth(not content.has("error"), "content loads for the budget/PC tests")

	if not content.has("error"):
		_test_fresh_campaign_has_no_active_budget(t, content)
		_test_process_fiscal_year_seeds_fresh_budget(t, content)

		_test_january_keeps_the_live_level(t, content)
		_test_opposition_player_gets_government_ai_budget(t, content)

		_test_upkeep_zero_on_a_fresh_campaign(t, content)
		_test_upkeep_counts_enacted_laws(t, content)
		_test_upkeep_counts_sanctions_and_treaties(t, content)
	_test_regen_tracks_mandate_and_commitments(t, content)
	_test_regen_uses_a_soft_limit_not_a_hard_one_hundred(t, content)

	quit(t.finish())
