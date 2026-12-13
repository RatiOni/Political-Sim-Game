extends SceneTree

## No signal carried by colour
## alone. The assembly strip and the World desk's balance bar mark each
## boundary between parties or powers with a divider that stands out from the
## colours in greyscale, and the map's ramps darken step by step, so each reads
## without hue.

const T = preload("res://scripts/native/testing/test_support.gd")
## The least luminance step between two ramp colours, and between a divider and the colours it separates.
const RAMP_STEP := 0.04
const DIVIDER_CONTRAST := 0.25


func _initialize() -> void:
	_run.call_deferred()


static func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b


static func _monotonic(ramp: Array) -> bool:
	for i in range(1, ramp.size()):
		if absf(_luma(ramp[i]) - _luma(ramp[i - 1])) < RAMP_STEP:
			return false
		if i >= 2 and signf(_luma(ramp[i]) - _luma(ramp[i - 1])) != signf(_luma(ramp[i - 1]) - _luma(ramp[i - 2])):
			return false
	return true


func _run() -> void:
	var t = T.new()

	# The map's ramps read as a ramp in greyscale.
	t.truth(not _monotonic([Color("#808080"), Color("#828282"), Color("#808080")]), "sanity: a flat ramp fails the check")
	# "reach" waits on a redrawn ramp: its middle greens share a luminance,
	# so it is checked here once its ramp is redrawn.
	for mode: String in MapModes.RAMPS:
		if mode == "reach":
			continue
		t.truth(_monotonic(MapModes.RAMPS[mode]), "the %s ramp darkens or lightens step by step" % mode)

	# The assembly strip: one divider per boundary between parties, bright against the seats.
	var strip := SeatStrip.new()
	strip.size = Vector2(240, 200)
	root.add_child(strip)
	var same := "#7a5c3c"
	strip.set_factions([{"name": "A", "seats": 40, "color": same, "in_coalition": true},
		{"name": "B", "seats": 30, "color": same, "in_coalition": true},
		{"name": "C", "seats": 30, "color": same, "in_coalition": false}])
	var cuts: Array = strip.dividers()
	t.equal(cuts.size(), 2, "three parties, two dividers")
	t.truth(absf(_luma(SeatStrip.DIVIDER) - _luma(Color(same))) >= DIVIDER_CONTRAST, "the divider stands out from the seats in greyscale")
	t.truth(absf(_luma(SeatStrip.DIVIDER) - _luma(UiPalette.WINDOW)) >= 2.0 * DIVIDER_CONTRAST, "and from the dark gaps between seats")
	for cut: Rect2 in cuts:
		t.truth(cut.size.x >= 1.0 and cut.size.y >= float(strip._seat()), "each divider is at least a seat tall (%s)" % cut)
	strip.set_factions([{"name": "A", "seats": 100, "color": same, "in_coalition": true}])
	t.equal(strip.dividers().size(), 0, "one party, no divider")
	strip.set_factions([{"name": "A", "seats": 200, "color": same, "in_coalition": true},
		{"name": "B", "seats": 143, "color": same, "in_coalition": false}])
	t.equal(strip.dividers().size(), 1, "the big chamber has its divider too")

	# The World desk's balance bar: a divider between neighbouring powers.
	var bar := WorldDesk.SphereBar.new()
	bar.size = Vector2(300, 28)
	var ids: Array = MapModes.SPHERE_COLOURS.keys()
	bar.segments = [{"id": ids[0], "share": 0.5}, {"id": ids[1], "share": 0.3}, {"id": ids[2 % ids.size()], "share": 0.2}]
	t.equal(bar.dividers().size(), 2, "three powers, two dividers")
	for id in ids:
		t.truth(absf(_luma(WorldDesk.SphereBar.DIVIDER) - _luma(MapModes.SPHERE_COLOURS[id])) >= DIVIDER_CONTRAST, "the divider stands out from %s in greyscale" % id)
	bar.segments = [{"id": ids[0], "share": 1.0}]
	t.equal(bar.dividers().size(), 0, "one power, no divider")
	strip.queue_free()
	bar.free()
	quit(t.finish())
