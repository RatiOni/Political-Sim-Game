class_name AsciiConvert
extends ColorRect

## Lays the colour-ASCII converter (`shaders/ascii_convert.gdshader`) over a
## picture control: the control keeps drawing a smooth source, and this node
## turns every frame of it into glyphs. Add it as the picture's last child.
##
## Each scene picks one restrained palette — a colour-reduced print, never
## neon. `burst()` is the big-moment effect: every cell burns to cream, a
## shockwave ring runs out from the event, and the image fades back down the
## shading ramp.

const SHADER := preload("res://shaders/ascii_convert.gdshader")

const PALETTES := {
	"night": [
		Color("1a2340"), Color("3a4c66"), Color("55626e"), Color("6d6a62"), Color("b39f78"),
		Color("e4dbc0"), Color("d79a4c"), Color("8a4a34"), Color("5a5e3c"), Color("8f8a7a"),
		Color("2c3a52"), Color("a08c5a"),
	],
	"fire": [
		Color("d2742e"), Color("9c4a24"), Color("5e1d16"), Color("9e916a"), Color("e6dcc2"),
		Color("6e6862"), Color("38322e"), Color("c79a4c"), Color("461410"), Color("b8a47e"),
		Color("524c48"), Color("f0c878"),
	],
	"sea": [
		Color("16223c"), Color("35567a"), Color("5c6870"), Color("b09c78"), Color("e2dac4"),
		Color("4a6a72"), Color("d39a50"), Color("0e1828"), Color("98a6ae"), Color("8a7c62"),
		Color("7a4a36"), Color("27405e"),
	],
	"dusk": [
		Color("1c2440"), Color("3a4a6c"), Color("5a5a6a"), Color("b49a78"), Color("e8dcc0"),
		Color("d89048"), Color("8c4630"), Color("4e2a2a"), Color("2a3350"), Color("9a8a70"),
		Color("6a5a4c"), Color("f0c070"),
	],
}

var _tween: Tween
## Picture rows a smooth source is pixelled to (see `set_accent`); 0 = as drawn.
var _pixel_rows := 0
## One of those picture pixels, in the control's own units.
var pixel_size := 1.0


static func cover(target: Control, palette: String = "night") -> AsciiConvert:
	# A fresh copy of what is drawn so far, so two converted pictures on one
	# screen never read each other's stale pixels.
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	target.add_child(copy)
	var node := AsciiConvert.new()
	target.add_child(node)
	node.set_palette(palette)
	return node


func _init() -> void:
	name = "AsciiConvert"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter("ramp", ImageTexture.create_from_image(AsciiRamp.strip()))
	mat.set_shader_parameter("ramp_count", float(AsciiRamp.count()))
	mat.set_shader_parameter("cell_px", Vector2(GlyphBank.PICTURE_CELL))
	# The ground behind every picture is the room colour (it was a fixed
	# #0b0e09 in the shader).
	mat.set_shader_parameter("ground", Vector3(UiPalette.WINDOW.r, UiPalette.WINDOW.g, UiPalette.WINDOW.b))
	material = mat
	set_notify_transform(true)
	resized.connect(func() -> void:
		_param("size_px", size)
		_align())


func _ready() -> void:
	get_viewport().size_changed.connect(_align)
	_align()
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		settings.changed.connect(func(_key: String) -> void: _sync_motion())
	_sync_motion()


## Reduced motion freezes the shader's own animation (the water sparkle).
func _sync_motion() -> void:
	_param("motion", 0.0 if Overlay.reduced_motion(self) else 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED:
		_align()


## Where the cell grid starts, in physical pixels: the snapped control origin
## plus half the leftover, the same rule a painted GlyphGridView with a fixed
## cell uses, so converted and painted pictures share one grid.
static func grid_origin(full: Transform2D, logical_size: Vector2, cell: Vector2i) -> Vector2:
	var phys := Vector2i((logical_size * full.get_scale().x).floor())
	var cells := Vector2i(phys.x / cell.x, phys.y / cell.y)
	return full.origin.round() + Vector2((phys - cells * cell) / 2)


func _align() -> void:
	if not is_inside_tree():
		return
	var full := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	_param("grid_origin", grid_origin(full, size, GlyphBank.PICTURE_CELL))
	_param("full_from", full.origin)
	_param("full_size", (size * full.get_scale()).max(Vector2.ONE))
	if _pixel_rows > 0:
		var block := maxf(2.0, floorf(size.y * full.get_scale().x / _pixel_rows))
		pixel_size = block / full.get_scale().x
		_param("pixel", block)


func _param(key: String, value: Variant) -> void:
	(material as ShaderMaterial).set_shader_parameter(key, value)


func set_palette(palette: String) -> void:
	var colours: Array = PALETTES.get(palette, PALETTES["night"])
	var packed := PackedVector3Array()
	for c in colours:
		packed.append(Vector3(c.r, c.g, c.b))
	while packed.size() < 16:
		packed.append(packed[0])
	_param("palette", packed)
	_param("palette_size", colours.size())


## Pixel art with a light glyph accent (the same rule
## everywhere): the picture is left as it is, except inside `places` (Rect2s
## in local UV, at most 16: a sky, a window, smoke) and below the water line,
## where a light character is laid over it. `pixel_rows` > 0 samples a smooth
## source in square blocks (at least 2 pixels) so it has about that many rows,
## as pixel art.
func set_accent(places: Array = [], pixel_rows := 0) -> void:
	_param("masked", true)
	_param("accent", true)
	var rects := PackedVector4Array()
	for p in places.slice(0, 16):
		var rect := p as Rect2
		rects.append(Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
	_param("accent_count", rects.size())
	while rects.size() < 16:
		rects.append(Vector4.ZERO)
	_param("accent_rects", rects)
	_pixel_rows = pixel_rows
	_align()


## Night over the picture (0 none, 1 dark) and the lamps in it: `places` holds
## each one's centre and radii in local UV, `tones` its colour times its
## strength. At most `MAX_LIGHTS`.
const MAX_LIGHTS := 48


func set_night(depth: float, places: PackedVector4Array = [], tones: PackedVector4Array = []) -> void:
	_param("night", depth)
	_param("light_count", mini(places.size(), MAX_LIGHTS))
	if depth > 0.0 and not places.is_empty():
		places.resize(MAX_LIGHTS)
		tones.resize(MAX_LIGHTS)
		_param("lights", places)
		_param("light_tones", tones)


## Local UV row from which the picture is water, drawn in streaks. >1 = none.
func set_water_from(uv_y: float) -> void:
	_param("water_from", uv_y)


## The big-moment effect, centred on `at` (local UV).
func burst(at: Vector2 = Vector2(0.5, 0.5), seconds: float = 2.4) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_param("ring_at", at)
	_tween = create_tween().set_parallel(true)
	_tween.tween_method(func(v: float) -> void: _param("flash", v), 1.0, 0.0, seconds).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_method(func(v: float) -> void: _param("ring_radius", v), 4.0, size.length(), seconds * 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_tween.chain().tween_callback(func() -> void: _param("ring_radius", -1.0))
