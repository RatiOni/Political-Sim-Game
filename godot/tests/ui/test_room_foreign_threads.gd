extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


## A DeskView that records what the room asks it to draw, and draws nothing.
class Recorder extends DeskView:
	var lines: Array = []
	var rects: Array = []

	func line(a: Vector2, b: Vector2, c: Color, width: float = 1.0) -> void:
		lines.append({"a": a, "b": b, "c": c, "w": width})

	func rect(x: float, y: float, w: float, h: float, c: Color) -> void:
		rects.append({"r": Rect2(x, y, w, h), "c": c})

	func poly(_points: PackedVector2Array, _c: Color) -> void:
		pass

	func accent(_x: float, _y: float, _w: float, _h: float) -> void:
		pass


## The map's print can only be drawn inside a real draw, so the recorder is
## put on screen and paints the map itself.
func _painted(relations: Array, initiatives: Array) -> Recorder:
	var view := Recorder.new()
	view.size = Vector2(640, 420)
	view.painter = func(_v: DeskView, _t: float, _d: Dictionary) -> void:
		view.lines.clear()
		view.rects.clear()
		RoomForeign._map(view, 0.0, relations, initiatives)
	root.add_child(view)
	await process_frame
	await process_frame
	return view


func _count(rows: Array, colour: Color) -> int:
	return rows.filter(func(r: Dictionary) -> bool: return r["c"] == colour).size()


func _pins(view: Recorder) -> int:
	return view.rects.filter(func(r: Dictionary) -> bool: return (r["r"] as Rect2).size == Vector2(5, 5)).size()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var snapshot := {"diplomacy": [{"id": "krasova", "score": -0.5}, {"id": "hanlin", "score": 0.5}],
		"initiatives": {"running": [
			{"country_id": "krasova", "kind": "sanction", "progress": 0.4},
			{"country_id": "hanlin", "kind": "trade", "progress": 0.5},
			{"country_id": "atlantis", "kind": "improve", "progress": 0.5}]}}
	var data := RoomForeign.data_from(snapshot)
	t.equal(data["initiatives"].size(), 3, "the room reads every running initiative")
	t.equal(data["initiatives"][0], {"id": "krasova", "kind": "sanction", "progress": 0.4}, "as id, kind and progress")
	t.equal(RoomForeign.data_from({"diplomacy": []})["initiatives"], [], "and none when the snapshot has none")

	var quiet := await _painted(data["relations"], [])
	var busy := await _painted(data["relations"], data["initiatives"])
	var sanction := InitiativeLook.colour("sanction")
	var trade := InitiativeLook.colour("trade")
	t.equal(_count(quiet.lines, sanction) + _count(quiet.lines, trade), 0, "with nothing running there are no kind-coloured threads")
	t.truth(_count(busy.lines, sanction) >= 1, "a running sanction draws a thread in its colour")
	t.truth(_count(busy.lines, trade) >= 3, "a trade negotiation draws a dashed one, in segments")
	t.truth(_count(busy.rects, sanction) >= 1 and _count(busy.rects, trade) >= 1, "each carries a marker for its progress")
	t.equal(_count(busy.lines, InitiativeLook.colour("improve")), 0, "an initiative against a country with no pin draws nothing")
	t.truth(busy.lines.size() > quiet.lines.size(), "the room has more to show than before")

	# The faint threads home: one to a friend or a hostile power, none to a
	# neutral one, and a government the world does not have is left off.
	var string := DeskView.LAMP.darkened(0.55)
	t.equal(_count(quiet.lines, string), 2, "a friend and a hostile power each have a thread home")
	var plain := await _painted([{"id": "krasova", "tone": 0}, {"id": "atlantis", "tone": 1}, {"id": "", "tone": -1}], [])
	t.equal(_count(plain.lines, string), 0, "a neutral one and an unknown one have none")
	t.equal(_pins(plain), 1, "and only the known one is pinned")
	t.equal(_pins(quiet), 2, "as both known ones were")
	for view: Recorder in [quiet, busy, plain]:
		view.queue_free()
	quit(t.finish())
