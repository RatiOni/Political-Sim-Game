extends SceneTree

## Every town is painted in its own daylight (`RegionPaint`, `RegionTown` and a
## file each) and not by brightening a night picture: no black ground at noon, no
## lamplight by day, the season in the fields, and one picture by day and by night.
## A place without a painter of its own is still lit by the shader.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const WIDTHS := [240, 480, 770, 1200]
const TOWNS := ["vashtera", "sela", "kelvet", "vetrenka", "zavost", "mining_basin", "darev", "lower_kesla", "karsen", "orvena", "anera", "kostrel"]
## No town: the twelve above are all of Ardenia's.
const UNPAINTED := "elsewhere"


func _initialize() -> void:
	_run.call_deferred()


func _scene(id: String, extra: Dictionary = {}, width: int = 770) -> RegionScene:
	var s := RegionScene.new()
	s.month = int(extra.get("month", 6))
	var region := {"id": id, "development": 0.55, "state_reach": 0.6, "pressure": 0.2, "unemployment": 0.12, "population_share": 0.08}
	region.merge(extra, true)
	s.setup(region, width, 232)
	return s


## Mean luma of a band of rows, the clear sky left out.
func _luma(img: Image, y0: int, y1: int) -> float:
	var sum := 0.0
	var n := 0
	for y in range(y0, y1):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				sum += c.get_luminance()
				n += 1
	return sum / maxi(1, n)


func _count(img: Image, y0: int, y1: int, want: Callable) -> int:
	var n := 0
	for y in range(y0, y1):
		for x in img.get_width():
			if want.call(img.get_pixel(x, y)):
				n += 1
	return n


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(TOWNS.size(), RegionScene.LAND_OF.size(), "every town is looked at here")
	for id: String in TOWNS:
		_town(t, id)
	var s := _scene("sela")
	RegionBake.bake(s)
	var bare := _scene(UNPAINTED)
	RegionBake.bake(bare)
	t.truth(bare.day == null, "a place the shader lights has no day picture")

	# --- clouds
	var strip := RegionPaint.clouds(s, true)
	var white := _count(strip, 0, s.horizon, func(c: Color) -> bool: return c.a > 0.0)
	t.truth(strip.get_width() == s.cols and white > 400 and white < s.cols * s.horizon / 3, "clouds cross a sky that stays mostly open (%d)" % white)

	# --- Sela's sunflowers
	var petal := func(c: Color) -> bool: return c.r > 0.9 and c.g > 0.7 and c.b < 0.4
	for month in [1, 4, 7, 10]:
		var m := _scene("sela", {"month": month})
		RegionBake.bake(m)
		var petals := _count(m.day, m.front, m.h, petal)
		t.truth(petals > 800 if month == 7 else petals < 50, "month %d: sunflowers bloom in summer only (%d)" % [month, petals])

	# --- movers take the light they stand in
	var coat := Color(0.28, 0.25, 0.22)
	t.truth(RegionLife.by_day(coat).get_luminance() > coat.get_luminance() * 1.4, "a coat is lighter by day")
	var cloth := Color(0.89, 0.60, 0.23)
	t.truth(RegionLife.by_day(cloth).b < 0.4 and RegionLife.by_day(cloth).g < 0.8, "the flag keeps its gold")
	t.truth(RegionLife.by_day(RegionBake.LIT).get_luminance() < 0.4, "and a lit pane goes to dark glass")

	# --- and the view shows it without the shader
	var view := RegionView.new()
	view.size = Vector2(940, 465)
	root.add_child(view)
	for id in ["sela", UNPAINTED]:
		view.show_region({"id": id, "development": 0.55, "state_reach": 0.6, "population_share": 0.08})
		DayCycle._offset = -Time.get_ticks_msec() / 1000.0 / DayCycle.PERIOD
		for i in 3:
			await process_frame
		var lit := float((view._grade.material as ShaderMaterial).get_shader_parameter("daylight"))
		t.truth(lit == 0.0 if id == "sela" else lit > 0.9, "%s: the shader's daylight is %.1f at noon" % [id, lit])
		t.truth((view._day_tex != null) == (id == "sela"), "%s: %s day picture" % [id, "its own" if id == "sela" else "no"])
	view.queue_free()
	quit(t.finish())


## What holds of any of the twelve.
func _town(t: Variant, id: String) -> void:
	var s := _scene(id)
	var start := Time.get_ticks_msec()
	var dark := RegionBake.bake(s)
	print("%s baked in %d ms" % [id, Time.get_ticks_msec() - start])

	# --- day is a painting of its own, bright from the horizon to the near edge
	t.truth(s.day != null and s.day.get_size() == dark.get_size(), "%s has a day picture the size of its night one" % id)
	for band in [["the country", s.horizon, s.ground], ["the road", s.road_top, s.front], ["the near edge", s.front, s.h]]:
		var noon := _luma(s.day, band[1], band[2])
		var late := _luma(dark, band[1], band[2])
		t.truth(noon > 0.28, "%s: %s is lit at noon (%.2f)" % [id, band[0], noon])
		t.truth(late < noon * 0.6 and late > 0.035, "and dim, not black, at night (%.2f)" % late)

	# --- lamplight belongs to the night
	var lamp := func(c: Color) -> bool: return c.is_equal_approx(RegionBake.LIT_COOL) or absf(c.r - 1.0) < 0.01 and absf(c.g - 0.76) < 0.01 and absf(c.b - 0.40) < 0.01
	t.equal(_count(s.day, s.horizon, s.ground, lamp), 0, "%s: no lit window at noon" % id)
	t.truth(_count(dark, s.horizon, s.ground, lamp) > 0 and s.lit_windows.size() > 4, "%s: some at night (%d)" % [id, s.lit_windows.size()])
	var unique := {}
	for w in s.lit_windows:
		unique[w] = true
	t.equal(unique.size(), s.lit_windows.size(), "%s: each told to the life layer once, though the town is painted twice" % id)

	# --- the open sky is cut out for the clouds, and only the sky
	t.equal(s.day.get_pixel(4, 4).a, 0.0, "%s: the day picture is clear where the sky is" % id)
	t.equal(_count(s.day, s.horizon, s.h, func(c: Color) -> bool: return c.a < 1.0), 0, "%s: and nowhere below the horizon" % id)
	t.equal(_count(dark, 0, s.h, func(c: Color) -> bool: return c.a < 1.0), 0, "%s: the night picture is whole" % id)

	# --- snow lies in winter and at no other time
	var snow := func(c: Color) -> bool: return [RegionPaint.SNOW, RegionPaint.SNOW_SHADE].any(func(w: Color) -> bool: return absf(c.r - w.r) + absf(c.g - w.g) + absf(c.b - w.b) < 0.008)
	for month in [1, 4, 7, 10]:
		var m := _scene(id, {"month": month})
		RegionBake.bake(m)
		var lying := _count(m.day, 0, m.h, snow)
		t.truth(lying > 1500 if month == 1 else lying == 0, "%s, month %d: snow in winter only (%d)" % [id, month, lying])

	# --- the figures are too
	var poor := _scene(id, {"development": 0.2, "state_reach": 0.3, "unemployment": 0.2})
	RegionBake.bake(poor)
	var hall := func(b: Dictionary) -> bool: return b["kind"] == RegionScene.Build.CIVIC
	t.truth(s.buildings.any(hall) and poor.buildings.any(hall), "%s: the hall stands whatever the state's reach" % id)
	# The capital's flag is the Chamber's; everywhere else it is the hall's own.
	t.truth(s.flag_at.x >= 0 and (poor.flag_at.x < 0 or id == "vashtera"), "%s: its flag flies only where the state reaches" % id)
	var board := func(c: Color) -> bool: return absf(c.r - 0.50) + absf(c.g - 0.38) + absf(c.b - 0.25) < 0.02
	# The capital's is a ministry (`RegionVashtera._culture`), which does not shut.
	t.truth(id == "vashtera" or _count(poor.day, poor.ground - 40, poor.ground, board) > _count(s.day, s.ground - 40, s.ground, board) + 150, "%s: and where it does not, the hall is boarded up" % id)
	var earth := s.land in RegionScene.DIRT_ROADS
	t.truth(s.paved and poor.paved != earth, "%s: a poor town's road is %s" % [id, "earth" if earth else "tar, however broken"])
	t.truth(s.day.get_pixel(3, s.road_top + 6) != poor.day.get_pixel(3, poor.road_top + 6), "%s: and it does not look like a kept one" % id)
	var revolt := _scene(id, {"pressure": 0.9})
	RegionBake.bake(revolt)
	t.truth(_luma(revolt.day, revolt.front, revolt.h) < _luma(s.day, s.front, s.h) - 0.03, "%s: smoke dims a town in revolt" % id)

	# --- it holds at every width the app may ask for
	for width in WIDTHS:
		var w := _scene(id, {}, width)
		RegionBake.bake(w)
		var apart := true
		for i in w.buildings.size():
			var b: Dictionary = w.buildings[i]
			apart = apart and b["x"] >= 0 and b["x"] + b["w"] <= width
			apart = apart and (i == 0 or w.buildings[i - 1]["x"] + w.buildings[i - 1]["w"] <= b["x"])
		# The narrowest frame is a hall and the town's landmark.
		t.truth(apart and w.buildings.size() >= (1 if width < 300 else 3), "%s, %d wide: %d buildings, none overlapping or cut off" % [id, width, w.buildings.size()])
		t.equal(w.buildings.filter(hall).size(), 1, "%s, %d wide: one hall" % [id, width])
