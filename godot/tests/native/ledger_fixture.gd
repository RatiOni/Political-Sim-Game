extends RefCounted

## An economy section as the snapshot carries it, with its working figures under "figures"
## (EconomyLedger.read_model), sized like Ardenia's: four sectors and one more with no party, a debt below
## its premium line, a workforce above the usual skill, a cabinet with two threats and one empty post.
## For the ledger text and tab tests. Nothing here is production code.


static func economy() -> Dictionary:
	return {"growth": 0.025, "unemployment": 0.112, "inflation": 0.038, "debt": 0.64,
		"revenue": 12000.0, "expenditure": 13400.0, "figures": ledger()}


static func ledger() -> Dictionary:
	return {
		"sectors": [
			{"id": "industry", "name": "Industry", "share": 0.32, "growth": 0.018, "jobs": 0.27, "parties": [
				_party("national_conservatives", "National Conservatives", "Conservatives", 0.7, 0.00027)]},
			{"id": "agriculture", "name": "Agriculture", "share": 0.12, "growth": -0.004, "jobs": 0.15, "parties": [
				_party("agrarian_union", "Agrarian Union", "Agrarian Union", 0.3, -0.00006)]},
			{"id": "services", "name": "Services", "share": 0.44, "growth": 0.031, "jobs": 0.48, "parties": [
				_party("liberal_democrats", "Liberal Democrats", "Liberal Democrats", 0.6, 0.000465)]},
			{"id": "public", "name": "Public Sector", "share": 0.12, "growth": 0.0, "jobs": 0.10, "parties": [
				_party("social_democrats", "Social Democrats", "Social Democrats", 0.5, 0.0),
				_party("workers_front", "Workers' Front", "Workers' Front", 0.2, 0.0)]},
			{"id": "mining", "name": "Mining", "share": 0.02, "growth": 0.01, "jobs": 0.01, "parties": []},
		],
		"debt": {"amount": 8200.0, "share": 0.64, "market_rate": 0.045, "paid_rate": 0.041, "service": 418.0,
			"rate_parts": {"base": 0.045, "debt": 0.0, "inflation": 0.0}, "debt_line": 0.8, "inflation_line": 0.06},
		"workforce": {"skill": 0.56, "baseline": 0.5, "growth_effect": 0.0018, "rate_shift": -0.0072},
		"stance": {"fiscal_impulse": 0.006, "natural_unemployment": 0.079},
		"delivery": {"capacity": 0.61, "stability": 0.55, "ministers": 8, "threats": 2, "cabinet_risk": 0.25,
			"cabinet_risk_drag": 0.075, "health": 0.5425, "dampener": 0.77125, "ministries": [
				_ministry("finance", "Finance", 0.71, 0.8695, 0.6706, "Dorin Vasca", 0.8, 0.5365),
				_ministry("health", "Health", 0.4, 0.73, 0.563, "", 0.35, 0.1971),
				_ministry("defence", "Defence", 0.55, 0.7975, 0.6151, "Mara Teld", 0.62, 0.3814)]},
	}


static func _party(id: String, party_name: String, short_name: String, power: float, pull: float) -> Dictionary:
	return {"id": id, "name": party_name, "short_name": short_name, "power": power, "pull": pull}


static func _ministry(portfolio: String, ministry_name: String, delivery: float, factor: float, ceiling: float,
		minister: String, quality: float, delivered: float) -> Dictionary:
	return {"portfolio": portfolio, "name": ministry_name, "delivery": delivery, "factor": factor, "ceiling": ceiling,
		"minister": minister, "minister_quality": quality, "delivered": delivered}
