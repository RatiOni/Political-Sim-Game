extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")


static func _aligned(state: GameState, id: String, patron: String, share: float) -> void:
	var shares := {"concert": 0.05, "columbria": 0.05, "krasova": 0.05, "hanlin": 0.05}
	shares[patron] = share
	state.foreign.influence[id] = shares
	for p in SphereSim.POWERS:
		(state.foreign.influence_anchor[id][p] as Dictionary)["share"] = float(shares[p])


func _test_shifted_is_the_old_arithmetic_without_the_side_effects(t) -> void:
	var shares := {"concert": 0.6, "columbria": 0.1, "krasova": 0.2, "hanlin": 0.1}
	var moved := SphereSim.shifted(shares, "krasova", 0.3)
	t.equal(shares["krasova"], 0.2, "the input is untouched")
	t.near(float(moved["concert"]) + float(moved["columbria"]) + float(moved["krasova"]) + float(moved["hanlin"]), 1.0, 1e-9, "a sum past one is scaled back to one")
	var state := Fixture.state()
	var before: Dictionary = state.foreign.influence["kalvia"].duplicate()
	SphereSim._shift(state, "kalvia", "krasova", 0.1)
	t.equal(state.foreign.influence["kalvia"], SphereSim.shifted(before, "krasova", 0.1), "and _shift gives exactly what shifted does")


func _test_a_firm_ally_can_be_taken_by_a_rival(t) -> void:
	var state := Fixture.state()
	_aligned(state, "kalvia", "concert", 0.60)
	var notes: Array[String] = []
	t.truth(DefectionSim.consider(state, state.world_country("kalvia"), "offer", "krasova", notes), "an aligned country can be taken")
	var seen := SphereSim.classify(state.foreign.influence["kalvia"])
	t.equal([seen["status"], seen["sphere"]], ["aligned", "krasova"], "and ends aligned to the heir")
	t.near(float(state.foreign.influence["kalvia"]["concert"]), DefectionSim.PATRON_KEEPS, 1e-9, "the old patron keeps a little")
	t.equal(SphereSim.segment_of(state, "kalvia"), "krasova", "the map colour follows")
	var row: Dictionary = state.foreign.defections[0]
	t.equal([row["country_id"], row["from"], row["to"], row["cause"]], ["kalvia", "concert", "krasova", "offer"], "the row says who, from, to, and why")
	t.equal(state.foreign.defection_count, 1, "the count moves")
	t.equal(state.foreign.defected_turn["kalvia"], state.turn, "and the country's turn is kept")
	t.truth(String(row["statement"]) != "" and String(row["leader"]) != "", "with the leader's words")
	t.equal(state.monthly_news[-1]["key"], "world_defection", "on the front page's list")
	t.truth(String(state.monthly_news[-1]["fields"]["statement"]) != "" and not (state.monthly_news[-1]["fields"]["portrait"] as Dictionary).is_empty(), "with a statement and a face")
	t.equal(notes.size(), 1, "and one wire line")
	t.truth(Agenda.world_lines(state).size() >= 2, "plus the old leader's and the new patron's quotes")
	t.equal(Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("defection")), [], "and the state is valid")


func _test_who_cannot_defect(t) -> void:
	var state := Fixture.state()
	var notes: Array[String] = []
	t.truth(not DefectionSim.consider(state, state.world_country("aldermark"), "offer", "krasova", notes), "a power cannot")
	t.truth(not DefectionSim.consider(state, state.country, "offer", "krasova", notes), "nor can Ardenia (its position is the player's)")
	state.foreign.influence["borynia"] = {"concert": 0.30, "columbria": 0.20, "krasova": 0.0, "hanlin": 0.1}
	t.truth(not DefectionSim.consider(state, state.world_country("borynia"), "offer", "krasova", notes), "a country that is not aligned has nothing to leave")
	_aligned(state, "kalvia", "concert", 0.60)
	t.truth(DefectionSim.consider(state, state.world_country("kalvia"), "offer", "concert", notes), "a hint naming the patron itself is ignored and the heir is worked out")
	t.equal(state.foreign.defections[0]["to"], "columbria", "a democracy leaving the Concert goes to the democratic power")
	t.truth(state.foreign.defections[0]["to"] != state.foreign.defections[0]["from"], "and the heir is never the patron")


func _test_a_defection_always_lands_aligned_to_the_heir(t) -> void:
	for share in [0.51, 0.55, 0.60, 0.80, 0.95]:
		var state := Fixture.state()
		_aligned(state, "kalvia", "concert", share)
		var went := DefectionSim.consider(state, state.world_country("kalvia"), "offer", "hanlin", [] as Array[String])
		var seen := SphereSim.classify(state.foreign.influence["kalvia"])
		t.truth(went and seen["status"] == "aligned" and seen["sphere"] == "hanlin", "from a hold of %.2f it lands aligned to the heir, never half" % share)
	var contested := Fixture.state()
	contested.foreign.influence["kalvia"] = {"concert": 0.45, "columbria": 0.05, "krasova": 0.30, "hanlin": 0.05}
	var before: Dictionary = contested.foreign.influence["kalvia"].duplicate()
	t.truth(not DefectionSim.consider(contested, contested.world_country("kalvia"), "offer", "hanlin", [] as Array[String]), "a contested country is not taken")
	t.equal(contested.foreign.influence["kalvia"], before, "and nothing changes when it is not")
	t.equal(contested.foreign.defections, [], "or is recorded")


func _test_cooldown_and_the_campaign_cap(t) -> void:
	var state := Fixture.state()
	var notes: Array[String] = []
	_aligned(state, "kalvia", "concert", 0.60)
	t.truth(DefectionSim.consider(state, state.world_country("kalvia"), "offer", "krasova", notes), "the first goes")
	_aligned(state, "kalvia", "concert", 0.60)
	t.truth(not DefectionSim.consider(state, state.world_country("kalvia"), "offer", "krasova", notes), "the same country cannot go again within three years")
	state.turn += DefectionSim.COOLDOWN_MONTHS
	t.truth(DefectionSim.consider(state, state.world_country("kalvia"), "offer", "krasova", notes), "and can afterwards")
	var capped := Fixture.state()
	capped.foreign.defection_count = DefectionSim.MAX_PER_CAMPAIGN
	_aligned(capped, "kalvia", "concert", 0.60)
	t.truth(not DefectionSim.consider(capped, capped.world_country("kalvia"), "offer", "krasova", notes), "five a campaign is the most")


func _test_the_heir_follows_the_government_and_the_offers(t) -> void:
	var state := Fixture.state()
	_aligned(state, "kalvia", "concert", 0.60)
	var kalvia := state.world_country("kalvia")
	kalvia.regime_type = "authoritarian"
	t.equal(DefectionSim.heir_for(state, kalvia, "concert"), "krasova", "an army government leans to Krasova")
	state.foreign.offers["kalvia"] = {"hanlin": 1.0}
	t.equal(DefectionSim.heir_for(state, kalvia, "concert"), "hanlin", "a strong offer from another power tips it")
	state.foreign.offers.erase("kalvia")
	kalvia.regime_type = "parliamentary_democracy"
	t.equal(DefectionSim.heir_for(state, kalvia, "concert"), "columbria", "a democracy leaving the Concert goes to the democratic power")


func _test_a_new_government_may_take_its_country_over(t) -> void:
	var coups := 0
	var elections := 0
	var deaths := 0
	for turn in range(1, 31):
		for how in ["coup", "election", "death"]:
			var state := Fixture.state()
			state.turn = turn
			_aligned(state, "kalvia", "concert", 0.60)
			if how == "coup":
				state.world_country("kalvia").regime_type = "authoritarian"
			DefectionSim.on_new_government(state, state.world_country("kalvia"), how, [] as Array[String])
			var went := state.foreign.defections.size()
			coups += went if how == "coup" else 0
			elections += went if how == "election" else 0
			deaths += went if how == "death" else 0
	t.truth(coups >= 14 and coups <= 28, "a coup takes an aligned country most of the time (%d of 30)" % coups)
	t.truth(elections >= 2 and elections <= 16, "an election takes one now and then (%d of 30)" % elections)
	t.equal(deaths, 0, "a leader's death changes nothing")
	var state := Fixture.state()
	var rng_before := state.rng.to_dict()
	_aligned(state, "kalvia", "concert", 0.60)
	DefectionSim.on_new_government(state, state.world_country("kalvia"), "coup", [] as Array[String])
	t.equal(state.rng.to_dict(), rng_before, "none of it draws on the campaign stream")


func _test_the_leader_sim_calls_it_when_a_government_changes(t) -> void:
	var tried := 0
	var went := 0
	for turn in range(1, 41):
		var state := Fixture.state()
		state.turn = turn
		_aligned(state, "kalvia", "concert", 0.60)
		LeaderSim.coup(state, state.world_country("kalvia"), [] as Array[String])
		tried += 1
		went += state.foreign.defections.size()
	t.truth(went >= 10, "a coup in an aligned country often flips it (%d of %d)" % [went, tried])


func _test_losing_a_war_can_turn_a_country_to_the_winners_backer(t) -> void:
	var state := Fixture.state()
	_aligned(state, "marisca", "concert", 0.60)
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["backs"] = {"krasova": "a", "concert": "b"}
	var notes: Array[String] = []
	DefectionSim.on_war_end(state, "drevnia", "marisca", row, notes)
	t.equal(state.foreign.defections[0]["cause"], "war", "the cause is the war")
	t.equal(state.foreign.defections[0]["to"], "krasova", "and the heir is the power that backed the winner")
	var trade := Fixture.state()
	_aligned(trade, "marisca", "concert", 0.60)
	var small := Fixture.open(trade, "trade", "drevnia", "marisca")
	small["backs"] = {"krasova": "a"}
	DefectionSim.on_war_end(trade, "drevnia", "marisca", small, [] as Array[String])
	t.equal(trade.foreign.defections, [], "a lost trade war is not enough")
	var drawn := Fixture.state()
	_aligned(drawn, "marisca", "concert", 0.60)
	DefectionSim.on_war_end(drawn, "", "", Fixture.open(drawn, "war", "drevnia", "marisca"), [] as Array[String])
	t.equal(drawn.foreign.defections, [], "and a draw has no loser")
	var ended := Fixture.state()
	_aligned(ended, "marisca", "concert", 0.60)
	var finished := Fixture.open(ended, "war", "drevnia", "marisca")
	finished["backs"] = {"krasova": "a"}
	ended.world_country("drevnia").economy.gdp = 50000.0
	ended.world_country("marisca").economy.gdp = 1000.0
	WorldCrisisSim._end(ended, finished, "resolved", [] as Array[String])
	t.equal(ended.foreign.defections.size(), 1, "and WorldCrisisSim._end hands every lost war to it")


func _test_a_better_offer_must_hold_for_three_months(t) -> void:
	var state := Fixture.state()
	_aligned(state, "kalvia", "concert", 0.60)
	state.foreign.offers["kalvia"] = {"concert": 0.1, "krasova": 1.0}
	DefectionSim.monthly(state)
	DefectionSim.monthly(state)
	t.equal([state.foreign.offer_streak.get("kalvia", 0), state.foreign.defections.size()], [2, 0], "two months of outbidding are not enough")
	state.foreign.offers["kalvia"] = {"concert": 0.9, "krasova": 1.0}
	DefectionSim.monthly(state)
	t.equal([state.foreign.offer_streak.has("kalvia"), state.foreign.defections.size()], [false, 0], "one month of matching the offer resets the count")
	state.foreign.offers["kalvia"] = {"concert": 0.1, "krasova": 1.0}
	for _i in range(DefectionSim.OFFER_MONTHS):
		DefectionSim.monthly(state)
	t.equal(state.foreign.defections.size(), 1, "three in a row take it")
	t.equal(state.foreign.defections[0]["cause"], "offer", "for the better offer")
	t.equal(state.foreign.defections[0]["to"], "krasova", "to the power that made it")
	t.truth(not state.foreign.offer_streak.has("kalvia"), "and the count is cleared")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_shifted_is_the_old_arithmetic_without_the_side_effects(t)
	_test_a_firm_ally_can_be_taken_by_a_rival(t)
	_test_who_cannot_defect(t)
	_test_a_defection_always_lands_aligned_to_the_heir(t)
	_test_cooldown_and_the_campaign_cap(t)
	_test_the_heir_follows_the_government_and_the_offers(t)
	_test_a_new_government_may_take_its_country_over(t)
	_test_the_leader_sim_calls_it_when_a_government_changes(t)
	_test_losing_a_war_can_turn_a_country_to_the_winners_backer(t)
	_test_a_better_offer_must_hold_for_three_months(t)
	quit(t.finish())
