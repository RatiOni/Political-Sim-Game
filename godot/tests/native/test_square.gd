extends SceneTree

## The square (stage "square"): the crowd outside the Assembly for each live
## movement, and the two answers a player can give it. Reading it writes
## nothing, and every refusal leaves the state as it was.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Movements = preload("res://tests/native/test_movements.gd")
const M = preload("res://scripts/native/sim/movements_sim.gd")
const Square = preload("res://scripts/native/presentation/stage/square.gd")
const Actions = preload("res://scripts/native/actions/stage/square.gd")
const Picture = preload("res://scripts/ui/stage/square_picture.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	_test_rows(t)
	_test_reading_writes_nothing(t)
	_test_banners(t)
	_test_day_by_day(t)
	_test_card(t)
	_test_speak(t)
	_test_speak_refusals(t)
	_test_concede(t)
	_test_concede_refusals(t)
	_test_save(t)
	quit(t.finish())


static func _formed(role := "government") -> GameState:
	var s: GameState = Movements._state(role)
	Movements._hold(s, [Movements.KEY], M.FORM_HARDSHIP, M.FORM_MONTHS)
	return s


static func _movement(s: GameState) -> Dictionary:
	return Movements._formed(s)


## On to the day its question arrives, and let every due beat land.
static func _deliver(s: GameState) -> void:
	s.day_index += 4
	for beat in Agenda.take_due(s):
		if String(beat.kind) == "follow_up":
			EventsSim.arrive_beat(s, beat.data)


static func _row(s: GameState) -> Dictionary:
	var rows: Array = Square.read_model(s).movements
	return {} if rows.is_empty() else rows[0]


func _refused(t, s: GameState, kind: String, id: String, label: String) -> void:
	var before := s.to_dict()
	var result: Dictionary = Actions.act(s, kind, {"movement_id": id})
	t.truth(not bool(result.ok) and String(result.get("error", "")) != "" and s.to_dict() == before,
		"%s is refused and changes nothing: %s" % [kind, label])


func _test_rows(t) -> void:
	t.equal(Square.read_model(Movements._state()).movements, [], "no movement, no crowd")
	var s := _formed()
	var row := _row(s)
	t.equal(String(row.get("id", "")), String(_movement(s).id), "a live movement has a crowd")
	t.equal(float(row.get("size", 0.0)), float(_movement(s).size), "sized by the movement")
	t.truth(not (String(row.get("name", "[draft]")) + String(row.get("demand", ""))).contains("[draft]"),
		"no placeholder tag reaches the player")
	t.equal(String(row.get("speak_reason", "?")), "", "you may speak to it")
	var m := _movement(s)
	m["status"] = "met"
	t.equal(Square.read_model(s).movements, [], "a met movement goes home")


func _test_reading_writes_nothing(t) -> void:
	for s: GameState in [_formed(), _formed("opposition"), Movements._live_formed("line")]:
		var before := s.to_dict()
		t.truth(not _row(s).is_empty(), "there is a crowd to read")
		t.equal(s.to_dict(), before, "reading the square writes nothing")


func _test_banners(t) -> void:
	var ids := {}
	for rows: Array in M._catalog().demands.values():
		for row: Dictionary in rows:
			ids[String(row.id)] = true
	t.truth(Square.BANNERS.has_all(ids.keys()), "every demand the game can make has its own words")
	for id: String in ids.keys() + ["some_new_act"]:
		var words: String = Square.banner(id)
		var legible := words != "" and words.length() <= 18
		for c in words:
			legible = legible and RegionDetails.GLYPHS.has(c)
		t.truth(legible, "%s has a banner the pixel font can draw: %s" % [id, words])
		# The painting is 640 across; the poles and cloth need the rest.
		t.truth(Picture.banner_width(words) <= 560.0, "%s: the banner fits the painting" % id)


func _test_day_by_day(t) -> void:
	var s := _formed()
	var m := _movement(s)
	var last := Calendar.days_in_month(s.year, s.month)
	s.day = 1
	var first := float(_row(s).get("shown", -1.0))
	t.near(first, float(m.size) * Square.GATHER, 1e-9, "a new movement's crowd starts gathering")
	s.day = last
	t.near(float(_row(s).get("shown", -1.0)), float(m.size), 1e-9, "and is all there by the month's end")
	s.day = (last + 1) / 2
	var mid := float(_row(s).get("shown", -1.0))
	t.truth(mid > first and mid < float(m.size), "filling up in between")
	var sizes: Array[float] = [float(m.size)]
	for value in [M.FORM_HARDSHIP, M.FORM_HARDSHIP - M.HYSTERESIS * 0.5]:
		var before := float(m.size)
		Movements._month(s, [Movements.KEY], value)
		sizes.append(float(m.size))
		s.day = 1
		t.near(float(_row(s).get("shown", -1.0)), before, 1e-9, "a month starts from last month's crowd (hardship %.3f)" % value)
		s.day = last
		t.near(float(_row(s).get("shown", -1.0)), float(m.size), 1e-9, "and ends at this month's")
	t.truth(sizes[1] > sizes[0] and sizes[2] < sizes[1], "one month grew, the next thinned")


func _test_card(t) -> void:
	var s := _formed()
	var id := String(_movement(s).id)
	t.equal(Square.card_state(s, id), "coming", "its question is on the way")
	_deliver(s)
	t.equal(Square.card_state(s, id), "pending", "then on the desk")
	EventActions.resolve(s, "movement_formed", "ignore")
	t.equal(Square.card_state(s, id), "none", "then answered")
	var two := Movements._state()
	Movements._hold(two, [Movements.KEY, "anera:rural_households"], M.FORM_HARDSHIP, M.FORM_MONTHS)
	var live := M.live(two)
	t.equal(live.size(), 2, "two movements form")
	if live.size() == 2:
		_deliver(two)
		var states := [Square.card_state(two, String(live[0].id)), Square.card_state(two, String(live[1].id))]
		states.sort()
		t.equal(states, ["coming", "pending"], "the second question waits behind the first")


func _test_speak(t) -> void:
	for role in ["government", "opposition"]:
		var s := _formed(role)
		var m := _movement(s)
		var size := float(m.size)
		var capital := s.player.political_capital
		t.truth(bool(Actions.act(s, "speak", {"movement_id": m.id}).ok), "you speak to the crowd (%s)" % role)
		t.near(s.player.political_capital, capital - Square.SPEAK_COST, 1e-9, "for its price")
		t.near(float(m.size), size * (1.0 - Square.SPEAK_SHRINK), 1e-12, "and it thins by a tenth")
		t.equal(Square.speak_reason(s, String(m.id)), Square.TEXT.spoken, "once per movement")
		_refused(t, s, "speak", String(m.id), "a second time")


func _test_speak_refusals(t) -> void:
	var poor := _formed()
	poor.player.political_capital = Square.SPEAK_COST - 1.0
	_refused(t, poor, "speak", String(_movement(poor).id), "no political capital")
	var forming := _formed()
	forming.domestic.pending_formation = {"year": 1996}
	_refused(t, forming, "speak", String(_movement(forming).id), "a government is being formed")
	_refused(t, _formed(), "speak", "nope", "no such movement")


func _test_concede(t) -> void:
	var s := _formed()
	var m := _movement(s)
	_deliver(s)
	var card := _formed()
	_deliver(card)
	t.equal(Square.concede_reason(s, String(m.id)), "", "conceding is open once they ask")
	t.truth(bool(Actions.act(s, "concede", {"movement_id": m.id}).ok), "you give them what they ask")
	t.truth(bool(EventActions.resolve(card, "movement_formed", "meet").ok), "as the card's Meet")
	t.equal(s.to_dict(), card.to_dict(), "conceding is exactly the card's Meet")
	t.equal(String(m.answer), "meet", "the movement has its answer")
	# The question gone without an answer: the movement still takes one.
	var later := _formed()
	var n := _movement(later)
	later.day_index += 4
	Agenda.take_due(later)
	t.truth(bool(Actions.act(later, "concede", {"movement_id": n.id}).ok) and String(n.answer) == "meet",
		"conceding with no question on the desk")


func _test_concede_refusals(t) -> void:
	var early := _formed()
	_refused(t, early, "concede", String(_movement(early).id), "its question has not arrived")
	var promised := _formed()
	_deliver(promised)
	Actions.act(promised, "concede", {"movement_id": _movement(promised).id})
	_refused(t, promised, "concede", String(_movement(promised).id), "already promised")
	var opposition := _formed("opposition")
	_deliver(opposition)
	_refused(t, opposition, "concede", String(_movement(opposition).id), "not the government")
	t.equal(Square.concede_reason(opposition, String(_movement(opposition).id)), Square.TEXT.opposition, "and says so")
	var taking := _formed("opposition")
	taking.player.in_government = true
	_refused(t, taking, "concede", String(_movement(taking).id), "asked of the last government, not yet of you")
	var forming := _formed()
	_deliver(forming)
	forming.domestic.pending_formation = {"year": 1996}
	_refused(t, forming, "concede", String(_movement(forming).id), "a government is being formed")
	_refused(t, _formed(), "concede", "nope", "no such movement")


func _test_save(t) -> void:
	var s := _formed()
	var m := _movement(s)
	Actions.act(s, "speak", {"movement_id": m.id})
	var back := GameState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	t.truth(StateValidator.validate(back).is_empty(), "the loaded state is accepted")
	t.truth(Square.has_spoken(back, String(m.id)), "who you have spoken to survives a save")
	t.near(float(_movement(back).size), float(m.size), 1e-12, "and so does the thinner crowd")
	_refused(t, back, "speak", String(m.id), "again after a load")
	var old := s.to_dict()
	(old["campaign_meta"] as Dictionary).erase(Square.KEY)
	t.truth(not Square.has_spoken(GameState.from_dict(old), String(m.id)), "an older save has spoken to no one")
