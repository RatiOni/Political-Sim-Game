extends SceneTree

## The converter's characters come from the font at the shared picture cell:
## one cell per character, empty for space, solid for the full block, and
## the tone ramp gets denser from left to right.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _ink(img: Image, g: int, cell: Vector2i) -> float:
	var sum := 0.0
	for y in cell.y:
		for x in cell.x:
			sum += img.get_pixel(g * cell.x + x, y).r
	return sum / float(cell.x * cell.y)


## Ink in the top and bottom halves of character g's cell.
func _half(img: Image, g: int, cell: Vector2i) -> Vector2:
	var out := Vector2.ZERO
	for y in cell.y:
		for x in cell.x:
			var v := img.get_pixel(g * cell.x + x, y).r
			if y < cell.y / 2:
				out.x += v
			elif y > cell.y / 2:
				out.y += v
	return out / float(cell.x * (cell.y / 2))


func _run() -> void:
	var t = TestSupportScript.new()
	var cell := GlyphBank.PICTURE_CELL
	var img := AsciiRamp.strip()
	t.equal(img.get_size(), Vector2i(cell.x * AsciiRamp.count(), cell.y), "one picture cell per character")
	t.equal(_ink(img, 0, cell), 0.0, "space prints nothing")
	t.truth(_ink(img, AsciiRamp.TONE_END, cell) > 0.9, "the full block fills its cell")
	var dot := _ink(img, 1, cell)
	t.truth(dot > 0.0 and dot < 0.1, "a full stop is a little ink (%.3f)" % dot)
	var rising := true
	for g in range(4, AsciiRamp.TONE_END + 1):
		rising = rising and _ink(img, g, cell) >= _ink(img, g - 1, cell) - 0.02
	t.truth(rising, "from = upward the tone ramp does not get lighter")
	# Quadrant blocks by bit mask (1 TL, 2 TR, 4 BL, 8 BR): the top half (3)
	# inks the top of its cell, the bottom half (12) the bottom.
	t.equal(AsciiRamp.CHARS.length() - AsciiRamp.QUAD_START, 16, "sixteen quadrant blocks follow the ramp")
	var top := _half(img, AsciiRamp.QUAD_START + 3, cell)
	var low := _half(img, AsciiRamp.QUAD_START + 12, cell)
	t.truth(top.x > 0.8 and top.y < 0.2, "mask 3 inks the top half (%.2f / %.2f)" % [top.x, top.y])
	t.truth(low.x < 0.2 and low.y > 0.8, "mask 12 inks the bottom half (%.2f / %.2f)" % [low.x, low.y])
	quit(t.finish())
