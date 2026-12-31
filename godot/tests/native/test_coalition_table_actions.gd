extends SceneTree

## The morning-after table's data and its one move. The read model speaks only
## while a government is being formed; two ministries change hands between
## parties of the new government, nothing else moves, and it survives a save.

const T = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
const Model = preload("res://scripts/native/presentation/stage/coalition_table.gd")
const SLOT := "test_coalition_table_actions"


func _initialize() -> void:
	var t := T.new()
	var game = NativeGameScript.new()
	root.add_child(game)
	_new_campaign(game, "government")
	_test_the_read_model(t, game)
	_test_the_swap(t, game)
	_test_open_stories_follow_their_minister(t, game)
	_test_the_swap_refusals(t, game)
	_new_campaign(game, "opposition")
	_test_no_ask_from_opposition(t, game)
	game.free()
	quit(t.finish())


static func _new_campaign(game: Node, role: String) -> void:
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": 424242, "interactive_elections": true})


static func _to_election(game: Node) -> GameState:
	var s: GameState = game._state
	s.turn = 47
	s.year = 1997
	s.month = 2
	s.day = 28
	s.active_budget.year = s.year  # the settlement moves with the date, so it saves
	game.advance_day()
	return game._state


## The first willing offer of at least two parties that leaves both holding a ministry.
static func _shared_offer(s: GameState) -> Dictionary:
	for option in Elections.coalition_options(s):
		if not bool(option.willing) or (option.faction_ids as Array).size() < 2:
			continue
		var trial := GameState.from_dict(s.to_dict())
		Elections.settle(trial, option.faction_ids)
		var holders := {}
		for m in trial.ministers:
			holders[m.faction_id] = true
		if holders.size() >= 2:
			return option
	return {}


static func _holder(s: GameState, portfolio: String) -> Minister:
	return CabinetActions._minister_for(s, portfolio)


static func _portfolio_of(s: GameState, own: bool) -> String:
	for m in s.ministers:
		if (m.faction_id == s.player.faction_id) == own:
			return m.portfolio
	return ""


func _test_the_read_model(t, game: Node) -> void:
	var s: GameState = game._state
	t.equal(Model.read_model(s), {}, "nothing to say before an election")
	s = _to_election(game)
	t.truth(not s.domestic.pending_formation.is_empty(), "the election waits for a government")
	var model: Dictionary = Model.read_model(s)
	var own := Elections._faction(s, s.player.faction_id)
	var others := 0
	for f in s.country.factions:
		if f == own or f.seats <= 0:
			t.truth(not model.parties.has(f.id), "%s has no row" % f.id)
			continue
		others += 1
		var row: Dictionary = model.parties.get(f.id, {})
		t.equal(row.get("leader"), f.leader, "%s: the leader is named" % f.id)
		t.equal(row.get("demand"), TrailDemands.demand_for(s, f), "%s: the demand is the engine's" % f.id)
		t.equal(row.get("refusal"), Elections.partner_refusal(own, f), "%s: the refusal is the engine's" % f.id)
	t.truth(others > 0, "there is somebody to bargain with")
	t.equal(game.snapshot().get("stage", {}).get("coalition_table"), model, "the snapshot carries it")
	t.equal(game.stage_action("coalition_table", "swap", {"a": "Finance", "b": "Justice"}).get("ok", true), false,
		"no swapping while the government is still being formed")


func _test_the_swap(t, game: Node) -> void:
	var s: GameState = game._state
	var option := _shared_offer(s)
	t.truth(not option.is_empty(), "the count leaves a government two parties share")
	if option.is_empty():
		return
	t.truth(game.domestic_action("coalition", {"faction_ids": option.faction_ids}).get("ok", false), "it takes office")
	s = game._state
	t.equal(Model.read_model(s), {}, "the model is empty once formed")
	var a := _portfolio_of(s, true)
	var b := _portfolio_of(s, false)
	var mine := _holder(s, a)
	var theirs := _holder(s, b)
	# A standing task belongs to the ministry, not to the person leaving it.
	mine.task = {"id": "chase_arrears", "target": "", "since": s.turn}
	var before := s.to_dict()
	var swapped: Dictionary = game.stage_action("coalition_table", "swap", {"a": a, "b": b})
	t.truth(swapped.get("ok", false), "two parties swap ministries: %s" % swapped.get("error", ""))
	s = game._state
	t.equal(_holder(s, a).id, theirs.id, "%s passes to the partner's minister" % a)
	t.equal(_holder(s, b).id, mine.id, "%s passes to mine" % b)
	t.equal(_holder(s, a).task.get("id"), "chase_arrears", "the task stays with its ministry")
	t.truth(_holder(s, b).task.is_empty(), "and does not follow the minister out")
	var after := s.to_dict()
	after.erase("ministers")
	var rest := before.duplicate(true)
	rest.erase("ministers")
	t.equal(after, rest, "nothing but the cabinet moves")
	t.truth(StateValidator.validate(s).is_empty(), "the swapped cabinet is valid: %s" % str(StateValidator.validate(s)))

	var full := s.to_dict()
	var saved: Dictionary = game.save(SLOT)
	t.truth(saved.get("ok", false), "a swapped cabinet saves: %s" % saved.get("error", ""))
	var loaded: Dictionary = game.load(SLOT)
	t.truth(loaded.get("ok", false), "and loads: %s" % loaded.get("error", ""))
	t.equal(game._state.to_dict(), full, "and the save holds the swap")
	DirAccess.remove_absolute(String(saved.get("path", "")))

	# Swapping back restores the cabinet the game staffed.
	t.truth(game.stage_action("coalition_table", "swap", {"a": a, "b": b}).get("ok", false), "and back again")
	t.equal(game._state.to_dict(), before, "swapping back is the untouched state")


## A situation, a waiting follow-up and a dated beat keep their minister, so
## they must name the ministry that minister now runs.
func _test_open_stories_follow_their_minister(t, game: Node) -> void:
	var s: GameState = game._state
	var a := _portfolio_of(s, true)
	var b := _portfolio_of(s, false)
	var mine := _holder(s, a)
	var theirs := _holder(s, b)
	var story := Situation.new()
	story.event_id = "cabinet_corruption_expose"
	story.subject = {"minister_id": mine.id, "minister": mine.name, "portfolio": a}
	s.pending_situations.append(story)
	s.scheduled_events.append({"event_id": "a_schemer_confronted", "due_turn": s.turn + 1,
		"subject": {"minister_id": theirs.id, "minister": theirs.name, "portfolio": b}})
	Agenda.schedule(s, s.day_index + 2, "follow_up", {"event_id": "a_schemer_moves",
		"subject": {"minister_id": mine.id, "minister": mine.name, "portfolio": a}})
	var before := s.to_dict()
	t.truth(game.stage_action("coalition_table", "swap", {"a": a, "b": b}).get("ok", false), "swapping with stories open")
	s = game._state
	t.equal(s.pending_situations[-1].subject.portfolio, b, "an open situation names the new ministry")
	t.equal(s.scheduled_events[-1].subject.portfolio, a, "so does a waiting follow-up")
	t.equal(Agenda._beats(s)[-1].data.subject.portfolio, b, "and a dated beat")
	game.stage_action("coalition_table", "swap", {"a": a, "b": b})
	t.equal(game._state.to_dict(), before, "and swapping back restores them")


## Coming from opposition there is no cabinet yet to read an ask from.
func _test_no_ask_from_opposition(t, game: Node) -> void:
	var s := _to_election(game)
	t.truth(not s.domestic.pending_formation.is_empty(), "an opposition reaches an election")
	t.equal(s.domestic.pending_formation.get("was_governing"), false, "from outside government")
	var parties: Dictionary = Model.read_model(s).get("parties", {})
	t.truth(not parties.is_empty(), "there are parties to show")
	for id in parties:
		t.equal(parties[id].demand, {}, "%s: no ask yet" % id)


func _test_the_swap_refusals(t, game: Node) -> void:
	var s: GameState = game._state
	var a := _portfolio_of(s, true)
	var same := ""
	for m in s.ministers:
		if m.faction_id == _holder(s, a).faction_id and m.portfolio != a:
			same = m.portfolio
	var b := _portfolio_of(s, false)
	var before := s.to_dict()
	for attempt in [["swap", a, same], ["swap", a, "Nowhere"], ["swap", a, a], ["other", a, b]]:
		if String(attempt[2]) == "":
			continue
		var result: Dictionary = game.stage_action("coalition_table", String(attempt[0]),
			{"a": attempt[1], "b": attempt[2]})
		t.equal(result.get("ok", true), false, "refused: %s" % str(attempt))
	t.equal(game._state.to_dict(), before, "refusals change nothing")
	game._state.turn += 1
	t.equal(game.stage_action("coalition_table", "swap", {"a": a, "b": b}).get("ok", true), false,
		"the table is gone by the next month")
	game._state.turn -= 1
	game._state.player.in_government = false
	t.equal(game.stage_action("coalition_table", "swap", {"a": a, "b": b}).get("ok", true), false,
		"an opposition has no cabinet to arrange")
