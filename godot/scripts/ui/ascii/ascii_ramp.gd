class_name AsciiRamp
extends RefCounted

## The converter's characters: real IBM Plex Mono glyphs, rasterised by the
## font at the shared picture cell (`GlyphBank.PICTURE_CELL`), so a converted
## picture is made of the same characters, at the same size, as a painted one.
## A tone ramp from empty to solid, the streaks water is drawn in, then the
## sixteen quadrant blocks by bit mask (1 top-left, 2 top-right, 4 bottom-
## left, 8 bottom-right). Index order is the contract with
## `shaders/ascii_convert.gdshader`.

const CHARS := " .:-=+*#▒▓█_~─≈ ▘▝▀▖▌▞▛▗▚▐▜▄▙▟█"
const TONE_END := 10   # 0..10 tone ramp; 11..14 water streaks
const QUAD_START := 15


static func count() -> int:
	return CHARS.length()


## One strip, cell.x * count() wide and cell.y high, L8 ink coverage.
static func strip(cell := GlyphBank.PICTURE_CELL) -> Image:
	var image := Image.create_empty(CHARS.length() * cell.x, cell.y, false, Image.FORMAT_L8)
	for g in CHARS.length():
		var ink := GlyphBank.coverage(CHARS[g], cell.x, cell.y)
		for y in cell.y:
			for x in cell.x:
				image.set_pixel(g * cell.x + x, y, Color(ink[y * cell.x + x], 0, 0))
	return image
