class_name ScaleBar
extends RefCounted

## A distance bar for both maps, from the Lorvaury export's own scale (one
## mile per map unit, WorldProjection) and the map's current zoom: the
## longest round distance that fits TARGET_PX, labelled in miles.

const STEPS: Array[int] = [1, 2, 5, 10, 20, 25, 50, 100, 200, 250, 500, 1000]
const TARGET_PX := 110.0
const FONT_SIZE := 16


static func miles_for(px_per_mile: float) -> int:
	var pick := STEPS[0]
	for s in STEPS:
		if s * px_per_mile <= TARGET_PX:
			pick = s
	return pick


## The bar's footprint with its label, its left end on `at` (the bar's baseline).
static func rect(at: Vector2, px_per_mile: float) -> Rect2:
	var length := roundf(miles_for(px_per_mile) * px_per_mile)
	return Rect2(at - Vector2(0, FONT_SIZE + 6), Vector2(maxf(length, 40.0), FONT_SIZE + 10))


static func draw(canvas: CanvasItem, at: Vector2, px_per_mile: float) -> void:
	if px_per_mile <= 0.0:
		return
	var miles := miles_for(px_per_mile)
	var length := roundf(miles * px_per_mile)
	var font := MapLabels.crisp(MapLabels.REGION_FONT)
	var ink := Color(UiPalette.TEXT, 0.85)
	var shadow: Color = MapPalette.DAY[MapPalette.INK]
	at = at.round()
	for o in MapLabels.OUTLINE:
		canvas.draw_rect(Rect2(at + o + Vector2(0, -1), Vector2(length, 3)), shadow)
		canvas.draw_string(font, at + o + Vector2(0, -6), "%d mi" % miles, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, shadow)
	canvas.draw_rect(Rect2(at + Vector2(0, -1), Vector2(length, 3)), ink)
	canvas.draw_rect(Rect2(at + Vector2(0, -5), Vector2(2, 7)), ink)
	canvas.draw_rect(Rect2(at + Vector2(length - 2, -5), Vector2(2, 7)), ink)
	canvas.draw_string(font, at + Vector2(0, -6), "%d mi" % miles, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, ink)
