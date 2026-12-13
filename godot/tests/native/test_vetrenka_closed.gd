extends SceneTree
## Once the state has retaken Vetrenka, no Vetrenka event can arrive again:
## not by the monthly draw, not by a follow-up scheduled before the recapture,
## not by a row waiting in scheduled_events. Before the recapture they still can.

const T = preload("res://scripts/native/testing/test_support.gd")
const NG = preload("res://scripts/native/native_game.gd")
const ArcTest = preload("res://tests/native/test_vetrenka_arc.gd")

func _vetrenka_on_desk(s: GameState) -> int:
	return s.pending_situations.filter(func(x): return x.event_id.begins_with("vetrenka_")).size()

## A follow-up beat this month, and an old-style row in scheduled_events.
func _schedule_before(s: GameState) -> void:
	EventsSim.queue(s, "vetrenka_crossroads", s.turn, "")
	s.scheduled_events.append({"event_id": "vetrenka_partition", "due_turn": s.turn, "target_country_id": ""})

func _initialize() -> void:
	var t := T.new()
	var friction := EventsSim.event_by_id("vetrenka_friction")

	# Before recapture: the draw may pick friction and scheduled follow-ups land.
	var open := ArcTest._state(31)
	t.truth(EventsSim._eligible(open, friction), "before recapture friction is in the draw")
	_schedule_before(open)
	NG.next_month(open)
	NG.next_month(open)
	t.truth(_vetrenka_on_desk(open) > 0, "before recapture a scheduled Vetrenka follow-up arrives")

	# After recapture: follow-ups scheduled beforehand, then many months.
	var s := ArcTest._state(31)
	_schedule_before(s)
	Arcs.run(s, "vetrenka_won")
	t.equal(SecuritySim.status(s), "retaken", "the army has retaken Vetrenka")
	t.truth(not EventsSim._eligible(s, friction), "after recapture friction is out of the draw")
	t.truth(EventsSim.arc_closed(s, friction) and not EventsSim.arc_closed(open, friction), "the gate closes only after recapture")
	t.truth(not EventsSim.arc_closed(s, {"id": "vasca_crackdown_works"}), "the gate leaves other arcs alone")
	var fired := 0
	for _m in range(36):
		NG.next_month(s)
		fired += _vetrenka_on_desk(s)
		for x in s.pending_situations.duplicate():
			if x.event_id.begins_with("vetrenka_"):
				s.pending_situations.erase(x)
	t.equal(fired, 0, "no Vetrenka event arrives in 36 months after recapture")
	t.truth(not s.scheduled_events.any(func(r): return String(r.get("event_id", "")).begins_with("vetrenka_")),
		"a waiting Vetrenka row is dropped, not kept retrying")
	quit(t.finish())
