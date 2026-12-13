extends SceneTree

## GlyphGridView: whole-pixel placement under a simulated device-pixel ratio,
## and dirty-row redraw (an unchanged grid records nothing).

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for dpr in [1.0, 1.5]:
		root.content_scale_factor = dpr
		var grid := GlyphGrid.for_tier(GlyphGrid.Tier.OPERATIONS, GlyphBank.cell_aspect())
		grid.blit_text(0, 0, "ARDENIA ─┼─ █▓▒░", SemanticStyleRole.TEXT, SemanticStyleRole.BG)
		var view := GlyphGridView.new()
		root.add_child(view)
		# A deliberately fractional position: snapping must still land on pixels.
		view.position = Vector2(10.3, 7.6)
		view.size = Vector2(1000.0, 600.0)
		view.setup(grid)
		await process_frame
		view.update_now()
		var label := "dpr %.1f" % dpr
		t.near(view.dpr, dpr, 0.001, label + ": the view reads the canvas scale as its DPR")
		t.truth(view.cell.x >= 1 and view.cell.y >= 1, label + ": cell %s" % view.cell)
		var xf := view.get_viewport().get_final_transform() * view.get_global_transform_with_canvas()
		var whole := true
		for cr in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(17, 9), Vector2i(grid.cols - 1, grid.rows - 1)]:
			var phys := xf * view.cells_to_local(Rect2i(cr, Vector2i.ONE)).position
			whole = whole and phys.is_equal_approx(phys.round())
		t.truth(whole, label + ": every sampled cell origin lands on a whole physical pixel from a fractional control position")
		t.equal(view.rows_drawn, grid.rows, label + ": first update records every row")
		view.rows_drawn = 0
		view.cells_drawn = 0
		view.update_now()
		t.equal(view.rows_drawn, 0, label + ": an unchanged grid redraws nothing")
		grid.set_cell(3, 5, "#".unicode_at(0), SemanticStyleRole.ACCENT, SemanticStyleRole.BG)
		view.update_now()
		t.equal(view.rows_drawn, 1, label + ": one changed cell redraws one row")
		view.queue_free()
		await process_frame
	quit(t.finish())
