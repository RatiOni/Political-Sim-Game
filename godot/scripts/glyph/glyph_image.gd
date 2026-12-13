class_name GlyphImage
extends RefCounted

## Converts finished art (a city-scene bake, a portrait, a room) into glyph
## cells, so the pictures keep their colour and detail but
## are built from characters on the shared grid. The image is never shown:
## each cell reads its own SHAPE_W x SHAPE_H source pixels and decides
##   - a flat cell: a texture glyph (no letters) in the cell's colour;
##   - a cell with an edge in it: the glyph whose ink shape best matches
##     where the bright part of the cell is (a window, a roof line, a mast).
## Two looks:
##   FG_ONLY  glyphs on the grid's background, as in the colour-ASCII
##            spec; brightness is ink density x intensity.
##   FILLED   each cell's background is its own colour, dimmed, and the glyph
##            draws the detail in full colour on top: closer to the pixel
##            scenes.
## Colours come from the image itself, reduced to one palette slot
## (`SemanticStyleRole.set_slot`); no colour is invented.

enum Look { FG_ONLY, FILLED }

const SW := GlyphBank.SHAPE_W
const SH := GlyphBank.SHAPE_H
## Luminance spread inside a cell above which it is drawn as an edge.
const EDGE_SPREAD := 0.16
## Below this value a fg-only cell is left blank.
const BLACK := 0.07
## FILLED: the background is the cell's colour at this share of its value.
const FILL := 0.55
## A previous glyph is kept while its score is within this of the best.
const HYSTERESIS := 0.02

## Texture glyphs for flat areas, light to dense. No letters: letters read
## as words, not surface.
const TONE := "·.,'`:;-~=+*^\"░▒▓█#%"
const SHAPE_BANKS := ["block", "h_edge", "v_edge", "diag", "punct", "sparse"]

static var _tone: Array = []     # Metrics sorted by density
static var _shapes: Array = []   # Metrics with an ink shape


## Writes `img` into `grid` at `at`, `cells` wide and high. Hysteresis reads
## what is already in `grid`, so re-converting an animated source does not
## make settled cells flicker.
static func convert(img: Image, grid: GlyphGrid, slot: int, look := Look.FILLED,
		at := Vector2i.ZERO, cells := Vector2i.ZERO, back := SemanticStyleRole.BG) -> void:
	_ensure()
	if cells == Vector2i.ZERO:
		cells = Vector2i(grid.cols - at.x, grid.rows - at.y)
	var src := img
	if img.get_width() != cells.x * SW or img.get_height() != cells.y * SH:
		src = img.duplicate() as Image
		src.resize(cells.x * SW, cells.y * SH, Image.INTERPOLATE_BILINEAR)
	if src.get_format() != Image.FORMAT_RGBA8:
		src = src.duplicate() as Image
		src.convert(Image.FORMAT_RGBA8)
	var data := src.get_data()
	var stride := cells.x * SW
	var decided: Array = []   # per cell: [code, fg Color, bg Color or null, level] or null
	var used := PackedColorArray()
	for r in cells.y:
		for c in cells.x:
			var prev := grid.glyph[grid.index(at.x + c, at.y + r)] if grid.inside(at.x + c, at.y + r) else 32
			var d = _cell(_read(data, stride, c, r), prev, c, r, look)
			decided.append(d)
			if d != null:
				used.append(d[1])
				if d[2] != null:
					used.append(d[2])
	var palette := quantise(used, SemanticStyleRole.SLOT_SIZE)
	SemanticStyleRole.set_slot(slot, palette)
	var base := SemanticStyleRole.slot_base(slot)
	var k := 0
	for r in cells.y:
		for c in cells.x:
			var d = decided[k]
			k += 1
			if d == null:
				grid.set_cell(at.x + c, at.y + r, 32, SemanticStyleRole.TEXT, back, 255)
				continue
			var b: int = back if d[2] == null else base + nearest(palette, d[2])
			grid.set_cell(at.x + c, at.y + r, d[0], base + nearest(palette, d[1]), b, d[3])
	grid.mark_all_dirty()


static func _read(data: PackedByteArray, stride: int, c: int, r: int) -> Array[Color]:
	var px: Array[Color] = []
	for y in SH:
		var row := ((r * SH + y) * stride + c * SW) * 4
		for x in SW:
			var o := row + x * 4
			px.append(Color8(data[o], data[o + 1], data[o + 2]))
	return px


static func _cell(px: Array[Color], prev: int, c: int, r: int, look: int):
	var lo := 1.0
	var hi := 0.0
	var lum := PackedFloat32Array()
	for p in px:
		var l := p.get_luminance()
		lum.append(l)
		lo = minf(lo, l)
		hi = maxf(hi, l)
	if hi - lo < EDGE_SPREAD:
		return _flat(_mean(px), prev, c, r, look)
	# Two groups split halfway: the bright part is the glyph's ink, the dark
	# part the background (the grid's, or the cell's own when FILLED).
	var split := (lo + hi) * 0.5
	var mask := PackedFloat32Array()
	mask.resize(px.size())
	var bright: Array[Color] = []
	var dark: Array[Color] = []
	for i in px.size():
		if lum[i] > split:
			mask[i] = 1.0
			bright.append(px[i])
		else:
			dark.append(px[i])
	var fg := _mean(bright)
	var code := _match(mask, prev)
	if look == Look.FILLED:
		return [code, fg, _mean(dark), 255]
	var v := _value(fg)
	if v < BLACK:
		return null
	return [code, _hue(fg), null, _level(v)]


static func _flat(mean: Color, prev: int, c: int, r: int, look: int):
	var v := _value(mean)
	if look == Look.FILLED:
		# The background carries the colour; a light texture glyph a shade
		# brighter carries the surface, so a wall is not a flat tile.
		var want := clampf(0.04 + v * 0.18, 0.04, 0.22)
		var lift := mean.lightened(0.18) if v < 0.75 else mean.darkened(0.12)
		return [_tone_pick(want, prev, c, r).code, lift, mean.darkened(1.0 - FILL), 255]
	if v < BLACK:
		return null
	var pick := _tone_pick(clampf(v * 0.85, 0.02, 0.98), prev, c, r)
	# A glyph looks brighter than its ink share (light spreads), roughly as
	# density^0.7; intensity makes up the rest of the value.
	return [pick.code, _hue(mean), null, _level(v / pow(maxf(pick.density, 0.01), 0.7) * 0.85)]


## The tone glyph nearest `want`, varied a little by cell so a surface reads
## as a texture rather than a repeated stamp, and sticky across re-converts.
static func _tone_pick(want: float, prev: int, c: int, r: int) -> GlyphBank.Metrics:
	var choices: Array = []
	var best: GlyphBank.Metrics = _tone[0]
	for m: GlyphBank.Metrics in _tone:
		if absf(m.density - want) < absf(best.density - want):
			best = m
		if m.density >= want * 0.75 and m.density <= want * 1.35:
			if m.code == prev:
				return m
			choices.append(m)
	if choices.is_empty():
		return best
	return choices[absi(hash(Vector2i(c, r))) % choices.size()]


## The glyph whose ink shape is closest to the cell's bright mask.
static func _match(mask: PackedFloat32Array, prev: int) -> int:
	var best := 32
	var best_score := INF
	var prev_score := INF
	for m: GlyphBank.Metrics in _shapes:
		var s := 0.0
		for i in mask.size():
			var e := m.shape[i] - mask[i]
			s += e * e
		s /= mask.size()
		if s < best_score:
			best_score = s
			best = m.code
		if m.code == prev:
			prev_score = s
	return prev if prev_score <= best_score + HYSTERESIS else best


static func _mean(px: Array[Color]) -> Color:
	var m := Color(0, 0, 0)
	for p in px:
		m += p
	m /= float(maxi(px.size(), 1))
	return Color(m.r, m.g, m.b)


static func _value(col: Color) -> float:
	return maxf(col.r, maxf(col.g, col.b))


static func _hue(col: Color) -> Color:
	var v := _value(col)
	return Color(col.r / v, col.g / v, col.b / v) if v > 0.0 else Color.BLACK


static func _level(v: float) -> int:
	return clampi(roundi(clampf(v, 0.0, 1.0) * 255.0), 40, 255)


## Up to `size` colours that cover `cols`: the most common colours on a
## coarse lattice, each the average of the colours that fell in it.
static func quantise(cols: PackedColorArray, size: int) -> PackedColorArray:
	var sums := {}
	for col in cols:
		var key := Vector3i(roundi(col.r * 10.0), roundi(col.g * 10.0), roundi(col.b * 10.0))
		if not sums.has(key):
			sums[key] = [Color(0, 0, 0, 0), 0]
		var e: Array = sums[key]
		e[0] += col
		e[1] += 1
	var keys := sums.keys()
	keys.sort_custom(func(a, b) -> bool: return sums[a][1] > sums[b][1])
	var out := PackedColorArray()
	for key in keys.slice(0, size):
		var e: Array = sums[key]
		var avg: Color = e[0] / float(e[1])
		out.append(Color(avg.r, avg.g, avg.b))
	if out.is_empty():
		out.append(Color.WHITE)
	return out


static func nearest(palette: PackedColorArray, col: Color) -> int:
	var best := 0
	var best_d := INF
	for i in palette.size():
		var p := palette[i]
		var d := (p.r - col.r) ** 2 * 0.3 + (p.g - col.g) ** 2 * 0.59 + (p.b - col.b) ** 2 * 0.11
		if d < best_d:
			best_d = d
			best = i
	return best


static func _ensure() -> void:
	if not _tone.is_empty():
		return
	for ch in TONE:
		var m := GlyphBank.metrics(ch)
		if m != null and m.density > 0.005:
			_tone.append(m)
	_tone.sort_custom(func(a, b) -> bool: return a.density < b.density)
	var seen := {}
	for bank in SHAPE_BANKS:
		for m: GlyphBank.Metrics in GlyphBank.bank(bank):
			if m.density > 0.005 and not seen.has(m.code):
				seen[m.code] = true
				_shapes.append(m)
