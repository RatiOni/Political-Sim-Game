class_name GlyphBank
extends RefCounted

## The glyph library: functional banks of characters plus metrics measured
## from the font itself. Each glyph is rasterised once by FreeType into the
## FontFile's own glyph cache (no viewport, so this works headless), and its
## coverage, centre of mass, stroke direction (Sobel structure tensor) and
## side connections are read off the bitmap. Nothing here is guessed.
##
## A glyph the font does not contain is dropped from its bank and listed in
## `missing()`; the renderer must never fall back to a system font.

const FONT_PATH := "res://assets/fonts/IBMPlexMono-Regular.ttf"
const EMPHASIS_FONT_PATH := "res://assets/fonts/IBMPlexMono-SemiBold.ttf"
const REF_SIZE := 48
## Each glyph's ink is also kept as a coarse SHAPE_W x SHAPE_H coverage map,
## so a picture cell can be matched to the glyph whose ink looks most like it.
const SHAPE_W := 4
const SHAPE_H := 8
## The cell every picture uses, in physical pixels (7x15 keeps characters readable, 5x11 is the finer option).
const PICTURE_CELL := Vector2i(7, 15)

enum { DIR_NONE, DIR_H, DIR_V, DIR_RISE, DIR_FALL }  # RISE is '/', FALL is '\'
const SIDE_N := 1
const SIDE_E := 2
const SIDE_S := 4
const SIDE_W := 8

const BS := "\\"
const QT := "\""

## Bank name -> characters, before the font check. The order inside a bank
## carries no meaning; selection is by measured metrics.
static var BANK_SOURCE := {
	"sparse": " ·˙.,'`",
	"punct": ".,:;'`" + QT + "^~-_",
	"mid": "+=*oxcsvi%!",
	"heavy": "#@&%MWB8$",
	"h_edge": "-─━═_¯~",
	"v_edge": "|│┃║!¦",
	"diag": "/" + BS + "╱╲",
	"frame": "┌┐└┘├┤┬┴┼─│╔╗╚╝╠╣╦╩╬═║╭╮╯╰┄┆",
	"particle": "·˙.°•'`,*",
	"block": "█▓▒░▀▄▌▐▖▗▘▝▙▛▜▟▁▂▃▅▆▇▔▕▏",
	"map": "≈~^" + QT + "',.↑¥:;n",
	"ui": "›»«‹→←↓↑¤◊×±§¶†[]<>",
	# Glyphs the brief asked for but IBM Plex Mono does not contain. Kept
	# here so the check runs on every start and the report stays honest.
	"wanted_missing": "‾∙∧∩♣♠τ⌂►▸◆◇●○■□▲▼▶◀",
}


class Metrics:
	var ch := ""
	var code := 0
	var density := 0.0        # ink / cell area, 0..1
	var com := Vector2(0.5, 0.5)  # centre of mass in the cell, 0..1, y down
	var dir := DIR_NONE       # dominant stroke direction
	var angle := 0.0          # stroke angle in degrees, 0..180, y down
	var coherence := 0.0      # 0 = no direction, 1 = a single clean stroke
	var sides := 0            # SIDE_* bits: ink reaching the cell edges
	var noise := false
	var border := false
	var text := false
	var particle := false
	var shape := PackedFloat32Array()  # SHAPE_W x SHAPE_H ink coverage, row-major


static var _metrics := {}     # ch -> Metrics
static var _banks := {}       # name -> Array[Metrics]
static var _missing := ""
static var _aspect := 0.0
static var _block_top := 0.0
static var _block_h := 0.0
static var _ref_box := Vector3i.ZERO   # raster box at REF_SIZE: w, top, h


static func font() -> FontFile:
	return load(FONT_PATH)


## Measure everything once per process. Cheap enough (~100 glyphs) to redo at
## every start, so there is no on-disk cache to go stale against the font.
static func ensure() -> void:
	if not _banks.is_empty():
		return
	var f := font()
	var size := Vector2i(REF_SIZE, 0)
	var wanted := {}
	for bank in BANK_SOURCE:
		for c in String(BANK_SOURCE[bank]):
			wanted[c] = true
	var present: Array = []
	for c in wanted:
		var code := String(c).unicode_at(0)
		if f.has_char(code):
			present.append(c)
			f.render_glyph(0, size, f.get_glyph_index(REF_SIZE, code, 0))
		elif not _missing.contains(c):
			_missing += c
	var pages := {}
	# The cell is the full block's box, not the line box: in Plex Mono █ sits
	# ~4 px (at 48 px) below the ascent and hangs past the descent. Box-drawing
	# glyphs share that box, so measuring against it is what makes ┼ reach all
	# four sides and lets the renderer tile blocks without seams.
	var w := int(ceil(f.get_char_size("M".unicode_at(0), REF_SIZE).x))
	var pad := 12
	var probe_top := int(f.get_ascent(REF_SIZE)) + pad
	var probe_h := probe_top + int(f.get_descent(REF_SIZE)) + pad
	var block := _raster(f, size, "█".unicode_at(0), pages, w, probe_top, probe_h)
	var first := -1
	var last := -1
	for y in probe_h:
		if block[y * w + w / 2] > 0.5:
			last = y
			if first < 0:
				first = y
	_block_top = float(probe_top - first) / REF_SIZE
	_block_h = float(last - first + 1) / REF_SIZE
	_ref_box = Vector3i(w, probe_top - first, last - first + 1)
	for c in present:
		_metrics[c] = _measure(f, size, c, pages, w, probe_top - first, last - first + 1)
	for bank in BANK_SOURCE:
		var list: Array = []
		for c in String(BANK_SOURCE[bank]):
			if _metrics.has(c):
				list.append(_metrics[c])
		_banks[bank] = list
	_aspect = f.get_char_size("M".unicode_at(0), REF_SIZE).x / (last - first + 1)


static func missing() -> String:
	ensure()
	return _missing


static func bank(name: String) -> Array:
	ensure()
	return _banks.get(name, [])


static func metrics(ch: String) -> Metrics:
	ensure()
	return _metrics.get(ch)


## Cell width over cell height, from the font's own advance and full block.
static func cell_aspect() -> float:
	ensure()
	return _aspect


## The full block's top (above the baseline) and height, in em.
static func block_box_em() -> Vector2:
	ensure()
	return Vector2(_block_top, _block_h)


static func _measure(f: FontFile, size: Vector2i, c: String, pages: Dictionary, w: int, top: int, h: int) -> Metrics:
	var m := Metrics.new()
	m.ch = c
	m.code = c.unicode_at(0)
	m.text = m.code >= 33 and m.code <= 126
	var ink := _raster(f, size, m.code, pages, w, top, h)
	_analyse(m, ink, w, h)
	m.shape = _downsample(ink, w, h, SHAPE_W, SHAPE_H)
	return m


## A glyph's coverage in a w x h box whose row 0 is `top` px above baseline.
static func _raster(f: FontFile, size: Vector2i, code: int, pages: Dictionary, w: int, top: int, h: int) -> PackedFloat32Array:
	var ink := PackedFloat32Array()
	ink.resize(w * h)
	var gi := f.get_glyph_index(REF_SIZE, code, 0)
	var page := f.get_glyph_texture_idx(0, size, gi)
	if page < 0:
		return ink
	if not pages.has(page):
		pages[page] = f.get_texture_image(0, size, page)
	var img: Image = pages[page]
	var uv := Rect2i(f.get_glyph_uv_rect(0, size, gi))
	var off := Vector2i(f.get_glyph_offset(0, size, gi).round())
	for by in uv.size.y:
		var y := top + off.y + by
		if y < 0 or y >= h:
			continue
		for bx in uv.size.x:
			var x := off.x + bx
			if x < 0 or x >= w:
				continue
			ink[y * w + x] = img.get_pixel(uv.position.x + bx, uv.position.y + by).a
	return ink


static func _analyse(m: Metrics, ink: PackedFloat32Array, w: int, h: int) -> void:
	var total := 0.0
	var cx := 0.0
	var cy := 0.0
	for y in h:
		for x in w:
			var a := ink[y * w + x]
			total += a
			cx += a * (x + 0.5)
			cy += a * (y + 0.5)
	m.density = total / float(w * h)
	if total > 0.0:
		m.com = Vector2(cx / total / w, cy / total / h)
	# Structure tensor of the Sobel gradient: the gradient points across a
	# stroke, so the stroke runs at the dominant gradient angle + 90 degrees.
	var jxx := 0.0
	var jyy := 0.0
	var jxy := 0.0
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			var gx := (ink[(y - 1) * w + x + 1] + 2.0 * ink[y * w + x + 1] + ink[(y + 1) * w + x + 1]) \
				- (ink[(y - 1) * w + x - 1] + 2.0 * ink[y * w + x - 1] + ink[(y + 1) * w + x - 1])
			var gy := (ink[(y + 1) * w + x - 1] + 2.0 * ink[(y + 1) * w + x] + ink[(y + 1) * w + x + 1]) \
				- (ink[(y - 1) * w + x - 1] + 2.0 * ink[(y - 1) * w + x] + ink[(y - 1) * w + x + 1])
			jxx += gx * gx
			jyy += gy * gy
			jxy += gx * gy
	var trace := jxx + jyy
	if trace > 0.0:
		m.coherence = sqrt((jxx - jyy) ** 2 + 4.0 * jxy * jxy) / trace
		var grad := 0.5 * atan2(2.0 * jxy, jxx - jyy)
		m.angle = fposmod(rad_to_deg(grad) + 90.0, 180.0)
	m.dir = direction_of(m.angle) if m.coherence >= 0.35 and m.density > 0.005 else DIR_NONE
	m.sides = _sides(ink, w, h)
	m.noise = m.dir == DIR_NONE and m.density > 0.02 and m.density < 0.6
	m.border = _bit_count(m.sides) >= 2
	m.particle = m.density > 0.0 and m.density < 0.08


## Stroke angle (degrees, y down, 0..180) to a direction class. In y-down
## space '\' falls at under 90 degrees and '/' rises at over 90. The vertical
## band is narrow because tall cells make every diagonal steep: Plex Mono's
## '/' measures 111 degrees and its corner-to-corner '╱' 118.
static func direction_of(angle: float) -> int:
	var a := fposmod(angle, 180.0)
	if a < 20.0 or a >= 160.0:
		return DIR_H
	if a < 82.0:
		return DIR_FALL
	if a <= 98.0:
		return DIR_V
	return DIR_RISE


## Smallest difference between two stroke angles, 0..90 degrees.
static func angle_gap(a: float, b: float) -> float:
	var d := fposmod(a - b, 180.0)
	return minf(d, 180.0 - d)


static func _sides(ink: PackedFloat32Array, w: int, h: int) -> int:
	var bits := 0
	if _band(ink, w, w / 3, 2 * w / 3, 0, 2) > 0.3:
		bits |= SIDE_N
	if _band(ink, w, w / 3, 2 * w / 3, h - 2, h) > 0.3:
		bits |= SIDE_S
	if _band(ink, w, 0, 2, h / 3, 2 * h / 3) > 0.3:
		bits |= SIDE_W
	if _band(ink, w, w - 2, w, h / 3, 2 * h / 3) > 0.3:
		bits |= SIDE_E
	return bits


static func _band(ink: PackedFloat32Array, w: int, x0: int, x1: int, y0: int, y1: int) -> float:
	var best := 0.0
	# Any ink line crossing the band counts: take the strongest column or row.
	for y in range(y0, y1):
		var s := 0.0
		for x in range(x0, x1):
			s += ink[y * w + x]
		best = maxf(best, s / maxf(1.0, x1 - x0))
	for x in range(x0, x1):
		var s := 0.0
		for y in range(y0, y1):
			s += ink[y * w + x]
		best = maxf(best, s / maxf(1.0, y1 - y0))
	return best


static func _bit_count(v: int) -> int:
	var n := 0
	while v:
		n += v & 1
		v >>= 1
	return n


## A tone ramp from the given characters: `steps` glyphs whose measured
## densities are as evenly spaced as the font allows, sorted light to dark.
## Even spacing is what keeps a linear gradient from banding unevenly.
static func ramp(chars: String, steps: int) -> Array:
	ensure()
	var pool: Array = []
	for c in chars:
		if _metrics.has(c) and not pool.has(_metrics[c]):
			pool.append(_metrics[c])
	pool.sort_custom(func(a, b): return a.density < b.density)
	if pool.size() <= steps:
		return pool
	var top: float = pool[-1].density
	var out: Array = []
	for k in steps:
		var want := top * k / float(steps - 1)
		var best: Metrics = null
		for m in pool:
			if not out.has(m) and (best == null or absf(m.density - want) < absf(best.density - want)):
				best = m
		out.append(best)
	out.sort_custom(func(a, b): return a.density < b.density)
	return out


## Area-average a w x h coverage map down to ow x oh.
static func _downsample(ink: PackedFloat32Array, w: int, h: int, ow: int, oh: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(ow * oh)
	var n := PackedFloat32Array()
	n.resize(ow * oh)
	for y in h:
		var sy := mini(y * oh / h, oh - 1)
		for x in w:
			var k := sy * ow + mini(x * ow / w, ow - 1)
			out[k] += ink[y * w + x]
			n[k] += 1.0
	for k in out.size():
		out[k] /= maxf(n[k], 1.0)
	return out


## A character's ink coverage in a w x h cell, 0..1, row-major: the font's
## own outline, measured in the full block's box like every other metric.
static func coverage(ch: String, w: int, h: int) -> PackedFloat32Array:
	ensure()
	var f := font()
	var ink := _raster(f, Vector2i(REF_SIZE, 0), ch.unicode_at(0), {}, _ref_box.x, _ref_box.y, _ref_box.z)
	return _downsample(ink, _ref_box.x, _ref_box.z, w, h)
