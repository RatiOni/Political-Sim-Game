extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Opposition = preload("res://tests/native/test_initiative_opposition.gd")

const OPTION_KEYS := ["id", "kind", "terms", "country_id", "label", "group", "blurb", "months", "currency", "portfolio",
	"added_load", "eligible", "disabled_reason", "load_after", "pace_after", "effects_preview"]


static func _row(model: Dictionary, country_id: String, kind: String, terms := "") -> Dictionary:
	for c in model["countries"]:
		if c["id"] == country_id:
			for o in c["options"]:
				if o["kind"] == kind and o["terms"] == terms:
					return o
	return {}


func _test_the_model_has_its_contract(t) -> void:
	var state := Opposition._state("government")
	var snap := NativeGameScript._build_snapshot(state)
	var model: Dictionary = snap["initiatives"]
	for key in ["mode", "note", "capacity", "running", "countries", "isf"]:
		t.truth(model.has(key), "the model has %s" % key)
	t.equal(model["mode"], "government", "in office the mode is government")
	t.equal((model["countries"] as Array).size(), state.world.size(), "one row per world country")
	t.equal((model["countries"] as Array).map(func(c: Dictionary) -> String: return c["id"]), (snap["diplomacy"] as Array).map(func(r: Dictionary) -> String: return r["id"]), "in the same order as the diplomacy rows")
	t.truth(not snap.has("diplomatic_standing"), "no standing")
	t.truth((snap["diplomacy"] as Array).all(func(r: Dictionary) -> bool: return not r.has("actions")), "the old action list is gone")
	t.truth((snap["foreign"]["steps"] as Array).all(func(s: Dictionary) -> bool: return not s.has("cost") and not s.has("currency")), "orientation steps carry no price")


func _test_every_option_row_is_whole_and_priced_in_workload(t) -> void:
	for role in ["government", "opposition"]:
		var model: Dictionary = NativeGameScript._build_snapshot(Opposition._state(role))["initiatives"]
		var count := 0
		var bad: Array[String] = []
		for c in model["countries"]:
			for o in c["options"]:
				count += 1
				var label := "%s/%s" % [c["id"], o["id"]]
				for key in OPTION_KEYS:
					if not o.has(key):
						bad.append("%s lacks %s" % [label, key])
				if o.get("currency") != "ministry" or o.get("portfolio") != "Foreign Affairs" or o.has("cost") or o.has("pc_cost"):
					bad.append("%s is not priced in workload only" % label)
				for r in o.get("effects_preview", []):
					if not (r.has("text") and r.has("tone") and int(r["tone"]) in [-1, 0, 1]):
						bad.append("%s has a malformed preview row" % label)
		t.equal(bad, [] as Array[String], "%s: every option row is whole and priced in workload" % role)
		t.truth(count > (100 if role == "government" else 20), "%s: the lint sees the catalogue (%d rows)" % [role, count])

func _test_out_of_office_only_meetings_are_listed(t) -> void:
	var model: Dictionary = NativeGameScript._build_snapshot(Opposition._state("opposition"))["initiatives"]
	t.equal(model["mode"], "opposition", "the mode is opposition")
	t.truth((model["countries"] as Array).all(func(c: Dictionary) -> bool: return (c["options"] as Array).size() == 1 and c["options"][0]["kind"] == "meet"), "every country offers only a meeting")
	t.equal(model["isf"], {}, "and the ISF is not on the page")
	var meet: Dictionary = _row(model, "veldoria", "meet")
	t.near(float(meet["added_load"]), 0.0, 1e-9, "a meeting loads no ministry")
	t.truth((meet["effects_preview"] as Array).any(func(r: Dictionary) -> bool: return String(r["text"]).contains("trust")), "and its hover shows trust")


func _test_the_hover_is_the_effect(t) -> void:
	var state := Opposition._state("government")
	for seat in state.foreign.leaders:
		state.foreign.leaders[seat]["trust"] = 0.5
	var model: Dictionary = NativeGameScript._build_snapshot(state)["initiatives"]
	var trade: Dictionary = _row(model, "hanlin", "trade")
	var name := String(state.foreign.leaders["hanlin"]["name"])
	var shown := (trade["effects_preview"] as Array).filter(func(r: Dictionary) -> bool: return String(r["text"]) == "%s trust %+.0f" % [name, LeaderSim.VERB_TRUST["trade_agreement"] * 100.0])
	t.equal(shown.size(), 1, "the hover shows the leader's trust change")
	t.equal(int(shown[0]["tone"]), 1, "in green")
	var hold := (trade["effects_preview"] as Array).filter(func(r: Dictionary) -> bool: return String(r["text"]).contains("hold on"))
	t.truth(not hold.is_empty() and int(hold[0]["tone"]) == 0, "and the sphere shift, neutral")
	t.truth((trade["effects_preview"] as Array).any(func(r: Dictionary) -> bool: return String(r["text"]).begins_with("Foreign Affairs workload")), "and the ministry's load")
	var before := float(state.foreign.leaders["hanlin"]["trust"])
	InitiativeSim.start(state, "trade", "hanlin")
	for _m in range(6):
		state.turn += 1
		InitiativeSim.monthly(state)
	t.near(float(state.foreign.leaders["hanlin"]["trust"]) - before, LeaderSim.VERB_TRUST["trade_agreement"], 1e-9, "the trust that arrives is the trust the hover promised")
	var sanction: Dictionary = _row(model, "veldoria", "sanction", "sanction")
	t.truth((sanction["effects_preview"] as Array).any(func(r: Dictionary) -> bool: return int(r["tone"]) == -1), "a sanction shows red")


func _test_the_hover_warns_when_one_more_overloads(t) -> void:
	var state := Opposition._state("government")
	for kind in ["bloc", "bloc", "trade", "trade", "aid", "aid", "guarantee", "guarantee"]:
		state.foreign.initiatives.append(InitiativeSim.new_row(state, kind, "", state.world[state.foreign.initiatives.size()].id))
	var improve: Dictionary = _row(NativeGameScript._build_snapshot(state)["initiatives"], "krasova", "improve")
	t.truth(float(improve["load_after"]) > 1.0 and float(improve["pace_after"]) < 1.0, "the row knows it would overload")
	var red := (improve["effects_preview"] as Array).filter(func(r: Dictionary) -> bool: return int(r["tone"]) == -1 and (String(r["text"]).contains("load") or String(r["text"]).contains("slows")))
	t.equal(red.size(), 2, "the hover says so twice, in red: the load and the slowing")
	t.truth(bool(improve["eligible"]), "but starting is not refused")


func _test_running_rows_and_the_game_entry_points(t) -> void:
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": "government", "seed": 424242})
	var r: Dictionary = game.start_initiative("improve", "veldoria")
	t.truth(r.get("ok", false), "an initiative starts through the game")
	var running: Array = r["snapshot"]["initiatives"]["running"]
	t.equal(running.size(), 1, "and the returned snapshot shows it")
	var row: Dictionary = running[0]
	for key in ["id", "kind", "terms", "label", "country_id", "country_name", "months", "months_left", "progress", "load", "effect_scale", "effects_preview", "can_cancel"]:
		t.truth(row.has(key), "a running row has %s" % key)
	t.equal(int(row["months_left"]), 4, "four months to go")
	t.equal(float(row["effect_scale"]), 1.0, "at full effect before the first tick")
	t.truth(not game.start_initiative("improve", "veldoria").get("ok", true), "the same work twice is refused")
	t.truth(not game.start_initiative("bribery", "veldoria").get("ok", true), "an unknown kind is refused")
	var cancelled: Dictionary = game.cancel_initiative(String(row["id"]))
	t.truth(cancelled.get("ok", false) and (cancelled["snapshot"]["initiatives"]["running"] as Array).is_empty(), "it can be called off")
	game.free()


func _test_play_off_and_withdraw_rows_appear_when_they_apply(t) -> void:
	var state := Opposition._state("government")
	var model: Dictionary = NativeGameScript._build_snapshot(state)["initiatives"]
	t.truth(not _row(model, "krasova", "play_off").is_empty(), "playing Krasova off is offered while Ardenia is contested")
	t.truth(_row(model, "hanlin", "play_off").is_empty(), "but not Hanlin, which is not one of the two")
	t.truth(not _row(model, "solheim", "bloc", "meridian_partnership").is_empty(), "Solheim offers the Meridian partnership")
	state.foreign.influence["ardenia"] = {"concert": 0.7, "columbria": 0.05, "krasova": 0.05, "hanlin": 0.05}
	t.truth(_row(NativeGameScript._build_snapshot(state)["initiatives"], "krasova", "play_off").is_empty(), "nothing to play off once Ardenia is aligned")
	DiplomacyActions.act(state, "trade_agreement", "hanlin")
	var treaty := String((state.country.relations["hanlin"] as Country.BilateralRelation).treaties[0]["id"])
	t.truth(not _row(NativeGameScript._build_snapshot(state)["initiatives"], "hanlin", "withdraw", treaty).is_empty(), "a treaty can be ended from its country's row")
	t.truth(_row(NativeGameScript._build_snapshot(state)["initiatives"], "hanlin", "sanction", "lift").is_empty(), "lifting is offered only where there are sanctions")


func _test_the_isf_row_appears_only_when_suspended(t) -> void:
	var state := Opposition._state("government")
	t.equal(NativeGameScript._build_snapshot(state)["initiatives"]["isf"], {}, "no ISF row while the programme runs")
	state.foreign.isf["suspended"] = true
	var row: Dictionary = NativeGameScript._build_snapshot(state)["initiatives"]["isf"]
	t.truth(not row.is_empty() and bool(row["eligible"]) and row["kind"] == "isf", "a suspended programme offers renegotiation")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_the_model_has_its_contract(t)
	_test_every_option_row_is_whole_and_priced_in_workload(t)
	_test_out_of_office_only_meetings_are_listed(t)
	_test_the_hover_is_the_effect(t)
	_test_the_hover_warns_when_one_more_overloads(t)
	_test_running_rows_and_the_game_entry_points(t)
	_test_play_off_and_withdraw_rows_appear_when_they_apply(t)
	_test_the_isf_row_appears_only_when_suspended(t)
	quit(t.finish())
