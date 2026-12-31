class_name MapModeBar
extends HBoxContainer

## The map's lens switcher: one fixed-size button per `MapModes` mode, the
## active one flagged (`metadata/active`, which CellButton inks gold). In the
## compact layout a single dropdown of the modes stands in the same slot. Choosing
## a mode emits `mode_chosen`; the app tells the map, the title and the legend.

signal mode_chosen(mode: String)

const BUTTON_SIZE := Vector2(128, 28)
const CYCLE_SIZE := Vector2(128, 28)
const LABELS := {"physical": "Terrain", "political": "Political", "pressure": "Pressure", "parties": "Parties", "jobs": "Jobs", "reach": "Reach", "hardship": "Hardship"}
## Bar order: the plain terrain map first (the physical map, 6 Nov), then
## the lenses. Ids MapModes does not define are skipped.
const ORDER := ["physical", "political", "pressure", "parties", "jobs", "reach", "hardship"]

var mode := "pressure"
var _cycle := OptionButton.new()


func _init() -> void:
	name = "MapModeBar"
	add_theme_constant_override("separation", 4)
	for id in _ids():
		var button := CellButton.new()
		button.name = "Mode_%s" % id
		button.text = LABELS[id]
		button.custom_minimum_size = BUTTON_SIZE
		button.focus_mode = Control.FOCUS_NONE
		button.tooltip_text = "%s (%s cycles the map's lens)" % [MapModes.title(id), Keys.label("map_mode")]
		button.pressed.connect(choose.bind(id))
		add_child(button)
	_cycle.name = "ModeCycle"
	_cycle.custom_minimum_size = CYCLE_SIZE
	_cycle.focus_mode = Control.FOCUS_NONE
	_cycle.fit_to_longest_item = false
	_cycle.clip_text = true
	for id in _ids():
		_cycle.add_item(LABELS[id])
	_cycle.item_selected.connect(func(index: int) -> void: choose(_ids()[index]))
	_cycle.visible = false
	add_child(_cycle)
	_mark()


## Compact: one dropdown in place of the buttons.
func set_compact(compact: bool) -> void:
	_cycle.visible = compact
	for id in _ids():
		(get_node("Mode_%s" % id) as Control).visible = not compact


func choose(id: String) -> void:
	if id == mode or not MapModes.MODES.has(id):
		return
	mode = id
	_mark()
	mode_chosen.emit(mode)


func cycle() -> void:
	choose(MapModes.next(mode))


func _mark() -> void:
	for id in _ids():
		var button := get_node("Mode_%s" % id) as Button
		button.set_meta("active", id == mode)
		button.queue_redraw()
	_cycle.select(_ids().find(mode))


static func _ids() -> Array:
	return ORDER.filter(func(id: String) -> bool: return MapModes.MODES.has(id))
