extends SceneTree

## Every decision shows its effects on hover.
## Foreign steps, opposition acts and diplomacy acts each preview what they
## change, read from the same numbers the act uses.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _state(role: String) -> GameState:
	var state: GameState = GameFactory.new_campaign(ContentRepository.load_all(), {"country_id": "ardenia",
		"background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	state.player.political_capital = 100.0
	return state


func _test_foreign_steps(t) -> void:
	var state := _state("government")
	ForeignSim.ensure(state)
	var snap: Dictionary = NativeGameScript._build_snapshot(state)
	var steps: Array = snap["foreign"]["steps"]
	t.truth(not steps.is_empty() and steps.all(func(s: Dictionary) -> bool: return s.has("effects_preview")), "every foreign step carries a preview")
	var member := OrientationActions.preview(state, "union_member")
	var growth := member.filter(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Growth"))
	t.equal(growth, [{"text": "Growth %+.1f pts, permanently, building over %d months" % [OrientationActions.UNION_GROWTH * 100.0, OrientationActions.UNION_GROWTH_RAMP], "tone": 1}],
		"joining the Union previews its growth")
	t.equal(member[0], {"text": String(ForeignSim.milestone("union_member").get("body", "")), "tone": 0}, "after the milestone body, a neutral first row")
	var krasova := member.filter(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Krasova relations"))
	t.equal(krasova.size(), 1, "and Krasova's warmer relations")
	var leave_observer := OrientationActions.preview(state, "union_leave")
	t.equal(leave_observer, [{"text": "Krasova relations %+.0f" % (OrientationActions.OBSERVER_EXIT_COST * 100.0), "tone": -1}],
		"leaving as an observer costs only relations")
	state.foreign.reached["union_member"] = state.turn
	var leave_member := OrientationActions.preview(state, "union_leave")
	var costs := leave_member.filter(func(r: Dictionary) -> bool: return int(r["tone"]) != 0)
	t.truth(costs.size() == 3 and costs.all(func(r: Dictionary) -> bool: return int(r["tone"]) == -1),
		"leaving as a member shows three costs, all bad")


func _test_opposition_acts(t) -> void:
	var state := _state("opposition")
	var bill_id := String(LawActions.catalog_laws()[0].id)
	t.equal(OppositionActions.pledge_preview(), [{"text": "Credibility %+.1f pts" % (OppositionActions.PLEDGE_CREDIBILITY * 100.0), "tone": 1}], "a pledge previews its credibility")
	var before := state.opposition.credibility
	t.truth(OppositionActions.add_pledge(state, bill_id)["ok"], "the pledge is made")
	t.truth(is_equal_approx(state.opposition.credibility - before, OppositionActions.PLEDGE_CREDIBILITY) or state.opposition.credibility >= 1.0,
		"and earns what it previewed")
	var preview := OppositionActions.campaign_preview(state, bill_id)
	var result := OppositionActions.campaign(state, bill_id)
	t.truth(result["ok"], "the campaign runs")
	t.equal(preview[0]["text"], "Your support %+.1f pts" % (float(result["gain"]) * 100.0), "the campaign preview shows the support it then gains")
	var pledge := state.opposition.pledge_for(bill_id)
	var drop := OppositionActions.drop_preview(pledge)
	before = state.opposition.credibility
	OppositionActions.drop_pledge(state, bill_id)
	t.equal(drop[0]["text"], "Credibility %+.1f pts" % ((state.opposition.credibility - before) * 100.0), "dropping a campaigned pledge costs what it previewed")
	t.equal(int(drop[0]["tone"]), -1, "and reads as bad news")
	var model := OppositionActions.read_model(state)
	t.truth(model["pledge_options"].all(func(o: Dictionary) -> bool: return o.has("effects_preview")), "pledge options carry previews")
	t.truth(model["portfolios"].all(func(o: Dictionary) -> bool: return o.has("effects_preview")), "shadow appointments carry previews")
	t.equal(OppositionActions.response_preview("support")[0]["tone"], 0, "backing a bill is neutral")
	t.equal(OppositionActions.response_preview("amend").size(), 3, "an amendment previews what it changes")


func _test_diplomacy_acts(t) -> void:
	var state := _state("government")
	var rows: Array = DiplomacyActions.read_model(state)
	var model := InitiativeOptions.read_model(state)
	t.truth(not rows.is_empty() and (model["countries"] as Array).all(func(c: Dictionary) -> bool: return (c["options"] as Array).all(
		func(o: Dictionary) -> bool: return not (o["effects_preview"] as Array).is_empty())), "every initiative carries a preview")
	var other: Country = state.world_country(String(rows[0]["id"]))
	var preview := DiplomacyActions.preview(state, "improve_relations", other)
	var before := float(DiplomacySim.pair(state, other.id)[0].score)
	DiplomacyActions.improve_relations(state, other, "")
	var moved := float(DiplomacySim.pair(state, other.id)[0].score) - before
	t.equal(preview[0]["text"], "%s relations %+.0f" % [other.name, moved * 100.0], "outreach previews the warming it then brings")
	t.equal(DiplomacyActions.preview(state, "condemn", other)[0]["tone"], -1, "condemning sours relations")
	var sanction := DiplomacyActions.preview(state, "impose_sanctions", other)
	var lost := float(DiplomacySim.pair(state, other.id)[0].trade_volume)
	t.equal(sanction.any(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Growth")), lost > DiplomacyActions.FX["sanction_trade_floor"],
		"sanctions preview a growth cost only when there is trade to lose")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_foreign_steps(t)
	_test_opposition_acts(t)
	_test_diplomacy_acts(t)
	quit(t.finish())
