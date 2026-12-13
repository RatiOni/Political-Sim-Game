extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


static func _approach_beats(state: GameState) -> Array:
	return Agenda._beats(state).filter(func(b: Dictionary) -> bool:
		return String(b["kind"]) == "situation_arrives" and EventsSim.event_by_id(String(b["data"]["event_id"])).has("approach"))


func _test_every_want_has_every_kind(t) -> void:
	for want in LeaderSim.WANTS:
		for kind in ["offer", "warning", "demand"]:
			var event := EventsSim.event_by_id("approach_%s_%s" % [want, kind])
			t.truth(EventsSim.is_playable(event), "%s %s is playable" % [want, kind])
			t.equal(event.get("approach", {}).get("kind", ""), kind, "and is tagged as a %s" % kind)


func _test_the_generic_draw_leaves_approaches_alone(t) -> void:
	var state := Leaders._state()
	var drawn := 0
	for i in range(200):
		state.turn = 100 + i
		EventsSim._maybe_schedule_arrival(state, [])
		drawn = (Agenda._beats(state) as Array).size()
		state.pending_situations.clear()
	t.truth(drawn > 0, "the draw still brings ordinary situations")
	t.equal(_approach_beats(state).size(), 0, "but never an approach")


func _test_trust_sets_the_kind(t) -> void:
	var state := Leaders._state()
	var leader: Dictionary = state.foreign.leaders["merova"]
	leader["trust"] = LeaderSim.OFFER_TRUST
	t.equal(ApproachSim.kind_for(state, leader), "offer", "high trust brings offers")
	leader["trust"] = LeaderSim.OFFER_TRUST - 0.01
	t.equal(ApproachSim.kind_for(state, leader), "warning", "the middle brings warnings")
	leader["trust"] = LeaderSim.DEMAND_TRUST - 0.01
	t.equal(ApproachSim.kind_for(state, leader), "demand", "low trust brings demands")
	leader["trust"] = 0.9
	LeaderSim.adjust(state, leader, LeaderSim.GRUDGE_DELTA, "betrayed")
	t.equal(ApproachSim.kind_for(state, leader), "warning", "a recent grudge turns an offer into a warning")
	state.turn += LeaderSim.GRUDGE_MONTHS
	t.equal(ApproachSim.kind_for(state, leader), "offer", "until it is old")


func _test_who_speaks_for_an_event(t) -> void:
	var state := Leaders._state()
	var isf := EventsSim.event_by_id("isf_review_crisis")
	t.equal(LeaderSim.leader_for(state, isf, "")["seat"], "concert", "the fund's demand comes from the Concert")
	var arms := EventsSim.event_by_id("arms_offer")
	t.equal(LeaderSim.leader_for(state, arms, "veldoria")["seat"], "veldoria", "an untagged seat follows the target")
	t.truth(LeaderSim.leader_for(state, arms, "no_such").is_empty(), "and may be nobody")
	var plain := EventsSim.event_by_id("bumper_harvest")
	t.truth(LeaderSim.leader_for(state, plain, "krasova").is_empty(), "an ordinary situation has no speaker")


func _test_a_krasova_at_low_trust_makes_a_demand(t) -> void:
	var state := Leaders._state()
	for seat in state.foreign.leaders:
		state.foreign.leaders[seat]["last_approach_turn"] = state.turn
	state.foreign.leaders["krasova"]["last_approach_turn"] = -99
	state.foreign.leaders["krasova"]["trust"] = 0.1
	var pick := ApproachSim._want_driven(state)
	t.equal(pick["event"]["id"], "approach_territory_demand", "Krasova's hawk demands territory")
	t.equal(pick["target"], "krasova", "and concerns Krasova")
	state.event_fire_history["approach_territory_demand"] = state.turn
	t.truth(String(ApproachSim._want_driven(state).get("event", {}).get("id", "")) != "approach_territory_demand", "not again inside the repeat floor")


func _test_salience_rotates_speakers(t) -> void:
	var state := Leaders._state()
	var leader: Dictionary = state.foreign.leaders["krasova"]
	var fresh := ApproachSim.salience(state, leader)
	leader["last_approach_turn"] = state.turn
	t.near(ApproachSim.salience(state, leader), fresh - ApproachSim.SPOKE_PENALTY, 1e-9, "whoever spoke lately waits")
	var small: Dictionary = state.foreign.leaders["merova"]
	small["trust"] = leader["trust"]
	leader["last_approach_turn"] = -99
	t.near(ApproachSim.salience(state, leader) - ApproachSim.salience(state, small), ApproachSim.POWER_SALIENCE, 1e-9, "a power speaks before a small state at the same trust")


func _test_a_few_a_year_in_either_role(t) -> void:
	for in_government in [true, false]:
		var role := "government" if in_government else "opposition"
		var state := Leaders._state()
		state.player.in_government = in_government
		state.turn = 6
		var rng_before := state.rng.to_dict()
		var count := 0
		var wrong := 0
		for i in range(120):
			state.turn += 1
			state.event_fire_history.clear()
			state.pending_situations.clear()
			ApproachSim.monthly(state, [])
			for b in _approach_beats(state):
				count += 1
				wrong += 0 if EventsSim.audience_ok(state, EventsSim.event_by_id(String(b["data"]["event_id"]))) else 1
			Agenda.cancel(state, "situation_arrives")
		t.truth(count >= 20 and count <= 50, "%s: a few a year (%d in ten years)" % [role, count])
		t.equal(wrong, 0, "%s: every approach is one for that role" % role)
		t.equal(state.rng.to_dict(), rng_before, "%s: without touching the game's stream" % role)


func _test_gaps_and_the_full_desk(t) -> void:
	var state := Leaders._state()
	state.turn = 10
	state.foreign.approach_last_turn = 9
	for i in range(200):
		state.foreign.world_seed = i
		ApproachSim.monthly(state, [])
	t.equal(_approach_beats(state).size(), 0, "none straight after the last")
	state.foreign.approach_last_turn = -99
	for i in range(EventsSim.MAX_PENDING):
		var s := Situation.new()
		s.event_id = "bumper_harvest_%d" % i
		state.pending_situations.append(s)
	for i in range(200):
		state.foreign.world_seed = i
		ApproachSim.monthly(state, [])
	t.equal(_approach_beats(state).size(), 0, "none on a full desk")


## Fires on the first seed that rolls under the chance; the open count decides.
static func _fires_with_open(open: int, in_government := true) -> bool:
	var state := Leaders._state()
	state.player.in_government = in_government
	state.turn = 10
	for i in range(open):
		var s := Situation.new()
		s.event_id = "approach_trade_offer" if in_government else "approach_opposition_meeting"
		state.pending_situations.append(s)
	for i in range(200):
		state.foreign.world_seed = i
		state.foreign.approach_last_turn = -99
		ApproachSim.monthly(state, [])
		if _approach_beats(state).size() > 0:
			return true
	return false


func _test_never_more_than_two_open(t) -> void:
	t.truth(_fires_with_open(ApproachSim.MAX_OPEN - 1), "one open approach leaves room for another")
	t.truth(not _fires_with_open(ApproachSim.MAX_OPEN), "two open approaches hold the next back")
	t.truth(_fires_with_open(ApproachSim.MAX_OPEN - 1, false), "in opposition one open approach leaves room too")
	t.truth(not _fires_with_open(ApproachSim.MAX_OPEN, false), "and two hold the next back")
	var state := Leaders._state()
	state.turn = 10
	state.foreign.approach_last_turn = -99
	for i in range(200):
		state.foreign.world_seed = i
		state.foreign.approach_last_turn = -99
		ApproachSim.monthly(state, [])
	t.equal(_approach_beats(state).size(), ApproachSim.MAX_OPEN, "booked approaches count as open too")


func _test_the_concert_collects_on_the_association(t) -> void:
	var state := Leaders._state()
	var aid := func() -> bool: return ApproachSim._specific(state).any(func(p: Dictionary) -> bool: return p["event"]["id"] == "aid_conditions_due")
	t.truth(not aid.call(), "no conditions fall due before the association agreement")
	state.foreign.reached["concert_agreement"] = state.turn
	t.truth(aid.call(), "the Concert's leader comes to collect once it is signed")
	var pick: Dictionary = ApproachSim._specific(state).filter(func(p: Dictionary) -> bool: return p["event"]["id"] == "aid_conditions_due")[0]
	t.equal(pick["leader"]["seat"], "concert", "and it is the Concert's seat that speaks")
	state.foreign.reached["union_member"] = state.turn
	t.truth(not aid.call(), "a Union member owes the Concert nothing")


func _test_a_leaders_story_holds_its_place_in_the_draw(t) -> void:
	var with_story := Leaders._state()
	var without := Leaders._state()
	with_story.turn = 100
	without.turn = 100
	with_story.foreign.reached["concert_application"] = 0
	without.foreign.reached.erase("concert_application")
	t.truth(EventsSim.condition_met(with_story, "concert_delegation_due"), "the delegation is possible for an applicant")
	t.truth(not EventsSim.condition_met(without, "concert_delegation_due"), "and not otherwise")
	var ids := func(s: GameState) -> Array: return EventsSim.draw_pool(s).map(func(c: Array) -> String: return String(c[0]["id"]))
	t.truth("concert_delegation" in ids.call(with_story), "its weight stays in the draw")
	t.truth(not ("concert_delegation" in ids.call(without)), "only while it is possible")
	t.truth(not ids.call(with_story).any(func(id: String) -> bool: return id.begins_with("approach_")), "and a want-driven approach never enters it")




static func _land(state: GameState, event_id: String, target: String) -> Situation:
	var notes: Array[String] = []
	EventsSim._arrive(state, EventsSim.event_by_id(event_id), target, notes)
	return state.pending_situations[-1]


func _test_a_situation_has_a_face_and_a_name(t) -> void:
	var state := Leaders._state()
	_land(state, "approach_territory_demand", "krasova")
	var row: Dictionary = EventActions.read_model(state)[-1]
	var valen: Dictionary = state.foreign.leaders["krasova"]
	t.equal(row["leader_id"], valen["id"], "the row names its speaker")
	t.equal(row["leader_name"], valen["name"], "by name")
	t.equal(row["approach_kind"], "demand", "and says what kind of approach")
	t.equal(row["portrait"], LeaderSim.portrait(state, valen), "with a portrait")
	t.truth(String(row["title"]).contains(String(valen["name"])), "the title uses the name")
	t.truth(String(row["description"]).contains("Krasova"), "the description the country")
	t.truth(int(row["days_left"]) > 0, "and there is a deadline")
	var alert: Dictionary = Alerts.rows(state).filter(func(r: Dictionary) -> bool: return r["event_id"] == "approach_territory_demand")[0]
	t.truth(String(alert["title"]).contains(String(valen["name"])), "the alert uses the name too")
	var need: Dictionary = Relevance.build(state)["needs"].filter(func(n: Dictionary) -> bool:
		return String(n.get("route", {}).get("event_id", "")) == "approach_territory_demand")[0]
	t.equal(need["portrait"]["seed"], valen["id"], "NEEDS YOU carries the portrait")
	var plain := Leaders._state()
	_land(plain, "bumper_harvest", "")
	var other: Dictionary = EventActions.read_model(plain)[-1]
	t.equal([other["leader_id"], other["approach_kind"], other["portrait"]], ["", "", {}], "an ordinary situation has no face")


## Hanlin, not Krasova: Krasova's warmth with Ardenia is capped while Vetrenka is open.
func _test_an_answer_moves_trust_and_influence(t) -> void:
	var state := Leaders._state()
	var f := state.foreign
	var jiang: Dictionary = f.leaders["hanlin"]
	var president: Dictionary = f.leaders["concert"]
	(state.world_country("hanlin").relations["aldermark"] as Country.BilateralRelation).score = -0.8
	jiang["trust"] = 0.5
	president["trust"] = 0.5
	_land(state, "approach_alignment_offer", "hanlin")
	var hold := float(f.influence["ardenia"]["hanlin"])
	var rel := (state.country.relations["hanlin"] as Country.BilateralRelation).score
	t.truth(EventActions.resolve(state, "approach_alignment_offer", "accept").get("ok", false), "the offer can be accepted")
	t.near(float(jiang["trust"]), 0.6, 1e-9, "the speaker trusts more")
	t.near(float(president["trust"]), 0.45, 1e-9, "their rival trusts less")
	t.truth(float(f.influence["ardenia"]["hanlin"]) > hold, "the speaker's hold grows")
	t.truth((state.country.relations["hanlin"] as Country.BilateralRelation).score > rel, "and the relation warms")
	t.truth(not (jiang["memory"] as Array).is_empty(), "and it is remembered")
	var declined := Leaders._state()
	var other: Dictionary = declined.foreign.leaders["hanlin"]
	other["trust"] = 0.5
	_land(declined, "approach_alignment_offer", "hanlin")
	var kept := float(declined.foreign.influence["ardenia"]["hanlin"])
	EventActions.resolve(declined, "approach_alignment_offer", "decline")
	t.near(float(other["trust"]), 0.46, 1e-9, "declining costs a little trust")
	t.near(float(declined.foreign.influence["ardenia"]["hanlin"]), kept, 1e-9, "and moves no influence")


func _test_letting_it_lapse_costs_trust(t) -> void:
	var state := Leaders._state()
	var valen: Dictionary = state.foreign.leaders["krasova"]
	valen["trust"] = 0.5
	var s := _land(state, "approach_territory_demand", "krasova")
	s.deadline_day_index = state.day_index - 1
	var notes := EventsSim.lapse_due(state)
	t.near(float(valen["trust"]), 0.42, 1e-9, "the default answer applies")
	t.truth(notes[0].contains(String(valen["name"])), "and the line uses the name")


func _test_a_converted_event_derives_its_trust(t) -> void:
	var state := Leaders._state()
	var president: Dictionary = state.foreign.leaders["concert"]
	president["trust"] = 0.5
	var event := EventsSim.event_by_id("concert_delegation")
	var option := EventsSim.option_by_id(event, "embrace")
	var relation := float(option["relation_deltas"]["__western__"])
	var rows := ApproachSim._trust_rows(state, option, president)
	t.near(float(rows[0]["delta"]), relation * ApproachSim.TRUST_PER_RELATION, 1e-9, "1.5 times the relation change")
	var none := EventsSim.option_by_id(event, "note_politely")
	t.equal(ApproachSim._trust_rows(state, none, president).size(), 0, "no relation change, no trust change")


func _test_the_hover_shows_all_of_it(t) -> void:
	var state := Leaders._state()
	(state.world_country("krasova").relations["aldermark"] as Country.BilateralRelation).score = -0.8
	var event := EventsSim.event_by_id("approach_alignment_offer")
	var accept := EventsSim.option_by_id(event, "accept")
	var rows := OptionPreview.rows(state, accept, "krasova", event)
	var texts: Array = rows.map(func(r: Dictionary) -> String: return String(r["text"]))
	var valen := String(state.foreign.leaders["krasova"]["name"])
	t.truth(texts.has("%s trust +10" % valen), "the speaker's trust in numbers (%s)" % str(texts))
	t.truth(texts.has("%s trust -5" % String(state.foreign.leaders["concert"]["name"])), "and each rival's")
	t.truth(texts.has("Krasova's hold on Ardenia +4"), "and the influence shift")
	var trust_row: Array = rows.filter(func(r: Dictionary) -> bool: return String(r["text"]).ends_with("trust +10"))
	t.equal(int(trust_row[0]["tone"]), 1, "trust gained reads green")
	var rival_row: Array = rows.filter(func(r: Dictionary) -> bool: return String(r["text"]).ends_with("trust -5"))
	t.equal(int(rival_row[0]["tone"]), -1, "trust lost reads red")
	var plain := OptionPreview.rows(state, EventsSim.option_by_id(EventsSim.event_by_id("bumper_harvest"), EventsSim.event_by_id("bumper_harvest")["options"][0]["id"]), "")
	t.truth(not plain.any(func(r: Dictionary) -> bool: return String(r["text"]).contains("trust")), "an ordinary option shows no trust row")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_a_leaders_story_holds_its_place_in_the_draw(t)
	_test_the_concert_collects_on_the_association(t)
	_test_every_want_has_every_kind(t)
	_test_the_generic_draw_leaves_approaches_alone(t)
	_test_trust_sets_the_kind(t)
	_test_who_speaks_for_an_event(t)
	_test_a_krasova_at_low_trust_makes_a_demand(t)
	_test_salience_rotates_speakers(t)
	_test_a_few_a_year_in_either_role(t)
	_test_out_of_office_leaders_court_the_opposition(t)
	_test_trust_won_in_opposition_carries_into_office(t)
	_test_gaps_and_the_full_desk(t)
	_test_never_more_than_two_open(t)
	_test_a_situation_has_a_face_and_a_name(t)
	_test_an_answer_moves_trust_and_influence(t)
	_test_letting_it_lapse_costs_trust(t)
	_test_a_converted_event_derives_its_trust(t)
	_test_the_hover_shows_all_of_it(t)
	quit(t.finish())


func _test_out_of_office_leaders_court_the_opposition(t) -> void:
	var state := Leaders._state()
	var leader: Dictionary = state.foreign.leaders["concert"]
	for trust in [0.9, 0.5, 0.1]:
		leader["trust"] = trust
		state.player.in_government = true
		var in_office := ApproachSim.want_event_id(state, leader)
		state.player.in_government = false
		var out := ApproachSim.want_event_id(state, leader)
		t.truth(not in_office.begins_with("approach_opposition_"), "in office at trust %.1f: %s" % [trust, in_office])
		t.equal(out, "approach_opposition_%s" % ApproachSim.OPPOSITION_KIND[ApproachSim.kind_for(state, leader)], "in opposition at trust %.1f: %s" % [trust, out])
		t.truth(EventsSim.is_playable(EventsSim.event_by_id(out)), "and that event exists")
	for kind in ApproachSim.OPPOSITION_KIND.values():
		var event := EventsSim.event_by_id("approach_opposition_%s" % kind)
		t.equal(ApproachSim.kind_of(event), kind, "%s is tagged with its kind" % kind)
		state.player.in_government = true
		t.truth(not EventsSim.audience_ok(state, event), "%s never reaches a government" % kind)
		state.player.in_government = false
		t.truth(EventsSim.audience_ok(state, event), "%s reaches the opposition" % kind)
	state.player.in_government = false
	state.turn = 20
	state.foreign.approach_last_turn = -99
	var picked := ""
	for i in range(200):
		state.foreign.world_seed = i
		ApproachSim.monthly(state, [])
		if not _approach_beats(state).is_empty():
			picked = String(_approach_beats(state)[0]["data"]["event_id"])
			break
	t.truth(picked.begins_with("approach_opposition_"), "out of office a leader sends one (%s)" % picked)


func _test_trust_won_in_opposition_carries_into_office(t) -> void:
	var state := Leaders._state()
	state.player.in_government = false
	var leader: Dictionary = state.foreign.leaders["concert"]
	leader["trust"] = 0.5
	_land(state, "approach_opposition_meeting", String(leader["country_id"]))
	var row: Dictionary = EventActions.read_model(state)[-1]
	t.equal([row["leader_id"], row["approach_kind"]], [leader["id"], "meeting"], "the row names the speaker and the kind")
	t.equal(row["portrait"], LeaderSim.portrait(state, leader), "with a portrait")
	t.truth(int(row["days_left"]) > 0, "and a deadline")
	var texts: Array = (row["options"] as Array)[0]["effects_preview"].map(func(r: Dictionary) -> String: return String(r["text"]))
	t.truth(texts.has("%s trust +6" % leader["name"]), "the hover shows the trust (%s)" % str(texts))
	t.truth(EventActions.resolve(state, "approach_opposition_meeting", "meet").get("ok", false), "the opposition leader can take the meeting")
	t.near(float(leader["trust"]), 0.56, 1e-9, "and the leader trusts them more")
	var declined := Leaders._state()
	declined.player.in_government = false
	var cold: Dictionary = declined.foreign.leaders["concert"]
	cold["trust"] = 0.5
	_land(declined, "approach_opposition_meeting", String(cold["country_id"]))
	EventActions.resolve(declined, "approach_opposition_meeting", "decline")
	t.near(float(cold["trust"]), 0.47, 1e-9, "declining costs a little")
	state.player.in_government = true
	t.near(float(state.foreign.leaders["concert"]["trust"]), 0.56, 1e-9, "in office the trust is still there")
	leader["trust"] = LeaderSim.OFFER_TRUST
	t.equal(ApproachSim.want_event_id(state, leader), "approach_%s_offer" % leader["want"], "and trust high enough brings a government offer")
