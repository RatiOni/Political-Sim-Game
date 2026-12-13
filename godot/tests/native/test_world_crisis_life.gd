extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")


static func _calm(state: GameState, ids: Array) -> void:
	for id in ids:
		state.foreign.influence[id] = {"concert": 0.0, "columbria": 0.0, "krasova": 0.0, "hanlin": 0.0}
	for power in SphereSim.POWERS:
		var lead := PowerSim.lead_of(state, power)
		for id in ids:
			(lead.relations[id] as Country.BilateralRelation).score = 0.0


## `a` is `ratio` times as strong as `b`; both equally stable.
static func _equalise(state: GameState, a: String, b: String, ratio: float) -> void:
	for id in [a, b]:
		state.world_country(id).stability = 0.6
	state.world_country(b).economy.gdp = 10000.0
	state.world_country(a).economy.gdp = 10000.0 * ratio


static func _step(state: GameState, months: int) -> void:
	for _i in range(months):
		state.turn += 1
		WorldCrisisSim.monthly(state)


func _test_a_border_becomes_a_war_when_the_aggressor_dares(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	_equalise(state, "drevnia", "marisca", 3.0)
	var notes: Array[String] = []
	var row := WorldCrisisSim.open(state, state.world_country("drevnia"), state.world_country("marisca"), notes, "border")
	t.truth(WorldCrisisSim.will_fight(state, row), "a revanchist three times as strong will fight")
	_step(state, WorldCrisisSim.BORDER_MONTHS - 1)
	t.equal(state.foreign.crises[0]["kind"], "border", "before the window ends it is still a border crisis")
	_step(state, 1)
	t.equal(state.foreign.crises.size(), 1, "the crisis goes on")
	t.equal(state.foreign.crises[0]["kind"], "war", "as a war")
	t.equal(state.foreign.crises[0]["path"], ["border", "war"], "and the path remembers the border")
	t.equal(state.foreign.crises[0]["months"], 0, "with the war's own clock")
	t.equal(state.monthly_news[-1]["key"], "world_crisis_war", "and the front page's list says war")


func _test_a_weak_or_peaceable_aggressor_stands_down(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	_equalise(state, "drevnia", "marisca", 0.3)
	var row := WorldCrisisSim.open(state, state.world_country("drevnia"), state.world_country("marisca"), [] as Array[String], "border")
	t.truth(not WorldCrisisSim.will_fight(state, row), "a revanchist under 60% of the other side's strength will not")
	var before: float = (state.world_country("drevnia").relations["marisca"] as Country.BilateralRelation).score
	_step(state, WorldCrisisSim.BORDER_MONTHS)
	t.equal(state.foreign.crises.size(), 0, "so the crisis is over")
	var log: Dictionary = state.foreign.crisis_log[-1]
	t.equal([log["outcome"], log["winner"]], ["defused", ""], "defused, with no winner")
	t.equal(log["path"], ["border"], "never a war")
	t.equal(state.foreign.crisis_cooled["drevnia|marisca"], state.turn, "the pair cools from now")
	t.equal(state.foreign.crisis_heat["drevnia|marisca"], 0.0, "and its heat is spent")
	t.near((state.world_country("drevnia").relations["marisca"] as Country.BilateralRelation).score, before + WorldCrisisSim.DEFUSED_RELATION, 1e-9, "relations ease a little")
	t.equal(state.monthly_news[-1]["key"], "world_crisis_defused", "and it is told")
	state.foreign.crises.clear()
	var calm := Fixture.state()
	_calm(calm, ["haravan", "turaz"])
	_equalise(calm, "haravan", "turaz", 3.0)
	var peaceful := WorldCrisisSim.open(calm, calm.world_country("haravan"), calm.world_country("turaz"), [] as Array[String], "border")
	t.truth(not WorldCrisisSim.will_fight(calm, peaceful), "a survivor, however strong, is not aggressive enough")


func _test_war_lasts_longer_when_the_sides_are_close(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["backs"] = {}
	var lengths: Array = []
	for ratio in [1.0, 2.0, 8.0]:
		_equalise(state, "drevnia", "marisca", ratio)
		lengths.append(WorldCrisisSim.war_months(state, row))
	t.truth(lengths[0] > lengths[1] and lengths[1] >= lengths[2], "close sides fight longer (%s)" % str(lengths))
	t.equal(lengths[0], WorldCrisisSim.WAR_MIN_MONTHS + WorldCrisisSim.WAR_EXTRA_MONTHS, "an even war is the longest")
	t.truth(lengths[2] >= WorldCrisisSim.WAR_MIN_MONTHS, "and none is shorter than the floor")
	t.equal(WorldCrisisSim.months_total(state, row), lengths[2], "the window of a war is its length")
	row["kind"] = "trade"
	t.equal(WorldCrisisSim.months_total(state, row), WorldCrisisSim.TRADE_MONTHS, "a trade war has its own window")
	row["kind"] = "border"
	t.equal(WorldCrisisSim.months_total(state, row), WorldCrisisSim.BORDER_MONTHS, "and so does a border crisis")


func _test_a_war_ends_with_a_winner_and_costs_the_loser(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	_equalise(state, "drevnia", "marisca", 2.0)
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	var winner := state.world_country("drevnia")
	var loser := state.world_country("marisca")
	var before := [winner.stability, loser.stability]
	row["months"] = WorldCrisisSim.war_months(state, row) - 1
	_step(state, 1)
	t.equal(state.foreign.crises.size(), 0, "the war ends on its last month")
	var log: Dictionary = state.foreign.crisis_log[-1]
	t.equal([log["outcome"], log["winner"], log["loser"]], ["a", "drevnia", "marisca"], "the stronger side wins")
	var swing: Array = WorldCrisisSim.END_STABILITY["war"]
	t.near(loser.stability, before[1] + WorldCrisisSim.WAR_MONTH_STABILITY + float(swing[1]), 1e-9, "the loser pays the month and the defeat")
	t.near(winner.stability, before[0] + WorldCrisisSim.WAR_MONTH_STABILITY + float(swing[0]), 1e-9, "the winner pays the month and gains the win")
	t.equal(state.monthly_news[-1]["key"], "world_crisis_won", "the front page's list says who won")
	t.truth(String(state.monthly_news[-1]["fields"]["statement"]) != "", "in the winner's words")
	t.truth(log["voiced"].has("wire") and log["voiced"].has("statement"), "and the log remembers it was voiced")


func _test_a_draw_changes_nobody_but_costs_a_war_something(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	_equalise(state, "drevnia", "marisca", 1.0)
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["backs"] = {}
	var shares: Dictionary = state.foreign.influence["marisca"].duplicate()
	var before := [state.world_country("drevnia").stability, state.world_country("marisca").stability]
	WorldCrisisSim._end(state, row, "resolved", [] as Array[String])
	t.equal(state.foreign.crisis_log[-1]["outcome"], "draw", "equal sides draw")
	t.equal(state.foreign.influence["marisca"], shares, "and no hold moves")
	t.near(state.world_country("drevnia").stability, before[0] - WorldCrisisSim.WAR_DRAW_STABILITY, 1e-9, "but both pay for the war")
	t.near(state.world_country("marisca").stability, before[1] - WorldCrisisSim.WAR_DRAW_STABILITY, 1e-9, "alike")


func _test_the_backers_hold_moves_with_the_outcome(t) -> void:
	var state := Fixture.state()
	_calm(state, ["drevnia", "marisca"])
	_equalise(state, "drevnia", "marisca", 2.0)
	state.foreign.influence["marisca"] = {"concert": 0.3, "columbria": 0.1, "krasova": 0.2, "hanlin": 0.1}
	state.foreign.influence["drevnia"] = {"concert": 0.1, "columbria": 0.1, "krasova": 0.3, "hanlin": 0.1}
	var row := Fixture.open(state, "war", "drevnia", "marisca")
	row["backs"] = {"krasova": "a", "concert": "b"}
	var anchor_before: float = state.foreign.influence_anchor["marisca"]["krasova"]["share"]
	WorldCrisisSim._end(state, row, "resolved", [] as Array[String])
	t.near(state.foreign.influence["marisca"]["krasova"], 0.2 + WorldCrisisSim.WIN_HOLD, 1e-9, "the winner's backer gains in the loser")
	t.near(state.foreign.influence["marisca"]["concert"], 0.3 + WorldCrisisSim.LOSS_HOLD, 1e-9, "the loser's backer loses standing there")
	t.near(state.foreign.influence["drevnia"]["krasova"], 0.3 + WorldCrisisSim.WIN_HOME, 1e-9, "and the winner's backer gains a little at home")
	t.near(state.foreign.influence_anchor["marisca"]["krasova"]["share"], anchor_before + WorldCrisisSim.WIN_HOLD, 1e-9, "the anchor moves with the share, so the easing cannot undo it")
	# A trade war moves half as much.
	var half := Fixture.state()
	_calm(half, ["drevnia", "marisca"])
	_equalise(half, "drevnia", "marisca", 2.0)
	half.foreign.influence["marisca"] = {"concert": 0.3, "columbria": 0.1, "krasova": 0.2, "hanlin": 0.1}
	var trade := Fixture.open(half, "trade", "drevnia", "marisca")
	trade["backs"] = {"krasova": "a"}
	WorldCrisisSim._end(half, trade, "resolved", [] as Array[String])
	t.near(half.foreign.influence["marisca"]["krasova"], 0.2 + 0.5 * WorldCrisisSim.WIN_HOLD, 1e-9, "a trade war moves half of that")
	# A border crisis that dies down moves nothing.
	var quiet := Fixture.state()
	_calm(quiet, ["drevnia", "marisca"])
	quiet.foreign.influence["marisca"] = {"concert": 0.3, "columbria": 0.1, "krasova": 0.2, "hanlin": 0.1}
	var border := Fixture.open(quiet, "border", "drevnia", "marisca")
	border["backs"] = {"krasova": "a"}
	WorldCrisisSim._end(quiet, border, "defused", [] as Array[String])
	t.equal(quiet.foreign.influence["marisca"]["krasova"], 0.2, "a border crisis that fades moves no hold")


func _test_backing_the_winner_earns_trust_and_backing_the_loser_costs_it(t) -> void:
	for chosen in ["b", "a"]:
		var state := Fixture.state()
		_calm(state, ["ilmar", "ozmara"])
		_equalise(state, "ozmara", "ilmar", 3.0)
		var row := Fixture.open(state, "war", "ilmar", "ozmara")
		row["player_side"] = chosen
		var leader: Dictionary = state.foreign.leaders["ozmara"]
		leader["trust"] = 0.5
		var relation_before := (state.country.relations["ozmara"] as Country.BilateralRelation).score
		WorldCrisisSim._end(state, row, "resolved", [] as Array[String])
		t.equal(state.foreign.crisis_log[-1]["winner"], "ozmara", "Ozmara wins (side b)")
		if chosen == "b":
			t.near(float(leader["trust"]), 0.5 + WorldCrisisSim.PLAYER_WIN_TRUST, 1e-9, "backing the winner earns its leader's trust")
			t.truth((state.country.relations["ozmara"] as Country.BilateralRelation).score > relation_before, "and some warmth")
		else:
			t.near(float(leader["trust"]), 0.5 + WorldCrisisSim.PLAYER_LOSS_TRUST, 1e-9, "backing the loser costs it")
			t.near((state.country.relations["ozmara"] as Country.BilateralRelation).score, relation_before, 1e-9, "with no warmth gained")
	var none := Fixture.state()
	_calm(none, ["ilmar", "ozmara"])
	_equalise(none, "ozmara", "ilmar", 3.0)
	var untouched: Dictionary = none.foreign.leaders["ozmara"]
	untouched["trust"] = 0.5
	WorldCrisisSim._end(none, Fixture.open(none, "war", "ilmar", "ozmara"), "resolved", [] as Array[String])
	t.equal(untouched["trust"], 0.5, "a player who took no side owes and is owed nothing")


func _test_a_whole_crisis_from_heat_to_cooldown(t) -> void:
	var state := Fixture.state()
	Fixture.feud(state, "drevnia", "marisca")
	state.foreign.crisis_heat["drevnia|marisca"] = 0.999
	var rng_before := state.rng.to_dict()
	var opened := -1
	var ended := -1
	var reopened := -1
	var inside := 0
	for i in range(80):
		state.turn = WorldCrisisSim.FIRST_TURN + i
		if ended >= 0:
			state.foreign.crisis_heat["drevnia|marisca"] = 0.999
		WorldCrisisSim.monthly(state)
		if ended >= 0 and state.turn - ended < WorldCrisisSim.COOLDOWN_MONTHS and not state.foreign.crises.is_empty():
			inside += 1
		if opened < 0 and not state.foreign.crises.is_empty():
			opened = state.turn
		elif opened >= 0 and ended < 0 and state.foreign.crises.is_empty():
			ended = state.turn
		elif ended >= 0 and reopened < 0 and not state.foreign.crises.is_empty():
			reopened = state.turn
			break
	t.truth(opened > 0 and ended > opened, "it opens and ends (%d, %d)" % [opened, ended])
	t.truth(ended - opened <= WorldCrisisSim.BORDER_MONTHS + WorldCrisisSim.WAR_MIN_MONTHS + WorldCrisisSim.WAR_EXTRA_MONTHS + 1, "within a border crisis and a long war")
	t.equal(inside, 0, "a pair at boiling point stays quiet inside the cooldown")
	t.equal(reopened - ended, WorldCrisisSim.COOLDOWN_MONTHS, "and reopens the month the cooldown ends (%d)" % reopened)
	t.equal(state.rng.to_dict(), rng_before, "all of it without the campaign stream")
	var bad := Array(StateValidator.validate(state)).filter(func(e: String) -> bool: return e.contains("crisis") or e.contains("crises"))
	t.equal(bad, [], "and the state stays valid")
	var log: Dictionary = state.foreign.crisis_log[0]
	t.truth(log["voiced"].has("wire") and log["voiced"].has("statement"), "every crisis had a wire line and a leader's statement")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_border_becomes_a_war_when_the_aggressor_dares(t)
	_test_a_weak_or_peaceable_aggressor_stands_down(t)
	_test_war_lasts_longer_when_the_sides_are_close(t)
	_test_a_war_ends_with_a_winner_and_costs_the_loser(t)
	_test_a_draw_changes_nobody_but_costs_a_war_something(t)
	_test_the_backers_hold_moves_with_the_outcome(t)
	_test_backing_the_winner_earns_trust_and_backing_the_loser_costs_it(t)
	_test_a_whole_crisis_from_heat_to_cooldown(t)
	quit(t.finish())
