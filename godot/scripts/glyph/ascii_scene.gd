class_name AsciiScene
extends RefCounted

## A picture described as layered masks and vectors, then rasterised into
## glyph cells. Nothing here is an image under characters: every layer is
## sampled on a lattice at SUB samples per cell (so each cell's centre,
## corners and edge midpoints are real samples), and each cell is decided
## from its own 5x5 samples:
##   1. an explicit vector edge (stroke) in the cell -> a line glyph matching
##      the stroke's angle and position;
##   2. a silhouette or material contour crossing the cell -> an edge glyph
##      matching the contour's direction and where it crosses the cell;
##   3. otherwise the interior -> the cell's material bank, by density;
##   4. particles override sparse cells; highlight sets emphasis.
## A cell keeps its previous glyph while that glyph still scores within
## HYSTERESIS of the new best, so small changes do not make cells flicker.
##
## Layers: cover (silhouette), material (class), edge + edge_angle +
## edge_mat (vector edges), depth, motion, particles, intensity, highlight.
## World space is in cell widths on both axes, so a circle is round on screen
## even though cells are tall.

const SUB := 4
const AA := 0.55          # anti-alias width of painted shapes, in cell widths
const HYSTERESIS := 0.05
const EDGE_NONE := 0
const EDGE_LINE := 1
const EDGE_BLOCK := 2

var cols := 0
var rows := 0
var ratio := 2.0          # cell height in cell widths
var sw := 0
var sh := 0
var cover := PackedFloat32Array()
var material := PackedByteArray()
var depth := PackedFloat32Array()
var edge := PackedFloat32Array()
var edge_angle := PackedFloat32Array()
var edge_mat := PackedByteArray()
var motion := PackedByteArray()
var particles := PackedFloat32Array()
var intensity := PackedFloat32Array()
var highlight := PackedFloat32Array()
var materials: Array = []
var particle_material := -1
var salt := 0             # local presentation seed for pattern choice

var _prev := PackedInt32Array()


func _init(columns: int, row_count: int, background_role := SemanticStyleRole.BG, scene_salt := 0) -> void:
	cols = columns
	rows = row_count
	ratio = 1.0 / GlyphBank.cell_aspect()
	salt = scene_salt
	sw = cols * SUB + 1
	sh = rows * SUB + 1
	var n := sw * sh
	for arr in [cover, depth, edge, edge_angle, particles, intensity, highlight]:
		arr.resize(n)
	for arr in [material, edge_mat, motion]:
		arr.resize(n)
	depth.fill(1.0)
	intensity.fill(1.0)
	_prev.resize(cols * rows)
	_prev.fill(-1)
	add_material(" ", SemanticStyleRole.TEXT, background_role)


## A material: the bank its interior draws from (`fill`, turned into an even
## density ramp), its style tokens and how its contour is drawn. Options:
## pattern (texture glyphs, chosen by a local cell hash), pattern_fill (0..1
## share of cells that use it), edge (EDGE_*), edge_fg, lines (candidate
## line glyphs), blocks (candidate block glyphs), priority (which side of a
## two-material contour draws the edge), density, min_level, steps, tone
## (density x intensity, for gradients) and headroom (tone only).
func add_material(fill: String, fg: int, bg: int, opts := {}) -> int:
	var lines: String = opts.get("lines", "─│╱╲▁▔▏▕")
	materials.append({
		"fill": GlyphBank.ramp(fill, int(opts.get("steps", 10))),
		"pattern": GlyphBank.ramp(String(opts.get("pattern", "")), 99),
		"pattern_fill": float(opts.get("pattern_fill", 1.0)),
		"fg": fg, "bg": bg, "edge_fg": int(opts.get("edge_fg", fg)),
		"edge": int(opts.get("edge", EDGE_LINE)),
		"lines": GlyphBank.ramp(lines, 99),
		"blocks": GlyphBank.ramp(String(opts.get("blocks", "▀▄▌▐▖▗▘▝▙▛▜▟█")), 99),
		"priority": int(opts.get("priority", 1)),
		"density": float(opts.get("density", 1.0)),
		"min_level": int(opts.get("min_level", 90)),
		"tone": bool(opts.get("tone", false)),
		"headroom": float(opts.get("headroom", 1.0)),
	})
	return materials.size() - 1


func world(i: int, j: int) -> Vector2:
	return Vector2(i / float(SUB), j / float(SUB) * ratio)


func size_world() -> Vector2:
	return Vector2(cols, rows * ratio)


# --- painting -------------------------------------------------------------

## Calls fn(world_pos) for every sample; fn returns null or
## [cover, material, depth]. Used for fields: gradients, map sampling.
func paint_fn(fn: Callable) -> void:
	for j in sh:
		for i in sw:
			var v: Variant = fn.call(world(i, j))
			if v == null:
				continue
			var k := j * sw + i
			cover[k] = v[0]
			material[k] = v[1]
			depth[k] = v[2]


func paint_ellipse(center: Vector2, radii: Vector2, mat: int, shade := 1.0) -> void:
	var r := minf(radii.x, radii.y)
	_paint_sdf(Rect2(center - radii, radii * 2.0), func(p: Vector2) -> float:
		return (((p - center) / radii).length() - 1.0) * r, mat, shade)


func paint_polygon(points: PackedVector2Array, mat: int, shade := 1.0) -> void:
	var box := Rect2(points[0], Vector2.ZERO)
	for p in points:
		box = box.expand(p)
	_paint_sdf(box, func(p: Vector2) -> float:
		var d := _polyline_distance(points, p, true)
		return -d if Geometry2D.is_point_in_polygon(p, points) else d, mat, shade)


func _paint_sdf(box: Rect2, sdf: Callable, mat: int, shade: float) -> void:
	box = box.grow(AA)
	var i0 := clampi(floori(box.position.x * SUB), 0, sw - 1)
	var i1 := clampi(ceili(box.end.x * SUB), 0, sw - 1)
	var j0 := clampi(floori(box.position.y / ratio * SUB), 0, sh - 1)
	var j1 := clampi(ceili(box.end.y / ratio * SUB), 0, sh - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var cov := clampf(0.5 - float(sdf.call(world(i, j))) / AA, 0.0, 1.0)
			if cov <= 0.0:
				continue
			var k := j * sw + i
			if cov >= 0.5:
				material[k] = mat
				depth[k] = shade
			cover[k] = maxf(cover[k], cov)


## An explicit vector edge: samples within `width` of the polyline carry
## the segment's angle, so the cell draws a line glyph along it.
func stroke(points: PackedVector2Array, mat: int, width := 0.75) -> void:
	for s in range(points.size() - 1):
		var a := points[s]
		var b := points[s + 1]
		var ang := fposmod(rad_to_deg((b - a).angle()), 180.0)
		var box := Rect2(a, Vector2.ZERO).expand(b).grow(width)
		var i0 := clampi(floori(box.position.x * SUB), 0, sw - 1)
		var i1 := clampi(ceili(box.end.x * SUB), 0, sw - 1)
		var j0 := clampi(floori(box.position.y / ratio * SUB), 0, sh - 1)
		var j1 := clampi(ceili(box.end.y / ratio * SUB), 0, sh - 1)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := world(i, j)
				var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
				var w := 1.0 - d / width
				var k := j * sw + i
				if w > edge[k]:
					edge[k] = w
					edge_angle[k] = ang
					edge_mat[k] = mat


## Multiplies the depth layer by `factor` inside a soft ellipse, for samples
## of `only_mat` (or all, if -1): shadows and sockets without new shapes.
func shade_ellipse(center: Vector2, radii: Vector2, factor: float, only_mat := -1) -> void:
	var box := Rect2(center - radii, radii * 2.0)
	var i0 := clampi(floori(box.position.x * SUB), 0, sw - 1)
	var i1 := clampi(ceili(box.end.x * SUB), 0, sw - 1)
	var j0 := clampi(floori(box.position.y / ratio * SUB), 0, sh - 1)
	var j1 := clampi(ceili(box.end.y / ratio * SUB), 0, sh - 1)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var k := j * sw + i
			if only_mat >= 0 and material[k] != only_mat:
				continue
			var d := ((world(i, j) - center) / radii).length()
			if d < 1.0:
				depth[k] *= lerpf(factor, 1.0, smoothstep(0.4, 1.0, d))


func add_puff(center: Vector2, radius: float, strength: float) -> void:
	var box := Rect2(center, Vector2.ZERO).grow(radius * 2.0)  # exp(-4) beyond: negligible
	var i0 := clampi(floori(box.position.x * SUB), 0, sw - 1)
	var i1 := clampi(ceili(box.end.x * SUB), 0, sw - 1)
	var j0 := clampi(floori(box.position.y / ratio * SUB), 0, sh - 1)
	var j1 := clampi(ceili(box.end.y / ratio * SUB), 0, sh - 1)
	var inv := 1.0 / (radius * radius)
	var dy_step := ratio / SUB
	for j in range(j0, j1 + 1):
		var dy := j * dy_step - center.y
		var row := j * sw
		for i in range(i0, i1 + 1):
			var dx := i / float(SUB) - center.x
			particles[row + i] += strength * exp(-(dx * dx + dy * dy) * inv)


static func _polyline_distance(points: PackedVector2Array, p: Vector2, closed: bool) -> float:
	var best := INF
	var n := points.size()
	var last := n if closed else n - 1
	for s in last:
		var a := points[s]
		var b := points[(s + 1) % n]
		best = minf(best, p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b)))
	return best


# --- rasterising ----------------------------------------------------------

## Decides every cell (or those in `region`) and writes them into `grid`
## with this scene's cell (0, 0) at `at`.
func rasterise(grid: GlyphGrid, at := Vector2i.ZERO, region := Rect2i()) -> void:
	if region.size == Vector2i.ZERO:
		region = Rect2i(0, 0, cols, rows)
	for r in range(region.position.y, region.end.y):
		for c in range(region.position.x, region.end.x):
			_cell(grid, at, c, r)


func _cell(grid: GlyphGrid, at: Vector2i, c: int, r: int) -> void:
	var base := r * SUB * sw + c * SUB
	var prev := _prev[r * cols + c]
	var bits := 0
	var hmean := 0.0
	var pmean := 0.0
	var moving := 0
	var cmax := 0.0
	# Explicit edges: the strongest of this cell's own samples (the half-open
	# 4x4 block, so a line on a cell boundary is claimed by exactly one cell)
	# decides material and angle.
	var emax := 0.0
	var ek := -1
	for j in 4:
		for i in 4:
			var k := base + j * sw + i
			cmax = maxf(cmax, cover[k])
			if edge[k] > emax:
				emax = edge[k]
				ek = k
	# Overlay layers need only the centre, corners and edge midpoints.
	for j in [0, 2, 4]:
		for i in [0, 2, 4]:
			var k: int = base + j * sw + i
			hmean += highlight[k]
			cmax = maxf(cmax, cover[k])
			pmean += particles[k]
			moving |= motion[k]
	hmean /= 9.0
	pmean /= 9.0
	if hmean > 0.5:
		bits |= GlyphGrid.EMPHASIS
	if moving:
		bits |= GlyphGrid.ANIMATED

	var choice: Array = []  # [metrics or null, fg, bg, level]
	if emax >= 0.5:
		choice = _edge_cell(base, ek, prev)
	elif cmax <= 0.0:
		# Bare background (most of a particle scene): skip the area analysis.
		var back: Dictionary = materials[0]
		choice = [null, back["fg"], back["bg"], 255]
	else:
		choice = _area_cell(base, c, r, prev)
	var m: GlyphBank.Metrics = choice[0]
	if particle_material >= 0 and pmean > 0.04 and (m == null or m.density < 0.05):
		choice = _particle_cell(pmean, choice[2], prev)
		m = choice[0]
	var code := m.code if m != null else 32
	_prev[r * cols + c] = code
	grid.set_cell(at.x + c, at.y + r, code, choice[1], choice[2], choice[3], bits)


func _edge_cell(base: int, ek: int, prev: int) -> Array:
	var mat: Dictionary = materials[edge_mat[ek]]
	var angle := edge_angle[ek]
	var pos := Vector2.ZERO
	var wsum := 0.0
	for j in 5:
		for i in 5:
			var w := edge[base + j * sw + i]
			pos += Vector2(i, j) * 0.25 * w
			wsum += w
	pos /= wsum
	var rad := deg_to_rad(angle)
	var normal := Vector2(-sin(rad), cos(rad) * ratio).normalized()
	var best: GlyphBank.Metrics = null
	var best_s := INF
	var prev_s := INF
	for g: GlyphBank.Metrics in mat["lines"]:
		if g.density < 0.01:
			continue
		var s := GlyphBank.angle_gap(g.angle, angle) / 45.0 + absf((g.com - pos).dot(normal)) * 2.0
		if g.dir == GlyphBank.DIR_NONE:
			s += 1.0
		if s < best_s:
			best_s = s
			best = g
		if g.code == prev:
			prev_s = s
	if prev_s - best_s < HYSTERESIS:
		best = GlyphBank.metrics(String.chr(prev))
	var under: Dictionary = materials[material[base + 2 * sw + 2]]
	return [best, mat["fg"], under["bg"], 255]


func _area_cell(base: int, c: int, r: int, prev: int) -> Array:
	# Which materials are here, and which of them owns a contour.
	var ref := 0
	var ref_pri := -1
	var counts := {}
	for j in 5:
		for i in 5:
			var k := base + j * sw + i
			if cover[k] >= 0.5:
				var mi := material[k]
				counts[mi] = int(counts.get(mi, 0)) + 1
				if materials[mi]["priority"] > ref_pri:
					ref_pri = materials[mi]["priority"]
					ref = mi
	# The contour mask: the owner's side is every covered sample of equal or
	# higher priority (so forest meets plain without a line), the other side
	# is lower-priority material or bare background. A sample under half
	# covered never took a material, so it counts as partial owner coverage.
	var mask := PackedFloat32Array()
	mask.resize(25)
	var mmin := 1.0
	var mmax := 0.0
	var mmean := 0.0
	var cmean := 0.0
	var dsum := 0.0
	var isum := 0.0
	var lower := {}
	for j in 5:
		for i in 5:
			var k := base + j * sw + i
			var v := cover[k]
			if v >= 0.5 and materials[material[k]]["priority"] < ref_pri:
				lower[material[k]] = int(lower.get(material[k], 0)) + 1
				v = 0.0
			mask[j * 5 + i] = v
			mmin = minf(mmin, v)
			mmax = maxf(mmax, v)
			mmean += v
			cmean += cover[k]
			dsum += depth[k]
			isum += intensity[k]
	mmean /= 25.0
	cmean /= 25.0
	var shade := clampf(dsum / 25.0 * isum / 25.0, 0.0, 1.0)
	var owner: Dictionary = materials[ref]
	if mmax >= 0.5 and mmin < 0.5 and owner["edge"] != EDGE_NONE and (owner["edge"] == EDGE_BLOCK or _thinnest(mask, mmean, base, c, r, ref_pri)):
		var back := int(materials[0]["bg"])
		var most := 0
		for mi in lower:
			if lower[mi] > most:
				most = lower[mi]
				back = materials[mi]["bg"]
		return [_contour_glyph(mask, mmean, owner, prev), owner["edge_fg"], back, _level(owner, shade)]
	var major := 0
	var major_n := 0
	for mi in counts:
		if counts[mi] > major_n:
			major_n = counts[mi]
			major = mi
	var mat: Dictionary = materials[major]
	var level := _level(mat, shade)
	if cmean < 0.03:
		return [null, mat["fg"], materials[0]["bg"], level]
	var target := clampf(cmean * float(mat["density"]) * shade, 0.0, 1.0)
	if mat["tone"]:
		return _tone_cell(mat, target, prev)
	var pattern: Array = mat["pattern"]
	if not pattern.is_empty():
		var h := hash(Vector3i(c, r, salt))
		if (h % 1000) / 1000.0 < mat["pattern_fill"]:
			return [pattern[(h / 1000) % pattern.size()], mat["fg"], mat["bg"], level]
	return [_by_density(mat["fill"], target, prev), mat["fg"], mat["bg"], level]


## Non-maximum suppression for near-axis contours. A soft edge partly covers
## the cells on both sides of it; only the one the contour runs most nearly
## through (coverage closest to half) draws it, so a vertical side is one
## glyph thick, not two. Diagonals are left alone: a 45-degree line really
## does cross about two tall cells per row.
func _thinnest(mask: PackedFloat32Array, mmean: float, base: int, c: int, r: int, ref_pri: int) -> bool:
	var g := Vector2.ZERO
	for j in 5:
		for i in 5:
			g += Vector2(i - 2, j - 2) * mask[j * 5 + i]
	var nv := Vector2(g.x, g.y / ratio).normalized()
	var step := Vector2i.ZERO
	if absf(nv.x) > 0.87:
		step = Vector2i(1, 0)
	elif absf(nv.y) > 0.87:
		step = Vector2i(0, 1)
	else:
		return true
	var e := 1.0 - absf(2.0 * mmean - 1.0)
	for s: int in [-1, 1]:
		var nc := c + s * step.x
		var nr := r + s * step.y
		if nc < 0 or nr < 0 or nc >= cols or nr >= rows:
			continue
		var e2 := 1.0 - absf(2.0 * _mask_mean(base + s * (step.x * SUB + step.y * SUB * sw), ref_pri) - 1.0)
		if e2 > e or (e2 == e and s < 0):
			return false
	return true


func _mask_mean(base: int, ref_pri: int) -> float:
	var sum := 0.0
	for j in 5:
		for i in 5:
			var k := base + j * sw + i
			if cover[k] < 0.5 or materials[material[k]]["priority"] >= ref_pri:
				sum += cover[k]
	return sum / 25.0


static func _level(mat: Dictionary, shade: float) -> int:
	return clampi(int(mat["min_level"] + (255 - mat["min_level"]) * shade), 0, 255)


func _contour_glyph(mask: PackedFloat32Array, mmean: float, mat: Dictionary, prev: int) -> GlyphBank.Metrics:
	var g := Vector2.ZERO
	var com := Vector2.ZERO
	var total := 0.0
	for j in 5:
		for i in 5:
			var v := mask[j * 5 + i]
			g += Vector2(i - 2, j - 2) * v
			com += Vector2(i, j) * 0.25 * v
			total += v
	com = com / total if total > 0.0 else Vector2(0.5, 0.5)
	var n := g.normalized() if g.length() > 0.0001 else Vector2.DOWN
	# Visual angle: rows are `ratio` times taller than columns are wide.
	var nv := Vector2(n.x, n.y / ratio).normalized()
	var angle := fposmod(rad_to_deg(atan2(nv.x, -nv.y)), 180.0)
	var cross := Vector2(0.5, 0.5) - n * (mmean - 0.5)
	var best: GlyphBank.Metrics = null
	var best_s := INF
	var prev_s := INF
	var block: bool = mat["edge"] == EDGE_BLOCK
	var cands: Array = mat["blocks"] if block else mat["lines"]
	for m: GlyphBank.Metrics in cands:
		var s := 0.0
		if block:
			s = absf(m.density - mmean) * 2.0 + (m.com - com).length() * 1.5
		else:
			if m.density < 0.01:
				continue
			s = GlyphBank.angle_gap(m.angle, angle) / 45.0 + absf((m.com - cross).dot(n)) * 2.0
			if m.dir == GlyphBank.DIR_NONE:
				s += 1.0
		if s < best_s:
			best_s = s
			best = m
		if m.code == prev:
			prev_s = s
	if prev_s - best_s < HYSTERESIS:
		return GlyphBank.metrics(String.chr(prev))
	return best


## Tone mode, for gradients: the lightest glyph dense enough for the target,
## dimmed by the cell's intensity to land on it exactly. The font's density
## ladder is uneven (░ .14, ▒ .31, ▓ .71, █ .99 in Plex Mono), so density
## alone bands unevenly; density x intensity does not.
func _tone_cell(mat: Dictionary, target: float, prev: int) -> Array:
	var ramp: Array = mat["fill"]
	var want := target * float(ramp[-1].density)
	var best: GlyphBank.Metrics = ramp[-1]
	for m: GlyphBank.Metrics in ramp:
		# headroom < 1 picks a denser glyph drawn dimmer, so shadows read dark
		# instead of as sparse letters at full brightness.
		if m.density >= want / mat["headroom"] and m.density > 0.0:
			best = m
			break
	var p := GlyphBank.metrics(String.chr(prev)) if prev > 0 else null
	if p != null and ramp.has(p) and p.density >= want and p.density - best.density < HYSTERESIS:
		best = p
	if want < 0.004:
		return [null, mat["fg"], mat["bg"], 0]
	return [best, mat["fg"], mat["bg"], clampi(roundi(255.0 * want / best.density), 0, 255)]


## Nearest glyph in an even ramp to a 0..1 target, with hysteresis.
func _by_density(ramp: Array, target: float, prev: int) -> GlyphBank.Metrics:
	if ramp.is_empty():
		return null
	var top: float = maxf(ramp[-1].density, 0.0001)
	var best: GlyphBank.Metrics = null
	var best_s := INF
	var prev_s := INF
	for m: GlyphBank.Metrics in ramp:
		var s := absf(m.density / top - target)
		if s < best_s:
			best_s = s
			best = m
		if m.code == prev:
			prev_s = s
	if prev_s - best_s < HYSTERESIS:
		return GlyphBank.metrics(String.chr(prev))
	return best if best.code != 32 else null


func _particle_cell(pmean: float, back: int, prev: int) -> Array:
	var mat: Dictionary = materials[particle_material]
	var t := clampf(pmean, 0.0, 1.0)
	var m := _by_density(mat["fill"], t, prev)
	var level := clampi(int(mat["min_level"] + (255 - mat["min_level"]) * clampf(t * 1.6, 0.0, 1.0)), 0, 255)
	return [m, mat["fg"], back, level]
