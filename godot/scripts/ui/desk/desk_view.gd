class_name DeskView
extends Control

## A desk's own room — the treasury hall, the foreign ministry, the chamber —
## a smooth picture painted every frame, shown through `AsciiConvert` as pixel
## art with a light glyph accent only in the places the room marks with
## `accent()` (the same rule everywhere). No captions name
## what is shown.
## Look "printed" keeps the old all-glyph print for comparison.
##
## A room is a painter: `static func paint(v: DeskView, t: float, d: Dictionary)`
## that draws in a 640 x 420 authoring space (`SPACE`) with the helpers
## below. The view fits that space to its own *height* and centres it, so a
## room never crops vertically. On a panel wider than 640:420 the visible
## span runs from `left` to `right` (left < 0, right > 640): the core
## composition stays inside 0..640 and backdrop elements (walls, windows,
## shelving, rows of people) should repeat across left..right so the edges
## are never empty.
## Everything a painter knows about the game arrives in `data`; painters
## never read the app or the snapshot themselves.

const SPACE := Vector2(640, 420)
## Painters draw in these tones and the converter snaps them to its palette.
const INK := Color(0.05, 0.05, 0.06)      # the room's darkness
## Slate walls, warm stone, steel: tinted, not grey, so a room keeps its
## colour through the converter (ux_capture checks it).
const WALL := Color(0.13, 0.16, 0.22)
const STONE := Color(0.36, 0.29, 0.21)
const METAL := Color(0.34, 0.42, 0.50)
const WOOD := Color(0.30, 0.20, 0.13)
const PAPER := Color(0.78, 0.75, 0.66)
const FIGURE := Color(0.62, 0.59, 0.52)
const LAMP := Color(1.0, 0.78, 0.42)
const ALARM := Color(0.85, 0.25, 0.18)

var painter: Callable
var data: Dictionary = {}
var palette := "night"
## "accent" (default) or "printed"; set before the view enters the tree.
var look := "accent"
## Picture rows a room is pixelled to over the height of its `space` (the
## dossier town has 180); a tall frame has more, so its pixels are no coarser.
const PIXEL_ROWS := 210
## This picture's own; a painter with finer drawing asks for more.
var picture_rows := PIXEL_ROWS
## The authoring space fitted to the control. Rooms keep `SPACE`; a wider
## picture (the regional city scenes) sets its own.
var space := SPACE
## The converter laid over the picture, once the view is in the tree.
var ascii: AsciiConvert

## Visible authoring x at the panel's left and right edges (see above).
var left := 0.0
var right := 640.0
## Visible authoring y at the panel's top and bottom edges. On a panel
## taller than 640:420 the core composition still fits whole (it is never
## cropped), and a room paints its ceiling into top..0 and its near floor or
## furniture into 420..bottom, so the frame is never left black.
var top := 0.0
var bottom := 420.0

## 1 at noon, 0 at midnight (`DayCycle`), read once a frame: a room's windows
## show the same sky the towns stand under, and its lamps take over at night.
var daylight := 1.0

var _clock := 0.0
var _scale := 1.0
var _origin := Vector2.ZERO
## Accent places marked this frame and those last given to the converter,
## as Rect2s in local UV.
var _accents: Array = []
var _pushed: Array = []
var _pushed_rows := 0
## One picture pixel in the control's units. Nothing is drawn thinner: a line
## finer than that falls between two samples and drops out of the picture.
var _pixel := 1.0
## A disc, one unit across the radius, made once: the
## engine builds new GPU buffers for every `draw_circle`, every frame.
var _disc_mesh: ArrayMesh
## This frame's night and lamps, for the converter (see `dusk` and `light`).
var _night := 0.0
var _sky_line: Texture2D
var _lights := PackedVector4Array()
var _tones := PackedVector4Array()


func _init() -> void:
	_disc_mesh = _ring()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _ready() -> void:
	ascii = AsciiConvert.cover(self, palette)
	if look == "accent":
		ascii.set_accent([], PIXEL_ROWS)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	queue_redraw()


## Below this a room cannot show anything, and the fit below divides by it:
## a view squeezed to a sliver would scale to ~0, giving `left`/`right` in the
## hundreds of thousands and painters that allocate an entry per few units.
const MIN_DRAW := 16.0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), INK, true)
	if size.x < MIN_DRAW or size.y < MIN_DRAW:
		return
	# Fit the whole core composition: never crop it (the
	# chamber's edges were once cut off). A narrow panel
	# letterboxes instead (dark bands); a wide one shows backdrop either side.
	_scale = minf(size.y / space.y, size.x / space.x)
	_origin = ((size - space * _scale) * 0.5).floor()
	left = -_origin.x / _scale
	right = space.x + _origin.x / _scale
	top = -_origin.y / _scale
	# From the frame's own foot: the origin is floored, so mirroring `top` would stop a pixel or two short.
	bottom = (size.y - _origin.y) / _scale
	_accents.clear()
	_pixel = ascii.pixel_size if look == "accent" and ascii != null else 1.0
	daylight = DayCycle.daylight()
	_night = 0.0
	_lights.clear()
	_tones.clear()
	if painter.is_valid():
		painter.call(self, _clock, data)
	var rows := roundi(picture_rows * (bottom - top) / space.y)
	if look == "accent" and ascii != null and (_accents != _pushed or rows != _pushed_rows):
		_pushed = _accents.duplicate()
		_pushed_rows = rows
		ascii.set_accent(_accents, rows)
	if look == "accent" and ascii != null:
		ascii.set_night(_night, _lights, _tones)


# --- helpers, all in authoring space ------------------------------------

func at(p: Vector2) -> Vector2:
	return _origin + p * _scale


## Marks an authoring-space rect for the glyph accent: a window onto the
## night, a wall map, a screen. At most 16 per room; the rest are dropped.
func accent(x: float, y: float, w: float, h: float) -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var a := at(Vector2(x, y))
	_accents.append(Rect2(a / size, Vector2(w, h) * _scale / size))


## An open sky over the whole picture, down to `line`: one texel to a column, how
## far it reaches as a share of the height.
func sky_line(line: Texture2D) -> void:
	if ascii != null and line != _sky_line:
		_sky_line = line
		(ascii.material as ShaderMaterial).set_shader_parameter("sky_mask", line)


## The sky through a window, top to bottom of the pane: the towns' own blues by
## day, their night with a few stars after dark.
const SKY_DAY := [Color(0.22, 0.46, 0.76), Color(0.62, 0.80, 0.90)]
const SKY_NIGHT := [Color(0.03, 0.05, 0.12), Color(0.12, 0.17, 0.30)]
const GLOW := Color(1.0, 0.84, 0.56)


func sky_tone(depth: float) -> Color:
	return SKY_NIGHT[0].lerp(SKY_NIGHT[1], depth).lerp(SKY_DAY[0].lerp(SKY_DAY[1], depth), daylight)


## A pane of sky in bands, with a cloud by day and stars by night. `seed` keeps
## one window's sky from being its neighbour's.
func sky(x: float, y: float, w: float, h: float, seed: float = 0.0) -> void:
	var bands := 6
	for i in bands:
		rect(x, y + h * i / bands, w, h / bands + 0.5, sky_tone((i + 0.5) / bands))
	if daylight > 0.5:
		var cx := x + w * (0.25 + 0.5 * fposmod(seed * 0.37, 1.0))
		var cy := y + h * (0.25 + 0.3 * fposmod(seed * 0.71, 1.0))
		var cloud := Color(0.97, 0.97, 0.94, (daylight - 0.5) * 2.0)
		rect(cx - w * 0.22, cy, w * 0.44, h * 0.07, cloud)
		rect(cx - w * 0.12, cy - h * 0.05, w * 0.26, h * 0.06, cloud)
	else:
		for k in 5:
			rect(x + fposmod(seed * 13.0 + k * 7.3, w - 2.0), y + fposmod(seed * 5.0 + k * 13.1, h * 0.8), 1.2, 1.2,
				Color(0.86, 0.88, 0.96, (0.5 - daylight) * 1.6))


## Night falls over the whole room as the windows darken, wherever in the painter
## it is called; what `light` reaches keeps its colours. `always` is for a room
## the day never enters.
func dusk(depth: float = 0.9, always := false) -> void:
	_night = depth * (1.0 if always else 1.0 - daylight)


## A lamp: `r` is how far it reaches across and down, `strength` 1 gives back the
## full colours at its centre. Costs nothing by day.
func light(centre: Vector2, r: Vector2, strength: float = 1.0, tone: Color = GLOW) -> void:
	if size.x < MIN_DRAW or size.y < MIN_DRAW:
		return
	var c := at(centre) / size
	_lights.append(Vector4(c.x, c.y, r.x * _scale / size.x, r.y * _scale / size.y))
	_tones.append(Vector4(tone.r, tone.g, tone.b, 0.0) * strength)


## The middle of the picture pixel `p` falls in: something round is drawn even
## only from there.
func on_pixel(p: Vector2) -> Vector2:
	return (((at(p) / _pixel).floor() + Vector2(0.5, 0.5)) * _pixel - _origin) / _scale


## The hands of a wall clock, telling the hour the windows show; `ahead` is
## another capital's, in hours.
func clock_hands(c: Vector2, r: float, ink: Color, ahead: float = 0.0) -> void:
	var hour := fposmod(DayCycle.phase() * 24.0 + 12.0 + ahead, 24.0)
	line(c, c + Vector2.from_angle(hour / 12.0 * TAU - PI * 0.5) * r * 0.62, ink, 2.0)
	line(c, c + Vector2.from_angle(fposmod(hour, 1.0) * TAU - PI * 0.5) * r, ink, 1.5)


## Daylight falling from a window at `from` onto the floor at `to` (its two
## ends): a pale patch by day, gone at night.
func sunpatch(a: Vector2, b: Vector2, depth: float, slant: float) -> void:
	if daylight > 0.3:
		poly(PackedVector2Array([a, b, b + Vector2(slant, depth), a + Vector2(slant, depth)]), Color(1.0, 0.95, 0.80, 0.12 * daylight))


func rect(x: float, y: float, w: float, h: float, c: Color) -> void:
	if w == 0.0 or h == 0.0:
		return
	var s := Vector2(w, h) * _scale
	draw_rect(Rect2(at(Vector2(x, y)), Vector2(maxf(s.x, _pixel) if w > 0.0 else s.x, maxf(s.y, _pixel) if h > 0.0 else s.y)), c, true)


func line(a: Vector2, b: Vector2, c: Color, width: float = 1.0) -> void:
	draw_line(at(a), at(b), c, maxf(_pixel, width * _scale))


func poly(points: PackedVector2Array, c: Color) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(at(p))
	# The same pixels either way, but the renderer batches primitives: a polygon
	# is a draw call and a set of GPU buffers of its own, every frame.
	if _halves(out):
		draw_primitive(out, PackedColorArray([c, c, c, c]), PackedVector2Array())
	else:
		draw_colored_polygon(out, c)


## Four corners that the line from the first to the third parts in two, which is
## how `draw_primitive` cuts them.
static func _halves(q: PackedVector2Array) -> bool:
	if q.size() != 4:
		return false
	var across := q[2] - q[0]
	return across.cross(q[1] - q[0]) * across.cross(q[3] - q[0]) < 0.0


func disc(centre: Vector2, r: float, c: Color) -> void:
	draw_mesh(_disc_mesh, null, Transform2D(0.0, Vector2.ONE * r * _scale, 0.0, at(centre)), c)


## A disc as `draw_circle` cuts it: a fan of 64 corners.
static func _ring() -> ArrayMesh:
	var points := PackedVector2Array()
	var index := PackedInt32Array()
	for i in 64:
		points.append(Vector2.from_angle(i * TAU / 64.0))
	for i in range(1, 63):
		index.append_array([0, i, i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A coffered ceiling from the far wall's top (y = 0) up to `top`, in the
## floor's perspective: rows deepen and coffers widen toward the viewer.
## `pitch` is one coffer's width where the ceiling meets the wall.
func ceiling(vp: Vector2, field: Color, coffer: Color, rib: Color, pitch: float = 40.0) -> void:
	if top >= 0.0 or vp.y <= 0.0:
		return
	rect(left, top, right - left, -top, field)
	var y := 0.0
	var step := 9.0
	while y > top:
		var y1 := y - step
		var f0 := (vp.y - y) / vp.y
		var f1 := (vp.y - y1) / vp.y
		var gap := step * 0.16
		for c in range(int(floorf((left - vp.x) / (pitch * f0))) - 1, int(ceilf((right - vp.x) / (pitch * f0))) + 1):
			var a := (c + 0.1) * pitch
			var b := (c + 0.9) * pitch
			if vp.x + b * f1 < left or vp.x + a * f1 > right:
				continue
			poly(PackedVector2Array([Vector2(vp.x + a * f0, y - gap), Vector2(vp.x + b * f0, y - gap),
				Vector2(vp.x + b * f1, y1 + gap), Vector2(vp.x + a * f1, y1 + gap)]), coffer)
		rect(left, y1 - 0.5, right - left, 1.0, field.lerp(rib, 0.4))
		y = y1
		step *= 1.35


## The front of the near furniture (a counter, a rail) from y = 420 down to
## `bottom`: a top rail, a run of inset panels `depth` tall, a kick board,
## then the boarded floor it stands on.
func apron(body: Color, rail: Color, panel: Color, pitch: float = 64.0, depth: float = 78.0) -> void:
	if bottom <= space.y:
		return
	var w := right - left
	var h := bottom - space.y
	rect(left, space.y, w, h, body)
	var face := minf(h, depth)
	if face > 14.0:
		var first := int(floorf(left / pitch)) - 1
		for i in range(first, first + int(w / pitch) + 3):
			var x := i * pitch
			rect(x + 5, space.y + 6, pitch - 10, face - 14, panel)
			rect(x + 5, space.y + 6, pitch - 10, 1.5, rail.darkened(0.35))
			rect(x + 5, space.y + 6, 1.5, face - 14, panel.darkened(0.3))
	rect(left, space.y, w, 2.0, rail)
	if h > depth:
		rect(left, space.y + depth - 5, w, 5, body.darkened(0.35))
		# The floor it stands on, in its own wood's shade: never a black band (a tall frame shows a lot of it).
		rect(left, space.y + depth, w, h - depth, body.darkened(0.22))
		rect(left, space.y + depth, w, 1.5, body.darkened(0.5))
		var y := space.y + depth + 9.0
		var gap := 9.0
		while y < bottom:
			rect(left, y, w, 1.0, body.darkened(0.34))
			y += gap
			gap *= 1.25


## Faces and hands; dimmed with the figure's own tone (see `_skin`).
const SKIN := Color(0.80, 0.66, 0.50)
const HAIR := [Color(0.12, 0.10, 0.09), Color(0.30, 0.24, 0.18), Color(0.52, 0.50, 0.47)]
## Hair seen from behind is the whole head, so it runs lighter than the room.
const HAIR_BACK := [Color(0.08, 0.07, 0.07), Color(0.13, 0.11, 0.10), Color(0.50, 0.50, 0.50), Color(0.10, 0.09, 0.08), Color(0.62, 0.56, 0.44)]
const CHAIR := Color(0.13, 0.11, 0.10)


## A small figure, `h` tall when standing, feet at `foot`, in `tone`
## (clothes) with a face in `skin` (default: a skin tone dimmed to match
## `tone`, so a far grey figure does not grow a glowing head). Head, a
## shoulder line wider than the head, darker trousers with a gap between the
## legs: enough to read as a person at three or four cells wide.
## Poses: "stand", "walk" (two steps by `t`), "sit" (at a desk, legs hidden),
## "arms_up", "point" (one arm out toward +x), "seated" (on a chair seen from
## the front: chair back behind the shoulders, knees and shins), "back"
## (standing, seen from behind: all hair, no face), "sit_back" (seated, seen
## from behind: head and shoulders over a chair back).
func figure(x: float, foot: float, tone: Color = FIGURE, pose: String = "stand", t: float = 0.0, h: float = 18.0, skin: Color = Color(0, 0, 0, 0)) -> void:
	var u := h / 18.0
	var y := foot - h
	if pose == "seated" or pose == "sit_back":
		y = foot - 14.0 * u if pose == "seated" else foot - 13.0 * u
	var face := skin if skin.a > 0.0 else _skin(tone)
	var hair: Color = HAIR[posmod(int(x * 0.37 + h), HAIR.size())]
	hair = hair.darkened(clampf(0.5 - tone.get_luminance(), 0.0, 0.4))
	var legs := tone.darkened(0.38)
	var chair := CHAIR.lerp(tone.darkened(0.7), 0.3)
	if pose == "seated":
		rect(x - 3 * u, y + 3 * u, 10 * u, 9 * u, chair)            # chair back
	var back := pose == "back" or pose == "sit_back"
	if back:
		hair = (HAIR_BACK[posmod(int(x * 0.53 + h * 3.0), HAIR_BACK.size())] as Color).darkened(clampf(0.45 - tone.get_luminance(), 0.0, 0.3))
		rect(x + 1 * u, y + 3.6 * u, 2 * u, 1.6 * u, face)              # the nape
	# Head: a face with a cap of hair, or all hair from behind.
	rect(x, y, 4 * u, 4 * u, hair if back else face)
	if not back and h >= 22.0:
		rect(x, y, 4 * u, 1.3 * u, hair)
	# Shoulders run wider than the head; the torso narrows under them.
	rect(x - 2.5 * u, y + 5 * u, 9 * u, 2 * u, tone)
	rect(x - 1 * u, y + 7 * u, 6 * u, 5 * u, tone)
	if back:
		# Seen from behind we face the room's light: a rim along the crown
		# and the shoulders keeps a dark head legible on a dark room.
		rect(x + 0.5 * u, y - 0.2 * u, 3 * u, 1.1 * u, hair.lightened(0.4))
		rect(x - 2 * u, y + 5 * u, 8 * u, 1 * u, tone.lightened(0.28))
	match pose:
		"arms_up":
			rect(x - 3 * u, y - 2 * u, 1.5 * u, 8 * u, tone)
			rect(x + 5.5 * u, y - 2 * u, 1.5 * u, 8 * u, tone)
			rect(x - 3 * u, y - 3 * u, 1.5 * u, 1.2 * u, face)
			rect(x + 5.5 * u, y - 3 * u, 1.5 * u, 1.2 * u, face)
		"point":
			rect(x - 2.5 * u, y + 5 * u, 1.5 * u, 6 * u, tone)
			rect(x + 5 * u, y + 5.5 * u, 7 * u, 1.5 * u, tone)
			rect(x + 12 * u, y + 5.5 * u, 1.5 * u, 1.5 * u, face)
		"sit_back":
			pass
		_:
			rect(x - 2.5 * u, y + 5 * u, 1.5 * u, 6 * u, tone.darkened(0.12))
			rect(x + 5 * u, y + 5 * u, 1.5 * u, 6 * u, tone.darkened(0.12))
			if not back and h >= 22.0:
				rect(x - 2.5 * u, y + 11 * u, 1.5 * u, 1.2 * u, face)
				rect(x + 5 * u, y + 11 * u, 1.5 * u, 1.2 * u, face)
	match pose:
		"sit":
			return
		"sit_back":
			rect(x - 3 * u, y + 9.5 * u, 10 * u, 3.5 * u, chair)       # chair back
			return
		"seated":
			rect(x - 1.5 * u, y + 11.5 * u, 7 * u, 2 * u, legs)        # lap, knees
			rect(x - 0.5 * u, y + 13.5 * u, 2 * u, 4.5 * u, legs)
			rect(x + 2.5 * u, y + 13.5 * u, 2 * u, 4.5 * u, legs)
			rect(x - 3 * u, y + 12 * u, 1.2 * u, 6 * u, chair)
			rect(x + 5.8 * u, y + 12 * u, 1.2 * u, 6 * u, chair)
			return
	var step := (int(t * 3.0) % 2) if pose == "walk" else -1
	match step:
		0:
			rect(x - 1 * u, y + 12 * u, 2 * u, 6 * u, legs)
			rect(x + 3 * u, y + 12 * u, 2 * u, 6 * u, legs)
		1:
			rect(x + 0.2 * u, y + 12 * u, 2 * u, 6 * u, legs)
			rect(x + 2 * u, y + 12 * u, 2 * u, 6 * u, legs.darkened(0.2))
		_:
			rect(x - 0.3 * u, y + 12 * u, 2 * u, 6 * u, legs)
			rect(x + 2.7 * u, y + 12 * u, 2 * u, 6 * u, legs)


## A face tone matched to how lit the figure's clothes are.
static func _skin(tone: Color) -> Color:
	var k := clampf(tone.get_luminance() / 0.55, 0.3, 1.2)
	return Color(SKIN.r * k, SKIN.g * k, SKIN.b * k)
