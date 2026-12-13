extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixture = preload("res://tests/native/crisis_fixture.gd")
const IDS := {"border": "approach_crisis_border", "trade": "approach_crisis_trade", "war": "approach_crisis_war"}
const KINDS := {"border": "warning", "trade": "offer", "war": "demand"}


func _test_the_catalogue_entries_are_plain_and_playable(t) -> void:
	for kind in IDS:
		var id: String = IDS[kind]
		var e := EventsSim.event_by_id(id)
		t.truth(not e.is_empty(), "%s is authored" % id)
		t.equal(e["approach"], {"kind": KINDS[kind], "want": "crisis"}, "%s is an approach of its own sort" % id)
		t.equal([e["condition"], float(e["chance"]), e["audience"], e["category"], e["portfolio"]], ["never", 0.0, "government", "Approach", "Foreign Affairs"], "%s is booked by the crisis sim, in office only" % id)
		t.equal((e["options"] as Array).map(func(o: Dictionary) -> String: return String(o["id"])), ["back_asker", "back_other", "stay_out"], "%s has the three answers" % id)
		t.equal(e["default_option_id"], "stay_out", "%s lapses to staying out" % id)
		t.equal(EventsSim.option_by_id(e, "stay_out").get("requires"), null, "and the default is never gated")
		t.truth(EventsSim.is_playable(e), "%s has every handler it names" % id)
		var filled := String(e["title"]).format({"leader": "Leader", "country": "Country"}) + String(e["description"]).format({"leader": "Leader", "country": "Country"})
		t.truth(not filled.contains("{") and not filled.contains("}"), "%s fills from {leader} and {country} alone" % id)
		t.truth(String(e["title"]).length() <= 60 and String(e["description"]).length() <= 140, "%s is short" % id)
		for o in e["options"]:
			t.equal(float(o.get("pc_cost", 0.0)), 0.0, "%s/%s costs no capital" % [id, o["id"]])
			t.truth(String(o["label"]).length() <= 28 and String(o["description"]).length() <= 90 and not String(o["label"]).contains("—"), "%s/%s reads short and plain" % [id, o["id"]])
			t.truth(o.has("trust_deltas") and not o.has("ds_cost"), "%s/%s pays in trust" % [id, o["id"]])
		t.equal(EventsSim.option_by_id(e, "back_asker")["on_apply"], "crisis_back_asker", "%s: backing the asker" % id)
		t.equal(EventsSim.option_by_id(e, "back_other")["on_apply"], "crisis_back_other", "%s: backing the other side" % id)
		t.equal(EventsSim.option_by_id(e, "stay_out").get("on_apply"), null, "%s: staying out sets nothing" % id)
		var gain := float(EventsSim.option_by_id(e, "back_asker")["trust_deltas"]["__leader__"])
		var loss := float(EventsSim.option_by_id(e, "back_other")["trust_deltas"]["__leader__"])
		var idle := float(EventsSim.option_by_id(e, "stay_out")["trust_deltas"]["__leader__"])
		t.truth(gain > 0.0 and loss < idle and idle < 0.0, "%s: backing them pleases, backing the other side hurts most, silence costs a little" % id)


func _test_the_generic_draws_leave_them_alone(t) -> void:
	var state := Fixture.state()
	Fixture.open(state, "war", "ilmar", "ozmara")
	var pool: Array = EventsSim.draw_pool(state).map(func(p: Array) -> String: return String(p[0]["id"]))
	var specific: Array = ApproachSim._specific(state).map(func(r: Dictionary) -> String: return String(r["event"]["id"]))
	for id in IDS.values():
		t.truth(not (id in pool), "%s is not in the generic draw" % id)
		t.truth(not (id in specific), "%s is not a 'specific' approach" % id)


func _test_each_kind_arrives_addressed_to_the_asker_and_is_answered_for_trust(t) -> void:
	for kind in IDS:
		var state := Fixture.state()
		for seat in state.foreign.leaders.keys():
			if bool(state.foreign.leaders[seat]["rotating"]):
				state.foreign.leaders.erase(seat)
		state.turn = 20
		var row := Fixture.open(state, kind, "ilmar", "ozmara")
		var rng_before := state.rng.to_dict()
		CrisisApproach.monthly(state)
		var beat: Dictionary = Agenda._beats(state).filter(func(b: Dictionary) -> bool: return String(b["kind"]) == "situation_arrives")[0]
		var arrived := EventsSim.arrive_beat(state, beat["data"])
		t.equal(state.rng.to_dict(), rng_before, "%s: booking and arriving draw nothing from the stream" % kind)
		t.truth(String(arrived["line"]) != "", "%s: it arrives" % kind)
		t.equal([state.pending_situations[0].event_id, state.pending_situations[0].target_country_id], [IDS[kind], "ozmara"], "%s: the right event, to Ozmara" % kind)
		var e := EventsSim.event_by_id(String(IDS[kind]))
		var leader: Dictionary = state.foreign.leaders["ozmara"]
		t.truth(EventsSim.worded(state, e, "title", "ozmara").contains(String(leader["name"])) or EventsSim.worded(state, e, "description", "ozmara").contains(String(leader["name"])), "%s: it names Ozmara's leader" % kind)
		leader["trust"] = 0.5
		state.player.political_capital = 50.0
		var load := MinistryGate.commitments_for(state, "Foreign Affairs")
		var result := EventActions.resolve(state, String(IDS[kind]), "back_asker")
		t.truth(bool(result.get("ok", false)), "%s: backing the asker can be answered (%s)" % [kind, result.get("error", "")])
		t.equal(row["player_side"], "b", "%s: and takes Ozmara's side" % kind)
		t.near(float(leader["trust"]), 0.5 + float(EventsSim.option_by_id(e, "back_asker")["trust_deltas"]["__leader__"]), 1e-9, "%s: Ozmara's leader trusts Ardenia more by the authored amount" % kind)
		t.equal([state.player.political_capital, MinistryGate.commitments_for(state, "Foreign Affairs")], [50.0, load], "%s: no capital, no capacity" % kind)
	var other := Fixture.state()
	other.turn = 20
	var crisis := Fixture.open(other, "war", "ilmar", "ozmara")
	other.pending_situations.append(Situation.new())
	other.pending_situations[0].event_id = "approach_crisis_war"
	other.pending_situations[0].target_country_id = "ozmara"
	other.pending_situations[0].deadline_day_index = other.day_index + 30
	crisis["asker"] = {"country_id": "ozmara", "side": "b"}
	other.foreign.leaders["ozmara"]["trust"] = 0.5
	EventActions.resolve(other, "approach_crisis_war", "back_other")
	t.equal(crisis["player_side"], "a", "backing the other side puts Ardenia behind Ilmar")
	t.truth(float(other.foreign.leaders["ozmara"]["trust"]) < 0.5, "and costs the asker's trust")
	var quiet := Fixture.state()
	quiet.turn = 20
	var calm := Fixture.open(quiet, "war", "ilmar", "ozmara")
	quiet.pending_situations.append(Situation.new())
	quiet.pending_situations[0].event_id = "approach_crisis_war"
	quiet.pending_situations[0].target_country_id = "ozmara"
	quiet.pending_situations[0].deadline_day_index = quiet.day_index + 30
	calm["asker"] = {"country_id": "ozmara", "side": "b"}
	EventActions.resolve(quiet, "approach_crisis_war", "stay_out")
	t.equal(calm["player_side"], "", "staying out takes no side")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_catalogue_entries_are_plain_and_playable(t)
	_test_the_generic_draws_leave_them_alone(t)
	_test_each_kind_arrives_addressed_to_the_asker_and_is_answered_for_trust(t)
	quit(t.finish())
