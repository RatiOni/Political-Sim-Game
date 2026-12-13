extends SceneTree

## Character-cell renderer core: tiers, layout, metrics, selection,
## hysteresis, determinism and RNG isolation.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	_tiers(t)
	_layout(t)
	_metrics(t)
	_selection(t)
	_hysteresis(t)
	_determinism(t)
	_rng_isolation(t)
	_grid_writes(t)
	quit(t.finish())


func _tiers(t) -> void:
	var aspect := GlyphBank.cell_aspect()
	t.truth(aspect > 0.4 and aspect < 0.5, "font cell aspect is measured from IBM Plex Mono (~0.45), got %.3f" % aspect)
	t.equal(GlyphGrid.for_tier(GlyphGrid.Tier.DOCUMENT, aspect).cols, 120, "document tier is 120 columns")
	t.equal(GlyphGrid.for_tier(GlyphGrid.Tier.OPERATIONS, aspect).cols, 160, "operations tier is 160 columns")
	t.equal(GlyphGrid.for_tier(GlyphGrid.Tier.CINEMATIC, aspect).cols, 192, "cinematic tier is 192 columns")
	var g := GlyphGrid.for_tier(GlyphGrid.Tier.OPERATIONS, aspect)
	t.equal(g.rows, roundi(160 * aspect * 9.0 / 16.0), "rows derive from the font aspect, not square cells")
	t.truth(g.rows != roundi(160 * 9.0 / 16.0), "rows differ from a square-cell grid (%d)" % g.rows)


func _layout(t) -> void:
	var aspect := GlyphBank.cell_aspect()
	for res in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(2560, 1440)]:
		for dpr in [1.0, 1.5]:
			for tier in [GlyphGrid.Tier.DOCUMENT, GlyphGrid.Tier.OPERATIONS, GlyphGrid.Tier.CINEMATIC]:
				var g := GlyphGrid.for_tier(tier, aspect)
				# The surface is `res` logical px; physical = res * dpr.
				var f := GlyphGrid.fit(g.cols, g.rows, aspect, res, dpr)
				var cell: Vector2i = f["cell"]
				var o: Vector2i = f["origin"]
				var phys: Vector2i = f["physical"]
				var label := "%dx%d dpr %.1f tier %d" % [res.x, res.y, dpr, g.cols]
				t.truth(cell.x >= 1 and cell.y >= 1, label + ": whole-pixel cell %s" % cell)
				t.truth(o.x >= 0 and o.y >= 0 and o.x + cell.x * g.cols <= phys.x and o.y + cell.y * g.rows <= phys.y, label + ": grid fits, letterboxed")
				t.truth(absi((phys.x - cell.x * g.cols) - 2 * o.x) <= 1 and absi((phys.y - cell.y * g.rows) - 2 * o.y) <= 1, label + ": letterbox is centred")
				t.truth(absf(float(cell.x) / cell.y - aspect) < 0.08, label + ": cell keeps the font aspect (%.3f vs %.3f)" % [float(cell.x) / cell.y, aspect])
				t.truth(cell.x * g.cols * 100 >= phys.x * 90 or cell.y * g.rows * 100 >= phys.y * 90, label + ": the grid fills at least 90%% of one screen axis")
		var one := GlyphGrid.fit(160, GlyphGrid.rows_for(160, aspect), aspect, res, 1.0)
		var hi := GlyphGrid.fit(160, GlyphGrid.rows_for(160, aspect), aspect, res, 1.5)
		t.truth(hi["cell"].x > one["cell"].x, "%dx%d: 1.5 DPR gets larger physical cells than 1.0" % [res.x, res.y])
	var at720 := GlyphGrid.fit(160, GlyphGrid.rows_for(160, aspect), aspect, Vector2(1280, 720))
	t.equal(at720["cell"].x, 8, "operations tier at 1280x720 is 8 px wide (fills the width)")


func _metrics(t) -> void:
	var dot := GlyphBank.metrics(".")
	var hash_m := GlyphBank.metrics("#")
	var full := GlyphBank.metrics("█")
	t.truth(dot.density < hash_m.density and hash_m.density < full.density, "density . (%.3f) < # (%.3f) < █ (%.3f)" % [dot.density, hash_m.density, full.density])
	t.truth(full.density > 0.9, "█ fills its cell (%.3f)" % full.density)
	t.equal(GlyphBank.metrics("-").dir, GlyphBank.DIR_H, "- is horizontal")
	t.equal(GlyphBank.metrics("─").dir, GlyphBank.DIR_H, "─ is horizontal")
	t.equal(GlyphBank.metrics("|").dir, GlyphBank.DIR_V, "| is vertical")
	t.equal(GlyphBank.metrics("/").dir, GlyphBank.DIR_RISE, "/ is a rising diagonal")
	t.equal(GlyphBank.metrics(GlyphBank.BS).dir, GlyphBank.DIR_FALL, "\\ is a falling diagonal")
	t.equal(GlyphBank.metrics("+").dir, GlyphBank.DIR_NONE, "+ has no single direction")
	t.truth(GlyphBank.metrics("_").com.y > GlyphBank.metrics("-").com.y, "_ sits lower than -")
	t.truth(GlyphBank.metrics("¯").com.y < GlyphBank.metrics("-").com.y, "¯ sits higher than -")
	t.equal(GlyphBank.metrics("┼").sides, 15, "┼ reaches all four sides")
	t.equal(GlyphBank.metrics("┌").sides, GlyphBank.SIDE_E | GlyphBank.SIDE_S, "┌ reaches east and south")
	t.truth(GlyphBank.metrics("┼").border and not GlyphBank.metrics("o").border, "border suitability comes from measured sides")
	t.truth(GlyphBank.metrics("·").particle and not GlyphBank.metrics("#").particle, "particle suitability comes from measured density")
	t.truth(GlyphBank.metrics("%").noise and not GlyphBank.metrics("─").noise, "noise suitability excludes directional glyphs")
	t.truth(GlyphBank.metrics("A").text if GlyphBank.metrics("A") else GlyphBank.metrics("x").text, "letters are text-suitable")
	t.equal(GlyphBank.metrics("▲"), null, "a glyph missing from the font is not in the bank")
	t.truth(GlyphBank.missing().contains("▲"), "missing glyphs are reported: %s" % GlyphBank.missing())
	var ramp := GlyphBank.ramp(GlyphBank.BANK_SOURCE["sparse"] + GlyphBank.BANK_SOURCE["mid"] + GlyphBank.BANK_SOURCE["heavy"] + "░▒▓█", 8)
	var increasing := true
	var widest := 0.0
	for k in range(1, ramp.size()):
		increasing = increasing and ramp[k].density > ramp[k - 1].density
		widest = maxf(widest, ramp[k].density - ramp[k - 1].density)
	t.truth(increasing and ramp.size() == 8, "an 8-step ramp is strictly increasing in measured density")
	t.truth(widest > 0.25, "the font's own density ladder is uneven (widest step %.3f), so gradients need tone mode" % widest)
	# Tone mode: a 48-cell linear ramp must rise evenly in density x intensity.
	var s := AsciiScene.new(48, 1)
	var m := s.add_material(" ·.:;+=xX$&#░▒▓█", SemanticStyleRole.TEXT, SemanticStyleRole.BG, {"edge": AsciiScene.EDGE_NONE, "tone": true, "steps": 16})
	s.paint_fn(func(p: Vector2): return [1.0, m, clampf(p.x / 48.0, 0.0, 1.0)])
	var g := GlyphGrid.new(48, 1)
	s.rasterise(g)
	var tone := PackedFloat32Array()
	for c in 48:
		var gm := GlyphBank.metrics(g.get_char(c, 0))
		tone.append((gm.density if gm else 0.0) * g.intensity[c] / 255.0)
	var mono := true
	var step := 0.0
	for c in range(1, 48):
		mono = mono and tone[c] >= tone[c - 1] - 0.005
		step = maxf(step, tone[c] - tone[c - 1])
	t.truth(mono, "a tone-mode linear gradient never steps backwards")
	t.truth(step < 0.05, "a tone-mode linear gradient rises evenly: largest step %.3f for an ideal %.3f" % [step, 1.0 / 48.0])
	var ascii_only := GlyphBank.ramp(GlyphBank.BANK_SOURCE["mid"] + GlyphBank.BANK_SOURCE["heavy"], 6)
	t.truth(ascii_only[-1].density < 0.35, "plain ASCII tops out far below a solid cell (%.3f), which is why the ramp needs blocks" % ascii_only[-1].density)


func _scene(columns := 3, row_count := 3) -> AsciiScene:
	return AsciiScene.new(columns, row_count)


func _selection(t) -> void:
	# A horizontal contour: the lower half of the scene is solid.
	var s := _scene(5, 3)
	var m := s.add_material(" ", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	var top := s.ratio * 1.5
	s.paint_polygon(PackedVector2Array([Vector2(-1, top), Vector2(6, top), Vector2(6, 9), Vector2(-1, 9)]), m)
	var g := GlyphGrid.new(5, 3)
	s.rasterise(g)
	var mid := GlyphBank.metrics(g.get_char(2, 1))
	t.truth(mid != null and mid.dir == GlyphBank.DIR_H, "an edge cell on a horizontal contour picks a horizontal glyph (%s)" % g.get_char(2, 1))
	# A vertical contour.
	var v := _scene(5, 3)
	var mv := v.add_material(" ", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	v.paint_polygon(PackedVector2Array([Vector2(2.5, -1), Vector2(9, -1), Vector2(9, 9), Vector2(2.5, 9)]), mv)
	var gv := GlyphGrid.new(5, 3)
	v.rasterise(gv)
	t.equal(GlyphBank.metrics(gv.get_char(2, 1)).dir, GlyphBank.DIR_V, "an edge cell on a vertical contour picks a vertical glyph (%s)" % gv.get_char(2, 1))
	# A rising diagonal stroke.
	var d := _scene(6, 3)
	var md := d.add_material(" ", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	d.stroke(PackedVector2Array([Vector2(0, d.ratio * 3), Vector2(d.ratio * 3, 0)]), md)
	var gd := GlyphGrid.new(6, 3)
	d.rasterise(gd)
	# Row 1's centre is 1.5 ratio down; the line x + y = 3 ratio crosses it at column 3.
	var on_line := GlyphBank.metrics(gd.get_char(3, 1))
	t.truth(on_line != null and on_line.dir == GlyphBank.DIR_RISE, "a 45-degree rising stroke picks a rising glyph (%s)" % gd.get_char(3, 1))
	# A full cell of a solid-ramp material.
	var f := _scene()
	var mf := f.add_material(GlyphBank.BANK_SOURCE["sparse"] + GlyphBank.BANK_SOURCE["mid"] + GlyphBank.BANK_SOURCE["heavy"] + GlyphBank.BANK_SOURCE["block"], SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	f.paint_polygon(PackedVector2Array([Vector2(-2, -2), Vector2(9, -2), Vector2(9, 12), Vector2(-2, 12)]), mf)
	var gf := GlyphGrid.new(3, 3)
	f.rasterise(gf)
	t.truth(GlyphBank.bank("block").has(GlyphBank.metrics(gf.get_char(1, 1))), "a full cell picks the solid bank (%s)" % gf.get_char(1, 1))
	t.equal(gf.get_char(1, 1), "█", "a full cell picks the full block")


func _hysteresis(t) -> void:
	var s := _scene(1, 1)
	var m := s.add_material(GlyphBank.BANK_SOURCE["sparse"] + GlyphBank.BANK_SOURCE["mid"] + GlyphBank.BANK_SOURCE["heavy"] + "█", SemanticStyleRole.TEXT, SemanticStyleRole.BG, {"edge": AsciiScene.EDGE_NONE})
	s.paint_fn(func(_p): return [1.0, m, 1.0])
	# Find a target that sits just on a glyph boundary-ish: start mid-ramp.
	s.intensity.fill(0.5)
	var g := GlyphGrid.new(1, 1)
	s.rasterise(g)
	var before := g.get_char(0, 0)
	s.intensity.fill(0.52)
	s.rasterise(g)
	t.equal(g.get_char(0, 0), before, "a 2%% change keeps the glyph (%s)" % before)
	s.intensity.fill(0.9)
	s.rasterise(g)
	t.truth(g.get_char(0, 0) != before, "a large change does replace it (%s -> %s)" % [before, g.get_char(0, 0)])
	# Hysteresis also holds at a boundary: walk the target up in 2% steps and
	# count changes; without hysteresis a boundary flickers back and forth.
	var flips := 0
	var last := g.get_char(0, 0)
	for k in 40:
		s.intensity.fill(0.5 + 0.02 * sin(k * 1.3))
		s.rasterise(g)
		if g.get_char(0, 0) != last:
			flips += 1
			last = g.get_char(0, 0)
	t.truth(flips <= 2, "jitter of +-2%% around one value changes the glyph at most twice in 40 frames (%d)" % flips)


func _smoke(seed_turn: int) -> GlyphGrid:
	var anim := AsciiAnimation.new(7, seed_turn)
	var s := AsciiScene.new(12, 8)
	s.particle_material = s.add_material(" .·:;+*%", SemanticStyleRole.DIM, SemanticStyleRole.BG)
	var g := GlyphGrid.new(12, 8)
	for f in 10:
		anim.frame = f
		s.particles.fill(0.0)
		for p in 6:
			var rng := anim.rng(p)
			s.add_puff(Vector2(rng.randf_range(2, 10), rng.randf_range(2, 14)), 1.5, rng.randf_range(0.3, 1.0))
		s.rasterise(g)
	return g


func _determinism(t) -> void:
	var a := _smoke(3)
	var b := _smoke(3)
	t.equal(a.glyph, b.glyph, "the same seed gives an identical grid")
	t.equal(a.intensity, b.intensity, "the same seed gives identical intensities")
	t.truth(_smoke(4).glyph != a.glyph, "a different turn gives a different grid")


func _rng_isolation(t) -> void:
	seed(12345)
	var expected := randi()
	seed(12345)
	_smoke(9)
	var anim := AsciiAnimation.new(1, 1)
	var src := GlyphGrid.new(8, 4)
	src.blit_text(0, 0, "ARDENIA", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	var dst := GlyphGrid.new(8, 4)
	anim.char_assembly(dst, src, Rect2i(0, 0, 8, 4), 0.5)
	AsciiAnimation.density_wipe(dst, src, Rect2i(0, 0, 8, 4), 0.5)
	AsciiAnimation.row_feed(dst, src, Rect2i(0, 0, 8, 4), 0.5)
	t.equal(randi(), expected, "scene, animation and transitions never touch the global RNG")


func _grid_writes(t) -> void:
	var g := GlyphGrid.new(10, 4)
	g.take_dirty_rows()
	g.blit_text(1, 2, "HELLO", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	t.equal(g.take_dirty_rows(), PackedInt32Array([2]), "writing one row dirties only that row")
	g.blit_text(1, 2, "HELLO", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	t.equal(g.take_dirty_rows().size(), 0, "rewriting identical cells dirties nothing")
	g.frame_box(Rect2i(0, 0, 10, 4), SemanticStyleRole.EDGE, SemanticStyleRole.BG)
	t.equal(g.get_char(0, 0) + g.get_char(9, 0) + g.get_char(0, 3) + g.get_char(9, 3), "┌┐└┘", "frame_box draws corners")
	var anim := AsciiAnimation.new(0, 0, 15)
	var steps := 0
	for k in 60:
		steps += anim.advance(1.0 / 60.0)
	t.equal(steps, 15, "the presentation clock steps 15 frames per second of real time")
