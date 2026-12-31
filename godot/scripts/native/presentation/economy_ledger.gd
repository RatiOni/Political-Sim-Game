class_name EconomyLedger
extends RefCounted
## The economy's working figures that were computed and shown nowhere:
## what each sector is worth and which parties it strengthens, what the market
## asks for the debt against what the state pays, what the workforce adds, and how much of a
## law's effect the institutions let through. Read-only: every figure is read from the place that
## computes it (Economy, EconomySim); nothing is worked out here.
##
## snapshot["economy"]["figures"]. Shares and rates are fractions (0.05 is 5 percent).
##   sectors   [{id, name, share, growth, jobs, parties: [{id, name, short_name, power, pull}]}]
##               share of the economy, the sector's growth, share of jobs. Each month the growth moves
##               the power of the parties aligned with it by pull (negative while the sector shrinks).
##   debt      {amount, share, market_rate, paid_rate, service, rate_parts: {base, debt, inflation},
##              debt_line, inflation_line}
##               the market asks market_rate (the three parts add up to it, between its floor and
##               ceiling); the state pays paid_rate, which closes on it slowly; service is the year's
##               interest bill. debt and inflation are the premiums for debt and inflation above their lines.
##   workforce {skill, baseline, growth_effect, rate_shift}
##               growth_effect is added to yearly growth, rate_shift to the natural unemployment rate.
##   stance    {fiscal_impulse, natural_unemployment}
##   delivery  {capacity, stability, ministers, threats, cabinet_risk, cabinet_risk_drag, health, dampener,
##              ministries: [{portfolio, name, delivery, factor, ceiling, minister, minister_quality, delivered}]}
##               the institutions (capacity, less the drag of ministers who are a threat, with stability)
##               let dampener of an institutional law through; a ministry's ceiling is dampener times its
##               factor, and delivered also counts its minister's quality.
## {} when there is no economy to read.


static func read_model(state: GameState) -> Dictionary:
	if state == null or state.country == null or state.country.economy == null:
		return {}
	var econ: Economy = state.country.economy
	return {
		"sectors": _sectors(state, econ),
		"debt": _debt(econ),
		"workforce": {"skill": econ.workforce_quality, "baseline": EconomySim.BASE_WORKFORCE_QUALITY,
			"growth_effect": EconomySim.workforce_growth_effect(econ), "rate_shift": EconomySim.workforce_rate_shift(econ)},
		"stance": {"fiscal_impulse": econ.fiscal_impulse, "natural_unemployment": econ.natural_unemployment},
		"delivery": _delivery(state),
	}


static func _sectors(state: GameState, econ: Economy) -> Array:
	var rows: Array = []
	for sector in econ.sectors:
		var parties: Array = []
		for faction_id in sector.aligned_faction_ids:
			for faction in state.country.factions:
				if faction.id == faction_id:
					parties.append({"id": faction.id, "name": faction.name,
						"short_name": faction.short_name if faction.short_name != "" else faction.name,
						"power": faction.power, "pull": EconomySim.sector_power_pull(sector)})
		rows.append({"id": sector.id, "name": sector.name, "share": sector.gdp_share,
			"growth": sector.growth_rate, "jobs": sector.employment_share, "parties": parties})
	return rows


static func _debt(econ: Economy) -> Dictionary:
	return {"amount": econ.public_debt, "share": econ.public_debt_pct,
		"market_rate": econ.market_interest_rate(), "paid_rate": econ.effective_interest_rate,
		"service": econ.debt_service, "rate_parts": econ.market_rate_parts(),
		"debt_line": Economy.DEBT_PREMIUM_THRESHOLD, "inflation_line": Economy.INFLATION_PREMIUM_THRESHOLD}


static func _delivery(state: GameState) -> Dictionary:
	var health := EconomySim.institutional_health(state)
	var risk := EconomySim.cabinet_risk(state)
	var ministries: Array = []
	# Made on first use, and in a new opposition campaign none are made yet when this is read.
	# Listed here without being stored: a ministry records its funding when it is made.
	var held: Dictionary = state.ministries if not state.ministries.is_empty() else MinistriesSim.initial_ministry_states(state)
	for portfolio in held:
		var ministry: MinistryState = held[portfolio] as MinistryState
		if ministry == null:
			continue
		var row := EconomySim.portfolio_delivery(state, String(portfolio))
		row["portfolio"] = String(portfolio)
		row["name"] = PortfolioName.of(portfolio)
		row["delivery"] = ministry.delivery
		ministries.append(row)
	return {"capacity": state.country.bureaucratic_capacity, "stability": state.stability_value,
		"ministers": state.ministers.size(), "threats": EconomySim.cabinet_threats(state),
		"cabinet_risk": risk, "cabinet_risk_drag": risk * EconomySim.CABINET_RISK_DRAG,
		"health": health, "dampener": EconomySim.dampener_for(health), "ministries": ministries}
