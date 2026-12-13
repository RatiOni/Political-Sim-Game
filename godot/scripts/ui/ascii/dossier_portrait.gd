class_name DossierPortrait
extends Control

## A person's pixel bust in a dark frame, for the cabinet desk and anywhere
## else a person is shown. Integer-scaled with nearest filtering, sitting on
## the frame's bottom edge; side margins continue the bust's edge columns.
## The stamp (a role, a caps line) is drawn underneath only when the control
## is at least 16 px taller than wide; otherwise it becomes the tooltip.
## The control never sizes itself: the caller decides.

const FRAME := 2
const STAMP_ROOM := 16

static var _cache := {}  # "id|colour" -> [Image, ImageTexture]

var stamp := ""
var _image: Image
var _texture: ImageTexture


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	resized.connect(_sync_stamp)


func set_person(id: String, party_colour: Color, stamp_text: String = "", gender: String = "", bloc: String = "") -> void:
	var key := "%s|%s|%s|%s" % [id, party_colour.to_html(), gender, bloc]
	if not _cache.has(key):
		var img := PortraitGen.generate(id, party_colour, gender, bloc)
		_cache[key] = [img, ImageTexture.create_from_image(img)]
	_image = _cache[key][0]
	_texture = _cache[key][1]
	stamp = stamp_text
	_sync_stamp()


func picture() -> Image:
	return _image


func stamp_visible() -> bool:
	return stamp != "" and size.y >= size.x + STAMP_ROOM


func _sync_stamp() -> void:
	tooltip_text = "" if stamp_visible() else stamp
	queue_redraw()


func _draw() -> void:
	if _texture == null:
		return
	var area := Rect2(Vector2.ZERO, Vector2(size.x, size.x) if stamp_visible() else size)
	draw_rect(area, UiPalette.EDGE)  # WINDOW vanished against the dark panels
	var inner := area.grow(-FRAME)
	draw_rect(inner, _image.get_pixel(0, 0))
	var n := PortraitGen.N
	var side := n * maxi(1, floori(minf(inner.size.x, inner.size.y) / n))
	var at := Vector2(inner.position.x + floorf((inner.size.x - side) / 2.0), inner.end.y - side)
	draw_texture_rect(_texture, Rect2(at, Vector2(side, side)), false)
	var gap := at.x - inner.position.x
	if gap > 0:
		draw_texture_rect_region(_texture, Rect2(inner.position.x, at.y, gap, side), Rect2(0, 0, 1, n))
		draw_texture_rect_region(_texture, Rect2(at.x + side, at.y, inner.end.x - at.x - side, side),
			Rect2(n - 1, 0, 1, n))
	if stamp_visible():
		var font := get_theme_default_font()
		var fs := get_theme_default_font_size()
		draw_string(font, Vector2(0, size.x + STAMP_ROOM - 4), stamp.to_upper(),
			HORIZONTAL_ALIGNMENT_CENTER, size.x, fs, UiPalette.TEXT_DIM)
