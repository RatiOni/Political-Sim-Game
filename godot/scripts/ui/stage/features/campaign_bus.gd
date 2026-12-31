extends RefCounted

## The campaign bus on screen. In the month before a vote a strip floats over
## the map and a bus drives the roads to the stops (scripts/map/map_buses.gd);
## the rules are in actions/stage/campaign_bus.gd. The clock keeps running.

const Bus = preload("res://scripts/native/actions/stage/campaign_bus.gd")
const Strip = preload("res://scripts/ui/stage/bus_strip.gd")
const Buses = preload("res://scripts/map/map_buses.gd")
## Days an arrival's poll line stays in the strip.
const NOTE_DAYS := 3

var _stage: Node
var _data := {}
var _strip: Strip
var _buses: Buses
var _picker: Picker
var _picking := false
var _hover := ""
var _error := ""
var _line := ""
var _note := {}
## Region ids already seen arrived; null until the first look after a load.
var _seen: Variant = null


func setup(stage: Node) -> void:
	_stage = stage


func on_snapshot(stage: Node, snapshot: Dictionary) -> void:
	var data: Dictionary = snapshot.get("stage", {}).get("campaign_bus", {})
	var map := stage.host.get_node_or_null("%ArdeniaMap") as ArdeniaMap
	if data.is_empty() or map == null or map.unavailable:
		reset()
		return
	if int(data.day_index) != int(_data.get("day_index", -1)):
		_error = ""  # a refusal is said once, not for days
	_data = data
	if _strip == null:
		_build(map)
	var arrived: Array = data.stops.filter(func(s: Dictionary) -> bool: return bool(s.arrived))
	var fresh: Array = [] if _seen == null else arrived.filter(
		func(s: Dictionary) -> bool: return not (_seen as Array).has(s.region_id))
	_seen = arrived.map(func(s: Dictionary) -> String: return s.region_id)
	var factions: Array = snapshot.get("factions", [])
	_buses.show_data(data, _colour(factions, String(data.own)), _colour(factions, String(data.rival.get("party", ""))))
	for stop: Dictionary in fresh:
		_buses.celebrate(String(stop.region_id))
	if not fresh.is_empty():
		var stop: Dictionary = fresh[-1]
		_note = {"line": Bus.TEXT.poll % [stop.name, float(stop.before) * 100.0, float(stop.after) * 100.0],
			"until": int(stop.arrive) + NOTE_DAYS}
		stage.host._sfx_cue("confirm")
		if not _picking:
			_line = _note.line
			_strip.say_poll(stop.name, float(stop.before), float(stop.after))
	_show()


## A load, a new campaign or the campaign month over: the screen starts again.
func reset() -> void:
	for node in [_strip, _buses, _picker]:
		if is_instance_valid(node):
			node.get_parent().remove_child(node)
			node.queue_free()
	_strip = null
	_buses = null
	_picker = null
	_data = {}
	_seen = null
	_note = {}
	_picking = false
	_hover = ""
	_error = ""
	_line = ""


func _build(map: ArdeniaMap) -> void:
	_picker = Picker.new()
	_picker.map = map
	_picker.visible = false
	_picker.picked.connect(_on_picked)
	_picker.hovered.connect(_on_hover)
	_picker.cancelled.connect(_set_picking.bind(false))
	map.add_child(_picker)
	map.move_child(_picker, 0)  # under the zoom buttons
	_buses = Buses.new()
	_buses.map = map
	map._canvas.add_child(_buses)
	_strip = Strip.new()
	_strip.add_requested.connect(func(id: String) -> void: _act("route", id))
	_strip.drop_requested.connect(func(id: String) -> void: _act("cancel", id))
	_strip.pick_requested.connect(_set_picking)
	map.add_child(_strip)


func _set_picking(on: bool) -> void:
	if _strip == null:
		return
	_picking = on
	_picker.visible = on
	_hover = ""
	_error = ""
	_show()


func _on_picked(region_id: String) -> void:
	var planned: bool = _data.stops.any(func(s: Dictionary) -> bool: return s.region_id == region_id)
	_act("cancel" if planned else "route", region_id)


func _on_hover(region_id: String) -> void:
	if region_id == _hover:
		return
	_hover = region_id
	_error = ""
	_show()


func _act(kind: String, region_id: String) -> void:
	if region_id == "":
		return
	_note = {}
	_error = ""
	var result: Dictionary = _stage.host._game.stage_action("campaign_bus", kind, {"region_id": region_id})
	if bool(result.get("ok", false)):
		_stage.host._sfx_cue("selection")
		return
	_error = String(result.get("error", ""))
	_stage.host._sfx_cue("deny")
	_show()


func _show() -> void:
	if _strip == null:
		return
	_strip.show_data(_data, _picking)
	var line := _status_line()
	if line != _line:
		_line = line
		_strip.say(line)


func _status_line() -> String:
	if _error != "":
		return _error
	if _picking:
		return _hover_line()
	if not _note.is_empty() and int(_data.day_index) <= int(_note.until):
		return _note.line
	for stop: Dictionary in _data.stops:
		if not bool(stop.arrived):
			return Bus.TEXT.driving % [stop.name, stop.date]
	var countdown: String = Bus.TEXT.vote_tomorrow if int(_data.days_left) <= 1 \
		else Bus.TEXT.vote_in % int(_data.days_left)
	var where: String = Bus.TEXT.waiting % _data.capital if _data.stops.is_empty() \
		else Bus.TEXT.there % _data.stops[-1].name
	return "%s · %s" % [countdown, where]


func _hover_line() -> String:
	if _hover == "":
		return Bus.TEXT.pick_hint
	for i in (_data.stops as Array).size():
		var stop: Dictionary = _data.stops[i]
		if stop.region_id != _hover:
			continue
		if bool(stop.arrived):
			return Bus.TEXT.hover_done % stop.name
		return (Bus.TEXT.hover_stop if bool(stop.removable) else Bus.TEXT.hover_driving) % [stop.name, i + 1]
	for choice: Dictionary in _data.choices:
		if choice.region_id == _hover:
			return choice.reason if String(choice.reason) != "" \
				else Bus.TEXT.hover % [choice.name, float(choice.poll) * 100.0, choice.date]
	return Bus.TEXT.no_vote


static func _colour(factions: Array, id: String) -> Color:
	var colours := UiPalette.party_colors(factions.map(func(f: Dictionary) -> String: return String(f.get("color", ""))))
	for i in factions.size():
		if String(factions[i].get("id", "")) == id:
			return colours[i]
	return UiPalette.TEXT


## Takes the map's clicks while the player is picking stops: a click names a
## region, a drag still pans, the wheel still zooms, Back stops picking.
class Picker extends Control:
	signal picked(region_id: String)
	signal hovered(region_id: String)
	signal cancelled

	const DRAG := 4.0
	var map: ArdeniaMap
	var _press := Vector2.ZERO
	var _dragged := false

	func _init() -> void:
		name = "BusPicker"
		mouse_filter = Control.MOUSE_FILTER_PASS
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press = event.position
				# A double click's second press picks nothing: the first already did.
				_dragged = event.double_click
			elif not _dragged:
				var id := map.region_at(event.position)
				if id != "":
					picked.emit(id)
			accept_event()
		elif event is InputEventMouseMotion:
			if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
				if _dragged or event.position.distance_to(_press) > DRAG:
					_dragged = true
					map.pan_by(event.relative)
					accept_event()
			else:
				hovered.emit(map.region_at(event.position))

	func _notification(what: int) -> void:
		if what == NOTIFICATION_MOUSE_EXIT:
			hovered.emit("")

	func _input(event: InputEvent) -> void:
		if is_visible_in_tree() and event.is_action_pressed("back") and not Overlay.any_open(get_tree()):
			get_viewport().set_input_as_handled()
			cancelled.emit()
