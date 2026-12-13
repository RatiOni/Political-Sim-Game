extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")


## No power has a pull on either party, so nobody backs anybody.
static func _calm(state: GameState, ids: Array) -> void:
	for id in ids:
		state.foreign.influence[id] = {"concert": 0.0, "columbria": 0.0, "krasova": 0.0, "hanlin": 0.0}
	for power in SphereSim.POWERS:
		var lead := PowerSim.lead_of(state, power)
		for id in ids:
			(lead.relations[id] as Country.BilateralRelation).score = 0.0


func _test_base_is_the_balance_weight(t) -> void:
	var state := Fixture.state()
	var c := state.world_country("drevnia")
	c.economy.gdp = 16000.0
	c.stability = 0.5
	t.near(CrisisStrength.base(state, c), 16000.0 * 0.75, 1e-9, "GDP times a half plus half of stability")
	t.near(CrisisStrength.base(state, state.country), state.country.economy.gdp * (0.5 + 0.5 * state.stability_value), 1e-9, "Ardenia reads its own stability value")


func _test_backers_add_to_a_side(t) -> void:
	var state := Fixture.state()
	for id in ["drevnia", "marisca"]:
		var c := state.world_country(id)
		c.economy.gdp = 10000.0
		c.stability = 0.6
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	var own := CrisisStrength.base(state, state.world_country("drevnia"))
	row["backs"] = {}
	t.near(CrisisStrength.side_strength(state, row, "a"), own, 1e-9, "alone, a side is its own weight")
	row["backs"] = {"krasova": "a"}
	t.near(CrisisStrength.side_strength(state, row, "a"), own * (1.0 + CrisisStrength.POWER_BACK), 1e-6, "a great power adds 60%")
	t.near(CrisisStrength.side_strength(state, row, "b"), CrisisStrength.base(state, state.world_country("marisca")), 1e-9, "and the other side is unchanged")
	row["backs"] = {"krasova": "a", "hanlin": "a"}
	t.near(CrisisStrength.side_strength(state, row, "a"), own * (1.0 + 2.0 * CrisisStrength.POWER_BACK), 1e-6, "two powers add 120%")
	row["backs"] = {"kalvia": "a"}
	var kalvia := CrisisStrength.base(state, state.world_country("kalvia"))
	t.near(CrisisStrength.side_strength(state, row, "a"), own * (1.0 + minf(CrisisStrength.SMALL_BACK_CAP, CrisisStrength.SMALL_BACK * kalvia / own)), 1e-6, "a smaller state adds a quarter of its weight, capped")
	row["backs"] = {"kalvia": "a", "solheim": "a", "nordhaven": "a", "selenne": "a"}
	t.near(CrisisStrength.side_strength(state, row, "a"), own * (1.0 + CrisisStrength.SMALL_BACK_CAP), 1e-6, "however many small friends, the cap holds")
	row["backs"] = {state.country.id: "b"}
	t.truth(CrisisStrength.side_strength(state, row, "b") > CrisisStrength.base(state, state.world_country("marisca")), "Ardenia's backing counts like any state's")


func _test_the_verdict_needs_a_clear_lead(t) -> void:
	var state := Fixture.state()
	var a := state.world_country("drevnia")
	var b := state.world_country("marisca")
	a.stability = 0.6
	b.stability = 0.6
	b.economy.gdp = 10000.0
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["backs"] = {}
	a.economy.gdp = 10000.0
	t.equal(CrisisStrength.verdict(state, row)["side"], "draw", "equal sides draw")
	a.economy.gdp = 10000.0 * (CrisisStrength.DECISIVE - 0.05)
	t.equal(CrisisStrength.verdict(state, row)["side"], "draw", "just under the line is still a draw")
	a.economy.gdp = 10000.0 * (CrisisStrength.DECISIVE + 0.05)
	t.equal(CrisisStrength.verdict(state, row)["side"], "a", "just over it, the stronger side wins")
	a.economy.gdp = 5000.0
	var v := CrisisStrength.verdict(state, row)
	t.equal(v["side"], "b", "and the other way round")
	t.near(float(v["ratio"]), 2.0, 1e-6, "the ratio is read from the strengths")
	t.near(CrisisStrength.share_of_a(state, row), float(v["a"]) / (float(v["a"]) + float(v["b"])), 1e-9, "the share of a is its strength over the pair")


func _test_the_military_design_can_replace_the_numbers(t) -> void:
	var state := Fixture.state()
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["backs"] = {}
	var plain := CrisisStrength.verdict(state, row)
	CrisisStrength.military_hook = func(_state: GameState, _row: Dictionary, side: String) -> float: return 70.0 if side == "b" else 10.0
	var hooked := CrisisStrength.verdict(state, row)
	CrisisStrength.military_hook = Callable()
	t.equal(hooked["side"], "b", "a hook decides the war")
	t.near(float(hooked["ratio"]), 7.0, 1e-9, "by its own numbers")
	t.equal(CrisisStrength.verdict(state, row), plain, "and unsetting it restores the economy's reading")


func _test_powers_back_the_side_they_are_closer_to(t) -> void:
	var state := Fixture.state()
	var row := Fixture.open(state, "border", "drevnia", "marisca")
	_calm(state, ["drevnia", "marisca"])
	t.equal(CrisisStrength.backers(state, row), {}, "with no pull, nobody backs a side")
	state.foreign.influence["drevnia"]["krasova"] = 0.60
	state.foreign.influence["marisca"]["concert"] = 0.50
	var backs := CrisisStrength.backers(state, row)
	t.equal(backs.get("krasova"), "a", "Krasova backs the state it holds")
	t.equal(backs.get("concert"), "b", "the Concert backs the other")
	t.truth(not backs.has("hanlin") and not backs.has("columbria"), "powers with no pull stay out")
	state.foreign.influence["marisca"]["krasova"] = 0.55
	t.truth(not CrisisStrength.backers(state, row).has("krasova"), "a gap under 0.12 is too small to choose")
	state.foreign.influence["marisca"]["krasova"] = 0.0
	var lead := PowerSim.lead_of(state, "hanlin")
	(lead.relations["marisca"] as Country.BilateralRelation).score = 0.9
	t.equal(CrisisStrength.backers(state, row).get("hanlin"), "b", "relations count too: warmth alone can tip a power")
	t.near(CrisisStrength.pull(state, "hanlin", state.world_country("marisca")), CrisisStrength.RELATION_PULL * 0.9, 1e-9, "by 0.3 of the lead state's relation")


func _test_allies_pacts_and_the_player_back_a_side(t) -> void:
	var state := Fixture.state()
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	_calm(state, ["drevnia", "marisca"])
	state.world_country("drevnia").agenda["ally"] = "kalvia"
	state.world_country("marisca").agenda["ally"] = "krasova"
	var backs := CrisisStrength.backers(state, row)
	t.equal(backs.get("kalvia"), "a", "a smaller state backs its ally")
	t.truth(not backs.has("krasova"), "an ally that is a power is left to the power rule")
	t.truth(not backs.has(state.country.id), "Ardenia backs nobody by default")
	(state.country.relations["marisca"] as Country.BilateralRelation).treaties.append({"id": "d", "type": "defense", "name": "Pact", "parties": [], "turns_active": 0})
	t.equal(CrisisStrength.backers(state, row).get(state.country.id), "b", "a defence pact puts Ardenia behind its partner")
	row["player_side"] = "a"
	t.equal(CrisisStrength.backers(state, row).get(state.country.id), "a", "and the player's own answer wins over the pact")
	var rng_before := state.rng.to_dict()
	CrisisStrength.backers(state, row)
	t.equal(state.rng.to_dict(), rng_before, "none of it touches the campaign stream")


func _test_a_speaker_for_every_country(t) -> void:
	var state := Fixture.state()
	var seated := LeaderSim.speaker(state, "ozmara")
	t.equal(seated, state.foreign.leaders["ozmara"], "a seated country speaks through its seat")
	var plain := LeaderSim.speaker(state, "drevnia")
	t.equal(plain["name"], state.world_country("drevnia").leader_name, "an unseated one through its head of government")
	t.truth(String(plain["stance"]) in LeaderSim.STANCES and String(plain["gender"]) in ["f", "m"], "with a stance and a gender")
	t.equal(plain["id"], "drevnia:%s" % plain["name"], "and a stable id for the portrait")
	t.truth(LeaderSim.statement(state, plain, "claims", "Marisca") != "", "and something to say")
	t.equal(LeaderSim.portrait(state, plain)["seed"], plain["id"], "and a face")
	t.equal(LeaderSim.speaker(state, "nowhere"), {}, "an unknown country has no speaker")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_base_is_the_balance_weight(t)
	_test_backers_add_to_a_side(t)
	_test_the_verdict_needs_a_clear_lead(t)
	_test_the_military_design_can_replace_the_numbers(t)
	_test_powers_back_the_side_they_are_closer_to(t)
	_test_allies_pacts_and_the_player_back_a_side(t)
	_test_a_speaker_for_every_country(t)
	quit(t.finish())
