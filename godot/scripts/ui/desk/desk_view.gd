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
## Picture rows a room is pixelled to (the dossier town has 180).
const PIXEL_ROWS := 210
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

var _clock := 0.0
var _scale := 1.0
var _origin := Vector2.ZERO
## Accent places marked this frame and those last given to the converter,
## as Rect2s in local UV.
var _accents: Array = []
var _pushed: Array = []


func _init() -> void:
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
	if painter.is_valid():
		painter.call(self, _clock, data)
	if look == "accent" and ascii != null and _accents != _pushed:
		_pushed = _accents.duplicate()
		ascii.set_accent(_accents, PIXEL_ROWS)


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


func rect(x: float, y: float, w: float, h: float, c: Color) -> void:
	draw_rect(Rect2(at(Vector2(x, y)), Vector2(w, h) * _scale), c, true)


func line(a: Vector2, b: Vector2, c: Color, width: float = 1.0) -> void:
	draw_line(at(a), at(b), c, maxf(1.0, width * _scale))


func poly(points: PackedVector2Array, c: Color) -> void:
	var out := PackedVector2Array()
	for p in points:
		out.append(at(p))
	draw_colored_polygon(out, c)


func disc(centre: Vector2, r: float, c: Color) -> void:
	draw_circle(at(centre), r * _scale, c)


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
		rect(left, y1 - 0.5, right - left, 1.0, rib)
		y = y1
		step *= 1.35


## The front of the near furniture (a counter, a rail) from y = 420 down to
## `bottom`: a top rail, a run of inset panels `depth` tall, a kick board,
## then the dark floor it stands on.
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
		rect(left, space.y + depth, w, h - depth, INK.lerp(body, 0.25))
		rect(left, space.y + depth, w, 1.5, INK)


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
