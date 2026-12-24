class_name EconomySim
extends RefCounted


const ContentRepositoryScript = preload("res://scripts/native/content/content_repository.gd")

const BASE_WORKFORCE_QUALITY := 0.5
const BASE_BUREAUCRATIC_CAPACITY := 0.75
const WORKFORCE_GROWTH_FACTOR := 0.03
## Each month a sector's growth moves the power of the parties aligned with it by this much per point of growth.
const SECTOR_POWER_PER_GROWTH := 0.015
## Capacity the institutions lose for each unit of cabinet risk (the share of ministers who are a threat).
const CABINET_RISK_DRAG := 0.3
## What a portfolio with no minister delivers of a law, against a minister's own quality.
const VACANT_MINISTER_QUALITY := 0.35
const TRADE_CUSTOMS_RATE := 0.05

const FISCAL_MULTIPLIER := 0.8
const MAX_FISCAL_IMPULSE := 0.04
const SPENDING_TREND_ADAPTATION := 1.0 / 24.0

const NATURAL_UNEMPLOYMENT_BASE := 0.10
const WORKFORCE_NATURAL_RATE_EFFECT := 0.12
const CAPACITY_NATURAL_RATE_EFFECT := 0.04
const NATURAL_UNEMPLOYMENT_MIN := 0.03
const NATURAL_UNEMPLOYMENT_MAX := 0.20
const UNEMPLOYMENT_REVERSION := 0.02
const OKUN_COEFFICIENT := 0.5

const INFLATION_ANCHOR := 0.02
const INFLATION_REVERSION := 0.008
const ANCHOR_SLIPS_ABOVE := 0.08
const ANCHOR_SLIP_RANGE := 0.25
const ANCHOR_MIN_CREDIBILITY := 0.25
const DEFICIT_INFLATION_FACTOR := 0.006
const DEMAND_INFLATION_FACTOR := 0.04
const MONETISATION_THRESHOLD := 1.0
const MONETISATION_INFLATION_FACTOR := 0.002
const STRUCTURAL_INFLATION_MAX := 0.60

const INTEREST_REPRICING := 1.0 / 36.0
const MAX_DEBT_PCT := 4.0


static func update(state: GameState) -> void:
	_update_workforce_quality(state)
	_update_bureaucratic_capacity(state)
	_update_sectors(state)
	_update_fiscal_baseline(state)
	_update_fiscal_stance(state)
	_update_labour_market(state)
	_update_budget_lines(state)
	_update_prices(state)
	_apply_headline_stats(state)
	_compound_gdp(state)
	_update_balance_sheet(state)


static func _update_workforce_quality(state: GameState) -> void:
	var econ := state.country.economy
	econ.workforce_quality = clampf(
		BASE_WORKFORCE_QUALITY + _modifiers_sum(state, "workforce_quality"), 0.0, 1.0)


static func _update_bureaucratic_capacity(state: GameState) -> void:
	state.country.bureaucratic_capacity = clampf(
		BASE_BUREAUCRATIC_CAPACITY + _modifiers_sum(state, "bureaucratic_capacity"), 0.0, 1.0)


static func _update_sectors(state: GameState) -> void:
	var econ := state.country.economy
	if econ.sectors.is_empty():
		return

	var weighted_growth := 0.0
	for s in econ.sectors:
		weighted_growth += s.gdp_share * s.growth_rate
	var workforce_bonus := workforce_growth_effect(econ)
	var target_growth := weighted_growth + workforce_bonus + econ.structural_growth_offset
	econ.structural_growth_rate += (target_growth - econ.structural_growth_rate) * 0.25

	for sector in econ.sectors:
		var relative: float = sector.growth_rate - weighted_growth
		sector.gdp_share = maxf(0.01, sector.gdp_share + relative * 0.01)
		sector.employment_share = maxf(0.01, sector.employment_share +
			(sector.gdp_share - sector.employment_share) * 0.04)

	var total_gdp_share := 0.0
	var total_emp_share := 0.0
	for s in econ.sectors:
		total_gdp_share += s.gdp_share
		total_emp_share += s.employment_share
	if total_gdp_share > 0.0:
		for s in econ.sectors:
			s.gdp_share /= total_gdp_share
	if total_emp_share > 0.0:
		for s in econ.sectors:
			s.employment_share /= total_emp_share

	for sector in econ.sectors:
		for fid in sector.aligned_faction_ids:
			var faction := _faction_by_id(state, fid)
			if faction != null:
				faction.power = clampf(faction.power + sector_power_pull(sector), 0.0, 1.0)


## What the workforce's skill adds to the economy's yearly growth: below the baseline it takes away.
static func workforce_growth_effect(econ: Economy) -> float:
	return (econ.workforce_quality - BASE_WORKFORCE_QUALITY) * WORKFORCE_GROWTH_FACTOR


## What a sector's growth does to each aligned party's power in a month (negative while it shrinks).
static func sector_power_pull(sector: Economy.Sector) -> float:
	return sector.growth_rate * SECTOR_POWER_PER_GROWTH


static func _faction_by_id(state: GameState, faction_id: String) -> Faction:
	for f in state.country.factions:
		if f.id == faction_id:
			return f
	return null


static func _update_fiscal_baseline(state: GameState) -> void:
	var econ := state.country.economy
	var monthly_structural_growth := econ.structural_growth_rate / 12.0
	econ.structural_revenue *= (1.0 + monthly_structural_growth)
	econ.spending_trend *= (1.0 + monthly_structural_growth)
	# The twelve lines own programme spending: revenue grows, the pool follows
	# it, and the lines' actual money is what the books pay.
	econ.structural_expenditure = BudgetSim.ensure_budget_state(state).expenditure()

	var total_trade_revenue := 0.0
	for rel in state.country.relations.values():
		var relation: Country.BilateralRelation = rel
		var has_trade := false
		for tr in relation.treaties:
			if tr is Dictionary and String(tr.get("type", "")) == "trade":
				has_trade = true
				break
		if has_trade:
			total_trade_revenue += relation.trade_volume * TRADE_CUSTOMS_RATE
	econ.trade_revenue_contribution = total_trade_revenue


static func _update_fiscal_stance(state: GameState) -> void:
	var econ := state.country.economy
	var primary := econ.structural_expenditure + _modifiers_sum(state, "budget_expenditure")
	if econ.spending_trend <= 0.0:
		econ.spending_trend = primary
	var gap_share := 0.0 if econ.gdp <= 0.0 else (primary - econ.spending_trend) / econ.gdp
	econ.fiscal_impulse = clampf(gap_share * FISCAL_MULTIPLIER, -MAX_FISCAL_IMPULSE, MAX_FISCAL_IMPULSE)
	econ.spending_trend += (primary - econ.spending_trend) * SPENDING_TREND_ADAPTATION


static func demand_gap(state: GameState) -> float:
	var econ := state.country.economy
	return econ.fiscal_impulse + _modifiers_sum(state, "gdp_growth")


static func natural_unemployment_for(state: GameState) -> float:
	var econ := state.country.economy
	return clampf(NATURAL_UNEMPLOYMENT_BASE
		+ workforce_rate_shift(econ)
		- (state.country.bureaucratic_capacity - BASE_BUREAUCRATIC_CAPACITY) * CAPACITY_NATURAL_RATE_EFFECT,
		NATURAL_UNEMPLOYMENT_MIN, NATURAL_UNEMPLOYMENT_MAX)


## What the workforce's skill does to the natural unemployment rate: above the baseline it lowers it.
static func workforce_rate_shift(econ: Economy) -> float:
	return -(econ.workforce_quality - BASE_WORKFORCE_QUALITY) * WORKFORCE_NATURAL_RATE_EFFECT


static func _update_labour_market(state: GameState) -> void:
	var econ := state.country.economy
	econ.natural_unemployment = natural_unemployment_for(state)
	var reversion := (econ.natural_unemployment - econ.structural_unemployment) * UNEMPLOYMENT_REVERSION
	var demand_effect := demand_gap(state) * OKUN_COEFFICIENT / 12.0
	econ.structural_unemployment = clampf(
		econ.structural_unemployment + reversion - demand_effect, 0.01, 0.50)


static func anchor_credibility(inflation: float) -> float:
	var slip := clampf((inflation - ANCHOR_SLIPS_ABOVE) / ANCHOR_SLIP_RANGE, 0.0, 1.0)
	return lerpf(1.0, ANCHOR_MIN_CREDIBILITY, slip)


static func _update_prices(state: GameState) -> void:
	var econ := state.country.economy
	var deficit := clampf(econ.deficit_share_of_gdp(), -0.10, 0.30)
	var monetisation := maxf(0.0, econ.public_debt_pct - MONETISATION_THRESHOLD)
	var financed_deficit := maxf(0.0, deficit) * PolicyConsequences.fiscal_inflation_factor(state) + minf(0.0, deficit)
	var drift := (financed_deficit * DEFICIT_INFLATION_FACTOR
		+ demand_gap(state) * DEMAND_INFLATION_FACTOR
		+ monetisation * MONETISATION_INFLATION_FACTOR * PolicyConsequences.fiscal_inflation_factor(state)
		+ (INFLATION_ANCHOR - econ.structural_inflation) * INFLATION_REVERSION
			* anchor_credibility(econ.structural_inflation))
	econ.structural_inflation = clampf(econ.structural_inflation + drift, 0.0, STRUCTURAL_INFLATION_MAX)


static func _apply_headline_stats(state: GameState) -> void:
	var econ := state.country.economy

	econ.growth_rate = clampf(
		econ.structural_growth_rate + econ.fiscal_impulse + _modifiers_sum(state, "gdp_growth"), -0.15, 0.20)
	econ.unemployment = clampf(
		econ.structural_unemployment + _modifiers_sum(state, "unemployment"), 0.01, 0.50)
	econ.inflation = clampf(
		econ.structural_inflation + _modifiers_sum(state, "inflation"), 0.0, 1.0)

	_update_budget_lines(state)


static func _update_budget_lines(state: GameState) -> void:
	var econ := state.country.economy
	econ.debt_service = econ.interest_bill()
	econ.budget.revenue = (econ.structural_revenue + econ.trade_revenue_contribution
		+ _modifiers_sum(state, "budget_revenue"))
	econ.budget.expenditure = (econ.structural_expenditure
		+ _modifiers_sum(state, "budget_expenditure") + econ.debt_service)


static func _compound_gdp(state: GameState) -> void:
	var econ := state.country.economy
	econ.gdp *= (1.0 + econ.growth_rate / 12.0)


static func _update_balance_sheet(state: GameState) -> void:
	var econ := state.country.economy
	if econ.gdp <= 0.0:
		return
	econ.public_debt = clampf(econ.public_debt + (econ.budget.expenditure - econ.budget.revenue) / 12.0,
		0.0, MAX_DEBT_PCT * econ.gdp)
	econ.effective_interest_rate += (econ.market_interest_rate() - econ.effective_interest_rate) * INTEREST_REPRICING


static func _modifiers_sum(state: GameState, target: String) -> float:
	var total := 0.0
	for m in state.modifiers:
		if m.target != target:
			continue
		var value := m.current_value()
		if m.institutional:
			value *= _implementation_quality_for(state, m.portfolio)
		total += value
	return total


static func _implementation_quality_for(state: GameState, portfolio: String) -> float:
	var minister_component := 1.0
	if portfolio != "":
		var minister := _minister_for_portfolio(state, portfolio)
		minister_component = VACANT_MINISTER_QUALITY if minister == null else minister.implementation_quality()
	return minister_component * _implementation_ceiling_for(state, portfolio)


## What a portfolio could deliver with a perfect minister: the institutions'
## dampener times the ministry's delivery factor. The trail measures a law
## against this ("kept" is measured against what is achievable).
static func _implementation_ceiling_for(state: GameState, portfolio: String) -> float:
	return dampener_for(institutional_health(state)) * _policy_delivery_factor(state, portfolio)


## How sound the institutions are: capacity, less what ministers who are a threat drag off it
## (cabinet risk), mixed half and half with stability. Every institutional law is held under the
## dampener this sets.
static func institutional_health(state: GameState) -> float:
	var drag := cabinet_risk(state) * CABINET_RISK_DRAG
	return clampf((state.country.bureaucratic_capacity - drag) * 0.5 + state.stability_value * 0.5, 0.0, 1.0)


static func dampener_for(health: float) -> float:
	return 0.5 + 0.5 * health


## One portfolio's delivery, in the order it applies: what the ministry delivers (factor), the
## ceiling the institutions leave it, the minister's own quality, and what reaches people (delivered).
static func portfolio_delivery(state: GameState, portfolio: String) -> Dictionary:
	var minister := _minister_for_portfolio(state, portfolio)
	return {"factor": _policy_delivery_factor(state, portfolio),
		"ceiling": _implementation_ceiling_for(state, portfolio),
		"minister": "" if minister == null else minister.name,
		"minister_quality": VACANT_MINISTER_QUALITY if minister == null else minister.implementation_quality(),
		"delivered": _implementation_quality_for(state, portfolio)}


static func _minister_for_portfolio(state: GameState, portfolio: String) -> Minister:
	for m in state.ministers:
		if m.portfolio == portfolio:
			return m
	return null


## How many ministers are a threat to the government.
static func cabinet_threats(state: GameState) -> int:
	var threats := 0
	for m in state.ministers:
		if m.threat_level() > 0.5:
			threats += 1
	return threats


## The share of the cabinet that is a threat.
static func cabinet_risk(state: GameState) -> float:
	if state.ministers.is_empty():
		return 0.0
	return float(cabinet_threats(state)) / float(state.ministers.size())


static func _policy_delivery_factor(state: GameState, portfolio: String) -> float:
	if portfolio == "":
		return 1.0
	var ministry: MinistryState = state.ministries.get(portfolio)
	var delivery := 1.0 if ministry == null else ministry.delivery
	return 0.55 + 0.45 * delivery
