class_name GuideMarks
extends Control

## Four corner brackets in the accent colour around whatever the guide is pointing at.
## No dimming and no input: the player must be able to click the target and
## everything else. The pulse steps through four levels (the overlay ramp),
## never a smooth fade; under reduced motion it holds steady at full.

const ARM := 10.0        # length of each bracket arm, px
const WEIGHT := 2.0      # line thickness, px
const GAP := 4.0         # space between the target and the brackets
const PERIOD := 1.2      # seconds per pulse
const LEVELS := [0.55, 0.7, 0.85, 1.0]

var _target := Rect2()
var _clock := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	set_process(not Overlay.reduced_motion(self))


## `rect` is in this node's coordinates. An empty rect hides the marks.
func set_target(rect: Rect2) -> void:
	_target = rect
	queue_redraw()


func level() -> float:
	if not is_processing():
		return 1.0
	var wave := 0.5 - 0.5 * cos(TAU * fposmod(_clock, PERIOD) / PERIOD)
	return LEVELS[mini(LEVELS.size() - 1, int(wave * LEVELS.size()))]


func _process(delta: float) -> void:
	var before := level()
	_clock += delta
	if level() != before:
		queue_redraw()


func _draw() -> void:
	if _target.size == Vector2.ZERO:
		return
	var r := _target.grow(GAP)
	var c := Color(UiPalette.GOLD, level())
	for corner in [r.position, Vector2(r.end.x, r.position.y), Vector2(r.position.x, r.end.y), r.end]:
		var sx := 1.0 if corner.x == r.position.x else -1.0
		var sy := 1.0 if corner.y == r.position.y else -1.0
		var at: Vector2 = corner - Vector2(WEIGHT if sx < 0 else 0.0, WEIGHT if sy < 0 else 0.0)
		draw_rect(Rect2(at.x if sx > 0 else at.x - ARM + WEIGHT, at.y, ARM, WEIGHT), c)
		draw_rect(Rect2(at.x, at.y if sy > 0 else at.y - ARM + WEIGHT, WEIGHT, ARM), c)
