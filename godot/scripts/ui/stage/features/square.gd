extends RefCounted
## Watches the movements (stage "square") and shows the square when one first
## appears or has grown sharply. What it has seen is session memory, never the
## save, so skipping leaves the game exactly as it was.

const Moment = preload("res://scripts/ui/stage/square_moment.gd")
## Shown again once a movement is this many times what it was when last shown.
## At ±5% a month that is four months of growth; tune by play.
const SHARP_GROWTH := 1.2

var _seen := {}     # movement id -> size when last shown
var _waiting := {}  # movement id -> true: shown once its question has arrived
var _moments := {}  # movement id -> its moment, queued or on screen
var _baselined := false


## A load or a new campaign: what it holds is not news (the director frees moments).
func reset() -> void:
	_seen.clear()
	_waiting.clear()
	_moments.clear()
	_baselined = false


func on_snapshot(stage: Node, snapshot: Dictionary) -> void:
	var live := {}
	for row: Dictionary in snapshot.get("stage", {}).get("square", {}).get("movements", []):
		var id := String(row.id)
		live[id] = row
		if not _seen.has(id):
			_seen[id] = float(row.size)
			# At a load only a question still on its way is news.
			if _baselined or String(row.card) == "coming":
				_waiting[id] = true
		elif float(row.size) >= float(_seen[id]) * SHARP_GROWTH:
			_seen[id] = float(row.size)
			_waiting[id] = true
	_baselined = true
	for id: String in _moments:
		_moments[id].show_row(live.get(id, {}))
	var forming := not (snapshot.get("domestic", {}).get("formation", {}) as Dictionary).is_empty()
	for id: String in _waiting.keys():
		if not live.has(id):
			_waiting.erase(id)
		elif not forming and String(live[id].card) != "coming" and not _moments.has(id):
			_waiting.erase(id)
			var moment := Moment.new()
			moment.show_row(live[id])
			moment.finished.connect(_on_finished.bind(id), CONNECT_ONE_SHOT)
			_moments[id] = moment
			stage.show_moment(moment)


func _on_finished(id: String) -> void:
	_moments.erase(id)
