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
## A town with its own daylight (`RegionScene.day`): the day picture, the open
## sky behind it and the two strips of cloud that cross that sky.
var _day_tex: ImageTexture
var _day_sky: ImageTexture
var _clouds: Array[ImageTexture] = []
## The last few pictures painted, by their key (see `_take_down`).
const SHELF := 6
var _shelf := {}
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
	(_grade.material as ShaderMaterial).set_shader_parameter("daylight", 0.0 if _day_tex != null else DayCycle.daylight())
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
	var built := (_region.get("programmes_done", []) as Array).size() * 10
	if _region.get("active_program") is Dictionary:
		var running := _region["active_program"] as Dictionary
		built += int(3.0 * float(running.get("months_active", 0)) / maxf(1.0, float(running.get("duration", 12))))
	# The caption turns on exact figures the picture's own steps share, so it is part
	# of what a picture is kept under: the two change together.
	var key := "%s|%d|%d|%.2f|%.2f|%.2f|%.2f|%.2f|%s|%s|%.3f|%s|%d|%d|%s|%s" % [
		_region.get("id", ""), cols, rows, snappedf(RegionScene.f(_region, "development"), 0.02),
		snappedf(RegionScene.f(_region, "state_reach"), 0.05), snappedf(RegionScene.f(_region, "pressure"), 0.05),
		snappedf(RegionScene.f(_region, "unemployment"), 0.02), snappedf(RegionScene.f(_region, "insurgency"), 0.05),
		program, _region.get("control", "state"), snappedf(float(_region.get("population_share", 0.0)), 0.005),
		RegionScene.season_of(month), _parties().size() * 100 + int(fposmod(day_index / 29.5, 1.0) * 8.0), built,
		RegionCity.caption(_region), bool(_region.get("civil_war", false))]
	if key != _baked_key or _static_tex == null:
		_baked_key = key
		if not _take_down(key):
			_scene = RegionScene.new()
			_scene.month = month
			_scene.day_index = day_index
			_scene.parties = _parties()
			_scene.setup(_region, cols, rows)
			_static_tex = ImageTexture.create_from_image(RegionBake.bake(_scene))
			_bake_day()
			_put_up(key)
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
	_draw_still(Rect2(_origin, used))
	_life.canvas = self
	_life.origin = _origin
	_life.px = _scale
	_life.night = 1.0 - DayCycle.daylight()
	_life.hour = fposmod(DayCycle.phase() * 24.0 + 12.0, 24.0)
	_life.draw(_scene, _clock)
	preload("res://scripts/ui/stage/square_crowd.gd").draw(self, _life, _scene, _clock)


## Going back and forth between a few regions paints each of them once: true if
## this picture is on the shelf, and it is up again.
func _take_down(key: String) -> bool:
	if not _shelf.has(key):
		return false
	var kept: Array = _shelf[key]
	_scene = kept[0]
	_static_tex = kept[1]
	_day_tex = kept[2]
	_day_sky = kept[3]
	_clouds.assign(kept[4])
	return true


func _put_up(key: String) -> void:
	if _shelf.size() >= SHELF:
		_shelf.erase(_shelf.keys()[0])            # the oldest
	_shelf[key] = [_scene, _static_tex, _day_tex, _day_sky, _clouds.duplicate()]


func _bake_day() -> void:
	_day_tex = null
	_clouds.clear()
	if _scene.day == null:
		return
	_day_tex = ImageTexture.create_from_image(_scene.day)
	var open := Image.create_empty(_scene.cols, _scene.horizon + 1, false, Image.FORMAT_RGBA8)
	RegionBake.painter(open, _scene, false).sky()
	_day_sky = ImageTexture.create_from_image(open)
	for near in [false, true]:
		_clouds.append(ImageTexture.create_from_image(RegionPaint.clouds(_scene, near)))


## The still picture. A town with its own daylight fades between its two
## paintings; the clouds cross behind the day one a whole pixel at a time.
func _draw_still(at: Rect2) -> void:
	var light := DayCycle.daylight() if _day_tex != null else 0.0
	if light > 0.0:
		draw_texture_rect(_day_sky, Rect2(at.position, _day_sky.get_size() * _scale), false)
		for i in _clouds.size():
			var strip := _clouds[i]
			var w := strip.get_width()
			var by := int(_clock * (1.6 if i == 1 else 0.7)) % w
			var tall := strip.get_height()
			draw_texture_rect_region(strip, Rect2(at.position + Vector2(by, 0) * _scale, Vector2(w - by, tall) * _scale), Rect2(0, 0, w - by, tall))
			if by > 0:
				draw_texture_rect_region(strip, Rect2(at.position, Vector2(by, tall) * _scale), Rect2(w - by, 0, by, tall))
		draw_texture_rect(_day_tex, at, false)
	if light < 1.0:
		draw_texture_rect(_static_tex, at, false, Color(1, 1, 1, 1.0 - light))
