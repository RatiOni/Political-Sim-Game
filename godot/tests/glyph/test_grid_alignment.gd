extends SceneTree

## A converted picture (AsciiConvert's shader) and a painted glyph view with
## the same fixed cell, over the same control, start their cell grids at the
## same physical pixel, wherever the control sits and whatever its scale.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var cell := GlyphBank.PICTURE_CELL
	var view := GlyphGridView.new()
	view.size = Vector2(103, 52)
	view.setup(GlyphGrid.new(103 / cell.x, 52 / cell.y), cell)
	root.add_child(view)
	for case in [[Vector2(13.4, 7.0), 1.0], [Vector2(40.0, 22.6), 1.0], [Vector2(25.0, 9.0), 1.5]]:
		var full := Transform2D(0.0, Vector2.ONE * case[1], 0.0, case[0])
		view.grid = GlyphGrid.new(int(103 * case[1]) / cell.x, int(52 * case[1]) / cell.y)
		view._layout(full)
		var painted := full.origin.round() + Vector2(view.origin)
		var converted := AsciiConvert.grid_origin(full, view.size, cell)
		t.equal(converted, painted, "at %s x%.1f the converted grid starts where the painted one does" % case)
		t.truth(converted != Vector2(view.origin), "at %s the grid follows the control, not the screen origin" % case[0])
	# The live converter publishes its origin to the shader.
	var host := Control.new()
	host.position = Vector2(30, 12)
	host.size = Vector2(103, 52)
	root.add_child(host)
	var cover := AsciiConvert.cover(host)
	cover.size = host.size
	await process_frame
	var full := cover.get_viewport().get_final_transform() * cover.get_global_transform_with_canvas()
	t.equal((cover.material as ShaderMaterial).get_shader_parameter("grid_origin"), AsciiConvert.grid_origin(full, cover.size, cell), "the converter hands its grid origin to the shader")
	quit(t.finish())
