extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const APPROACHES_WITHOUT_A_PRICE := ["border_incident", "spy_scandal", "concert_delegation", "union_invitation",
	"union_pressure", "sanctions_coalition", "rival_interests", "aid_conditions_due", "isf_review_crisis", "arms_offer"]


static func _state() -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	state.player.political_capital = 50.0
	return state


static func _pend(state: GameState, event_id: String) -> void:
	var s := Situation.new()
	s.event_id = event_id
	s.arrived_turn = state.turn
	s.deadline_day_index = state.day_index + 2 * 30
	state.pending_situations.append(s)


func _option(state: GameState, event_id: String, option_id: String) -> Dictionary:
	for row in EventActions.read_model(state):
		if row["event_id"] == event_id:
			return row["options"].filter(func(o): return o["id"] == option_id)[0]
	return {}


func _test_currency_split(t) -> void:
	t.equal(EventsSim.answer_currency(EventsSim.event_by_id("border_incident")), "pc", "an approach has no foreign price")
	t.equal(EventsSim.answer_currency(EventsSim.event_by_id("vetrenka_crossroads")), "ministry", "Vetrenka loads the ministry")
	t.equal(EventsSim.answer_currency(EventsSim.event_by_id("refugee_crisis")), "ministry", "so does a refugee crisis")
	t.equal(EventsSim.answer_currency(EventsSim.event_by_id("trade_route_disruption")), "ministry", "and a trade disruption, which is priced by id")
	t.equal(EventsSim.answer_currency(EventsSim.event_by_id("strike_wave")), "pc", "a strike stays in PC")


func _test_no_approach_carries_a_price(t) -> void:
	for id in APPROACHES_WITHOUT_A_PRICE:
		var event := EventsSim.event_by_id(id)
		t.truth(event.has("approach"), "%s is an approach" % id)
		t.truth((event["options"] as Array).all(func(o: Dictionary) -> bool: return float(o.get("pc_cost", 0.0)) == 0.0), "%s costs nothing to answer" % id)
	t.equal(EventsSim.option_cost(EventsSim.option_by_id(EventsSim.event_by_id("vetrenka_crossroads"), "settlement")), 18.0, "a non-approach keeps its old figure as workload")


func _test_an_approach_answer_costs_only_trust(t) -> void:
	var state := _state()
	_pend(state, "border_incident")
	var opt := _option(state, "border_incident", "escalate")
	t.truth(opt["currency"] == "pc" and float(opt["cost"]) == 0.0 and not opt.has("ds_cost") and not opt.has("load_after"), "the read model shows no price and no ministry load")
	var load := MinistryGate.commitments_for(state, "Foreign Affairs")
	t.truth(EventActions.resolve(state, "border_incident", "escalate")["ok"], "it can be answered")
	t.near(state.player.political_capital, 50.0, 1e-9, "no capital is spent")
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs"), load, 1e-9, "and no capacity")


func _test_a_workload_answer_loads_the_ministry(t) -> void:
	var state := _state()
	_pend(state, "vetrenka_crossroads")
	var opt := _option(state, "vetrenka_crossroads", "formalise")
	t.truth(opt["currency"] == "ministry" and opt["portfolio"] == "Foreign Affairs", "the read model names the ministry")
	t.near(float(opt["added_load"]), 0.10, 1e-9, "ten old points are 0.10 of load")
	t.truth(not opt.has("cost") and not opt.has("pc_cost") and not opt.has("ds_cost"), "and keeps no price keys")
	var gate := MinistryGate.load_of(state, "Foreign Affairs")
	t.near(float(opt["load_after"]), (float(gate["workload"]) + 0.10) / float(gate["capacity"]), 1e-9, "it says how loaded the ministry would be after answering")
	t.truth(float(opt["load_after"]) > float(gate["load"]), "which is above its load now")
	state.player.political_capital = 0.0
	t.truth(EventActions.resolve(state, "vetrenka_crossroads", "formalise")["ok"], "it is never refused for want of points")
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs"), 0.10, 1e-9, "the load is committed")
	state.turn += EventsSim.ANSWER_MONTHS
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs"), 0.0, 1e-9, "for six months")


func _test_lapse_cost_is_stated_and_charged(t) -> void:
	var state := _state()
	_pend(state, "vetrenka_crossroads")
	var rows := EventActions.read_model(state)
	var lapse: Array = rows[0]["lapse_cost"]
	t.truth(not lapse.is_empty() and String(lapse[0]) == "Foreign Affairs workload +10%", "a lapse that loads the ministry says so first (%s)" % [lapse])
	var event := EventsSim.event_by_id("vetrenka_crossroads")
	EventsSim.charge_answer(state, event, EventsSim.option_by_id(event, "formalise"))
	t.near(MinistryGate.commitments_for(state, "Foreign Affairs"), 0.10, 1e-9, "a lapsed Vetrenka answer loads the ministry")
	t.near(state.player.political_capital, 50.0, 1e-9, "and leaves PC alone")
	var pc_event := {"id": "x", "category": "Faction"}
	EventsSim.charge_answer(state, pc_event, {"pc_cost": 7.0})
	t.near(state.player.political_capital, 43.0, 1e-9, "a political-capital lapse still charges capital")
	EventsSim.charge_answer(state, pc_event, {"pc_cost": 700.0})
	t.equal(state.player.political_capital, 0.0, "and clamps at zero")

func _test_every_lapse_cost_is_shown(t) -> void:
	var state := _state()
	_pend(state, "vetrenka_crossroads")
	_pend(state, "a_schemer_stirs")
	var rows := EventActions.read_model(state)
	var schemer: Array = rows[1]["lapse_cost"]
	# The schemer chain hints and never names its next scene;
	# other follow-ups still name theirs (test_option_preview).
	var moves := String(EventsSim.event_by_id("a_schemer_moves")["title"])
	t.truth(schemer.any(func(l): return String(l).begins_with("The minister")), "the schemer's lapse hints at its consequence (%s)" % [schemer])
	t.truth(not schemer.any(func(l): return String(l).contains(moves)), "and does not name it (%s)" % [schemer])
	var needs: Array = Relevance.build(state)["needs"].filter(func(n): return n["source"] == "alert" and n["decision"])
	t.truth(needs.size() >= 2, "sanity: both situations are needs (%d)" % needs.size())
	t.truth(needs.all(func(n): return n.has("lapse_cost") and n["lapse_cost"] is Array), "every situation need carries its lapse cost")
	t.truth(needs.all(func(n): return String(n["lapse_text"]).begins_with("Lapse: ") and String(n["lapse_text"]).length() <= 44), "and a one-line lapse_text of at most 44 characters")
	t.equal(Relevance.lapse_text([]), "", "a free lapse has no text")
	t.truth(Relevance.lapse_text(["Foreign Affairs workload +10%"]).begins_with("Lapse: "), "a priced lapse has text")
	for e in EventsSim.catalog():
		var lines := EventsSim.lapse_cost(state, String(e["id"]))
		t.truth(not lines.any(func(l): return String(l).contains("consequences later")), "%s states its lapse cost" % e["id"])


func _test_a_capital_shortfall_refuses_atomically(t) -> void:
	var state := _state()
	_pend(state, "strike_wave")
	var opt := _option(state, "strike_wave", "send_police")
	state.player.political_capital = maxf(0.0, float(opt.get("cost", 0.0)) - 1.0)
	var pc := state.player.political_capital
	var before := state.to_dict()
	var r := EventActions.resolve(state, "strike_wave", "send_police")
	t.truth(float(opt.get("cost", 0.0)) > 0.0, "sanity: the police answer is priced (%s)" % opt.get("cost", 0.0))
	t.truth(not r["ok"], "short of capital, the answer is refused (%s)" % r.get("error", ""))
	t.truth(state.to_dict() == before, "and nothing changes")
	state.player.political_capital = 50.0
	t.truth(EventActions.resolve(state, "strike_wave", "send_police")["ok"], "with the capital it is answered")
	t.truth(state.player.political_capital < 50.0, "and the capital is spent (%.1f, was %.1f short)" % [state.player.political_capital, pc])



func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_currency_split(t)
	_test_no_approach_carries_a_price(t)
	_test_an_approach_answer_costs_only_trust(t)
	_test_a_workload_answer_loads_the_ministry(t)
	_test_lapse_cost_is_stated_and_charged(t)
	_test_every_lapse_cost_is_shown(t)
	_test_a_capital_shortfall_refuses_atomically(t)
	quit(t.finish())
