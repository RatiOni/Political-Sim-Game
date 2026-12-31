extends SceneTree

## Plan item 2a: a promise, a campaign or a rule says what it will do before the
## click, from the same numbers the act uses.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


func _initialize() -> void:
	var t := TestSupportScript.new()
	_test_promise_offers(t)
	_test_regional_campaign(t)
	_test_by_election(t)
	_test_record_rule(t)
	_test_thresholds(t)
	_test_pledges(t)
	quit(t.finish())


static func _has(rows: Array, part: String) -> bool:
	return rows.any(func(r: Dictionary) -> bool: return String(r["text"]).contains(part))


static func _state(role: String) -> GameState:
	var state: GameState = Fixtures._state(role)
	state.player.political_capital = 100.0
	return state


static func _offer(counterpart: Dictionary, kind: String) -> Dictionary:
	return (counterpart["offers"] as Array).filter(func(o: Dictionary) -> bool: return o["kind"] == kind)[0]


func _test_promise_offers(t) -> void:
	var state := _state("opposition")
	var before := state.to_dict()
	var model: Dictionary = DomesticPolitics.read_model(state)
	t.equal(state.to_dict(), before, "reading the previews changes nothing")
	var party: Dictionary = model["counterparts"].filter(func(c: Dictionary) -> bool: return String(c["wing_id"]) == "")[0]
	var bloc: Dictionary = model["counterparts"].filter(func(c: Dictionary) -> bool: return String(c["wing_id"]) != "")[0]
	var offer := _offer(party, "campaign")
	var rows: Array = offer["effects_preview"]
	t.equal(rows[0], {"text": "If kept: loyalty %+.0f, approval %+.1f pts" % [DomesticPolitics.KEPT_LOYALTY * 100.0, DomesticPolitics.KEPT_APPROVAL * 100.0], "tone": 1}, "what keeping it is worth")
	t.equal(rows[1], {"text": "If broken: loyalty %+.0f, approval %+.1f pts" % [DomesticPolitics.BROKEN_LOYALTY * 100.0, DomesticPolitics.BROKEN_APPROVAL * 100.0], "tone": -1}, "what breaking it costs")
	t.truth(_has(rows, "manifesto"), "an unpledged law goes on the manifesto")
	t.truth(not _has(rows, "favour"), "a party row owes no favour")
	t.truth(not _has(rows, "leave office"), "an opposition campaign promise does not lapse")
	t.truth(not _has(_offer(bloc, "campaign")["effects_preview"], "favour"), "a favour is owed only to a government")
	var office: Dictionary = DomesticPolitics.read_model(_state("government"))
	var office_bloc: Dictionary = office["counterparts"].filter(func(c: Dictionary) -> bool: return String(c["wing_id"]) != "")[0]
	t.truth(_has((office_bloc["offers"] as Array)[0]["effects_preview"], "favour"), "a bloc you promise from office would owe you one")
	t.truth(OppositionActions.add_pledge(state, String(offer["target"]))["ok"], "pledged by hand")
	var again: Dictionary = DomesticPolitics.read_model(state)["counterparts"].filter(func(c: Dictionary) -> bool: return c["id"] == party["id"])[0]
	t.truth(not _has(_offer(again, "campaign")["effects_preview"], "manifesto"), "a pledged law is already there")
	var government: Dictionary = DomesticPolitics.read_model(_state("government"))["counterparts"][0]
	var budget_rows: Array = _offer(government, "budget")["effects_preview"]
	t.truth(_has(budget_rows, "leave office"), "a government promise lapses out of office")
	t.truth(not _has(budget_rows, "manifesto"), "and pledges nothing")


func _test_regional_campaign(t) -> void:
	var state := _state("opposition")
	var cp: Dictionary = DomesticPolitics.read_model(state)["counterparts"][0]
	var bill := String(_offer(cp, "campaign")["target"])
	t.truth(DomesticPoliticsActions.act(state, "priority", {"bill_id": bill})["ok"], "a campaign priority")
	var ids: Array = state.regions.keys().filter(func(id: String) -> bool: return Elections.access(state.regions[id]) > 0.0)
	var region: RegionState = state.regions[ids[0]]
	var own := state.player.faction_id
	var row := func() -> Dictionary:
		return DomesticPolitics.read_model(state)["regions"].filter(func(r: Dictionary) -> bool: return r["id"] == ids[0])[0]
	var before := float(Elections.local_support(state, region)[own])
	var gain := DomesticPolitics.campaign_gain(state, region)
	var rows: Array = row.call()["effects_preview"]
	t.truth(gain > 0.0, "there is support to win here")
	t.equal(rows[0], {"text": "Your support here %+.1f pts (%.1f%% → %.1f%%)" % [gain * 100.0, before * 100.0, (before + gain) * 100.0], "tone": 1}, "the gain, before and after")
	t.truth(not _has(rows, "promise"), "no promise, no promise line")
	t.truth(DomesticPoliticsActions.act(state, "promise", {"counterpart_id": cp["id"], "offer_id": "campaign:" + bill})["ok"], "promise to campaign for it")
	t.truth(_has(row.call()["effects_preview"], "0 of %d so far" % DomesticPolitics.CAMPAIGNS_PROMISED), "the campaign counts towards the promise")
	t.truth(DomesticPoliticsActions.act(state, "campaign", {"region_id": ids[0]})["ok"], "the campaign")
	t.near(float(Elections.local_support(state, region)[own]), before + gain, 0.000001, "and does what the preview said")
	t.truth(_has(row.call()["effects_preview"], "1 of %d so far" % DomesticPolitics.CAMPAIGNS_PROMISED), "counted at once")
	# The same campaign promised to someone else too.
	var other: Dictionary = DomesticPolitics.read_model(state)["counterparts"].filter(func(c: Dictionary) -> bool: return c["id"] != cp["id"])[0]
	var second: Dictionary = (state.domestic.promises[-1] as Dictionary).duplicate()
	second.merge({"id": state.domestic.next_promise_id, "counterpart_id": other["id"]}, true)
	state.domestic.promises.append(second)
	var promised: Array = (row.call()["effects_preview"] as Array).filter(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Counts towards your promise to "))
	t.equal(promised.size(), 2, "one campaign counts for both, and both are shown")
	for key in region.party_support:
		region.party_support[key] = 0.9 if key == own else 0.1 / (region.party_support.size() - 1)
	var full: Array = row.call()["effects_preview"]
	t.equal(DomesticPolitics.campaign_gain(state, region), 0.0, "at the ceiling there is nothing to win")
	t.truth(_has(full, "ceiling") and int(full[0]["tone"]) == 0, "and the row says so")


func _test_by_election(t) -> void:
	var state := _state("opposition")
	var own := OppositionSim.own_party(state)
	var ruling := OppositionSim.ruling_party(state)
	for handler: String in ["by_election_national_push", "by_election_local_push"]:
		var fight: Dictionary = OppositionSim.BY_ELECTION[handler]
		own.support = ruling.support + 0.2
		var ahead: Array = EventSubject.preview_rows(state, handler, {})
		t.truth(_has(ahead, "you would win it"), handler + ": ahead, it wins")
		t.truth(ahead.any(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Win") and String(r["text"]).contains("government support %+.1f pts" % (float(fight["win"][1]) * 100.0))), handler + ": a win takes from the government")
		var credibility := state.opposition.credibility
		OppositionSim.run_event(state, handler)
		t.near(state.opposition.credibility - credibility, float(fight["win"][2]), 0.000001, handler + ": and a win moves what it said")
		own.support = maxf(0.0, ruling.support - 0.3)
		state.opposition.credibility = 0.5
		t.truth(_has(EventSubject.preview_rows(state, handler, {}), "you would lose it"), handler + ": far behind, it loses")
		OppositionSim.run_event(state, handler)
		t.near(state.opposition.credibility - 0.5, float(fight["lose"][2]), 0.000001, handler + ": and a loss moves what it said")
	t.equal(EventSubject.preview_rows(state, "by_election_stand_down", {}),
		[{"text": "Credibility %+.1f pts" % (OppositionSim.STAND_DOWN_CREDIBILITY * 100.0), "tone": -1}], "standing down has a price")
	var event: Dictionary = ContentRepository.load_all()["catalogs"]["events"]["events"].filter(func(e: Dictionary) -> bool: return e["id"] == "opposition_by_election")[0]
	t.truth(_has(OptionPreview.rows(state, event["options"][0], "", event), "you would"), "the card's option shows it")


func _test_record_rule(t) -> void:
	var rule := Trail.record_rule()
	t.truth(String(rule["text"]).contains("%.0f%%" % (Trail.KEPT_AT * 100.0)) and String(rule["text"]).contains("%.0f%%" % (Trail.PARTLY_AT * 100.0)), "the rule states both lines")
	var state := _state("government")
	HouseholdsSim.ensure_households(state)
	var content := ContentRepository.load_all()
	var programmes: Array = RegionalProgramActions.options_for(state, String(state.regions.keys()[0]), content)
	t.truth(not programmes.is_empty() and programmes.all(func(o: Dictionary) -> bool: return o.get("record_rule") == rule), "programmes state it")
	var bill := String(LawActions.catalog_laws()[0].id)
	t.equal(LawActions.preview_bill(state, bill)["preview"].get("record_rule"), rule, "a bill states it")
	t.truth(String(EventsSim.arrive_beat(state, {"event_id": "haldovo_pit_failing", "target_country_id": "", "follows_on": false})["line"]) != "", "the pit question arrives")
	var card: Dictionary = EventActions.read_model(state).filter(func(r: Dictionary) -> bool: return r["event_id"] == "haldovo_pit_failing")[0]
	for option: Dictionary in card["options"]:
		if option["id"] == "let_close":
			t.truth(not option.has("record_rule"), "letting the pit close promises nothing")
		else:
			t.equal(option.get("record_rule"), rule, "%s is a promise and says how it is judged" % option["id"])


func _test_thresholds(t) -> void:
	var state := _state("government")
	t.truth(String(EventsSim.arrive_beat(state, {"event_id": "bumper_harvest", "target_country_id": "", "follows_on": false})["line"]) != "", "a plain question arrives")
	var plain: Array = EventActions.read_model(state).filter(func(r: Dictionary) -> bool: return r["event_id"] == "bumper_harvest")
	t.truth(plain.size() == 1 and (plain[0]["options"] as Array).all(func(o: Dictionary) -> bool: return not o.has("record_rule")), "answers with no handler carry no rule")
	var rows: Array = CabinetActions.read_model(state)["portfolios"]
	var ministers: Array = rows.filter(func(r: Dictionary) -> bool: return r["incumbent"] != null)
	t.truth(not ministers.is_empty() and ministers.all(func(r: Dictionary) -> bool: return r["incumbent"]["threat_threshold"] == Arcs.SCHEMER_THRESHOLD), "a minister's threat is read against its line")
	var rules: Array = ConfidenceSim.read_model(state)["rules"]
	t.truth(_has(rules, "%.0f%%" % (ConfidenceSim.FORCED_THRESHOLD * 100.0)), "when a vote can be forced")
	t.truth(_has(rules, "%.0f%%" % (ConfidenceSim.SNAP_STABILITY_FLOOR * 100.0)), "when parliament is dissolved")
	t.truth(_has(rules, "loyalty to you"), "who backs a government you lead")
	t.truth(_has(rules, "%d months of an election" % ConfidenceSim.GRACE_AFTER_ELECTION) and _has(rules, "%d of a confidence vote" % ConfidenceSim.COOLDOWN_MONTHS), "when no vote can come")
	var outside: Array = ConfidenceSim.read_model(_state("opposition"))["rules"]
	t.truth(_has(outside, "views are close") and not _has(outside, "loyalty to you"), "who backs a government you oppose")
	t.truth(_has(outside, "another party backs it"), "your own party never does")
	var courting := "%.0f%% loyalty" % (ConfidenceSim.DEFECT_THRESHOLD * 100.0)
	t.truth(_has(outside, courting) and not _has(rules, courting), "when a courted bloc turns, said outside government only")


func _test_pledges(t) -> void:
	var state := _state("opposition")
	var bill := String(LawActions.catalog_laws().filter(func(l: Law) -> bool: return l.tier != "executive_order")[0].id)
	var option: Dictionary = OppositionActions.read_model(state)["pledge_options"].filter(func(o: Dictionary) -> bool: return o["id"] == bill)[0]
	t.truth(_has(option["effects_preview"], "%+.0f pts" % (OppositionSim.BROKEN_COST * 100.0)), "a pledge says what leaving it undone costs")
	t.truth(_has(option["effects_preview"], "turnout %+.0f pts" % (-OppositionSim.BROKEN_EDGE * Elections.PLATFORM_WEIGHT * 100.0)), "and the voters who stay home")
	t.truth(OppositionActions.add_pledge(state, bill)["ok"], "pledged")
	var counted := int(OppositionSim.PLEDGE_CAMPAIGNS_COUNTED)
	t.truth(_has(OppositionActions.campaign_preview(state, bill), "1 of the %d" % counted), "the first campaign that counts")
	state.opposition.pledge_for(bill)["campaigns"] = counted
	var late := OppositionActions.campaign_preview(state, bill)
	t.truth(_has(late, "nothing more") and not _has(late, "of the %d" % counted), "past the cap the platform gains nothing")
