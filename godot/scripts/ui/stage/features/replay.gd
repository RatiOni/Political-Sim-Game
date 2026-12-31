extends RefCounted

## The replay's two ways in: "Replay" on the Record desk and "Watch the replay"
## on the ending. Nothing plays by itself.

const MIN_MONTHS := 2  # one month is no time-lapse

var _stage: Node
var _button: CellButton


func setup(stage: Node) -> void:
	_stage = stage
	stage.host.set_meta("replay", self)  # the ending asks here (epilogue_screen.gd)
	var desk: Node = stage.host.get_node_or_null("%RecordsPanel")
	if desk == null:
		return
	_button = CellButton.new()
	_button.name = "ReplayButton"
	_button.text = ReplayView.TEXT["button"]
	_button.custom_minimum_size = Vector2(112, 28)  # as wide as the Codex button beside it
	_button.pressed.connect(watch)
	var header: Node = desk.find_child("Header")
	header.add_child(_button)
	header.move_child(_button, 1)  # after the desk's name
	_set_ready(false)


func on_snapshot(_s: Node, snapshot: Dictionary) -> void:
	if _button != null:
		_set_ready(_recorded(snapshot) >= MIN_MONTHS)


func reset() -> void:
	if _button != null:
		_set_ready(false)


func _set_ready(ready: bool) -> void:
	_button.disabled = not ready
	_button.tooltip_text = ReplayView.TEXT["button_tip" if ready else "button_tip_wait"]


static func _recorded(snapshot: Dictionary) -> int:
	return int(snapshot.get("stage", {}).get("replay", {}).get("months", 0))


## Plays the record so far; null when there is not enough of it.
func watch() -> ReplayView:
	var game: Node = _stage.get_node_or_null("/root/NativeGame")
	if game == null:
		return null
	var months: Array = game.stage_action("replay", "history", {}, true).get("months", [])
	var map := _stage.host.get_node_or_null("%ArdeniaMap") as ArdeniaMap
	if months.size() < MIN_MONTHS or map == null:
		return null
	var today: Dictionary = _stage.host.snapshot
	var view := ReplayView.new(months, today.get("regions", []), today.get("factions", []),
		today.get("history", {}).get("elections", []), map)
	_stage.show_moment(view)
	return view


## A button beside Continue on the ending: the ending closes, the replay plays,
## and the ending comes back.
func offer(row: BoxContainer, screen: Overlay, epilogue: Dictionary) -> void:
	if _recorded(_stage.host.snapshot) < MIN_MONTHS:
		return
	var button := CellButton.new()
	button.name = "WatchReplayButton"
	button.text = ReplayView.TEXT["ending_button"]
	button.custom_minimum_size = Vector2(200, 44)
	button.pressed.connect(_from_ending.bind(screen, epilogue))
	row.add_child(button)
	row.move_child(button, 0)


func _from_ending(screen: Overlay, epilogue: Dictionary) -> void:
	var host: Node = _stage.host
	screen.close()  # the stage shows nothing while an overlay is up
	var view := watch()
	if view != null:
		var again := func() -> void: EpilogueScreen.open(host, epilogue)
		view.finished.connect(again, CONNECT_ONE_SHOT)
