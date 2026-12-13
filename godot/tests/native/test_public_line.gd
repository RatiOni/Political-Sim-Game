extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Leaders = preload("res://tests/native/test_leaders.gd")


static func _state_with_move() -> GameState:
	var state := Leaders._state()
	(state.world_country("krasova").relations["aldermark"] as Country.BilateralRelation).score = -0.8
	(state.world_country("krasova").relations["veldoria"] as Country.BilateralRelation).score = 0.2
	state.foreign.leaders["veldoria"]["trust"] = 0.5
	state.foreign.leaders["krasova"]["trust"] = 0.5
	state.foreign.leaders["concert"]["trust"] = 0.5
	var moved := {"lines": [] as Array[String], "stop": false}
	PowerSim._move(state, "krasova", state.world_country("veldoria"), "pressure", moved)
	return state


static func _row(state: GameState) -> Dictionary:
	return state.foreign.world_moves[-1]


func _test_praise(t) -> void:
	var state := _state_with_move()
	var r := PublicLineActions.act(state, String(_row(state)["id"]), "praise")
	t.truth(r.get("ok", false), "a line can be taken")
	var f := state.foreign
	t.near(float(f.leaders["krasova"]["trust"]), 0.5 + PublicLineActions.MOVER["praise"], 1e-9, "the mover likes it")
	t.near(float(f.leaders["concert"]["trust"]), 0.5 - PublicLineActions.MOVER["praise"] * LeaderSim.RIVAL_SHARE, 1e-9, "their rival does not")
	t.near(float(f.leaders["veldoria"]["trust"]), 0.5 + PublicLineActions.VICTIM["praise"], 1e-9, "nor does the country it was done to")
	t.equal(_row(state)["line"], "praise", "the record says so")
	t.truth(not PublicLineActions.act(state, String(_row(state)["id"]), "criticise").get("ok", true), "a line is taken once")
	t.truth(not Agenda.world_lines(state).is_empty(), "and it is on the wire")


func _test_criticise_is_the_reverse(t) -> void:
	var state := _state_with_move()
	PublicLineActions.act(state, String(_row(state)["id"]), "criticise")
	var f := state.foreign
	t.near(float(f.leaders["krasova"]["trust"]), 0.5 + PublicLineActions.MOVER["criticise"], 1e-9, "the mover resents it")
	t.near(float(f.leaders["veldoria"]["trust"]), 0.5 + PublicLineActions.VICTIM["criticise"], 1e-9, "the country it was done to is glad")


func _test_quiet_costs_only_with_friends(t) -> void:
	var state := _state_with_move()
	PublicLineActions.act(state, String(_row(state)["id"]), "quiet")
	t.near(float(state.foreign.leaders["krasova"]["trust"]), 0.5, 1e-9, "no cost with a leader who expects nothing")
	var friendly := _state_with_move()
	friendly.foreign.leaders["krasova"]["trust"] = PublicLineActions.FRIEND_TRUST
	PublicLineActions.act(friendly, String(_row(friendly)["id"]), "quiet")
	t.near(float(friendly.foreign.leaders["krasova"]["trust"]), PublicLineActions.FRIEND_TRUST + PublicLineActions.QUIET_COST, 1e-9, "a friend notices")


func _test_a_move_left_alone_counts_as_quiet(t) -> void:
	var state := _state_with_move()
	state.foreign.leaders["krasova"]["trust"] = PublicLineActions.FRIEND_TRUST
	PublicLineActions.lapse(state)
	t.equal(_row(state)["line"], "", "not while it is fresh")
	state.day_index += PublicLineActions.WINDOW_DAYS + 1
	PublicLineActions.lapse(state)
	t.equal(_row(state)["line"], "quiet", "after the window it counts as silence")
	t.near(float(state.foreign.leaders["krasova"]["trust"]), PublicLineActions.FRIEND_TRUST + PublicLineActions.QUIET_COST, 1e-9, "at the same price")
	t.truth(not PublicLineActions.is_open(state, _row(state)), "and the line is closed")


func _test_what_can_be_answered(t) -> void:
	var state := _state_with_move()
	t.truth(PublicLineActions.is_open(state, _row(state)), "another country's move is open")
	var moved := {"lines": [] as Array[String], "stop": false}
	PowerSim._move(state, "krasova", state.country, "pressure", moved)
	t.truth(not PublicLineActions.is_open(state, _row(state)), "a move on Ardenia is not a matter for comment")
	t.equal(PublicLineActions.options(state, _row(state)), [], "and offers no options")
	t.truth(not PublicLineActions.act(state, "no_such", "praise").get("ok", true), "an unknown move is refused")
	var open := _state_with_move()
	t.truth(not PublicLineActions.act(open, String(_row(open)["id"]), "shout").get("ok", true), "an unknown line is refused")


func _test_the_snapshot_previews_each_line(t) -> void:
	var state := _state_with_move()
	var row: Dictionary = NativeGameScript._build_snapshot(state)["world_moves"][0]
	t.truth(bool(row["line_open"]), "the row is open")
	t.equal(row["options"].map(func(o: Dictionary) -> String: return String(o["id"])), ["praise", "criticise", "quiet"], "three lines to take")
	var praise: Dictionary = row["options"][0]
	var valen := String(state.foreign.leaders["krasova"]["name"])
	t.truth(praise["preview"].any(func(p: Dictionary) -> bool: return p["text"] == "%s trust +4" % valen and int(p["tone"]) == 1), "the hover shows the gain")
	t.truth(praise["preview"].any(func(p: Dictionary) -> bool: return int(p["tone"]) == -1), "and the cost")
	var keys: Array = row.keys()
	for key in ["id", "day_index", "date_text", "power", "actor", "actor_name", "verb", "target", "target_name", "leader_id", "speaker", "statement", "text", "large", "line", "line_open", "options"]:
		t.truth(key in keys, "the row has %s" % key)


func _test_opposition_can_speak(t) -> void:
	var state := _state_with_move()
	state.player.in_government = false
	t.truth(PublicLineActions.act(state, String(_row(state)["id"]), "praise").get("ok", false), "an opposition leader can take a line")


func _test_acts_change_trust(t) -> void:
	var state := Leaders._state()
	var f := state.foreign
	(state.world_country("krasova").relations["aldermark"] as Country.BilateralRelation).score = -0.8
	f.leaders["krasova"]["trust"] = 0.5
	f.leaders["concert"]["trust"] = 0.5
	t.truth(DiplomacyActions.act(state, "condemn", "krasova").get("ok", false), "sanity: the condemnation goes through")
	t.near(float(f.leaders["krasova"]["trust"]), 0.5 + LeaderSim.VERB_TRUST["condemn"], 1e-9, "condemning costs that leader's trust")
	t.near(float(f.leaders["concert"]["trust"]), 0.5 - LeaderSim.VERB_TRUST["condemn"] * LeaderSim.RIVAL_SHARE, 1e-9, "and earns a rival's")
	t.truth(Agenda.world_lines(state).any(func(l: String) -> bool: return l.contains(String(f.leaders["krasova"]["name"]))), "and the leader answers by name")
	var refused := Leaders._state()
	refused.player.in_government = false
	var before := float(refused.foreign.leaders["krasova"]["trust"])
	t.truth(not DiplomacyActions.act(refused, "impose_sanctions", "krasova").get("ok", true), "sanity: out of office it is refused")
	t.equal(float(refused.foreign.leaders["krasova"]["trust"]), before, "a refused act changes nothing")


func _test_a_summit_is_spoken_of(t) -> void:
	var state := Leaders._state()
	var before := float(state.foreign.leaders["veldoria"]["trust"])
	t.truth(DiplomacyActions.act(state, "hold_summit", "veldoria").get("ok", false), "sanity: the summit is held")
	t.near(float(state.foreign.leaders["veldoria"]["trust"]), before + LeaderSim.VERB_TRUST["hold_summit"], 1e-9, "a summit builds trust")
	t.truth(not Agenda.world_lines(state).is_empty(), "and the leader speaks")
	var line_count := Agenda.world_lines(state).size()
	LeaderSim.on_diplomacy(state, "improve_relations", "veldoria")
	t.equal(Agenda.world_lines(state).size(), line_count, "ordinary business needs no statement")


func _test_orientation_moves_the_powers(t) -> void:
	var state := Leaders._state()
	var f := state.foreign
	f.leaders["krasova"]["trust"] = 0.5
	f.leaders["concert"]["trust"] = 0.5
	LeaderSim.on_orientation(state, "union_member")
	t.truth(float(f.leaders["krasova"]["trust"]) > 0.5, "joining the Union pleases Krasova")
	t.truth(float(f.leaders["concert"]["trust"]) < 0.5, "and worries the Concert")
	var before := float(f.leaders["krasova"]["trust"])
	LeaderSim.on_orientation(state, "isf_renegotiate")
	t.equal(float(f.leaders["krasova"]["trust"]), before, "a verb no power cares about moves nothing")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_praise(t)
	_test_criticise_is_the_reverse(t)
	_test_quiet_costs_only_with_friends(t)
	_test_a_move_left_alone_counts_as_quiet(t)
	_test_what_can_be_answered(t)
	_test_the_snapshot_previews_each_line(t)
	_test_opposition_can_speak(t)
	_test_acts_change_trust(t)
	_test_a_summit_is_spoken_of(t)
	_test_orientation_moves_the_powers(t)
	quit(t.finish())
