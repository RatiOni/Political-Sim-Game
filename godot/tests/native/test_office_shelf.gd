extends SceneTree

## The office's objects: each one is there exactly when the player's decision
## behind it is in state, and not otherwise. They and the seen list survive
## save and load, and looking at them writes nothing but the seen list.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Office = preload("res://scripts/native/presentation/stage/office.gd")
const RoomOffice = preload("res://scripts/ui/desk/room_office.gd")
const SEED := 424242
const SLOT := "zz_office"


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	_test_a_new_office_is_bare(t)
	_test_miners_lamp(t)
	_test_bound_volumes(t)
	_test_front_pages(t)
	_test_plaques(t)
	_test_treaty_flags(t)
	_test_vasca_file(t)
	_test_vetrenka_map(t)
	_test_desk_outcomes(t)
	_test_save_and_load(t)
	_test_the_seen_list(t)
	_test_a_long_campaign_fits_the_room(t)
	for suffix in ["", ".tmp", ".bak"]:
		var path := "user://saves/%s.json%s" % [SLOT, suffix]
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	quit(t.finish())


static func _state() -> GameState:
	return Fixtures._state("government", SEED)


static func _objects(state: GameState) -> Array:
	return Office.read_model(state)["objects"]


static func _of(state: GameState, kind: String) -> Array:
	return _objects(state).filter(func(o: Dictionary) -> bool: return o["kind"] == kind)


## Lands the situation the way a drawn beat does (its subject included); a
## report takes effect as it lands.
static func _arrive(state: GameState, event_id: String) -> bool:
	var beat := {"event_id": event_id, "target_country_id": "", "follows_on": false}
	return String(EventsSim.arrive_beat(state, beat)["line"]) != ""


static func _decide(state: GameState, event_id: String, option_id: String) -> bool:
	state.player.political_capital = 500.0
	return _arrive(state, event_id) and bool(EventActions.resolve(state, event_id, option_id).get("ok", false))


## Left unanswered past its day, so the default takes it (the game's own path).
static func _ignore(state: GameState, event_id: String) -> bool:
	if not _arrive(state, event_id):
		return false
	state.pending_situations[-1].deadline_day_index = state.day_index - 1
	EventsSim.lapse_due(state)
	return true


static func _give_seats(state: GameState, faction_id: String) -> void:
	var total := Fixtures._total_seats(state)
	for f in state.country.factions:
		f.seats = total if f.id == faction_id else 0


## Proposes and resolves a catalogue bill; the law's final status ("" refused).
static func _vote(state: GameState, bill_id: String) -> String:
	state.player.political_capital = 500.0
	if not LawActions.propose(state, bill_id).get("ok", false):
		return ""
	var law: Law = state.pending_law
	state.pending_law = null
	LawActions.resolve(state, law)
	return law.status


## Catalogue bills until one ends with `status`; its id.
static func _first_ending(state: GameState, status: String) -> String:
	for law in LawActions.catalog_laws():
		if state.law_history.any(func(l: Law) -> bool: return l.id == law.id):
			continue
		if _vote(state, law.id) == status:
			return law.id
	return ""


## Starts the first programme any region allows and runs it to its end.
static func _finish_a_programme(state: GameState) -> Dictionary:
	var content := ContentRepository.load_all()
	for region_id in state.regions:
		for row in RegionalProgramActions.options_for(state, String(region_id), content):
			if not row["eligible"]:
				continue
			RegionalProgramActions.start(state, String(region_id), String(row["id"]), content)
			var programme: RegionState.RegionalProgram = state.regional_programs[-1]
			programme.months_active = programme.duration - 1
			NativeGameScript.next_month(state)
			return {"region": String(region_id), "name": String(row["name"])}
	return {}


func _test_a_new_office_is_bare(t) -> void:
	t.equal(Office.read_model(_state()), {"objects": [], "seen": []}, "a new campaign's office holds nothing yet")


func _test_miners_lamp(t) -> void:
	var kept := _state()
	t.truth(_decide(kept, "haldovo_pit_failing", "keep_working"), "sanity: the pit can be kept working")
	var lamps := _of(kept, "lamp")
	t.equal(lamps.size(), 1, "keeping the pit open puts a miner's lamp in the office")
	if lamps.size() == 1:
		t.equal([lamps[0]["name"], lamps[0]["date"]], [Office.LAMP, TrailText.month_year(kept, kept.turn)], "named and dated the month it was decided")
	for option in ["managed_closure", "let_close"]:
		var shut := _state()
		t.truth(_decide(shut, "haldovo_pit_failing", option), "sanity: %s can be chosen" % option)
		t.equal(_of(shut, "lamp"), [], "%s leaves no lamp" % option)
	var ignored := _state()
	t.truth(_ignore(ignored, "haldovo_pit_failing"), "sanity: the pit question lapses")
	t.equal(_of(ignored, "lamp"), [], "nor does leaving the question unanswered")
	t.truth(_decide(kept, "haldovo_pit_failing", "let_close"), "sanity: the pit can be let go a year later")
	t.equal(_of(kept, "lamp").size(), 1, "a winter paid for keeps its lamp after the pit shuts")


func _test_bound_volumes(t) -> void:
	var state := _state()
	_give_seats(state, Fixtures._rival_id(state))
	var voted_down := _first_ending(state, "rejected")
	t.truth(voted_down != "", "sanity: some bill is voted down")
	var shelf := func() -> Array: return _of(state, "book").map(func(o: Dictionary) -> String: return o["id"])
	t.truth(not shelf.call().has("book:%s" % voted_down), "a bill voted down binds no volume")
	var before: Array = shelf.call()
	_give_seats(state, state.player.faction_id)
	var passed := _first_ending(state, "enacted")
	t.truth(passed != "", "sanity: some bill passes")
	t.equal(shelf.call(), before + ["book:%s" % passed], "a law you passed is a bound volume")
	var mine: Array = _of(state, "book").filter(func(o: Dictionary) -> bool: return o["id"] == "book:%s" % passed)
	var law: Law = state.law_history[-1]
	if mine.size() == 1:
		t.equal([mine[0]["name"], mine[0]["date"]], [law.name, TrailText.month_year(state, law.enacted_turn)], "with its name and date")
	var count: int = shelf.call().size()
	var theirs := Law.from_dict(law.to_dict())
	theirs.id = "their_own_act"
	theirs.proposed_by = Fixtures._rival_id(state)
	state.law_history.append(theirs)
	t.equal(shelf.call().size(), count, "a law another government passed is not yours")
	state.player.political_capital = 500.0
	var repealed: Dictionary = LawActions.repeal(state, passed)
	t.truth(repealed.get("ok", false), "sanity: your law can be repealed (%s)" % repealed.get("error", ""))
	t.equal(shelf.call().size(), count, "repealing it leaves the volume on the shelf")
	var again := Law.from_dict(law.to_dict())
	again.status = "enacted"
	again.enacted_turn = state.turn + 5
	state.law_history.append(again)
	t.equal(shelf.call().size(), count, "passing the same act again adds no second volume")


func _test_front_pages(t) -> void:
	var held := _state()
	Fixtures._make_landslide(held, held.player.faction_id)
	Elections.hold(held, false)
	var fronts := _of(held, "front")
	t.equal(fronts.size(), 1, "an election leaves one framed front page")
	if fronts.size() == 1:
		t.equal([fronts[0]["name"], fronts[0]["won"], fronts[0]["date"]],
			[Office.FRONT_HELD, true, TrailText.month_year(held, held.election_history[0].turn)], "holding office reads as held")
	var lost := _state()
	Fixtures._make_landslide(lost, Fixtures._rival_id(lost))
	Elections.hold(lost, false)
	t.truth(lost.election_history[-1].player_lost_office, "sanity: the government falls")
	t.equal([_of(lost, "front")[0]["name"], _of(lost, "front")[0]["won"]], [Office.FRONT_LOST, false], "losing office reads as lost")
	Fixtures._make_landslide(lost, lost.player.faction_id)
	lost.turn += 48
	Elections.hold(lost, false)
	var names := _of(lost, "front").map(func(o: Dictionary) -> String: return o["name"])
	t.equal(names, [Office.FRONT_LOST, Office.FRONT_TOOK], "one page per election, oldest first, and winning back reads as taken")
	var out := Fixtures._state("opposition", SEED)
	Fixtures._make_landslide(out, out.ruling_faction_id)
	Elections.hold(out, false)
	t.equal(_of(out, "front")[0]["name"], Office.FRONT_OPPOSITION, "staying out reads as opposition")
	var waiting := _state()
	waiting.domestic.interactive_elections = true
	Elections.hold(waiting, false)
	t.truth(not waiting.domestic.pending_formation.is_empty(), "sanity: the result waits for a government")
	t.equal([_of(waiting, "front")[0]["name"], _of(waiting, "front")[0]["won"]], [Office.FRONT_PENDING, false],
		"a result not yet settled claims no winner")


func _test_plaques(t) -> void:
	var state := _state()
	var content := ContentRepository.load_all()
	var started := false
	for region_id in state.regions:
		for row in RegionalProgramActions.options_for(state, String(region_id), content):
			if not started and row["eligible"]:
				started = RegionalProgramActions.start(state, String(region_id), String(row["id"]), content).get("ok", false)
	t.truth(started, "sanity: a programme starts")
	t.equal(_of(state, "plaque"), [], "a programme still under way has no plaque")
	var done := _state()
	var finished := _finish_a_programme(done)
	var plaques := _of(done, "plaque")
	t.equal(plaques.size(), 1, "a finished regional programme hangs a plaque")
	if plaques.size() == 1:
		var region_id: String = finished["region"]
		var row: Dictionary = done.regions[region_id].programmes_done[0]
		t.equal([plaques[0]["name"], plaques[0]["date"]],
			["%s, %s" % [finished["name"], TrailText.region_name(region_id)], TrailText.month_year(done, int(row["month"]))],
			"naming the programme, the region and the month")


func _test_treaty_flags(t) -> void:
	var state := _state()
	var other := ""
	for c in state.world:
		if other == "" and DiplomacyActions.reason_for(state, "trade_agreement", c.id) == "":
			other = c.id
	t.truth(DiplomacyActions.act(state, "trade_agreement", other).get("ok", false), "sanity: a trade pact is signed")
	var flags := _of(state, "flag")
	t.equal(flags.size(), 1, "a treaty you signed stands as a small flag")
	if flags.size() == 1:
		t.equal([flags[0]["country"], flags[0]["name"], flags[0]["date"]],
			[other, "Trade Agreement with %s" % state.world_country(other).name, TrailText.month_year(state, state.turn)],
			"of that country, named and dated")
	for rel in DiplomacySim.pair(state, other):
		(rel as Country.BilateralRelation).score = 0.9
	if DiplomacyActions.reason_for(state, "defense_pact", other) == "":
		DiplomacyActions.act(state, "defense_pact", other)
		t.equal(_of(state, "flag").size(), 2, "a defence pact stands beside it")
	var treaty_ids: Array = (DiplomacySim.pair(state, other)[0] as Country.BilateralRelation).treaties.map(
		func(tr: Dictionary) -> String: return String(tr["id"]))
	for treaty_id in treaty_ids:
		t.truth(DiplomacyActions.act(state, "break_treaty", other, treaty_id).get("ok", false), "sanity: %s is torn up" % treaty_id)
	t.equal(_of(state, "flag"), [], "a treaty torn up takes its flag with it")


func _test_vasca_file(t) -> void:
	var endings := [
		["vasca_crackdown_works", "public_trial", "captured"],
		["vasca_last_stand", "storm_it", "dead"],
		["vasca_last_stand", "negotiate_exit", "exiled"],
		["vasca_amnesty_holds", "formalise", "isolated"],
		["vasca_last_stand", "let_it_lie", "unresolved"],
	]
	for c in endings:
		var state := _state()
		t.truth(_decide(state, c[0], c[1]), "sanity: %s/%s resolves" % [c[0], c[1]])
		var files := _of(state, "vasca")
		t.equal(files.map(func(o: Dictionary) -> String: return o["name"]), [Office.VASCA_NAMES[c[2]]],
			"the Vasca file records '%s'" % c[2])
	var open := _state()
	_decide(open, "vasca_stirs", "crackdown")
	t.equal(_of(open, "vasca"), [], "a story still running has no file")
	var drifted := _state()
	t.truth(_ignore(drifted, "vasca_last_stand"), "sanity: the last stand lapses")
	t.equal(drifted.campaign_meta.get("vasca_status", ""), "unresolved", "sanity: ignoring the last stand still ends the story")
	t.equal(_of(drifted, "vasca"), [], "but a file you never touched is not on your desk")


func _test_vetrenka_map(t) -> void:
	for status in Arcs.VETRENKA_REGION_OUTCOMES:
		t.truth(String(Office.VETRENKA_NAMES.get(status, "")) != "", "every ending of the line has a name: %s" % status)
	var peace := _state()
	t.truth(_decide(peace, "vetrenka_crossroads", "settlement"), "sanity: talks can be opened")
	t.equal(_of(peace, "vetrenka"), [], "talks still running hang no map")
	t.truth(_arrive(peace, "vetrenka_settled"), "sanity: the talks settle")   # a report: it lands signed
	t.equal(_of(peace, "vetrenka").map(func(o: Dictionary) -> String: return o["name"]), [Office.VETRENKA_NAMES["settled"]],
		"a settlement you chose hangs its map")
	var hardened := _state()
	t.truth(_ignore(hardened, "vetrenka_crossroads"), "sanity: the crossroads lapses")
	t.truth(_arrive(hardened, "vetrenka_partition"), "sanity: the line becomes a border")
	t.truth(_arrive(hardened, "vetrenka_normalised"), "sanity: and nobody asks about it")
	t.equal(hardened.campaign_meta.get("vetrenka_status", ""), "partitioned", "sanity: the line hardens by itself")
	t.equal(_of(hardened, "vetrenka"), [], "a line that hardened by inattention hangs no map")
	var defended := _state()
	_ignore(defended, "vetrenka_crossroads")
	_arrive(defended, "vetrenka_partition")
	t.truth(_decide(defended, "vetrenka_backlash", "defend_the_line"), "sanity: the line can be defended")
	t.equal(_of(defended, "vetrenka").map(func(o: Dictionary) -> String: return o["name"]), [Office.VETRENKA_NAMES["partitioned"]],
		"a line you chose to defend hangs its map")


static func _month(state: GameState) -> void:
	state.turn += 1
	SecuritySim.monthly(state)


## A desk operation funded to its last step, then the month that finishes it.
static func _complete(state: GameState, kind: String) -> bool:
	if not SecurityActions.act(state, kind, {}).get("ok", false):
		return false
	state.security.operation.progress = float(SecuritySim.SPECS[kind]["months"]) - 0.01
	_month(state)
	return state.security.operation == null and String(state.security.reports.back().outcome) == "completed"


## The security desk moves the line after the story has closed and writes no
## history row: its outcome still hangs the map, dated by the desk and new.
func _test_desk_outcomes(t) -> void:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": SEED})
	var state: GameState = game._state
	BudgetSim.ensure_budget_state(state)
	MinistriesSim.ensure_ministries(state)
	state.campaign_meta["vetrenka_status"] = "partitioned"
	t.equal(_of(state, "vetrenka"), [], "a line nobody answered for hangs no map")
	# An unfunded army in an unstable country is routed.
	var allocations: Dictionary = state.active_budget.allocations.duplicate()
	var stability := state.stability_value
	for id in MinistriesSim.envelope_ids("Defense"):
		state.active_budget.allocations[id] = 0.0
	state.security.readiness = 0.56
	state.stability_value = 0.15
	t.truth(SecurityActions.act(state, "campaign", {}).get("ok", false), "sanity: the weak campaign launches")
	_month(state)
	t.equal(SecuritySim.status(state), "routed", "sanity: it is routed")
	var routed := _of(state, "vetrenka")
	t.equal(routed.map(func(o: Dictionary) -> Array: return [o["name"], o["date"]]),
		[[Office.VETRENKA_NAMES["routed"], TrailText.month_year(state, state.turn)]], "the desk's rout hangs the map")
	state.active_budget.allocations = allocations
	state.stability_value = stability
	t.truth(_complete(state, "talks"), "sanity: talks settle the line")
	var settled := _of(state, "vetrenka")
	t.equal(settled.map(func(o: Dictionary) -> String: return o["name"]), [Office.VETRENKA_NAMES["settled"]],
		"and the desk's talks rehang it")
	t.truth(settled.size() == 1 and routed.size() == 1 and settled[0]["id"] != routed[0]["id"], "a changed map is new again")
	t.truth(game.save(SLOT).get("ok", false) and game.load(SLOT).get("ok", false), "the campaign saves and loads")
	t.equal(_of(game._state, "vetrenka"), settled, "after loading, the same map and date")


func _test_save_and_load(t) -> void:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": SEED})
	var state: GameState = game._state
	_decide(state, "haldovo_pit_failing", "keep_working")
	_decide(state, "vasca_last_stand", "negotiate_exit")
	_decide(state, "vetrenka_crossroads", "settlement")
	_arrive(state, "vetrenka_settled")
	_give_seats(state, state.player.faction_id)
	_first_ending(state, "enacted")
	for c in state.world:
		if DiplomacyActions.reason_for(state, "trade_agreement", c.id) == "":
			DiplomacyActions.act(state, "trade_agreement", c.id)
			break
	_finish_a_programme(state)
	Elections.hold(state, false)
	var before := Office.read_model(state)
	var kinds := {}
	for o in before["objects"]:
		kinds[o["kind"]] = true
	t.equal(kinds.keys().size(), 7, "sanity: every kind of object is in the room: %s" % [kinds.keys()])
	var ids: Array = (before["objects"] as Array).map(func(o: Dictionary) -> String: return o["id"])
	t.truth(game.stage_note("office", "seen", {"ids": ids}).get("ok", false), "the visit is remembered")
	t.truth(not game.snapshot()["stage"].has("office"), "the dashboard's snapshot does not build the room")
	t.equal(game.stage_query("office"), {"objects": before["objects"], "seen": ids}, "the room is read when it is asked for")
	var saved: Dictionary = game.save(SLOT)
	t.truth(saved.get("ok", false), "the campaign saves: %s" % saved.get("error", ""))
	var loaded: Dictionary = game.load(SLOT)
	t.truth(loaded.get("ok", false), "and loads: %s" % loaded.get("error", ""))
	t.equal(Office.read_model(game._state), {"objects": before["objects"], "seen": ids},
		"after loading, the same objects and the same ones seen")


func _test_the_seen_list(t) -> void:
	var game: Node = root.get_node("NativeGame")
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": SEED})
	_decide(game._state, "haldovo_pit_failing", "keep_working")
	game.snapshot()   # anything a snapshot fills in is in place before the compare
	var before: Dictionary = game._state.to_dict()
	t.truth(not game.stage_note("office", "seen", {"ids": "lamp"}).get("ok", true), "a list that is not a list is refused")
	t.truth(not game.stage_note("office", "redecorate", {}).get("ok", true), "an unknown move is refused")
	t.equal(game._state.to_dict(), before, "refusals write nothing")
	t.truth(game.stage_note("office", "seen", {"ids": ["lamp"]}).get("ok", false), "seeing the lamp is recorded")
	var after: Dictionary = game._state.to_dict()
	t.equal(after["campaign_meta"].get("office"), {"seen": ["lamp"]}, "in the office's own corner of the campaign")
	after["campaign_meta"].erase("office")
	t.equal(after, before, "and nothing else changes: no roll, no reaction line")
	t.equal(Office.read_model(game._state)["seen"], ["lamp"], "the office knows what was seen")


func _test_a_long_campaign_fits_the_room(t) -> void:
	var objects: Array = [{"id": "lamp", "kind": "lamp"}, {"id": "vasca", "kind": "vasca"}, {"id": "vetrenka", "kind": "vetrenka"}]
	var counts := {"book": 90, "front": 12, "plaque": 48, "flag": 16}
	for kind in counts:
		for i in int(counts[kind]):
			objects.append({"id": "%s:%d" % [kind, i], "kind": kind})
	var slots: Array = RoomOffice.layout(objects)
	t.equal(slots.size(), objects.size(), "every object gets a place")
	var hanging := slots.filter(func(s: Dictionary) -> bool:
		return s["object"]["kind"] == "flag" and not is_equal_approx((s["rect"] as Rect2).end.y, RoomOffice.FLAGS.end.y))
	t.equal(hanging, [], "every flag stands on the desk")
	t.truth(RoomOffice.VETRENKA.all(func(p: Vector2) -> bool: return p.x < RoomOffice.MAP_FROM.x + RoomOffice.MAP_SIZE.x * 0.3),
		"the framed map has Vetrenka in the west")
	var room := Rect2(Vector2.ZERO, DeskView.SPACE)
	var outside := slots.filter(func(s: Dictionary) -> bool: return not room.encloses(s["rect"]))
	t.equal(outside, [], "inside the room")
	var clashes: Array = []
	for i in slots.size():
		for j in range(i + 1, slots.size()):
			if (slots[i]["rect"] as Rect2).grow(-0.1).intersects((slots[j]["rect"] as Rect2).grow(-0.1)):
				clashes.append([slots[i]["object"]["id"], slots[j]["object"]["id"]])
	t.equal(clashes, [], "and none on top of another")
