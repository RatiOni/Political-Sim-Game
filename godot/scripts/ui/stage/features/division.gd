extends RefCounted
## The Division: when a close vote on your own bill, or in opposition on the
## government's, falls due (NativeGame holds it), or the vote button is pressed
## for your own, the chamber fills the screen.

const Moment = preload("res://scripts/ui/stage/division_moment.gd")

var _moment: Control
var _wired := false


func setup(stage: Node) -> void:
	var settings := stage.get_node_or_null("/root/Settings")
	if settings != null:
		settings.changed.connect(_on_setting_changed.bind(stage))


func on_snapshot(stage: Node, snapshot: Dictionary) -> void:
	_set_hold(stage)
	_wire(stage)
	var data: Dictionary = snapshot.get("stage", {}).get("division", {})
	if data.get("due", false):
		_open(stage, snapshot, data)


## A load or a new campaign drops whatever was up.
func reset() -> void:
	_moment = null


func _on_setting_changed(key: String, stage: Node) -> void:
	if key == "messages/vote":
		_set_hold(stage)


## Options > Messages: a vote waits only while your bill's vote stops the clock
## ("pause", the default, also before that setting exists).
func _set_hold(stage: Node) -> void:
	var game: Variant = stage.host.get("_game")
	if game != null:
		var choice: Variant = stage.host.call("_setting", "messages/vote", "pause")
		game.set("hold_divisions", choice == null or String(choice) == "pause")


## The legislation desk's vote button asks here first: a close one opens the
## chamber, any other is called as before.
func _wire(stage: Node) -> void:
	var desk: Variant = stage.host.get("_legislation")
	if _wired or desk == null:
		return
	var button := stage.host.find_child("VoteBillButton", true, false) as Button
	if button == null or not button.pressed.is_connected(desk.call_vote):
		return
	button.pressed.disconnect(desk.call_vote)
	button.pressed.connect(_on_vote_button.bind(stage, button))
	_wired = true


func _on_vote_button(stage: Node, button: Button) -> void:
	if button.disabled:
		return
	var snapshot: Dictionary = stage.host.snapshot
	var data: Dictionary = snapshot.get("stage", {}).get("division", {})
	if data.get("close", false):
		_open(stage, snapshot, data)
	else:
		stage.host.get("_legislation").call_vote()


func _open(stage: Node, snapshot: Dictionary, data: Dictionary) -> void:
	if is_instance_valid(_moment):
		return
	_moment = Moment.new()
	_moment.setup(stage.host, data, snapshot.get("factions", []))
	_moment.finished.connect(reset)
	stage.show_moment(_moment)
