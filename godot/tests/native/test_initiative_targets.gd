extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _game(role: String):
	var game = NativeGameScript.new()
	root.add_child(game)
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal", "opening_role": role, "seed": 424242})
	return game


static func _target(game, id: String) -> Dictionary:
	for tg in game.snapshot()["initiatives"]["targets"]:
		if tg["id"] == id:
			return tg
	return {}


static func _option(target: Dictionary, terms: String) -> Dictionary:
	for o in target.get("options", []):
		if o["terms"] == terms:
			return o
	return {}


func _test_targets_list_every_bloc_and_the_isf(t) -> void:
	var game = _game("government")
	var targets: Array = game.snapshot()["initiatives"]["targets"]
	t.equal(targets.map(func(x: Dictionary) -> String: return x["id"]), ["concert", "meridian", "union", "isf"], "concert, meridian, union and the ISF are targets")
	for tg in targets:
		t.truth(tg.has("name") and tg["name"] != "" and tg["kind"] in ["bloc", "isf"], "%s has a name and a kind" % tg["id"])
	t.truth(not _option(_target(game, "concert"), "concert_agreement").is_empty(), "the Concert offers its agreement")
	t.equal((_target(game, "isf")["options"] as Array).size(), 1, "the ISF offers its one row in office")
	t.truth((game.snapshot()["initiatives"]["countries"] as Array).size() > 0, "countries[] is still there")


func _test_the_concert_is_started_through_the_read_model(t) -> void:
	var game = _game("government")
	var concert := _target(game, "concert")
	t.truth(_option(concert, "concert_application").is_empty(), "Ardenia has already applied, so the application is not offered again")
	var agreement := _option(concert, "concert_agreement")
	t.truth(not agreement.is_empty() and not bool(agreement["eligible"]) and String(agreement["disabled_reason"]) != "", "the agreement is the open step, closed for now with a reason")
	t.truth(not game.start_initiative(agreement["kind"], agreement["country_id"], agreement["terms"]).get("ok", true), "and refused")
	# The application, from a start that has not lodged it.
	game._state.foreign.reached.erase("concert_application")
	var app := _option(_target(game, "concert"), "concert_application")
	t.truth(bool(app["eligible"]), "the application is open in office (%s)" % app["disabled_reason"])
	t.truth(game.start_initiative(app["kind"], app["country_id"], app["terms"]).get("ok", false), "it starts from the row's own fields")
	t.truth(not game.start_initiative("bloc", "concert", "concert_application").get("ok", true), "the same step by bloc id is refused as a repeat")
	for i in 6:
		InitiativeSim.monthly(game._state)
	t.truth(game._state.foreign.reached.has("concert_application"), "the application completes")
	# The agreement, once its conditions hold.
	var law := Law.new()
	law.id = OrientationSim.BANK_ACT
	game._state.enacted_laws.append(law)
	game._state.foreign.western_qualifying_months = OrientationActions.QUALIFYING_MONTHS_FOR_AGREEMENT
	agreement = _option(_target(game, "concert"), "concert_agreement")
	t.truth(bool(agreement["eligible"]), "the agreement opens when its conditions hold (%s)" % agreement["disabled_reason"])
	t.truth(game.start_initiative(agreement["kind"], agreement["country_id"], agreement["terms"]).get("ok", false), "and starts from the row's own fields")


func _test_the_bloc_id_maps_to_the_anchor(t) -> void:
	var game = _game("government")
	game._state.foreign.reached.erase("concert_application")
	var r: Dictionary = game.start_initiative("bloc", "concert", "concert_application")
	t.truth(r.get("ok", false), "start_initiative accepts the bloc id (%s)" % r.get("error", ""))
	t.equal(String(game._state.foreign.initiatives[0]["country_id"]), InitiativeSim.target_country("bloc", "concert"), "the row runs through the anchor")


func _test_opposition_refuses_atomically(t) -> void:
	var game = _game("opposition")
	var before: Variant = game._state.foreign.initiatives.duplicate(true)
	var any := 0
	for tg in game.snapshot()["initiatives"]["targets"]:
		for o in tg["options"]:
			any += 1
			t.truth(not bool(o["eligible"]) and String(o["disabled_reason"]) != "", "%s is closed out of office with a reason" % o["id"])
			var r: Dictionary = game.start_initiative(o["kind"], o["country_id"], o["terms"])
			t.truth(not r.get("ok", true), "%s is refused" % o["id"])
	t.truth(any > 0, "the options are still listed so the page can say why")
	t.equal(game._state.foreign.initiatives, before, "nothing started")
	var app: Dictionary = game.start_initiative("bloc", "concert", "concert_application")
	t.truth(not app.get("ok", true), "the bloc id is refused too")


func _test_every_ineligible_option_has_a_reason(t) -> void:
	for role in ["government", "opposition"]:
		var game = _game(role)
		for tg in game.snapshot()["initiatives"]["targets"]:
			for o in tg["options"]:
				t.truth(bool(o["eligible"]) or String(o["disabled_reason"]) != "", "%s/%s has a reason when closed" % [role, o["id"]])


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_targets_list_every_bloc_and_the_isf(t)
	_test_the_concert_is_started_through_the_read_model(t)
	_test_the_bloc_id_maps_to_the_anchor(t)
	_test_opposition_refuses_atomically(t)
	_test_every_ineligible_option_has_a_reason(t)
	quit(t.finish())
