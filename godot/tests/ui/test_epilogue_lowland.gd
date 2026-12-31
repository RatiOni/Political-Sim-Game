extends SceneTree

## Vasca's ending is painted in the back country (DECISIONS 7b), not on a
## snow-capped range: the forest edge rises only a few rows over the town's far
## line and stays behind it, the hut stands where that line runs level, and its
## window is lit only while the holdout lasts. Run on a plain fixture (a flat
## far line, a bump of tall buildings in one version) so each figure is exact.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const FAR_LINE := 100          # the row the town's far line stands on
const BUMP := Vector2i(500, 520)   # columns where tall buildings push the line up to row 70
const BACKGROUND := Color(0.05, 0.05, 0.10)


func _initialize() -> void:
	_run.call_deferred()


func _scene(bump: bool) -> RegionScene:
	var s := RegionScene.new()
	s.month = 10
	s.setup({"id": "vashtera", "development": 0.6, "state_reach": 0.6, "pressure": 0.2, "unemployment": 0.1, "population_share": 0.2}, 640, 240)
	var mask := Image.create(s.cols, 1, false, Image.FORMAT_RGBA8)
	for x in s.cols:
		var row := 70 if bump and x >= BUMP.x and x < BUMP.y else FAR_LINE
		mask.set_pixel(x, 0, Color(float(row) / float(s.h), 0.0, 0.0, 1.0))
	s.sky_mask = mask
	return s


func _picture(s: RegionScene) -> Image:
	var img := Image.create(s.cols, s.h, false, Image.FORMAT_RGBA8)
	img.fill(BACKGROUND)
	return img


func _same(a: Color, b: Color, tol: float) -> bool:
	return absf(a.r - b.r) <= tol and absf(a.g - b.g) <= tol and absf(a.b - b.b) <= tol


## The box round every pixel that is no longer the background.
func _painted(img: Image) -> Rect2i:
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i(-1, -1)
	for y in img.get_height():
		for x in img.get_width():
			if not _same(img.get_pixel(x, y), BACKGROUND, 0.004):
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _count(img: Image, want: Color) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if _same(img.get_pixel(x, y), want, 0.012):
				n += 1
	return n


func _run() -> void:
	var t = TestSupportScript.new()
	var s := _scene(false)

	# --- the forest edge: low, on the right, and behind the town
	var lit := _picture(s)
	t.equal(EpilogueProps.vasca(lit, s, "unresolved"), "vasca_light", "an unresolved Vasca draws its light")
	var dark := _picture(s)
	t.equal(EpilogueProps.vasca(dark, s, "captured"), "vasca_dark", "a captured one draws its dark")
	for pair in [["lit", lit], ["dark", dark]]:
		var box := _painted(pair[1])
		t.truth(box.position.y >= FAR_LINE - 34, "%s: nothing rises more than 34 rows over the far line, so no range (top row %d)" % [pair[0], box.position.y])
		t.truth(box.position.x >= int(s.cols * 0.45) - 8, "%s: the forest keeps to the right of the frame (left edge %d)" % [pair[0], box.position.x])
	t.truth(_painted(dark).end.y <= FAR_LINE, "and with no light on, it stays behind the far line (bottom row %d)" % _painted(dark).end.y)

	# --- the hut shows a light only while the holdout lasts
	t.truth(_count(lit, RegionBake.LIT) >= 4, "the unresolved hut has a lit window (%d)" % _count(lit, RegionBake.LIT))
	t.equal(_count(dark, RegionBake.LIT), 0, "the captured one has none")
	t.truth(_count(dark, RegionBake.DARK_GLASS) > 0, "only dark glass")

	# --- the hut stands where the far line runs level
	var flat := _picture(s)
	var at := EpilogueProps.forest_right(flat, s)
	t.truth(at.x >= int(s.cols * 0.78) and at.x <= int(s.cols * 0.93), "on the right of the frame (%d)" % at.x)
	t.equal(at.y, FAR_LINE, "with its foot on the far line")
	var raised := _scene(true)
	var at_bump := EpilogueProps.forest_right(_picture(raised), raised)
	t.truth(at_bump.x + 14 <= BUMP.x or at_bump.x >= BUMP.y, "and keeps clear of tall buildings pushing the line up (%d)" % at_bump.x)
	t.equal(at_bump.y, FAR_LINE, "still on the line")

	# --- the other two endings keep their pictures, and share the forest
	var stone := _picture(s)
	t.equal(EpilogueProps.vasca(stone, s, "dead"), "vasca_stone", "a dead Vasca keeps its stone")
	var boat := _picture(s)
	t.equal(EpilogueProps.vasca(boat, s, "exiled"), "vasca_boat", "an exiled one keeps its boat")
	t.truth(_count(stone, RegionBake.LIT) == 0 and _count(boat, RegionBake.LIT) == 0, "neither leaves a hut lit")
	t.truth(_painted(stone).position.y >= FAR_LINE - 34 and _painted(boat).position.y >= FAR_LINE - 34, "and both stand under the same low forest")
	quit(t.finish())
