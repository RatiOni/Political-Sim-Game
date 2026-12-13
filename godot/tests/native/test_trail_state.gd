extends SceneTree

const T = preload("res://scripts/native/testing/test_support.gd")
const Fixtures = preload("res://tests/native/test_elections.gd")


static func row(id: int, kind := "law", status := "pending", settled_turn := -1) -> Dictionary:
	return {"id": id, "kind": kind, "source_id": "minimum_wage_act", "title": "Minimum Wage Increase Act",
		"opened_turn": 0, "status": status,
		"claim": {"text": "Covered workers earn 18% more.", "preview": [], "start_turn": -1, "review_turn": -1,
			"horizon_months": 7, "who": []},
		"cost": {}, "condition": {},
		"reading": {"turn": -1, "share": -1.0, "by_region": {}, "by_group": {}},
		"reviews": [], "folded": 0, "settled_turn": settled_turn,
		"verdict": status if settled_turn >= 0 else "", "report": ""}


static func _errors(s: GameState) -> Array:
	return Array(StateValidator.validate(s)).filter(func(e): return String(e).contains("trail"))


func _initialize() -> void:
	var t := T.new()
	var s: GameState = Fixtures._state()
	t.truth(s.trail != null and s.trail.records.is_empty(), "a new campaign starts with an empty trail")
	t.equal(_errors(s).size(), 0, "an empty trail validates")

	s.trail.records.append(row(1))
	s.trail.next_id = 2
	var wire: Variant = JSON.parse_string(JSON.stringify(s.trail.to_dict()))
	var back := TrailState.from_dict(wire)
	t.truth(back != null and back.records.size() == 1, "a trail survives a JSON round trip")
	t.equal(int(back.records[0].id), 1, "the record keeps its id (JSON turns ints into floats; reads must cast)")
	t.equal(back.next_id, 2, "the id counter survives")
	t.equal(GameState.from_dict(s.to_dict()).trail.records.size(), 1, "GameState carries the trail through to_dict/from_dict")

	var d := s.to_dict()
	d.erase("trail")
	var old := GameState.from_dict(d)
	t.truth(old != null and old.trail.records.is_empty() and old.trail.next_id == 1, "an old save without a trail opens empty")
	t.equal(_errors(old).size(), 0, "and validates")
	d["trail"] = "junk"
	t.equal(GameState.from_dict(d), null, "a malformed trail refuses to load")

	# Corrupt ledgers are named by the validator (both branches of every rule).
	var dup: GameState = Fixtures._state()
	dup.trail.records = [row(1), row(1)] as Array[Dictionary]
	dup.trail.next_id = 3
	t.truth(_errors(dup).size() > 0, "a duplicate id is an error")
	var kind: GameState = Fixtures._state()
	kind.trail.records = [row(1, "wizardry")] as Array[Dictionary]
	kind.trail.next_id = 2
	t.truth(_errors(kind).size() > 0, "an unknown kind is an error")
	var future: GameState = Fixtures._state()
	var r := row(1)
	r["opened_turn"] = future.turn + 5
	future.trail.records = [r] as Array[Dictionary]
	future.trail.next_id = 2
	t.truth(_errors(future).size() > 0, "a record opened in the future is an error")
	var crowded: GameState = Fixtures._state()
	for i in range(Trail.OPEN_LIMIT + 1):
		crowded.trail.records.append(row(i + 1))
	crowded.trail.next_id = Trail.OPEN_LIMIT + 2
	t.truth(_errors(crowded).size() > 0, "more open records than the limit is an error")
	var mismatch: GameState = Fixtures._state()
	mismatch.trail.records = [row(1, "law", "kept", -1)] as Array[Dictionary]
	mismatch.trail.next_id = 2
	t.truth(_errors(mismatch).size() > 0, "a settled status on an open record is an error")
	var fine: GameState = Fixtures._state()
	fine.trail.records = [row(1, "law", "kept", 0), row(2, "law", "pending")] as Array[Dictionary]
	fine.trail.next_id = 3
	t.equal(_errors(fine).size(), 0, "a settled and an open record together validate")
	quit(t.finish())
