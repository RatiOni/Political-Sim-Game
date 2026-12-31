extends SceneTree

## A house has to read as a house against whatever stands behind it.
## Each house's outline is measured in greyscale against the pixel
## beside it in the picture as it stood before the houses went up. The tiered
## plots that were rejected (as committed at 49821a9e) fail all three bounds
## below: at the panel size the worst house's outline averaged a step of 0.066
## and was 69% weak, the town 30% weak. The backdrop must pass them. The day
## picture is held to them as they stand; the night one, painted by moonlight,
## to the same steps in proportion to its light.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const WEAK := 0.07          # a smaller luma step than this is lost at a glance
const WORST_MEAN := 0.095   # every house's outline stands at least this far off
const WORST_WEAK := 0.45    # and no house loses more than this share of it
const TOWN_WEAK := 0.20     # nor the town as a whole more than this
## Width, height and development: the test size, the dossier panel, the panel
## in a poor town (darker walls) and in a rich one (the works building).
const TOWNS := [[480, 180, 0.45], [770, 232, 0.62], [770, 232, 0.2], [770, 232, 0.85]]


func _initialize() -> void:
	_run.call_deferred()


static func _luma(c: Color) -> float:
	return c.r * 0.2126 + c.g * 0.7152 + c.b * 0.0722


## Over every house, the luma step from each outline pixel of `front` to the
## backdrop beside it (left, right and above), down to `ground`.
static func _outline(front: Image, back: Image, houses: Array, ground: int, light: float = 1.0) -> Dictionary:
	var total := 0
	var weak := 0
	var worst_mean := 1.0
	var worst_weak := 0.0
	for b in houses:
		var n := 0
		var lost := 0
		var sum := 0.0
		for x in range(maxi(0, int(b["x"]) - 1), mini(front.get_width(), int(b["x"]) + int(b["w"]) + 1)):
			for y in range(1, ground):
				if front.get_pixel(x, y) == back.get_pixel(x, y):
					continue
				for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
					var q: Vector2i = Vector2i(x, y) + d
					if q.x < 0 or q.x >= front.get_width() or front.get_pixelv(q) != back.get_pixelv(q):
						continue
					var step := absf(_luma(front.get_pixel(x, y)) - _luma(front.get_pixelv(q))) / light
					n += 1
					sum += step
					if step < WEAK:
						lost += 1
		if n == 0:
			continue
		total += n
		weak += lost
		worst_mean = minf(worst_mean, sum / n)
		worst_weak = maxf(worst_weak, float(lost) / n)
	return {"n": total, "weak": float(weak) / maxi(1, total), "worst_mean": worst_mean, "worst_weak": worst_weak}


## The mean luma of the land and the street: what light the picture is painted in.
static func _light(img: Image, s: RegionScene) -> float:
	var sum := 0.0
	for y in range(s.horizon, s.ground):
		for x in range(0, s.cols, 3):
			sum += _luma(img.get_pixel(x, y))
	return sum / ((s.ground - s.horizon) * ceili(s.cols / 3.0))


## A ten-wide wall of grey `wall` on a backdrop of grey `behind`.
func _toy(wall: float, behind: float) -> Dictionary:
	var back := Image.create(40, 30, false, Image.FORMAT_RGBA8)
	back.fill(Color(behind, behind, behind))
	var front := back.duplicate() as Image
	front.fill_rect(Rect2i(10, 10, 10, 20), Color(wall, wall, wall))
	return _outline(front, back, [{"x": 10, "w": 10}], 25)


func _run() -> void:
	var t = TestSupportScript.new()

	# --- the measure itself, both ways
	var merged := _toy(0.34, 0.30)
	var clear := _toy(0.34, 0.06)
	t.truth(merged["n"] > 0 and merged["weak"] == 1.0, "a wall on a backdrop of its own value is all weak outline (%.2f)" % merged["weak"])
	t.truth(merged["worst_mean"] < WORST_MEAN, "and fails the step bound (%.3f)" % merged["worst_mean"])
	t.truth(clear["weak"] == 0.0 and clear["worst_mean"] > WORST_MEAN, "a wall against a dark backdrop passes both (%.3f)" % clear["worst_mean"])

	# --- Orvena, by season
	for town in TOWNS:
		for month in [7, 10]:
			var s := RegionScene.new()
			s.month = month
			s.setup({"id": "orvena", "development": town[2], "state_reach": 0.6, "pressure": 0.2,
				"unemployment": 0.1, "population_share": 0.12}, town[0], town[1])
			var keep := {}
			RegionBake.bake(s, keep)
			# An empty plot is not a house: only what is built is held to the bounds.
			var built := s.buildings.filter(func(b: Dictionary) -> bool: return int(b["kind"]) != RegionScene.Build.LOT or RegionLegacy.built(b))
			var moonlight := _light(keep["houses"], s) / _light(keep["day"]["houses"], s)
			t.truth(moonlight > 0.2 and moonlight < 0.7, "the night picture has %.2f of the day's light" % moonlight)
			for hour in ["day", "night"]:
				var pair: Dictionary = keep["day"] if hour == "day" else keep
				var got := _outline(pair["houses"], pair["behind"], built, s.ground, 1.0 if hour == "day" else moonlight)
				var name := "%dx%d dev %.2f month %d, %s" % [town[0], town[1], town[2], month, hour]
				t.truth(got["n"] > 100, "%s: there are houses to measure (%d)" % [name, got["n"]])
				t.truth(got["worst_mean"] >= WORST_MEAN, "%s: every house stands off what is behind it (worst %.3f)" % [name, got["worst_mean"]])
				t.truth(got["worst_weak"] <= WORST_WEAK, "%s: no house melts into it (worst %.0f%% weak)" % [name, 100.0 * got["worst_weak"]])
				t.truth(got["weak"] <= TOWN_WEAK, "%s: nor the town as a whole (%.0f%% weak)" % [name, 100.0 * got["weak"]])
	quit(t.finish())
