extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")


## No power has a pull on either party, so opening a crisis announces no backers.
static func _calm(state: GameState, ids: Array) -> void:
	for id in ids:
		state.foreign.influence[id] = {"concert": 0.0, "columbria": 0.0, "krasova": 0.0, "hanlin": 0.0}
	for power in SphereSim.POWERS:
		var lead := PowerSim.lead_of(state, power)
		for id in ids:
			(lead.relations[id] as Country.BilateralRelation).score = 0.0


func _pairs(state: GameState) -> Array:
	return WorldCrisisSim.candidates(state).map(func(p: Array) -> String: return "%s|%s" % [p[0].id, p[1].id])


func _test_candidates_are_feuds_between_states_that_are_not_powers(t) -> void:
	var state := Fixture.state()
	t.equal(_pairs(state), [], "no feud, no candidate")
	Fixture.feud(state, "marisca", "drevnia")
	Fixture.feud(state, "krasova", "valcourt")
	Fixture.feud(state, "ardenia", "krasova")
	Fixture.feud(state, "haravan", "columbria")
	t.equal(_pairs(state), ["drevnia|marisca"], "only the feud between two smaller states counts, not power pairs or Ardenia's")
	state.world_country("marisca").in_civil_war = true
	t.equal(_pairs(state), [], "a state in civil war is not a party")
	state.world_country("marisca").in_civil_war = false
	state.world_arcs["drevnia|marisca"] = "axis"
	t.equal(_pairs(state), [], "only a feud counts, not an axis")


func _test_a_standing_feud_opens_a_crisis_in_time_without_the_stream(t) -> void:
	var state := Fixture.state()
	Fixture.feud(state, "drevnia", "marisca")
	var rng_before := state.rng.to_dict()
	var early := 0
	var opened := -1
	for i in range(200):
		state.turn = WorldCrisisSim.FIRST_TURN + i
		WorldCrisisSim.monthly(state)
		if i == 0 and not state.foreign.crises.is_empty():
			early += 1
		if not state.foreign.crises.is_empty():
			opened = i
			break
	t.equal(early, 0, "nothing opens on the first month")
	t.truth(opened > 3 and opened < 120, "a feud opens a crisis in time (month %d)" % opened)
	t.equal(state.rng.to_dict(), rng_before, "and draws nothing from the campaign stream")
	var row: Dictionary = state.foreign.crises[0]
	t.truth(String(row["kind"]) in ["border", "trade"], "it starts as a border crisis or a trade war")
	t.equal(row["a"], "drevnia", "the more aggressive state, a revanchist, is side a")
	t.equal(row["b"], "marisca", "and the other is side b")
	t.equal(state.foreign.crisis_seq, 1, "the count moves")
	t.equal(Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("crisis") or e.contains("crises")), [], "and the state stays valid")


func _test_the_same_state_opens_the_same_crisis(t) -> void:
	var seen: Array = []
	for _i in range(2):
		var state := Fixture.state()
		Fixture.feud(state, "drevnia", "marisca")
		for i in range(200):
			state.turn = WorldCrisisSim.FIRST_TURN + i
			WorldCrisisSim.monthly(state)
			if not state.foreign.crises.is_empty():
				break
		seen.append([state.turn, state.foreign.crises[0]["kind"]])
	t.equal(seen[0], seen[1], "a replay opens the same crisis in the same month")


func _test_a_neighbouring_pair_can_have_a_border_crisis_others_only_a_trade_war(t) -> void:
	var state := Fixture.state()
	# A real land border (review S13 corrected the lists to the map; Marisca is an island).
	t.truth(WorldCrisisSim.neighbours("drevnia", "selenne") and WorldCrisisSim.neighbours("selenne", "drevnia"), "the neighbour lists are read either way round")
	t.truth(not WorldCrisisSim.neighbours("solheim", "ulgar"), "Solheim and Ulgar share no border")
	var notes: Array[String] = []
	var far := WorldCrisisSim.open(state, state.world_country("solheim"), state.world_country("ulgar"), notes)
	t.equal(far["kind"], "trade", "a pair with no border can only fall into a trade war")
	state.foreign.crises.clear()
	var kinds := {}
	for turn in range(1, 40):
		state.turn = turn
		kinds[WorldCrisisSim.open(state, state.world_country("drevnia"), state.world_country("selenne"), notes)["kind"]] = true
		state.foreign.crises.clear()
	t.truth(kinds.has("border") and kinds.has("trade"), "neighbours get both, by the roll")


func _test_opening_speaks_and_costs(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	var drevnia := state.world_country("drevnia")
	var marisca := state.world_country("marisca")
	var notes: Array[String] = []
	var stability := [drevnia.stability, marisca.stability]
	var row := WorldCrisisSim.open(state, drevnia, marisca, notes, "border")
	t.equal(notes.size(), 1, "one wire line")
	t.truth(notes[0].contains("Drevnia") and notes[0].contains("Marisca"), "that names both (%s)" % notes[0])
	var news: Dictionary = state.monthly_news[-1]
	t.equal(news["key"], "world_crisis_border", "it is on the front page's list")
	t.truth(String(news["fields"]["statement"]) != "" and String(news["fields"]["speaker"]) != "" and not (news["fields"]["portrait"] as Dictionary).is_empty(), "with a leader's statement, a name and a face")
	t.truth(Agenda.world_lines(state).any(func(l: String) -> bool: return l.begins_with(String(news["fields"]["speaker"]))), "and both leaders' quotes on the wire")
	t.equal(row["voiced"], ["statement", "wire"], "the row records that it was voiced")
	t.equal(row["last_statement"]["speaker"], news["fields"]["speaker"], "and who spoke")
	t.equal([drevnia.stability, marisca.stability], stability, "a border crisis costs no stability yet")
	state.foreign.crises.clear()
	var ab: Country.BilateralRelation = drevnia.relations["marisca"]
	ab.trade_volume = 800.0
	(marisca.relations["drevnia"] as Country.BilateralRelation).trade_volume = 800.0
	WorldCrisisSim.open(state, drevnia, marisca, notes, "trade")
	t.near(ab.trade_volume, 400.0, 1e-9, "a trade war halves the trade between them")
	t.near((marisca.relations["drevnia"] as Country.BilateralRelation).trade_volume, 400.0, 1e-9, "on both sides of the ledger")
	t.near(drevnia.stability, stability[0] - 0.01, 1e-9, "and costs each a point of stability")


func _test_the_gates(t) -> void:
	var state := Fixture.state()
	Fixture.feud(state, "drevnia", "marisca")
	Fixture.feud(state, "haravan", "turaz")
	Fixture.feud(state, "ilmar", "ozmara")
	Fixture.feud(state, "solheim", "terand")
	Fixture.feud(state, "qadir", "solheim")
	for key in ["drevnia|marisca", "haravan|turaz", "ilmar|ozmara", "solheim|terand", "qadir|solheim"]:
		state.foreign.crisis_heat[key] = 0.999
	state.turn = WorldCrisisSim.FIRST_TURN - 1
	WorldCrisisSim.monthly(state)
	t.equal(state.foreign.crises.size(), 0, "nothing opens before the sixth month")
	state.turn = WorldCrisisSim.FIRST_TURN
	WorldCrisisSim.monthly(state)
	t.equal(state.foreign.crises.size(), 3, "at most three are open at once")
	var parties := {}
	for row in state.foreign.crises:
		parties[row["a"]] = true
		parties[row["b"]] = true
	t.equal(parties.size(), 6, "no country is in two crises")
	t.equal(state.foreign.crisis_heat["qadir|solheim"], 1.0, "a pair held back keeps its heat at the ceiling")
	state.foreign.crises.clear()
	state.foreign.crisis_cooled["drevnia|marisca"] = state.turn - 3
	state.foreign.crisis_heat["drevnia|marisca"] = 0.999
	state.turn += 1
	WorldCrisisSim.monthly(state)
	t.truth(not state.foreign.crises.any(func(r: Dictionary) -> bool: return r["a"] == "drevnia"), "a pair that just had one cools for a year")
	state.foreign.crises.clear()
	state.turn += WorldCrisisSim.COOLDOWN_MONTHS
	WorldCrisisSim.monthly(state)
	t.truth(state.foreign.crises.any(func(r: Dictionary) -> bool: return r["a"] == "drevnia"), "and then may start again")


static func _lean(state: GameState, id: String, shares: Dictionary) -> void:
	var all := {"concert": 0.0, "columbria": 0.0, "krasova": 0.0, "hanlin": 0.0}
	all.merge(shares, true)
	state.foreign.influence[id] = all


## One month's heat on ilmar|ozmara from zero, with the two states leaning as given.
static func _month_heat(ilmar: Dictionary, ozmara: Dictionary, cooled: bool) -> float:
	var state := Fixture.state()
	Fixture.feud(state, "ilmar", "ozmara")
	_lean(state, "ilmar", ilmar)
	_lean(state, "ozmara", ozmara)
	state.foreign.crisis_heat["ilmar|ozmara"] = 0.0
	state.turn = WorldCrisisSim.FIRST_TURN + WorldCrisisSim.COOLDOWN_MONTHS
	if cooled:
		state.foreign.crisis_cooled["ilmar|ozmara"] = 0
	WorldCrisisSim.monthly(state)
	return float(state.foreign.crisis_heat["ilmar|ozmara"])


func _test_a_proxy_pair_boils_sooner_the_first_time(t) -> void:
	var state := Fixture.state()
	var ilmar := state.world_country("ilmar")
	var ozmara := state.world_country("ozmara")
	var hanlin := {"hanlin": 0.7}
	var columbria := {"columbria": 0.7}
	var split := {"krasova": 0.4, "hanlin": 0.35}
	_lean(state, "ilmar", hanlin)
	_lean(state, "ozmara", columbria)
	t.truth(WorldCrisisSim.is_proxy(state, ilmar, ozmara), "clients of two different powers are a proxy pair")
	_lean(state, "ilmar", split)
	t.truth(WorldCrisisSim.is_proxy(state, ilmar, ozmara), "so is a state contested between two others against a third's client")
	_lean(state, "ozmara", {"hanlin": 0.7})
	t.truth(not WorldCrisisSim.is_proxy(state, ilmar, ozmara), "not when one side's contest includes the other's power")
	_lean(state, "ilmar", hanlin)
	t.truth(not WorldCrisisSim.is_proxy(state, ilmar, ozmara), "nor two clients of the same power")
	_lean(state, "ilmar", {})
	t.truth(not WorldCrisisSim.is_proxy(state, ilmar, ozmara), "nor a pair where one side leans to no power")
	var proxy := _month_heat(hanlin, columbria, false)
	var same := _month_heat(hanlin, hanlin, false)
	var loose := _month_heat({}, columbria, false)
	t.near(proxy - same, WorldCrisisSim.PROXY_HEAT, 1e-9, "a proxy pair gains the extra heat")
	t.near(loose, same, 1e-9, "a same-camp pair and an unaligned one gain the same, without it")
	t.near(_month_heat(hanlin, columbria, true), same, 1e-9, "after its first crisis a proxy pair heats at the plain rate")


func _test_the_close_runs_it(t) -> void:
	var state := Fixture.state()
	Fixture.feud(state, "drevnia", "marisca")
	state.foreign.crisis_heat["drevnia|marisca"] = 0.999
	state.turn = 10
	ForeignSim.monthly(state)
	t.equal(state.foreign.crises.size(), 1, "ForeignSim's monthly step starts crises")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_candidates_are_feuds_between_states_that_are_not_powers(t)
	_test_a_standing_feud_opens_a_crisis_in_time_without_the_stream(t)
	_test_the_same_state_opens_the_same_crisis(t)
	_test_a_neighbouring_pair_can_have_a_border_crisis_others_only_a_trade_war(t)
	_test_opening_speaks_and_costs(t)
	_test_the_gates(t)
	_test_a_proxy_pair_boils_sooner_the_first_time(t)
	_test_the_close_runs_it(t)
	quit(t.finish())
