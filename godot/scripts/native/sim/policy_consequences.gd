class_name PolicyConsequences
extends RefCounted
## Delivered legal entitlements and the land purchase contracts they create.
## Income is a level over the ordinary household path, never a monthly grant.

const WAGE_RISE := 0.18
const WAGE_INDEXATION := 0.45
const LAND_INCOME := 0.15
const LAND_REPAYMENT_DRAG := 0.025
const LAND_ROLLOUT_MONTHS := 24.0
const LAND_CREDIT_MONTHS := 120.0
const LAND_PURCHASE_M := 900.0
const LAND_REGISTRATION_M := 120.0
## A governor's cap on land claims (EventSubject): claims in a capped region
## go at this share of the normal pace until the cap ends.
const LAND_CAP_PACE := 0.5
const LAND_CAP_KEY := "land_claim_cap"
const CONTRACT_SOURCE := "policy_land_contracts"
const VERSION := 1


static func delivery(state: GameState, target: String) -> float:
	return clampf(EconomySim._modifiers_sum(state, target), 0.0, 1.0)


static func _reach(state: GameState, household: HouseholdGroupState) -> float:
	var region: RegionState = state.regions.get(household.region_id) as RegionState
	if region == null or region.control == "separatist":
		return 0.0
	return clampf(region.state_reach, 0.0, 1.0)


static func wage_coverage(definition: Dictionary) -> float:
	return clampf(float(definition.get("minimum_wage_coverage", 0.0)), 0.0, 1.0)


static func income_bonus(state: GameState, h: HouseholdGroupState, definition: Dictionary) -> float:
	var wage := WAGE_RISE * wage_coverage(definition) * delivery(state, "minimum_wage_enforcement") * _reach(state, h)
	var land := h.land_transfer_share * LAND_INCOME
	if h.land_credit_remaining > 0.0:
		land -= h.land_transfer_share * LAND_REPAYMENT_DRAG
	return clampf(wage + land, 0.0, WAGE_RISE + LAND_INCOME)


static func indexation_bonus(state: GameState, h: HouseholdGroupState, definition: Dictionary) -> float:
	return WAGE_INDEXATION * wage_coverage(definition) * delivery(state, "minimum_wage_enforcement") * _reach(state, h)


## Call after ministries and before the economic books close. Contracts survive
## repeal; only the current law's delivered rollout can create another transfer.
static func monthly(state: GameState) -> void:
	HouseholdsSim.ensure_households(state)
	state.modifiers = state.modifiers.filter(func(m: Modifier) -> bool: return m.source_id != CONTRACT_SOURCE)
	var rural_weight := 0.0
	for h: HouseholdGroupState in state.households.values():
		if h.group_id == "rural_households":
			rural_weight += RegionsSim.population_weight(state, h.region_id) * h.population_share
	var purchases := 0.0
	var repayments := 0.0
	var implementation := delivery(state, "land_reform_rollout")
	for h: HouseholdGroupState in state.households.values():
		if h.group_id != "rural_households":
			continue
		var weight := RegionsSim.population_weight(state, h.region_id) * h.population_share / maxf(0.001, rural_weight)
		# Existing families pay their contractual instalment even if parliament
		# repeals the law. New credit starts paying in the following month.
		var paid := minf(h.land_credit_remaining, h.land_transfer_share / LAND_CREDIT_MONTHS)
		h.land_credit_remaining = maxf(0.0, h.land_credit_remaining - paid)
		repayments += paid * weight * LAND_PURCHASE_M
		var transferred := minf(1.0 - h.land_transfer_share, implementation * _reach(state, h) / LAND_ROLLOUT_MONTHS * cap_pace(state, h.region_id))
		h.land_transfer_share += transferred
		h.land_credit_remaining += transferred
		purchases += transferred * weight * (LAND_PURCHASE_M + LAND_REGISTRATION_M)
	# Budget figures are annualised; the balance-sheet step divides by twelve.
	_contract_modifier(state, "land_purchase", "budget_expenditure", purchases * 12.0)
	_contract_modifier(state, "land_repayment", "budget_revenue", repayments * 12.0)


static func _contract_modifier(state: GameState, id: String, target: String, amount: float) -> void:
	if amount <= 0.000001:
		return
	var m := Modifier.new()
	m.id = id
	m.source = "Land transfers: purchase, registration and family credit"
	m.source_id = CONTRACT_SOURCE
	m.target = target
	m.magnitude = amount
	# Holds through the month it was booked in, so the treasury shown between
	# closes matches the books; next close replaces it (monthly filters by source).
	m.hold_duration = 1
	m.institutional = false # Signed purchase and credit contracts are liabilities.
	state.modifiers.append(m)


## Recompute a stored wedge on repeal without running another household month.
static func refresh_income_levels(state: GameState) -> void:
	var definitions := HouseholdsSim._definitions(HouseholdsSim._catalogs())
	for h: HouseholdGroupState in state.households.values():
		var next := income_bonus(state, h, definitions.get(h.group_id, {}))
		var ordinary_income := clampf(h.nominal_income_index / (1.0 + h.policy_income_bonus), 0.45, 2.5)
		h.nominal_income_index = clampf(ordinary_income * (1.0 + next), 0.45, 2.5)
		h.real_income_index = clampf(h.nominal_income_index / h.living_cost_index, 0.35, 2.0)
		h.policy_income_bonus = h.nominal_income_index / ordinary_income - 1.0


## Only existing eligible corruption stories receive more scrutiny. This
## changes their weight in the normal draw, adding no independent RNG draw.
static func event_chance(state: GameState, event: Dictionary) -> float:
	# A minister's standing task can cut an event's weight (L4); 1.0 without one.
	return _law_chance(state, event) * MinisterTasks.event_factor(state, String(event.get("id", "")))


static func _law_chance(state: GameState, event: Dictionary) -> float:
	var base := clampf(float(event.get("chance", 0.0)), 0.0, 1.0)
	if String(event.get("id", "")) in ["cabinet_corruption_expose", "corruption_expose_media"]:
		if EventsSim.condition_met(state, String(event.get("condition", "never"))):
			return clampf(base * (1.0 + delivery(state, "press_scrutiny")), 0.0, 1.0)
	return base


## Central-bank autonomy blocks the fiscal financing channel over time.
## Demand and the normal price anchor continue to operate as before.
static func fiscal_inflation_factor(state: GameState) -> float:
	return 1.0 - delivery(state, "central_bank_autonomy")


static func preview_rows(state: GameState, law_id: String) -> Array:
	var out: Array = []
	match law_id:
		"minimum_wage_act":
			out.append({"text": "Once coverage is complete, covered workers earn +18%, and their pay then rises with prices. It takes 6 months to work through in full.", "tone": 1})
			out.append({"text": "Repealing it ends both the rise and the indexing.", "tone": 0})
		"land_reform_act":
			out.append({"text": "As titles are transferred, which takes at least 24 months, rural families' earnings rise by up to +15%.", "tone": 1})
			out.append({"text": "The land costs 900 M and registration 120 M. Families pay it back over ten years and are 12.5% better off meanwhile. Repealing it stops new transfers, though titles and debts stay.", "tone": -1})
		"press_freedom_act":
			out.append({"text": "More cabinet and procurement scandals come to light, until the law is repealed.", "tone": -1})
		"central_bank_independence_act":
			out.append({"text": "Over 12 months, the inflation that comes from deficits and debt falls by as much as 75%. Repealing the law undoes that.", "tone": 1})
	if not out.is_empty() and state != null:
		var target := {"minimum_wage_act": "minimum_wage_enforcement", "land_reform_act": "land_reform_rollout", "press_freedom_act": "press_scrutiny", "central_bank_independence_act": "central_bank_autonomy"}
		out.append({"text": "Delivered so far: %.0f%%." % (delivery(state, target[law_id]) * 100.0), "tone": 0})
	return out


## Pure deterministic upgrade of an already decoded state: no passage replay,
## retroactive titles, loyalty grants, borrowing or purchase costs. The marker
## on enacted effects makes a second call harmless, including after round-trip.
static func upgrade_legacy(state: GameState) -> void:
	for law in state.enacted_laws:
		if int(law.effects.get("_policy_delivery_version", 0)) >= VERSION:
			continue
		var current := LawActions.catalog_law(law.id)
		if current == null or not current.effects.has("_policy_delivery_version"):
			continue
		current = Clauses.compose(current, law.clause_ids)
		# The enacted deltas stay as passed, so repeal reverses the shock the
		# law actually applied. Only the delivery modifiers and marker are new.
		var merged: Dictionary = law.effects.duplicate(true)
		var kept: Array = merged.get("modifiers", []).duplicate(true)
		var kept_ids: Array = kept.map(func(raw: Variant) -> String: return String(raw.get("id", "")) if raw is Dictionary else "")
		for raw: Dictionary in current.effects.get("modifiers", []):
			if String(raw.get("id", "")) not in kept_ids:
				kept.append(raw.duplicate(true))
		merged["modifiers"] = kept
		merged["_policy_delivery_version"] = current.effects["_policy_delivery_version"]
		for raw: Dictionary in current.effects.get("modifiers", []):
			var present := false
			for m in state.modifiers:
				if m.source_id == law.id and m.id == String(raw.get("id", "")):
					present = true
			if not present:
				var modifier := EffectBundle._modifier_from(raw, law.name, law.id)
				# Begin new delivery now; elapsed pre-migration time is not
				# evidence that implementation or transfers happened.
				state.modifiers.append(modifier)
		law.effects = merged


## LAND_CAP_PACE while a governor's cap on this region's land claims runs, else 1.
static func cap_pace(state: GameState, region_id: String) -> float:
	var caps: Dictionary = state.campaign_meta.get(LAND_CAP_KEY, {})
	return LAND_CAP_PACE if int(caps.get(region_id, -1)) > state.turn else 1.0
