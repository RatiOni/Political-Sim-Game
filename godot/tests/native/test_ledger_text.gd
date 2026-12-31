extends SceneTree

## The Treasury ledger's words (Awaiting 10a): what each section says and what its hovers name,
## with both sides of every branch (growing, shrinking, steady; below, at and above the market rate;
## above, at and below the usual skill; a post filled and a post empty). Figures are read from the
## ledger, never worked out: the last test feeds it numbers the engine would never write.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/ledger_fixture.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_nothing_to_show(t)
	_test_the_sections_and_their_order(t)
	_test_sectors(t)
	_test_debt(t)
	_test_workforce_and_what_moves_growth_and_jobs(t)
	_test_delivery(t)
	_test_ministries(t)
	_test_figures_are_read_not_worked_out(t)
	_test_hovers_fit_the_window(t)
	quit(t.finish())


static func _money(value: Variant) -> String:
	return "$%d" % int(round(float(value)))


static func _sections(economy: Dictionary) -> Array:
	return LedgerText.sections(economy, _money)


static func _section(sections: Array, id: String) -> Dictionary:
	for section: Dictionary in sections:
		if section["id"] == id:
			return section
	return {}


## The row whose first cell is `label` (rows are labelled in capitals).
static func _row(section: Dictionary, label: String) -> Dictionary:
	for row: Dictionary in section.get("rows", []):
		if String(row["cells"][0]).to_lower() == label:
			return row
	return {}


static func _economy_with(edit: Callable) -> Dictionary:
	var economy: Dictionary = Fixture.economy()
	edit.call(economy["figures"], economy)
	return economy


func _test_nothing_to_show(t) -> void:
	t.equal(_sections({}), [], "no economy, no ledger")
	t.equal(_sections({"growth": 0.02}), [], "an economy from before the ledger shows nothing")
	t.equal(_sections({"figures": {}}), [], "an empty ledger shows nothing")
	var only_debt := _sections({"figures": {"debt": Fixture.ledger()["debt"]}})
	t.equal(only_debt.map(func(s: Dictionary) -> String: return s["id"]), ["debt"], "a ledger with one part shows that part and no empty sections")


func _test_the_sections_and_their_order(t) -> void:
	var sections := _sections(Fixture.economy())
	t.equal(sections.map(func(s: Dictionary) -> String: return s["id"]),
		["sectors", "debt", "workforce", "underlying", "delivery", "ministries"], "six sections in the listed order")
	for section: Dictionary in sections:
		var columns: Array = section["columns"]
		for row: Dictionary in section["rows"]:
			t.equal((row["cells"] as Array).size(), columns.size(), "%s: every row has a cell for each column" % section["id"])
			t.truth(String(row["hover"]) != "", "%s: every row carries a hover (%s)" % [section["id"], row["cells"][0]])
	t.equal(_sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void: l["delivery"]["ministries"] = [])).size(), 5, "no ministries, no ministries table")


func _test_sectors(t) -> void:
	var sectors := _section(_sections(Fixture.economy()), "sectors")
	t.equal((sectors["rows"] as Array).size(), 5, "one row for each sector")
	t.equal(_row(sectors, "industry")["cells"], ["Industry", "32.0%", "+1.8%", "27.0%", "Conservatives"], "a growing sector: share, growth, jobs, the party it strengthens")
	t.equal(_row(sectors, "agriculture")["cells"][2], "-0.4%", "a shrinking sector shows its sign")
	t.equal(_row(sectors, "public sector")["cells"][2], "0.0%", "a steady sector shows no sign")
	t.equal(_row(sectors, "public sector")["cells"][4], "Social Democrats, Workers' Front", "two parties are both named")
	t.equal(_row(sectors, "mining")["cells"][4], "—", "a sector no party rides on says so")
	var growing: String = _row(sectors, "industry")["hover"]
	t.truth(growing.contains("growing 1.8% a year underneath") and growing.contains("adds to the power"), "a growing sector adds to the power of its party")
	t.truth(growing.contains("+0.03 points  National Conservatives (power now 70%)"), "the hover gives the pull a month and the party's power")
	t.truth(growing.contains("sets what it costs to lobby it and how heavily its loyalty\ncounts in public approval"), "and what power is for")
	var shrinking: String = _row(sectors, "agriculture")["hover"]
	t.truth(shrinking.contains("shrinking 0.4% a year underneath") and shrinking.contains("takes from the power"), "a shrinking sector takes from the power of its party")
	t.truth(shrinking.contains("-0.01 points  Agrarian Union"), "with the sign of the pull")
	var steady: String = _row(sectors, "public sector")["hover"]
	t.truth(steady.contains("holding steady") and steady.contains("At no growth it moves no party's power."), "a steady sector moves no one")
	t.truth(not steady.contains("adds to") and not steady.contains("takes from"), "and does not claim to")
	var bare: String = _row(sectors, "mining")["hover"]
	t.truth(bare.contains("No party's power rides on it.") and not bare.contains("adds to"), "a sector with no party says so")


func _test_debt(t) -> void:
	var debt := _section(_sections(Fixture.economy()), "debt")
	t.equal(debt["rows"].map(func(r: Dictionary) -> String: return r["cells"][0]),
		["Owed", "Market rate", "Rate paid", "Interest this year"], "the debt, what lenders ask, what the state pays, the bill")
	t.equal(_row(debt, "owed")["cells"][1], "$8200 M · 64% of output", "the debt goes through the desk's own money format")
	t.equal(_row(debt, "interest this year")["cells"][1], "$418 M", "and so does the interest bill")
	t.equal(_row(debt, "market rate")["cells"][1], "4.5%", "the market rate")
	var market: String = _row(debt, "market rate")["hover"]
	t.truth(market.contains("+4.5%  base rate") and market.contains("0.0%  premium for debt above 80% of output")
		and market.contains("0.0%  premium for inflation above 6%"), "the market rate is shown in its three parts, with the lines the premiums start at")
	t.truth(market.ends_with("Together: 4.5%."), "and the parts add up to it")
	var held := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void:
		l["debt"]["rate_parts"] = {"base": 0.05, "debt": 0.18, "inflation": 0.08}
		l["debt"]["market_rate"] = 0.20))
	var held_hover: String = _row(_section(held, "debt"), "market rate")["hover"]
	t.truth(held_hover.contains("Together that is 31.0%, and the rate is held at 20.0%."), "when the parts add up past the ceiling the rate is said to be held")
	t.truth(not held_hover.contains("Together:"), "and does not claim they add up")
	t.truth(String(_row(debt, "rate paid")["hover"]).contains("0.4 points below the market rate, and rising toward it."), "paying less than the market: below, rising")
	var at := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void: l["debt"]["paid_rate"] = 0.045))
	t.truth(String(_row(_section(at, "debt"), "rate paid")["hover"]).contains("It is at the market rate now."), "paying the market rate: at it")
	var above := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void: l["debt"]["paid_rate"] = 0.05))
	var above_hover: String = _row(_section(above, "debt"), "rate paid")["hover"]
	t.truth(above_hover.contains("0.5 points above the market rate, and falling toward it.") and not above_hover.contains("below"), "paying more than the market: above, falling")
	t.truth(String(_row(debt, "interest this year")["hover"]).replace("\n", " ").contains("paid before any department"), "the bill's hover says it comes first")


func _test_workforce_and_what_moves_growth_and_jobs(t) -> void:
	var sections := _sections(Fixture.economy())
	var workforce := _section(sections, "workforce")
	t.equal(_row(workforce, "skill")["cells"][1], "56%", "skill")
	t.equal(_row(workforce, "adds to yearly growth")["cells"][1], "+0.2 points", "what skill adds to growth, in points")
	t.equal(_row(workforce, "adds to natural unemployment")["cells"][1], "-0.7 points", "what it does to natural unemployment")
	t.truth(String(_row(workforce, "skill")["hover"]).contains("above the usual level of 50%"), "above the usual skill")
	var low := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void: l["workforce"]["skill"] = 0.4))
	t.truth(String(_row(_section(low, "workforce"), "skill")["hover"]).contains("below the usual level of 50%"), "below the usual skill")
	var usual := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void: l["workforce"]["skill"] = 0.5))
	t.truth(String(_row(_section(usual, "workforce"), "skill")["hover"]).contains("at the usual level of 50%"), "at the usual skill")
	var tiny := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void: l["workforce"]["rate_shift"] = -0.00001))
	t.equal(_row(_section(tiny, "workforce"), "adds to natural unemployment")["cells"][1], "0.0 points", "a nothing is not -0.0")
	var underlying := _section(sections, "underlying")
	t.equal(_row(underlying, "fiscal impulse")["cells"][1], "+0.6 points", "the fiscal impulse")
	t.equal(_row(underlying, "natural unemployment")["cells"][1], "7.9%", "natural unemployment")
	t.truth(String(_row(underlying, "natural unemployment")["hover"]).contains("It is 11.2% now, 3.3 points above it."), "unemployment above its natural rate")
	var below := _sections(_economy_with(func(_l: Dictionary, e: Dictionary) -> void: e["unemployment"] = 0.05))
	t.truth(String(_row(_section(below, "underlying"), "natural unemployment")["hover"]).contains("2.9 points below it."), "and below it")
	var level := _sections(_economy_with(func(_l: Dictionary, e: Dictionary) -> void: e["unemployment"] = 0.079))
	t.truth(String(_row(_section(level, "underlying"), "natural unemployment")["hover"]).contains("at that level."), "and at it")
	var unknown := _sections(_economy_with(func(_l: Dictionary, e: Dictionary) -> void: e.erase("unemployment")))
	t.truth(not String(_row(_section(unknown, "underlying"), "natural unemployment")["hover"]).contains("now"), "without the economy's own figure the hover does not guess it")


func _test_delivery(t) -> void:
	var delivery := _section(_sections(Fixture.economy()), "delivery")
	t.equal(delivery["rows"].map(func(r: Dictionary) -> String: return r["cells"][0]),
		["State capacity", "Cabinet risk", "Drag on capacity", "Stability", "Institutional health", "Institutions let through"], "the delivery breakdown, top to bottom")
	t.equal(_row(delivery, "state capacity")["cells"][1], "61%", "capacity")
	t.equal(_row(delivery, "cabinet risk")["cells"][1], "2 of 8 ministers", "the cabinet risk is counted in ministers")
	t.equal(_row(delivery, "drag on capacity")["cells"][1], "-7.5 points", "the drag is named and signed")
	t.equal(_row(delivery, "institutional health")["cells"][1], "54%", "health")
	t.equal(_row(delivery, "institutions let through")["cells"][1], "77%", "what the institutions let through")
	var health: String = _row(delivery, "institutional health")["hover"]
	t.truth(health.contains("61%  state capacity") and health.contains("-7.5 points  drag from ministers who are a threat (2 of 8)")
		and health.contains("55%  stability"), "health is shown as its three parts")
	t.truth(String(_row(delivery, "cabinet risk")["hover"]).contains("2 of 8 ministers are a threat to the government"), "the risk hover names the count")
	var empty := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void:
		l["delivery"]["ministers"] = 0
		l["delivery"]["threats"] = 0
		l["delivery"]["cabinet_risk"] = 0.0
		l["delivery"]["cabinet_risk_drag"] = 0.0))
	var bare := _section(empty, "delivery")
	t.equal(_row(bare, "cabinet risk")["cells"][1], "no cabinet", "no ministers, no cabinet")
	t.equal(_row(bare, "drag on capacity")["cells"][1], "0.0 points", "and no drag")
	t.truth(String(_row(bare, "cabinet risk")["hover"]).contains("There is no cabinet to carry a risk."), "the hover says why")
	t.truth(not String(_row(bare, "institutional health")["hover"]).contains("(0 of 0)"), "and health does not quote 0 of 0")


func _test_ministries(t) -> void:
	var ministries := _section(_sections(Fixture.economy()), "ministries")
	t.equal((ministries["rows"] as Array).size(), 3, "one row for each ministry")
	t.equal(_row(ministries, "finance")["cells"], ["Finance", "Dorin Vasca", "67%", "54%"], "a ministry: its minister, its ceiling, what reaches people")
	t.equal(_row(ministries, "health")["cells"], ["Health", "vacant", "56%", "20%"], "an empty post says so")
	var filled: String = _row(ministries, "finance")["hover"]
	t.truth(filled.contains("Delivery at Finance is 71%") and filled.contains("carry out 87% of what a law asks")
		and filled.contains("The institutions let 77% of that through: at best 67% of a law reaches people."), "the chain from the ministry to the institutions")
	t.truth(filled.contains("Dorin Vasca delivers 80% of the ceiling (competence, weighted by loyalty): 54% reaches people."), "to the minister")
	var vacant: String = _row(ministries, "health")["hover"]
	t.truth(vacant.contains("No minister holds this post, and a vacant post delivers 35% of the ceiling: 20% reaches people."), "or to the empty post")
	t.truth(not vacant.contains("competence"), "which has no competence to name")


## Plain hovers do not wrap, so no line of one may outrun a 1280x720 window.
func _test_hovers_fit_the_window(t) -> void:
	var lines: Array = []
	for economy: Dictionary in [Fixture.economy(), _economy_with(func(l: Dictionary, _e: Dictionary) -> void:
			l["debt"]["paid_rate"] = 0.05
			l["delivery"]["ministers"] = 0
			l["delivery"]["threats"] = 0)]:
		for section: Dictionary in _sections(economy):
			for part: Dictionary in (section["columns"] as Array) + (section["rows"] as Array):
				lines.append_array(String(part["hover"]).split("\n"))
	var long: Array = lines.filter(func(line: String) -> bool: return line.length() > 100)
	t.truth(not lines.is_empty() and long.is_empty(), "no hover line over 100 characters (%s)" % [long])


## The text reads the ledger and does no arithmetic of its own: a ledger the engine would never write is shown as written.
func _test_figures_are_read_not_worked_out(t) -> void:
	var odd := _sections(_economy_with(func(l: Dictionary, _e: Dictionary) -> void:
		l["delivery"]["health"] = 0.9
		l["delivery"]["dampener"] = 0.1
		l["delivery"]["ministries"][0]["delivered"] = 0.99
		l["debt"]["service"] = 999.0
		l["sectors"][0]["share"] = 0.5))
	var delivery := _section(odd, "delivery")
	t.equal(_row(delivery, "institutional health")["cells"][1], "90%", "health is the ledger's, not rebuilt from capacity and stability")
	t.equal(_row(delivery, "institutions let through")["cells"][1], "10%", "so is what the institutions let through")
	t.equal(_row(_section(odd, "ministries"), "finance")["cells"][3], "99%", "and what a ministry delivers")
	t.equal(_row(_section(odd, "debt"), "interest this year")["cells"][1], "$999 M", "and the interest bill")
	t.equal(_row(_section(odd, "sectors"), "industry")["cells"][1], "50.0%", "and a sector's share")
