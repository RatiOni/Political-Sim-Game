extends SceneTree

## Character-cell renderer core: tiers, layout, metrics and grid writes.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	_tiers(t)
	_layout(t)
	_metrics(t)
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
	var ascii_only := GlyphBank.ramp(GlyphBank.BANK_SOURCE["mid"] + GlyphBank.BANK_SOURCE["heavy"], 6)
	t.truth(ascii_only[-1].density < 0.35, "plain ASCII tops out far below a solid cell (%.3f), which is why the ramp needs blocks" % ascii_only[-1].density)


func _grid_writes(t) -> void:
	var g := GlyphGrid.new(10, 4)
	g.take_dirty_rows()
	g.blit_text(1, 2, "HELLO", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	t.equal(g.take_dirty_rows(), PackedInt32Array([2]), "writing one row dirties only that row")
	g.blit_text(1, 2, "HELLO", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
	t.equal(g.take_dirty_rows().size(), 0, "rewriting identical cells dirties nothing")
	g.frame_box(Rect2i(0, 0, 10, 4), SemanticStyleRole.EDGE, SemanticStyleRole.BG)
	t.equal(g.get_char(0, 0) + g.get_char(9, 0) + g.get_char(0, 3) + g.get_char(9, 3), "┌┐└┘", "frame_box draws corners")
