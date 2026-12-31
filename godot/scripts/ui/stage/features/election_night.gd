extends RefCounted

## A new election result opens election night. The first snapshot after a start
## or a load only sets the baseline, so an old result never plays again.

const Moment = preload("res://scripts/ui/stage/election_night/moment.gd")

var _seen := -1


func on_snapshot(stage: Node, snapshot: Dictionary) -> void:
	var model: Dictionary = snapshot.get("stage", {}).get("election_night", {})
	var count := int(model.get("count", 0))
	var seen := _seen
	_seen = count
	if seen >= 0 and count > seen:
		stage.show_moment(Moment.new(model, snapshot))


func reset() -> void:
	_seen = -1
