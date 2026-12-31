extends SceneTree

## The economy ledger: the figures the economy computes and no screen showed.
## Every figure here is read back from the place that computes it, so a change to the
## engine's own formula cannot leave the ledger telling the old story.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Polls = preload("res://tests/native/test_polls.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_snapshot_carries_the_ledger(t)
	_test_sectors_are_the_engines_sectors(t)
	_test_a_sector_moves_its_party_by_the_pull_shown(t)
	_test_the_market_rate_and_what_the_state_pays(t)
	_test_workforce_skill(t)
	_test_cabinet_risk_drags_what_reaches_people(t)
	_test_a_vacant_ministry_and_the_opposition(t)
	_test_nothing_to_read(t)
	quit(t.finish())


static func _government(months: int = 3) -> GameState:
	var state := Polls._state("government", 11)
	for _i in range(months):
		NativeGameScript.next_month(state)
	return state


static func _ledger(state: GameState) -> Dictionary:
	return NativeGameScript._build_snapshot(state)["economy"]["figures"]


func _test_the_snapshot_carries_the_ledger(t) -> void:
	var state := _government()
	var economy: Dictionary = NativeGameScript._build_snapshot(state)["economy"]
	for key in ["growth", "unemployment", "inflation", "debt", "revenue", "expenditure", "figures"]:
		t.truth(economy.has(key), "economy carries '%s'" % key)
	var ledger: Dictionary = economy["figures"]
	for key in ["sectors", "debt", "workforce", "stance", "delivery"]:
		t.truth(ledger.has(key), "the ledger carries '%s'" % key)
	t.near(float(ledger["debt"]["share"]), float(economy["debt"]), 1e-12, "the ledger's debt share is the one the header shows")
	t.near(float(ledger["stance"]["natural_unemployment"]), state.country.economy.natural_unemployment, 1e-12, "natural unemployment is the engine's")
	t.near(float(ledger["stance"]["fiscal_impulse"]), state.country.economy.fiscal_impulse, 1e-12, "the fiscal impulse is the engine's")


func _test_sectors_are_the_engines_sectors(t) -> void:
	var state := _government()
	var econ := state.country.economy
	var rows: Array = _ledger(state)["sectors"]
	t.equal(rows.size(), econ.sectors.size(), "one row for each sector")
	var share := 0.0
	var jobs := 0.0
	for row: Dictionary in rows:
		var sector := econ.sector_by_id(String(row["id"]))
		t.truth(sector != null, "%s is a sector of the economy" % row["id"])
		t.equal(row["name"], sector.name, "%s keeps its name" % row["id"])
		t.near(float(row["share"]), sector.gdp_share, 1e-12, "%s share of the economy" % row["id"])
		t.near(float(row["growth"]), sector.growth_rate, 1e-12, "%s growth" % row["id"])
		t.near(float(row["jobs"]), sector.employment_share, 1e-12, "%s share of jobs" % row["id"])
		share += float(row["share"])
		jobs += float(row["jobs"])
		var ids: Array = (row["parties"] as Array).map(func(p: Dictionary) -> String: return String(p["id"]))
		t.equal(ids, Array(sector.aligned_faction_ids), "%s names the parties it strengthens" % row["id"])
		for party: Dictionary in row["parties"]:
			t.truth(String(party["name"]) != "" and String(party["short_name"]) != "", "%s has a name to show" % party["id"])
	t.near(share, 1.0, 1e-6, "the shares of the economy add up to the whole")
	t.near(jobs, 1.0, 1e-6, "the shares of jobs add up to the whole")
	# A party that is not in the country is left out, as the simulation leaves it out.
	econ.sectors[0].aligned_faction_ids.append("no_such_party")
	var named := (_ledger(state)["sectors"][0]["parties"] as Array).map(func(p: Dictionary) -> String: return String(p["id"]))
	t.truth(not named.has("no_such_party"), "an unknown party is not listed")
	t.equal(named.size(), econ.sectors[0].aligned_faction_ids.size() - 1, "the known parties still are")


## The pull the ledger names is what the next monthly update does to each party's power,
## whether the sector grows or shrinks.
func _test_a_sector_moves_its_party_by_the_pull_shown(t) -> void:
	for growth in [0.04, -0.05]:
		var state := _government()
		var econ := state.country.economy
		econ.sectors[0].growth_rate = growth
		var expected := {}
		for row: Dictionary in _ledger(state)["sectors"]:
			for party: Dictionary in row["parties"]:
				expected[party["id"]] = float(expected.get(party["id"], 0.0)) + float(party["pull"])
		var before := {}
		for faction in state.country.factions:
			before[faction.id] = faction.power
		t.truth(expected.size() > 0, "some party answers to a sector")
		EconomySim._update_sectors(state)
		for faction in state.country.factions:
			if not expected.has(faction.id):
				t.near(faction.power, float(before[faction.id]), 1e-12, "%s answers to no sector and stays put" % faction.id)
				continue
			var at_edge: bool = float(before[faction.id]) + float(expected[faction.id]) <= 0.0 or float(before[faction.id]) + float(expected[faction.id]) >= 1.0
			t.truth(not at_edge, "%s starts clear of the limits, so the pull is not clipped" % faction.id)
			t.near(faction.power - float(before[faction.id]), float(expected[faction.id]), 1e-9, "%s moves by the pull shown (growth %+.2f)" % [faction.id, growth])
		var first: Dictionary = (_ledger(state)["sectors"] as Array)[0]
		for party: Dictionary in first["parties"]:
			t.truth((float(party["pull"]) > 0.0) == (growth > 0.0), "a sector growing %+.2f pulls its parties the same way" % growth)


func _test_the_market_rate_and_what_the_state_pays(t) -> void:
	var state := _government()
	var econ := state.country.economy
	# Low debt and calm prices: only the base rate.
	econ.public_debt_pct = 0.30
	econ.inflation = 0.03
	var calm: Dictionary = _ledger(state)["debt"]
	t.near(float(calm["rate_parts"]["debt"]), 0.0, 1e-12, "debt below the line adds nothing")
	t.near(float(calm["rate_parts"]["inflation"]), 0.0, 1e-12, "inflation below its line adds nothing")
	t.near(float(calm["market_rate"]), econ.market_interest_rate(), 1e-12, "the market rate is the engine's")
	t.near(float(calm["market_rate"]), float(calm["rate_parts"]["base"]), 1e-12, "with no premium the market asks the base rate")
	# Heavy debt and rising prices: each adds its premium, and the parts make the rate.
	econ.public_debt_pct = 1.20
	econ.inflation = 0.12
	var heavy: Dictionary = _ledger(state)["debt"]
	t.truth(float(heavy["rate_parts"]["debt"]) > 0.0, "debt above the line adds a premium")
	t.truth(float(heavy["rate_parts"]["inflation"]) > 0.0, "inflation above its line adds a premium")
	t.near(float(heavy["market_rate"]), float(heavy["rate_parts"]["base"]) + float(heavy["rate_parts"]["debt"]) + float(heavy["rate_parts"]["inflation"]), 1e-12, "the parts add up to the rate")
	t.truth(float(heavy["market_rate"]) > float(calm["market_rate"]), "worse books cost more to borrow against")
	t.truth(float(heavy["debt_line"]) < float(heavy["share"]), "the debt is over the line the premium starts at")
	# The market's rate has a ceiling: past it the parts still show what was asked.
	econ.public_debt_pct = 4.0
	econ.inflation = 0.60
	var runaway: Dictionary = _ledger(state)["debt"]
	t.truth(float(runaway["market_rate"]) < float(runaway["rate_parts"]["base"]) + float(runaway["rate_parts"]["debt"]) + float(runaway["rate_parts"]["inflation"]), "the ceiling holds the rate under its parts")
	t.near(float(runaway["market_rate"]), econ.market_interest_rate(), 1e-12, "and it is still the engine's rate")
	# What the state pays is its own figure, repricing toward the market's, and the year's bill is the engine's.
	econ.effective_interest_rate = 0.021
	econ.debt_service = econ.interest_bill()
	var paid: Dictionary = _ledger(state)["debt"]
	t.near(float(paid["paid_rate"]), 0.021, 1e-12, "the rate paid is the rate being paid")
	t.near(float(paid["service"]), econ.interest_bill(), 1e-9, "the year's service is the debt times that rate")
	t.near(float(paid["amount"]), econ.public_debt, 1e-9, "the amount owed")


func _test_workforce_skill(t) -> void:
	var state := _government()
	var econ := state.country.economy
	econ.workforce_quality = EconomySim.BASE_WORKFORCE_QUALITY
	var level: Dictionary = _ledger(state)["workforce"]
	t.near(float(level["growth_effect"]), 0.0, 1e-12, "skill at the baseline adds no growth")
	t.near(float(level["rate_shift"]), 0.0, 1e-12, "skill at the baseline leaves the natural rate alone")
	var natural_level := EconomySim.natural_unemployment_for(state)
	econ.workforce_quality = 0.8
	var skilled: Dictionary = _ledger(state)["workforce"]
	t.near(float(skilled["skill"]), 0.8, 1e-12, "the skill shown is the workforce's")
	t.truth(float(skilled["growth_effect"]) > 0.0, "a skilled workforce adds growth")
	t.truth(float(skilled["rate_shift"]) < 0.0, "a skilled workforce lowers the natural rate")
	t.near(EconomySim.natural_unemployment_for(state) - natural_level, float(skilled["rate_shift"]), 1e-12, "the shift is what the labour market uses")
	econ.workforce_quality = 0.2
	var unskilled: Dictionary = _ledger(state)["workforce"]
	t.truth(float(unskilled["growth_effect"]) < 0.0, "an unskilled workforce takes growth away")
	t.truth(float(unskilled["rate_shift"]) > 0.0, "an unskilled workforce raises the natural rate")


func _test_cabinet_risk_drags_what_reaches_people(t) -> void:
	var state := _government()
	for m in state.ministers:
		m.ambition = 0.0
	var calm: Dictionary = _ledger(state)["delivery"]
	t.equal(int(calm["threats"]), 0, "no minister is a threat")
	t.equal(int(calm["ministers"]), state.ministers.size(), "every minister is counted")
	t.near(float(calm["cabinet_risk"]), 0.0, 1e-12, "no cabinet risk")
	t.near(float(calm["cabinet_risk_drag"]), 0.0, 1e-12, "so no drag on the institutions")
	t.near(float(calm["dampener"]), EconomySim._implementation_ceiling_for(state, ""), 1e-12, "the dampener is the ceiling the laws are held under")
	t.near(float(calm["capacity"]), state.country.bureaucratic_capacity, 1e-12, "capacity is the country's")
	t.near(float(calm["stability"]), state.stability_value, 1e-12, "stability is the country's")

	var risky := 2
	for i in range(risky):
		state.ministers[i].ambition = 1.0
		state.ministers[i].loyalty = 0.0
		state.ministers[i].trait_id = ""
	var risk: Dictionary = _ledger(state)["delivery"]
	t.equal(int(risk["threats"]), risky, "two ministers are a threat")
	t.near(float(risk["cabinet_risk"]), float(risky) / float(state.ministers.size()), 1e-12, "the cabinet risk is their share of it")
	t.near(float(risk["cabinet_risk_drag"]), float(risk["cabinet_risk"]) * EconomySim.CABINET_RISK_DRAG, 1e-12, "the drag is taken off capacity")
	t.truth(float(risk["health"]) < float(calm["health"]), "the drag lowers the institutions' health")
	t.truth(float(risk["dampener"]) < float(calm["dampener"]), "and with it what they let through")
	t.near(float(risk["dampener"]), EconomySim._implementation_ceiling_for(state, ""), 1e-12, "still the ceiling the laws are held under")
	var quality_before := {}
	for row: Dictionary in calm["ministries"]:
		quality_before[row["portfolio"]] = float(row["ceiling"])
	t.truth(not (risk["ministries"] as Array).is_empty(), "every ministry has a row")
	for row: Dictionary in risk["ministries"]:
		var portfolio := String(row["portfolio"])
		t.near(float(row["ceiling"]), EconomySim._implementation_ceiling_for(state, portfolio), 1e-12, "%s ceiling" % portfolio)
		t.near(float(row["delivered"]), EconomySim._implementation_quality_for(state, portfolio), 1e-12, "%s delivered" % portfolio)
		t.near(float(row["delivered"]), float(row["ceiling"]) * float(row["minister_quality"]), 1e-9, "%s delivers its ceiling times its minister's quality" % portfolio)
		t.near(float(row["delivery"]), (state.ministries[portfolio] as MinistryState).delivery, 1e-12, "%s delivery is the ministry's" % portfolio)
		t.truth(float(row["ceiling"]) < float(quality_before[portfolio]), "%s ceiling fell with the cabinet risk" % portfolio)
		t.equal(row["name"], PortfolioName.of(portfolio), "%s is spelled as the rest of the game spells it" % portfolio)


func _test_a_vacant_ministry_and_the_opposition(t) -> void:
	var state := _government()
	var rows: Array = _ledger(state)["delivery"]["ministries"]
	var held: Dictionary = rows.filter(func(r: Dictionary) -> bool: return String(r["minister"]) != "")[0]
	t.truth(String(held["minister"]) != "", "a ministry with a minister names them")
	for m in state.ministers.duplicate():
		if m.portfolio == String(held["portfolio"]):
			state.ministers.erase(m)
	for row: Dictionary in _ledger(state)["delivery"]["ministries"]:
		if String(row["portfolio"]) == String(held["portfolio"]):
			t.equal(String(row["minister"]), "", "a vacant ministry names nobody")
			t.near(float(row["minister_quality"]), EconomySim.VACANT_MINISTER_QUALITY, 1e-12, "and delivers at the vacancy's quality")
	# The ledger alone: later parts of the snapshot make the ministries themselves.
	var fresh := Polls._state("opposition", 5)
	var listed: Array = EconomyLedger.read_model(fresh)["delivery"]["ministries"]
	t.equal(listed.size(), MinistriesSim.CORE_PORTFOLIOS.size(), "a new opposition campaign lists every ministry before its first month")
	t.truth(fresh.ministries.is_empty(), "and the ledger itself creates none")
	var opposition := Polls._state("opposition", 5)
	NativeGameScript.next_month(opposition)
	var delivery: Dictionary = _ledger(opposition)["delivery"]
	t.equal((delivery["ministries"] as Array).size(), opposition.ministries.size(), "an opposition player reads the same ledger")
	t.near(float(delivery["dampener"]), EconomySim._implementation_ceiling_for(opposition, ""), 1e-12, "with the same ceiling")


func _test_nothing_to_read(t) -> void:
	t.equal(EconomyLedger.read_model(null), {}, "no state, no ledger")
	t.equal(EconomyLedger.read_model(GameState.new()), {}, "no country, no ledger")
