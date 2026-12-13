class_name RegionView
extends Control

## A living view of one region's town by day or night (`DayCycle`): hand-pixelled
## pixel art, no ASCII conversion over it.
##
## THREE THINGS ARE KEPT APART ON PURPOSE (see `RegionScene`):
## 1. **Layout** is seeded from the region id, so a place keeps the same
##    ridges, street and buildings for the whole campaign.
## 2. **Condition** comes from the live figures, so the same town visibly
##    builds up, lights up, boards up or burns.
## 3. **Motion** runs on continuous time every frame (`RegionLife`,
##    `RegionExtras`), so smoke curls, traffic glides and people go home.
##
## PERFORMANCE: the still picture is baked once per change of condition into
## one texture at one image pixel per scene pixel (`RegionBake`), then scaled
## up by a whole number, nearest-neighbour. Only moving things are drawn per
## frame. The scale is the largest whole number that keeps at least MIN_ROWS
## scene rows, and every landmark is authored to fit MIN_ROWS, so nothing is
## cropped at any panel size the app uses.

const MAX_COLS := 1200   # bound on scene width, in scene pixels
const MIN_ROWS := 180
const MIN_W := 240
## How the town is drawn (pixel art, with a light glyph
## accent, after comparing the printed looks with the plain scene):
## - "accent" (default): the hand-pixelled scene untouched, with a light
##   character laid only over the sky, the smoke drifting through it, and
##   the water.
## - "printed": the whole scene printed through the converter in masked
##   mode, every cell a character whose ink keeps the scene's own pixels.
## - "pixel": the hand-pixelled scene alone, the fallback.
## CELL is the picture cell in physical pixels.
const LOOK := "accent"
const CELL := GlyphBank.PICTURE_CELL

var _region: Dictionary = {}
var _scene: RegionScene
var _life := RegionLife.new()
var _static_tex: ImageTexture
var _baked_key := ""
var _scale := 2
var _origin := Vector2.ZERO
var _clock := 0.0
var _grade: ColorRect
var look := LOOK
## The masked converter over the pixel scene ("printed", "accent").
var _printed: AsciiConvert


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(0, 300)


func _ready() -> void:
	clip_contents = true
	# The day grade reads the finished frame, so it needs a copy of it.
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(copy)
	_grade = ColorRect.new()
	_grade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grade.material = ShaderMaterial.new()
	(_grade.material as ShaderMaterial).shader = preload("res://shaders/day_grade.gdshader")
	add_child(_grade)
	if look == "printed" or look == "accent":
		_printed = AsciiConvert.cover(self, "night")
		(_printed.material as ShaderMaterial).set_shader_parameter("masked", true)
		(_printed.material as ShaderMaterial).set_shader_parameter("accent", look == "accent")


func show_region(region: Dictionary) -> void:
	_region = region
	queue_redraw()


func _process(delta: float) -> void:
	if _region.is_empty() or not is_visible_in_tree():
		return
	_clock += delta
	(_grade.material as ShaderMaterial).set_shader_parameter("daylight", DayCycle.daylight())
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


## The game date, if a parent carries the live snapshot (the app does).
## Empty when shown on its own; the scene then falls back to a quiet October.
func _date() -> Dictionary:
	var n := get_parent()
	while n != null:
		if "snapshot" in n and n.get("snapshot") is Dictionary:
			return (n.get("snapshot") as Dictionary).get("date", {})
		n = n.get_parent()
	return {}


func _parties() -> Array:
	var n := get_parent()
	while n != null:
		if "snapshot" in n and n.get("snapshot") is Dictionary:
			return (n.get("snapshot") as Dictionary).get("factions", [])
		n = n.get_parent()
	return []


## Scene layout for a panel size: whole-number scale, columns and rows.
static func fit(panel: Vector2) -> Dictionary:
	var s := maxi(1, int(panel.y / MIN_ROWS))
	var cols := clampi(int(panel.x / s), MIN_W, MAX_COLS)
	var rows := maxi(MIN_ROWS, int(panel.y / s))
	return {"scale": s, "cols": cols, "rows": rows}


func _draw() -> void:
	if _region.is_empty():
		draw_rect(Rect2(Vector2.ZERO, size), UiPalette.TRACK, true)
		return
	if size.x < 8.0 or size.y < 8.0:
		return
	var f := fit(size)
	_scale = f["scale"]
	var cols: int = f["cols"]
	var rows: int = f["rows"]
	var used := Vector2(cols, rows) * _scale
	_origin = ((size - used) * 0.5).floor()
	var date := _date()
	var month := int(date.get("month", 10))
	var day_index := int(date.get("day_index", int(date.get("turn", 0)) * 30))

	var program := ""
	if _region.get("active_program") is Dictionary:
		program = String((_region["active_program"] as Dictionary).get("program_id", ""))
	var key := "%s|%d|%d|%.2f|%.2f|%.2f|%.2f|%.2f|%s|%s|%.3f|%s|%d" % [
		_region.get("id", ""), cols, rows, snappedf(RegionScene.f(_region, "development"), 0.02),
		snappedf(RegionScene.f(_region, "state_reach"), 0.05), snappedf(RegionScene.f(_region, "pressure"), 0.05),
		snappedf(RegionScene.f(_region, "unemployment"), 0.02), snappedf(RegionScene.f(_region, "insurgency"), 0.05),
		program, _region.get("control", "state"), snappedf(float(_region.get("population_share", 0.0)), 0.005),
		RegionScene.season_of(month), _parties().size() * 100 + int(fposmod(day_index / 29.5, 1.0) * 8.0)]
	if key != _baked_key or _static_tex == null:
		_baked_key = key
		_scene = RegionScene.new()
		_scene.month = month
		_scene.day_index = day_index
		_scene.parties = _parties()
		_scene.setup(_region, cols, rows)
		_static_tex = ImageTexture.create_from_image(RegionBake.bake(_scene))
		var m := _grade.material as ShaderMaterial
		m.set_shader_parameter("sky_mask", ImageTexture.create_from_image(_scene.sky_mask))
		m.set_shader_parameter("horizon_v", float(_scene.horizon) / _scene.h)
		m.set_shader_parameter("gloom", _scene.gloom)
		m.set_shader_parameter("water_v", float(_scene.water_top) / _scene.h if _scene.water_top >= 0 else 2.0)
		if _printed != null:
			_printed.set_water_from((_origin.y + float(_scene.water_top) * _scale) / size.y if _scene.water_top >= 0 else 2.0)
		m.set_shader_parameter("scene_rect", Vector4(_origin.x / size.x, _origin.y / size.y, used.x / size.x, used.y / size.y))
		if _printed != null:
			var p := _printed.material as ShaderMaterial
			p.set_shader_parameter("sky_mask", m.get_shader_parameter("sky_mask"))
			p.set_shader_parameter("scene_rect", m.get_shader_parameter("scene_rect"))
	draw_texture_rect(_static_tex, Rect2(_origin, used), false)
	_life.canvas = self
	_life.origin = _origin
	_life.px = _scale
	_life.night = 1.0 - DayCycle.daylight()
	_life.hour = fposmod(DayCycle.phase() * 24.0 + 12.0, 24.0)
	_life.draw(_scene, _clock)
