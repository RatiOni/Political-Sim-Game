class_name GlyphDemo
extends RefCounted

## The six test-screen panels, built as glyph scenes. Layout is in
## operations-tier cells (160 x 41); the portrait and the table are nested
## surfaces of their own tier with explicit bounds.

const R = preload("res://scripts/glyph/style_roles.gd")

const EDGES := Rect2i(0, 0, 59, 20)
const GRADIENTS := Rect2i(59, 0, 59, 20)
const MAP := Rect2i(0, 20, 56, 21)
const TABLE := Rect2i(56, 20, 44, 21)
const SMOKE := Rect2i(100, 20, 18, 21)
const PORTRAIT := Rect2i(118, 0, 42, 41)

const PORTRAIT_CELLS := Vector2i(48, 44)   # cinematic tier
const TABLE_CELLS := Vector2i(35, 14)      # document tier

const SCENE_ID := 61106                    # presentation seed for this screen


static func inner(rect: Rect2i) -> Rect2i:
	return rect.grow(-1)


static func frame(grid: GlyphGrid, rect: Rect2i, title: String) -> void:
	grid.frame_box(rect, R.EDGE, R.BG)
	grid.blit_text(rect.position.x + 2, rect.position.y, " %s " % title, R.ACCENT, R.BG)


static func build_main(grid: GlyphGrid) -> void:
	frame(grid, EDGES, "EDGES")
	frame(grid, GRADIENTS, "GRADIENTS")
	frame(grid, MAP, "MAP · KELVET COAST")
	# The table brings its own document-tier frame; the panel only names it.
	grid.blit_text(TABLE.position.x + 2, TABLE.position.y, " TABLE · DOCUMENT TIER ", R.ACCENT, R.BG)
	frame(grid, SMOKE, "SMOKE")
	frame(grid, PORTRAIT, "PORTRAIT")
	_edges(grid)
	_gradients(grid)
	_map(grid)


# --- 1. edges ---------------------------------------------------------------

static func _edges(grid: GlyphGrid) -> void:
	var a := inner(EDGES)
	var s := AsciiScene.new(a.size.x, a.size.y, R.BG, SCENE_ID + 1)
	var ring := s.add_material(" ", R.TEXT, R.BG)
	var solid := s.add_material("█", R.ACCENT, R.BG, {"edge": AsciiScene.EDGE_BLOCK})
	var line := s.add_material(" ", R.GOOD, R.BG)
	var h := s.size_world().y
	s.paint_ellipse(Vector2(10.5, h * 0.5), Vector2(8.5, 8.5), ring)
	s.paint_polygon(PackedVector2Array([Vector2(28, h * 0.5 - 8.5), Vector2(37, h * 0.5 + 8.5), Vector2(19.5, h * 0.5 + 8.5)]), solid)
	# Straight strokes: horizontal, vertical, both diagonals.
	s.stroke(PackedVector2Array([Vector2(39.5, 3.0), Vector2(56.5, 3.0)]), line)
	s.stroke(PackedVector2Array([Vector2(40.5, 6.0), Vector2(40.5, h - 1.5)]), line)
	s.stroke(PackedVector2Array([Vector2(42.5, h - 1.5), Vector2(42.5 + 10.0, h - 11.5)]), line)
	s.stroke(PackedVector2Array([Vector2(44.5, 6.5), Vector2(44.5 + 11.0, 6.5 + 11.0)]), line)
	s.rasterise(grid, a.position)
	# A box-frame junction grid: every junction glyph in one lattice.
	_junctions(grid, Rect2i(a.position.x + 46, a.position.y + 11, 11, 7))


static func _junctions(grid: GlyphGrid, rect: Rect2i) -> void:
	var xs := [rect.position.x, rect.position.x + rect.size.x / 2, rect.end.x - 1]
	var ys := [rect.position.y, rect.position.y + rect.size.y / 2, rect.end.y - 1]
	for r in range(rect.position.y, rect.end.y):
		for c in range(rect.position.x, rect.end.x):
			var on_x := xs.has(c)
			var on_y := ys.has(r)
			if not (on_x or on_y):
				continue
			var ch := "─" if on_y and not on_x else "│"
			if on_x and on_y:
				var col := xs.find(c)
				var row := ys.find(r)
				ch = ["┌┬┐", "├┼┤", "└┴┘"][row][col]
			grid.set_cell(c, r, ch.unicode_at(0), R.DIM, R.BG)


# --- 2. gradients -----------------------------------------------------------

const TONE_RAMP := " ·.:;+=xX$&#░▒▓█"


static func _gradients(grid: GlyphGrid) -> void:
	var a := inner(GRADIENTS)
	var half := a.size.y / 2
	var lin := AsciiScene.new(a.size.x, half - 1, R.BG, SCENE_ID + 2)
	var m := lin.add_material(TONE_RAMP, R.TEXT, R.BG, {"edge": AsciiScene.EDGE_NONE, "tone": true, "steps": 16})
	var w := lin.size_world().x
	lin.paint_fn(func(p: Vector2): return [1.0, m, clampf(p.x / w, 0.0, 1.0)])
	lin.rasterise(grid, a.position)
	var rad := AsciiScene.new(a.size.x, a.size.y - half, R.BG, SCENE_ID + 3)
	var mr := rad.add_material(TONE_RAMP, R.ACCENT, R.BG, {"edge": AsciiScene.EDGE_NONE, "tone": true, "steps": 16})
	var c := rad.size_world() * 0.5
	var reach := rad.size_world().y * 0.62
	rad.paint_fn(func(p: Vector2): return [1.0, mr, clampf(1.0 - p.distance_to(c) / reach, 0.0, 1.0)])
	rad.rasterise(grid, a.position + Vector2i(0, half))
	grid.blit_text(a.position.x + 1, a.position.y + half - 1, "linear: density x intensity", R.FAINT, R.BG)


# --- 4. map patch -----------------------------------------------------------

const MAP_U := Vector2(0.05, 0.37)     # window on the baked map, as 0..1
const MAP_V := Vector2(0.49, 0.89)
const KELVET := 5                      # index in ardenia_world.json regions


static func _map(grid: GlyphGrid) -> void:
	var a := inner(MAP)
	var ids := Image.load_from_file(ProjectSettings.globalize_path("res://data/map/baked/region_ids.png"))
	var height := Image.load_from_file(ProjectSettings.globalize_path("res://data/map/baked/height.exr"))
	var geo := MapGeometry.load_world()
	var s := AsciiScene.new(a.size.x, a.size.y, R.BG, SCENE_ID + 4)
	# Water is carried by glyphs on the room's background, not by tinted
	# cells: a coast drawn by cell backgrounds would be pixel art.
	var sea_deep := s.add_material(" ", R.SEA, R.BG, {"pattern": "~≈~ ", "pattern_fill": 0.75, "edge": AsciiScene.EDGE_NONE, "priority": 0, "min_level": 200})
	var sea := s.add_material(" ", R.WAVE, R.BG, {"pattern": "≈~≈", "pattern_fill": 0.9, "edge": AsciiScene.EDGE_NONE, "priority": 0, "min_level": 220})
	var land := {"edge": AsciiScene.EDGE_LINE, "priority": 3, "edge_fg": R.SAND, "lines": "─│╱╲▁▔▏▕/" + GlyphBank.BS}
	var plain := s.add_material(" ", R.GRASS, R.BG, land.merged({"pattern": ",.'`" + GlyphBank.QT + ",", "pattern_fill": 0.6}))
	var forest := s.add_material(" ", R.FOREST, R.BG, land.merged({"pattern": "↑↑¥", "pattern_fill": 0.85}))
	var hills := s.add_material(" ", R.HILL, R.BG, land.merged({"pattern": "n^", "pattern_fill": 0.6}))
	var mountain := s.add_material(" ", R.ROCK_LIGHT, R.BG, land.merged({"pattern": "^", "pattern_fill": 0.95, "min_level": 120}))
	var foreign := s.add_material(" ", R.FAINT, R.BG, land.merged({"pattern": ".·", "pattern_fill": 0.35}))
	var foreign_high := s.add_material(" ", R.DIM, R.BG, land.merged({"pattern": "^n", "pattern_fill": 0.8}))
	var river := s.add_material(" ", R.RIVER, R.BG, {"lines": "≈│╱╲"})
	var road := s.add_material(" ", R.ROAD, R.BG, {"lines": "═║/" + GlyphBank.BS})
	var border := s.add_material(" ", R.ACCENT_DARK, R.BG, {"lines": "┄┆/" + GlyphBank.BS})
	var noise := FastNoiseLite.new()
	noise.seed = SCENE_ID
	noise.frequency = 0.05
	var size := s.size_world()
	var px := func(p: Vector2) -> Vector2i:
		var u := lerpf(MAP_U.x, MAP_U.y, p.x / size.x)
		var v := lerpf(MAP_V.x, MAP_V.y, p.y / size.y)
		return Vector2i(clampi(int(u * ids.get_width()), 0, ids.get_width() - 1), clampi(int(v * ids.get_height()), 0, ids.get_height() - 1))
	s.paint_fn(func(p: Vector2):
		var q: Vector2i = px.call(p)
		var id := ids.get_pixel(q.x, q.y).r8
		var e := height.get_pixel(q.x, q.y).r
		# Light from the north-west: slope toward it lifts intensity.
		var e2 := height.get_pixel(maxi(q.x - 2, 0), maxi(q.y - 2, 0)).r
		var lit := clampf(0.75 + (e2 - e) / 60.0, 0.35, 1.0)
		if id == MapBaker.SEA_REGION:
			return [1.0, sea_deep if e < -70.0 else sea, 1.0]
		if id == MapBaker.FOREIGN_REGION:
			return [1.0, foreign_high if e > 650.0 else foreign, lit]
		if e > 650.0:
			return [1.0, mountain, lit]
		if e > 470.0:
			return [1.0, hills, lit]
		if e > 300.0 and noise.get_noise_2d(q.x, q.y) > -0.05:
			return [1.0, forest, lit]
		return [1.0, plain, lit])
	# The border: Kelvet's edge against any other home region, as vector
	# edges whose angle comes from the region mask's own gradient.
	for j in s.sh:
		for i in s.sw:
			var q: Vector2i = px.call(s.world(i, j))
			var here := ids.get_pixel(q.x, q.y).r8
			var g := Vector2.ZERO
			var meets := false
			for d in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
				var o: Vector2i = (q + d).clamp(Vector2i.ZERO, Vector2i(ids.get_width() - 1, ids.get_height() - 1))
				var there := ids.get_pixel(o.x, o.y).r8
				if there < MapBaker.FOREIGN_REGION and there != here and (here == KELVET or there == KELVET) and here < MapBaker.FOREIGN_REGION:
					meets = true
				g += Vector2(d) * (1.0 if there == KELVET else 0.0)
			if meets and g.length() > 0.0:
				var k := j * s.sw + i
				s.edge[k] = 1.0
				# g points into Kelvet; the border runs perpendicular to it.
				s.edge_angle[k] = fposmod(rad_to_deg(atan2(g.x, -g.y)), 180.0)
				s.edge_mat[k] = border
	var to_world := func(uv: Vector2) -> Vector2:
		return Vector2((uv.x - MAP_U.x) / (MAP_U.y - MAP_U.x) * size.x, (uv.y - MAP_V.x) / (MAP_V.y - MAP_V.x) * size.y)
	var kesla := PackedVector2Array()
	for p in geo.kesla:
		kesla.append(to_world.call(p))
	s.stroke(kesla, river, 0.55)
	for route in geo.routes:
		if route["kind"] == "road" and route["points"].size() > 2:
			var pts := PackedVector2Array()
			for p in route["points"]:
				pts.append(to_world.call(p))
			s.stroke(pts, road, 0.45)
			break
	s.rasterise(grid, a.position)
	for city in geo.cities:
		var w: Vector2 = to_world.call(city["point"])
		var cell := Vector2i(int(w.x), int(w.y / s.ratio))
		if cell.x < 0 or cell.y < 0 or cell.x >= a.size.x or cell.y >= a.size.y:
			continue
		var label := " ◊ %s " % String(city["name"]).to_upper()
		var at := a.position + cell - Vector2i(1, 0)
		at.x = mini(at.x, a.end.x - label.length())
		grid.blit_text(at.x, at.y, label, R.TEXT, R.BG, 255, GlyphGrid.EMPHASIS)
		grid.set_cell(at.x + 1, at.y, "◊".unicode_at(0), R.ACCENT, R.BG, 255, GlyphGrid.EMPHASIS)


# --- 3. portrait (cinematic tier, nested) ------------------------------------

static func build_portrait() -> GlyphGrid:
	var g := GlyphGrid.new(PORTRAIT_CELLS.x, PORTRAIT_CELLS.y, GlyphGrid.Tier.CINEMATIC, R.BG)
	var s := AsciiScene.new(g.cols, g.rows, R.BG, SCENE_ID + 5)
	# Skin and cloth are tone materials: glyph density x intensity follows the
	# shading, so the head reads as a lit volume before it reads as glyphs.
	var tone := " .:-=+*#%░▒"
	var cloth := " .·:;=+"
	var jacket := s.add_material(cloth, R.DIM, R.BG, {"edge": AsciiScene.EDGE_LINE, "priority": 2, "edge_fg": R.EDGE, "tone": true, "steps": 7, "density": 0.45})
	var shirt := s.add_material(" ░▒▓", R.TEXT, R.BG, {"edge": AsciiScene.EDGE_NONE, "priority": 3, "tone": true, "steps": 12})
	var tie := s.add_material(" ░▒▓", R.ACCENT, R.BG, {"edge": AsciiScene.EDGE_LINE, "priority": 6, "edge_fg": R.ACCENT_DARK, "tone": true, "steps": 12, "lines": "│╱╲▏▕"})
	var hair := s.add_material(" .:;░▒", R.ACCENT_DARK, R.BG, {"edge": AsciiScene.EDGE_LINE, "priority": 4, "tone": true, "steps": 6, "density": 0.75})
	var skin := s.add_material(tone, R.TEXT, R.BG, {"edge": AsciiScene.EDGE_LINE, "priority": 5, "edge_fg": R.DIM, "tone": true, "steps": 12, "headroom": 0.55})
	var dark := s.add_material(" ", R.INK, R.BG, {"edge": AsciiScene.EDGE_NONE, "priority": 7})
	var brow := s.add_material(" ", R.ACCENT_DARK, R.BG, {"lines": "─━▁▔╱╲"})
	var lapel := s.add_material(" ", R.DIM, R.BG)
	var feature := s.add_material(" ", R.DIM, R.BG, {"lines": "│╱╲▏▕/" + GlyphBank.BS})
	var mouth := s.add_material(" ", R.ALARM, R.BG, {"lines": "─▁▔╱╲"})
	var H := s.size_world().y
	var y := func(f: float) -> float: return f * H
	var head_c := Vector2(24, y.call(0.39))
	var head_r := Vector2(11.4, y.call(0.205))
	# Shoulders and jacket, lapels.
	s.paint_polygon(PackedVector2Array([Vector2(0, H + 2), Vector2(0, y.call(0.86)), Vector2(5, y.call(0.78)), Vector2(15, y.call(0.73)),
		Vector2(33, y.call(0.73)), Vector2(43, y.call(0.78)), Vector2(48, y.call(0.86)), Vector2(48, H + 2)]), jacket, 0.75)
	# Neck in the chin's shadow, shirt V and collar, tie.
	s.paint_polygon(PackedVector2Array([Vector2(19.5, y.call(0.56)), Vector2(28.5, y.call(0.56)), Vector2(29, y.call(0.75)), Vector2(19, y.call(0.75))]), skin, 0.42)
	s.paint_polygon(PackedVector2Array([Vector2(17, y.call(0.73)), Vector2(24, y.call(0.93)), Vector2(31, y.call(0.73)), Vector2(28, y.call(0.71)), Vector2(24, y.call(0.80)), Vector2(20, y.call(0.71))]), shirt, 0.9)
	s.paint_polygon(PackedVector2Array([Vector2(22.6, y.call(0.775)), Vector2(25.4, y.call(0.775)), Vector2(26.2, y.call(0.90)), Vector2(24, H + 2), Vector2(21.8, y.call(0.90))]), tie, 0.85)
	s.stroke(PackedVector2Array([Vector2(16.5, y.call(0.735)), Vector2(21.5, H)]), lapel, 0.6)
	s.stroke(PackedVector2Array([Vector2(31.5, y.call(0.735)), Vector2(26.5, H)]), lapel, 0.6)
	# Hair behind, ears, face, fringe over the forehead.
	s.paint_ellipse(Vector2(24, y.call(0.30)), Vector2(13.0, y.call(0.17)), hair, 0.55)
	s.paint_ellipse(Vector2(12.2, y.call(0.40)), Vector2(1.8, y.call(0.045)), skin, 0.6)
	s.paint_ellipse(Vector2(35.8, y.call(0.40)), Vector2(1.8, y.call(0.045)), skin, 0.3)
	s.paint_ellipse(head_c, head_r, skin)
	s.paint_polygon(PackedVector2Array([Vector2(11.5, y.call(0.34)), Vector2(12.5, y.call(0.22)), Vector2(18, y.call(0.155)), Vector2(30, y.call(0.15)),
		Vector2(35.5, y.call(0.21)), Vector2(36.6, y.call(0.33)), Vector2(33.5, y.call(0.26)), Vector2(26, y.call(0.235)), Vector2(17, y.call(0.255)), Vector2(13.5, y.call(0.30))]), hair, 0.75)
	# Light the head as an ellipsoid from the upper left.
	var light := Vector3(-0.5, -0.25, 0.83).normalized()
	for k in s.depth.size():
		var p := s.world(k % s.sw, k / s.sw)
		var q := (p - head_c) / head_r
		if q.length() >= 1.0 or (s.material[k] != skin and s.material[k] != hair):
			continue
		var n := Vector3(q.x, q.y, sqrt(1.0 - q.length_squared()))
		s.depth[k] *= 0.16 + 0.84 * maxf(0.0, n.dot(light))
	# Sockets, the nose's shadow side, under the nose and lip, cheek hollow.
	for ex in [18.6, 29.4]:
		s.shade_ellipse(Vector2(ex, y.call(0.372)), Vector2(4.0, y.call(0.028)), 0.62, skin)
	s.shade_ellipse(Vector2(26.0, y.call(0.43)), Vector2(1.5, y.call(0.045)), 0.45, skin)
	s.shade_ellipse(Vector2(24.3, y.call(0.474)), Vector2(3.0, y.call(0.012)), 0.45, skin)
	s.shade_ellipse(Vector2(24.0, y.call(0.538)), Vector2(3.4, y.call(0.012)), 0.6, skin)
	s.shade_ellipse(Vector2(31.0, y.call(0.46)), Vector2(3.2, y.call(0.05)), 0.75, skin)
	# Eyes: dark almonds under the brows.
	for ex in [18.6, 29.4]:
		s.paint_ellipse(Vector2(ex, y.call(0.375)), Vector2(2.2, y.call(0.0105)), dark)
	s.stroke(PackedVector2Array([Vector2(15.2, y.call(0.345)), Vector2(18.5, y.call(0.333)), Vector2(21.8, y.call(0.343))]), brow, 0.7)
	s.stroke(PackedVector2Array([Vector2(26.2, y.call(0.343)), Vector2(29.5, y.call(0.333)), Vector2(32.8, y.call(0.345))]), brow, 0.7)
	# Nose bridge down to its base, then the mouth.
	s.stroke(PackedVector2Array([Vector2(24.8, y.call(0.39)), Vector2(25.6, y.call(0.455)), Vector2(23.2, y.call(0.47))]), feature, 0.6)
	s.stroke(PackedVector2Array([Vector2(20.0, y.call(0.515)), Vector2(24.0, y.call(0.521)), Vector2(28.0, y.call(0.515))]), mouth, 0.6)
	s.rasterise(g)
	# Catchlights: one lit glyph per eye, so the eyes read before the glyphs do.
	for ex in [18.6, 29.4]:
		var c := Vector2i(int(ex), int(0.375 * H / s.ratio))
		g.set_cell(c.x, c.y, "•".unicode_at(0), R.TEXT, R.BG, 255)
	return g




# --- 5. table (document tier, nested) ----------------------------------------

static func build_table(focus := 1) -> GlyphGrid:
	var g := GlyphGrid.new(TABLE_CELLS.x, TABLE_CELLS.y, GlyphGrid.Tier.DOCUMENT, R.BG)
	var w := g.cols
	g.frame_box(Rect2i(0, 0, w, g.rows), R.EDGE, R.BG)
	g.blit_text(2, 1, "CABINET", R.ACCENT, R.BG, 255, GlyphGrid.EMPHASIS)
	g.blit_text(w - 8, 1, "· LIVE", R.GOOD, R.BG)
	var c1 := 15
	var c2 := 22
	_rule(g, 2, "├", "┬", "┤", [c1, c2])
	g.blit_text(2, 3, "PORTFOLIO", R.DIM, R.BG)
	g.blit_text(c1 + 2, 3, "LOY", R.DIM, R.BG)
	g.blit_text(w - 8, 3, "BUDGET", R.DIM, R.BG)
	var rows := [["Finance", 0.82, 4210.5], ["Interior", 0.47, 988.0], ["Foreign", 0.91, 1102.7]]
	for k in rows.size():
		var r: int = 4 + k
		g.blit_text(2, r, rows[k][0], R.TEXT, R.BG)
		var loy := "%.2f" % rows[k][1]
		g.blit_text(c2 - 1 - loy.length(), r, loy, R.GOOD if rows[k][1] >= 0.55 else R.WARN, R.BG)
		var money := _thousands(rows[k][2])
		g.blit_text(w - 2 - money.length(), r, money, R.TEXT, R.BG)
	for r in range(3, 7):
		g.set_cell(c1, r, "│".unicode_at(0), R.EDGE, R.BG)
		g.set_cell(c2, r, "│".unicode_at(0), R.EDGE, R.BG)
	_rule(g, 7, "├", "┴", "┤", [c1, c2])
	g.blit_text(2, 8, "Loyalty is a share of one.", R.FAINT, R.BG)
	var commands := ["APPOINT MINISTER", "DISMISS MINISTER", "RESHUFFLE CABINET"]
	for k in commands.size():
		var r: int = 9 + k
		var on := k == focus
		var fg := R.ACCENT if on else R.TEXT
		g.blit_text(1, r, "›" if on else " ", R.ACCENT, R.BG, 255, GlyphGrid.EMPHASIS if on else 0)
		g.blit_text(2, r, "[ %d ] %s" % [k + 1, commands[k]], fg, R.RAISED if on else R.BG, 255, (GlyphGrid.EMPHASIS | GlyphGrid.INTERACTIVE) if on else GlyphGrid.INTERACTIVE)
		g.meta[g.index(2, r)] = {"command": commands[k].to_lower().replace(" ", "_")}
	return g


static func _rule(g: GlyphGrid, r: int, left: String, mid: String, right: String, at: Array) -> void:
	for c in range(1, g.cols - 1):
		g.set_cell(c, r, ("─" if not at.has(c) else mid).unicode_at(0), R.EDGE, R.BG)
	g.set_cell(0, r, left.unicode_at(0), R.EDGE, R.BG)
	g.set_cell(g.cols - 1, r, right.unicode_at(0), R.EDGE, R.BG)


static func _thousands(v: float) -> String:
	var whole := int(v)
	var s := str(whole)
	var out := ""
	while s.length() > 3:
		out = "," + s.right(3) + out
		s = s.left(s.length() - 3)
	return s + out + ".%d" % roundi((v - whole) * 10.0)


# --- 6. smoke (operations tier, animated) -------------------------------------

## The chimney and its smoke. `step(frame)` rewrites the particle layer for
## that frame and rasterises; hysteresis keeps calm cells still.
class Smoke:
	var scene: AsciiScene
	var anim: AsciiAnimation
	var at: Vector2i
	var _chimney_top := Vector2.ZERO

	func _init(area: Rect2i, sim_turn := 1) -> void:
		at = area.position
		anim = AsciiAnimation.new(SCENE_ID + 6, sim_turn, 15)
		scene = AsciiScene.new(area.size.x, area.size.y, R.BG, SCENE_ID + 6)
		var brick := scene.add_material("▓", R.ROCK, R.BG, {"edge": AsciiScene.EDGE_BLOCK, "priority": 3})
		var roof := scene.add_material("█", R.ROCK_DARK, R.BG, {"edge": AsciiScene.EDGE_BLOCK, "priority": 2})
		scene.particle_material = scene.add_material(" ·.:;°*o%", R.DIM, R.BG, {"min_level": 60})
		var size := scene.size_world()
		scene.paint_polygon(PackedVector2Array([Vector2(-1, size.y + 1), Vector2(-1, size.y - 6), Vector2(size.x + 1, size.y - 9), Vector2(size.x + 1, size.y + 1)]), roof)
		var cx := size.x * 0.4
		scene.paint_polygon(PackedVector2Array([Vector2(cx - 2, size.y - 6), Vector2(cx - 2, size.y - 17), Vector2(cx + 2, size.y - 17), Vector2(cx + 2, size.y - 7)]), brick)
		_chimney_top = Vector2(cx, size.y - 18.5)
		for k in scene.motion.size():
			if scene.world(k % scene.sw, k / scene.sw).y < _chimney_top.y + 2:
				scene.motion[k] = 1

	func step(grid: GlyphGrid) -> void:
		var f := anim.frame
		scene.particles.fill(0.0)
		for born in range(f - 60, f + 1):
			if born % 2 != 0:
				continue
			var age := f - born
			var rng := AsciiAnimation.rng_for(anim.scene_id, anim.turn, born, 0)
			var drift := rng.randf_range(0.02, 0.09)
			var phase := rng.randf() * TAU
			var p := _chimney_top + Vector2(drift * age + sin(age * 0.17 + phase) * (0.5 + age * 0.06), -age * 0.62)
			if p.y < -4.0:
				continue
			scene.add_puff(p, 0.9 + age * 0.08, 0.3 * exp(-age / 30.0))
		scene.rasterise(grid, at)
