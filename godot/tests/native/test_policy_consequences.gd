extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Game = preload("res://scripts/native/native_game.gd")

static func _state() -> GameState:
	var s := GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	HouseholdsSim.ensure_households(s)
	return s

static func _enact(s: GameState, id: String) -> void:
	var law := LawActions.catalog_law(id)
	EffectBundle.apply(s, law.effects, law.name, law.id)
	law.status = "enacted"
	law.enacted_turn = s.turn
	s.enacted_laws.append(law)
	for m in s.modifiers:
		m.age = 24

static func _strength(s: GameState, amount: float) -> void:
	for m in s.ministers:
		m.competence = amount
		m.loyalty = amount
		m.trait_id = ""
	for ministry: MinistryState in s.ministries.values():
		ministry.delivery = amount
	s.stability_value = amount
	s.country.bureaucratic_capacity = amount

static func _pulse(s: GameState) -> void:
	PolicyConsequences.monthly(s)
	HouseholdsSim.simulate(s)
	Modifiers.age_all(s)
	s.turn += 1

func _test_wage(t) -> void:
	var strong := _state()
	var weak := _state()
	_strength(strong, 1.0)
	_strength(weak, 0.1)
	_enact(strong, "minimum_wage_act")
	_enact(weak, "minimum_wage_act")
	HouseholdsSim.simulate(strong)
	HouseholdsSim.simulate(weak)
	var h: HouseholdGroupState = strong.households["vashtera:urban_workers"]
	t.truth(h.policy_income_bonus > weak.households[h.id].policy_income_bonus,
		"actual institutional implementation distinguishes strong and weak wage enforcement")
	t.equal(strong.households["vetrenka:urban_workers"].policy_income_bonus, 0.0,
		"uncontrolled separatist region receives no invented wage enforcement")
	var bonus := h.policy_income_bonus
	for i in 144:
		_pulse(strong)
	t.near(h.policy_income_bonus, bonus, 0.000001, "144-month wage entitlement is a bounded level")
	t.truth(h.real_income_index < 1.5 and h.real_income_index > 0.5, "144-month covered income does not compound 18% monthly")
	var nominal := h.nominal_income_index
	strong.player.political_capital = 100.0
	t.truth(LawActions.repeal(strong, "minimum_wage_act")["ok"], "wage repeal uses real action")
	t.equal(h.policy_income_bonus, 0.0, "repeal removes stored wage entitlement immediately")
	t.near(h.nominal_income_index, nominal / (1.0 + bonus), 0.000001, "repeal removes exactly the delivered level")
	_enact(strong, "minimum_wage_act")
	HouseholdsSim.simulate(strong)
	t.near(h.policy_income_bonus, bonus, 0.000001, "re-enactment restores one entitlement, without stacking")
	var capped := _state()
	_strength(capped, 1.0)
	var ch: HouseholdGroupState = capped.households["vashtera:urban_workers"]
	ch.nominal_income_index = 2.49
	ch.real_income_index = 2.0
	_enact(capped, "minimum_wage_act")
	HouseholdsSim.simulate(capped)
	var ordinary := ch.nominal_income_index / (1.0 + ch.policy_income_bonus)
	capped.player.political_capital = 100.0
	LawActions.repeal(capped, "minimum_wage_act")
	t.near(ch.nominal_income_index, ordinary, 0.000001, "repeal at the income cap preserves the ordinary income path")

func _test_land(t) -> void:
	var strong := _state()
	var weak := _state()
	_strength(strong, 1.0)
	_strength(weak, 0.1)
	_enact(strong, "land_reform_act")
	_enact(weak, "land_reform_act")
	_pulse(strong)
	_pulse(weak)
	var h: HouseholdGroupState = strong.households["sela:rural_households"]
	t.truth(h.land_transfer_share > weak.households[h.id].land_transfer_share, "land titles phase with institutional delivery")
	t.truth(h.land_transfer_share > 0.0 and h.land_transfer_share < 0.05, "first delivered month is a small transfer, not a full grant")
	t.equal(strong.households["vashtera:urban_workers"].land_transfer_share, 0.0, "urban workers receive no rural title")
	t.equal(strong.households["vetrenka:rural_households"].land_transfer_share, 0.0, "separatist territory receives no fictitious transfer")
	# Tick removed last month's costs; compute the next books explicitly.
	PolicyConsequences.monthly(strong)
	t.truth(EconomySim._modifiers_sum(strong, "budget_expenditure") > 0.0, "registration and purchases enter real expenditure modifiers")
	t.truth(EconomySim._modifiers_sum(strong, "budget_revenue") > 0.0, "later family repayments enter real revenue modifiers")
	HouseholdsSim.simulate(strong)
	var title := h.land_transfer_share
	var credit := h.land_credit_remaining
	var delivered := h.policy_income_bonus
	strong.player.political_capital = 100.0
	t.truth(LawActions.repeal(strong, "land_reform_act")["ok"], "land repeal uses real action")
	t.near(h.land_transfer_share, title, 0.000001, "completed transfers survive repeal")
	t.near(h.land_credit_remaining, credit, 0.000001, "accrued family credit survives repeal")
	t.near(h.policy_income_bonus, delivered, 0.000001, "completed farm income survives repeal")
	PolicyConsequences.monthly(strong)
	t.near(h.land_transfer_share, title, 0.000001, "repeal stops new transfers")
	t.truth(h.land_credit_remaining < credit, "credit repayments continue after repeal")
	t.near(EconomySim._modifiers_sum(strong, "budget_expenditure"), 0.0, 0.000001, "repealed rollout stops purchase costs")
	t.truth(EconomySim._modifiers_sum(strong, "budget_revenue") > 0.0, "contractual repayment revenue survives repeal")
	_enact(strong, "land_reform_act")
	PolicyConsequences.monthly(strong)
	t.truth(h.land_transfer_share > title and h.land_transfer_share < title + 0.05, "re-enactment resumes remaining transfers")
	var uninterrupted := GameState.from_dict(strong.to_dict())
	var restored := GameState.from_dict(strong.to_dict())
	for i in 144:
		_pulse(uninterrupted)
		_pulse(restored)
	t.equal(uninterrupted.to_dict(), restored.to_dict(), "mid-rollout household contracts continue deterministically after save round-trip")
	var final: HouseholdGroupState = restored.households[h.id]
	t.near(final.land_transfer_share, 1.0, 0.000001, "144-month transfer programme reaches its finite ceiling")
	t.truth(final.land_credit_remaining >= 0.0 and final.land_credit_remaining <= 1.0,
		"144-month credit remains bounded and nonnegative")

func _test_press_and_bank(t) -> void:
	var state := _state()
	_strength(state, 1.0)
	var event := EventsSim.event_by_id("cabinet_corruption_expose")
	var base := float(event["chance"])
	_enact(state, "press_freedom_act")
	t.near(PolicyConsequences.event_chance(state, event), base, 0.000001, "clean cabinet gains no invented press scandal")
	state.ministers[0].loyalty = 0.2
	t.truth(PolicyConsequences.event_chance(state, event) > base, "free press amplifies an existing scandal condition")
	var before := state.to_dict()
	var pool := EventsSim.draw_pool(state)
	for row in pool:
		if String(row[0]["id"]) == "cabinet_corruption_expose":
			t.near(row[1], PolicyConsequences.event_chance(state, event), 0.000001, "production event draw consumes scrutiny weight")
	for i in 4:
		LawActions.read_model(state)
		EventsSim.draw_pool(state)
	t.equal(state.to_dict(), before, "policy previews and event weighting have no RNG or state mutation")
	state.player.political_capital = 100.0
	LawActions.repeal(state, "press_freedom_act")
	t.near(PolicyConsequences.event_chance(state, event), base, 0.000001, "press repeal restores ordinary conditional chance")
	var no_bank := _state()
	var bank := _state()
	_strength(bank, 1.0)
	_strength(no_bank, 1.0)
	for s in [no_bank, bank]:
		s.country.economy.budget.expenditure = s.country.economy.budget.revenue + s.country.economy.gdp * 0.1
		s.country.economy.public_debt_pct = 1.5
	_enact(bank, "central_bank_independence_act")
	EconomySim._update_prices(no_bank)
	EconomySim._update_prices(bank)
	t.truth(bank.country.economy.structural_inflation < no_bank.country.economy.structural_inflation,
		"bank autonomy reduces the existing deficit and monetisation inflation channel")
	var surplus := _state()
	var surplus_bank := _state()
	_strength(surplus, 1.0)
	_strength(surplus_bank, 1.0)
	for s in [surplus, surplus_bank]:
		s.country.economy.budget.expenditure = s.country.economy.budget.revenue - s.country.economy.gdp * 0.05
		s.country.economy.public_debt_pct = 0.0
	_enact(surplus_bank, "central_bank_independence_act")
	EconomySim._update_prices(surplus)
	EconomySim._update_prices(surplus_bank)
	t.near(surplus_bank.country.economy.structural_inflation, surplus.country.economy.structural_inflation, 0.000001, "bank independence does not suppress surplus disinflation")
	bank.player.political_capital = 100.0
	LawActions.repeal(bank, "central_bank_independence_act")
	t.near(PolicyConsequences.fiscal_inflation_factor(bank), 1.0, 0.000001, "bank repeal restores fiscal financing exposure")

func _test_migration_and_preview(t) -> void:
	var state := _state()
	_enact(state, "central_bank_independence_act")
	_enact(state, "land_reform_act")
	state.modifiers.clear()
	for law in state.enacted_laws:
		law.effects.erase("_policy_delivery_version")
		law.effects["modifiers"] = []
		if law.id == "central_bank_independence_act":
			law.effects["inflation_delta"] = -0.012
			state.country.economy.structural_inflation -= 0.012
			state.country.economy.inflation -= 0.012
	var debt := state.country.economy.public_debt
	var loyalty := state.country.factions[0].loyalty
	var inflation := state.country.economy.structural_inflation
	PolicyConsequences.upgrade_legacy(state)
	t.near(state.country.economy.structural_inflation, inflation, 0.000001, "migration preserves historical inflation rather than inventing an adjustment")
	t.near(state.country.economy.public_debt, debt, 0.000001, "migration never replays borrowing or purchases")
	t.near(state.country.factions[0].loyalty, loyalty, 0.000001, "migration never replays passage loyalty")
	t.equal(state.households["sela:rural_households"].land_transfer_share, 0.0, "migration invents no retroactive completed titles")
	var once := state.to_dict()
	PolicyConsequences.upgrade_legacy(state)
	t.equal(state.to_dict(), once, "legacy upgrade is idempotent")
	var restored := GameState.from_dict(state.to_dict())
	PolicyConsequences.upgrade_legacy(restored)
	t.equal(restored.to_dict(), once, "upgrade stays idempotent after serialization")
	var legacy_bank: Law = state.enacted_laws.filter(func(l: Law) -> bool: return l.id == "central_bank_independence_act")[0]
	t.near(float(legacy_bank.effects["inflation_delta"]), -0.012, 0.000001, "upgrade keeps the inflation cut the legacy law applied")
	t.truth(legacy_bank.effects["modifiers"].any(func(m: Dictionary) -> bool: return m["id"] == "central_bank_autonomy"),
		"upgrade adds the new delivery modifier")
	var before_repeal := state.country.economy.structural_inflation
	state.player.political_capital = 100.0
	t.truth(LawActions.repeal(state, "central_bank_independence_act")["ok"], "the upgraded legacy law can be repealed")
	t.near(state.country.economy.structural_inflation - before_repeal, 0.012, 0.000001, "repeal reverses the original legacy inflation cut")
	var fresh := _state()
	_enact(fresh, "central_bank_independence_act")
	var fresh_effects: Dictionary = fresh.enacted_laws[0].effects.duplicate(true)
	PolicyConsequences.upgrade_legacy(fresh)
	t.equal(fresh.enacted_laws[0].effects, fresh_effects, "a current law is untouched by the upgrade")
	var fresh_inflation := fresh.country.economy.structural_inflation
	fresh.player.political_capital = 100.0
	LawActions.repeal(fresh, "central_bank_independence_act")
	t.near(fresh.country.economy.structural_inflation, fresh_inflation, 0.000001, "repealing a current law reverses no flat inflation cut it never applied")
	var preview := OptionPreview.lines(state, LawActions.catalog_law("minimum_wage_act").to_dict(), "")
	var text := "\n".join(preview)
	t.truth(text.contains("+18%") and text.contains("coverage") and text.contains("6 months"), "wage preview names level, coverage, delay and delivery")
	t.truth(text.contains("Spending +120 M") and text.contains("Unemployment +0.6 pts"), "wage preview preserves fiscal and job tradeoffs")
	var land := PolicyConsequences.preview_rows(state, "land_reform_act")
	t.truth(int(land[0]["tone"]) == 1 and int(land[1]["tone"]) == -1, "land preview distinguishes beneficial income from adverse financing")

static func _contracts(s: GameState, id: String) -> Array:
	return s.modifiers.filter(func(m: Modifier) -> bool: return m.source_id == PolicyConsequences.CONTRACT_SOURCE and m.id == id)

static func _shown_revenue(s: GameState) -> float:
	var total := 0.0
	for row in Game._revenue_sources(s):
		total += float(row["value"])
	return total

func _test_land_books_through_close(t) -> void:
	var land := _state()
	var plain := _state()
	for s in [land, plain]:
		_strength(s, 1.0)
	_enact(land, "land_reform_act")
	for i in 3:
		Game.close_month(land)
		Game.close_month(plain)
	var purchase := _contracts(land, "land_purchase")
	t.equal(purchase.size(), 1, "one purchase contract stands after several closes, replaced not stacked")
	t.truth(purchase.size() == 1 and purchase[0].current_value() > 0.0, "the purchase cost is still live after the close that booked it")
	t.truth(_contracts(land, "land_repayment").size() == 1, "the repayment contract is still live after the close")
	t.near(_shown_revenue(land), land.country.economy.budget.revenue, 0.000001, "the revenue shown equals the booked revenue")
	var booked_land := land.country.economy.budget.revenue - land.country.economy.budget.expenditure
	var shown := GameState.from_dict(land.to_dict())
	EconomySim._update_budget_lines(shown)
	# Interest reprices after the books close; compare the primary balance.
	var shown_econ := shown.country.economy
	var booked_econ := land.country.economy
	t.near(shown_econ.budget.expenditure - shown_econ.debt_service, booked_econ.budget.expenditure - booked_econ.debt_service, 0.000001, "the primary spending shown equals the booked spending")
	t.near(shown_econ.budget.revenue - shown_econ.budget.expenditure + shown_econ.debt_service,
		booked_econ.budget.revenue - booked_econ.budget.expenditure + booked_econ.debt_service, 0.000001, "the primary deficit shown equals the booked deficit")
	t.truth(booked_land < plain.country.economy.budget.revenue - plain.country.economy.budget.expenditure,
		"land purchases make the booked balance worse than without the law")
	t.equal(_contracts(plain, "land_purchase").size(), 0, "without the law no purchase contract exists")
	t.near(_shown_revenue(plain), plain.country.economy.budget.revenue, 0.000001, "without the law the shown revenue still equals the books")

## The bill hover's delivery readout already says which ministry delivers it,
## when it starts and how it is going; the preview rows must not say it again.
const DELIVERY_FACTS := ["delivery", "Starts after", "starting after", "After 1 month", "regional reach", "implemented strength", "channel"]

func _test_preview_rows_say_each_fact_once(t) -> void:
	var state := _state()
	for id in ["minimum_wage_act", "land_reform_act", "press_freedom_act", "central_bank_independence_act"]:
		var rows := PolicyConsequences.preview_rows(state, id)
		t.truth(rows.size() >= 2, "%s still explains what it does" % id)
		var repeats: Array = []
		var seen := {}
		for row in rows:
			var text := String(row["text"])
			for fact in DELIVERY_FACTS:
				if text.containsn(fact):
					repeats.append(fact)
			if text.contains(" - ") or text.contains("—") or text.contains("–"):
				repeats.append("dash")
			if seen.has(text):
				repeats.append("duplicate row")
			seen[text] = true
		t.equal(repeats, [], "%s preview leaves delivery facts to the readout" % id)
	t.equal(PolicyConsequences.preview_rows(state, "infrastructure_investment_act"), [], "a law without a delivery channel adds no preview rows")

func _initialize() -> void:
	var t := T.new()
	var base := _state()
	var wage := _state()
	_enact(wage, "minimum_wage_act")
	HouseholdsSim.simulate(base)
	HouseholdsSim.simulate(wage)
	t.truth(wage.households["vashtera:urban_workers"].real_income_index > base.households["vashtera:urban_workers"].real_income_index,
		"enacted minimum wage improves covered workers' delivered income")
	t.near(wage.households["vashtera:pensioners"].real_income_index, base.households["vashtera:pensioners"].real_income_index, 0.000001,
		"minimum wage does not grant an uncovered pensioner entitlement")
	var bank := _state()
	var inflation := bank.country.economy.structural_inflation
	_enact(bank, "central_bank_independence_act")
	t.near(bank.country.economy.structural_inflation, inflation, 0.000001, "bank independence has no immediate flat inflation windfall")
	_test_wage(t)
	_test_land(t)
	_test_press_and_bank(t)
	_test_migration_and_preview(t)
	_test_land_books_through_close(t)
	_test_preview_rows_say_each_fact_once(t)
	quit(t.finish())
