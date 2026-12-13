extends SceneTree

## Foreign Affairs once sat at 106% with two trade pacts
## and a competence-96 minister. Three treaties and an able minister stay under 80%.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Polls = preload("res://tests/native/test_polls.gd")


func _owner_state() -> GameState:
	var state := Polls._state("government", 11)
	ForeignSim.ensure(state)
	for _m in range(32):
		Polls.ordinary_programme(state)
		NativeGameScript.next_month(state)
	for m in state.ministers:
		if m.portfolio == "Foreign Affairs":
			m.competence = 0.96
	return state


func _sign(state: GameState, count: int) -> int:
	var signed := 0
	for c in state.world:
		if signed >= count:
			break
		if DiplomacyActions.act(state, "trade_agreement", c.id).get("ok", false):
			signed += 1
	return signed


func _test_three_treaties_leave_room(t) -> void:
	var state := _owner_state()
	t.equal(_sign(state, 3), 3, "three trade pacts signed")
	var load := float(MinistryGate.load_of(state, "Foreign Affairs")["load"])
	t.truth(load < 0.80, "three treaties and an able minister sit under 80%% (%.0f%%)" % (load * 100.0))
	var more := _sign(state, 4)
	var after := float(MinistryGate.load_of(state, "Foreign Affairs")["load"])
	var capacity := float(MinistryGate.load_of(state, "Foreign Affairs")["capacity"])
	t.near(after - load, more * MinistriesSim.TREATY_LOAD / capacity, 1e-6, "each further treaty still adds its share of work")


func _test_foreign_affairs_is_lighter_than_home_ministries(t) -> void:
	var state := _owner_state()
	var fa: Dictionary = MinistriesSim.workload_breakdown(state, "Foreign Affairs")
	var interior: Dictionary = MinistriesSim.workload_breakdown(state, "Interior")
	t.truth(float(fa["ordinary administration"]) < float(interior["ordinary administration"]),
		"Foreign Affairs' day job is lighter than Interior's")
	t.equal(float(interior["ordinary administration"]), MinistriesSim.BASE_WORKLOAD, "home ministries keep the ordinary load")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_three_treaties_leave_room(t)
	_test_foreign_affairs_is_lighter_than_home_ministries(t)
	quit(t.finish())
