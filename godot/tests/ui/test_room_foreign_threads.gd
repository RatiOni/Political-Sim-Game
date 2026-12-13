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


func _count(rows: Array, colour: Color) -> int:
	return rows.filter(func(r: Dictionary) -> bool: return r["c"] == colour).size()


func _initialize() -> void:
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

	var quiet := Recorder.new()
	RoomForeign._map(quiet, 0.0, data["relations"], [])
	var busy := Recorder.new()
	RoomForeign._map(busy, 0.0, data["relations"], data["initiatives"])
	var sanction := InitiativeLook.colour("sanction")
	var trade := InitiativeLook.colour("trade")
	t.equal(_count(quiet.lines, sanction) + _count(quiet.lines, trade), 0, "with nothing running there are no kind-coloured threads")
	t.truth(_count(busy.lines, sanction) >= 1, "a running sanction draws a thread in its colour")
	t.truth(_count(busy.lines, trade) >= 3, "a trade negotiation draws a dashed one, in segments")
	t.truth(_count(busy.rects, sanction) >= 1 and _count(busy.rects, trade) >= 1, "each carries a marker for its progress")
	t.equal(_count(busy.lines, InitiativeLook.colour("improve")), 0, "an initiative against a country with no pin draws nothing")
	t.truth(busy.lines.size() > quiet.lines.size(), "the room has more to show than before")
	quit(t.finish())
