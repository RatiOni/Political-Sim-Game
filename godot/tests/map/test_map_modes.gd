extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _hue_gap(a: Color, b: Color) -> float:
	var d := absf(a.h - b.h) * 360.0
	return minf(d, 360.0 - d)


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(MapModes.MODES, ["pressure", "parties", "jobs", "reach", "hardship", "political", "physical"], "five data lenses, pressure first, then the political and physical views")
	var lenses := MapModes.MODES.filter(func(m: String) -> bool: return not MapModes.plain(m))
	t.equal(MapModes.next("hardship"), "political", "the political view follows the lenses")
	t.equal(MapModes.next("political"), "physical", "then the physical view")
	t.equal(MapModes.next("physical"), "pressure", "cycling wraps round")
	var factions := [{"id": "a", "color": "#c03030"}, {"id": "b", "color": "#3030c0"}]

	# Each mode's two ends read as different colours.
	var lows := {"pressure": {"pressure": 0.0}, "jobs": {"unemployment": 0.0}, "reach": {"state_reach": 0.0},
		"hardship": {"hardship": 0.0}, "parties": {"party_support": {"a": 0.34, "b": 0.33}}}
	var highs := {"pressure": {"pressure": 1.0}, "jobs": {"unemployment": 0.5}, "reach": {"state_reach": 1.0},
		"hardship": {"hardship": 1.0}, "parties": {"party_support": {"a": 0.9, "b": 0.1}}}
	for mode in lenses:
		var lo := MapModes.wash(mode, lows[mode], factions)
		var hi := MapModes.wash(mode, highs[mode], factions)
		t.truth(lo.a > 0.0 and hi.a > 0.0, "%s fills both ends of its scale" % mode)
		t.truth(not lo.is_equal_approx(hi), "%s: low and high differ" % mode)

	# The four ramped modes end in clearly different hues.
	var ramped := ["pressure", "jobs", "reach", "hardship"]
	for i in ramped.size():
		for j in range(i + 1, ramped.size()):
			var a := MapModes.wash(ramped[i], highs[ramped[i]], factions)
			var b := MapModes.wash(ramped[j], highs[ramped[j]], factions)
			t.truth(_hue_gap(a, b) >= 25.0, "%s and %s high ends differ by 25 degrees of hue" % [ramped[i], ramped[j]])

	# Steps, not a blend: a nudge inside one band keeps the colour.
	t.equal(MapModes.wash("pressure", {"pressure": 0.50}, factions), MapModes.wash("pressure", {"pressure": 0.52}, factions),
		"a region reads as one band")

	# The header scale for every mode and world view.
	for mode in lenses + ["relations", "treaties", "sanctions", "tension"]:
		var s := MapModes.scale(mode)
		t.truth(String(s.get("title", "")) != "" and String(s.get("low_label", "")) != ""
			and String(s.get("high_label", "")) != "", "%s scale names itself and both ends" % mode)
		t.equal((s.get("stops", []) as Array).size(), 5, "%s scale has five stops" % mode)

	# Parties fill with the leading party's colour, bolder for a wider lead.
	var lead_b := MapModes.wash("parties", {"party_support": {"a": 0.2, "b": 0.6}}, factions)
	var party_b: Color = UiPalette.party_colors(["#c03030", "#3030c0"])[1]
	t.truth(is_equal_approx(lead_b.r, party_b.r) and is_equal_approx(lead_b.b, party_b.b), "parties fill in the leader's colour")
	t.truth(MapModes.wash("parties", highs["parties"], factions).a > MapModes.wash("parties", lows["parties"], factions).a,
		"a commanding lead fills bolder than a narrow one")
	t.equal(MapModes.wash("parties", {"party_support": {}}, factions).a, 0.0, "no ballot data, no marking")

	# Separatist territory keeps its hatch in every mode.
	for mode in lenses:
		t.equal(MapModes.wash(mode, {"control": "separatist", "pressure": 0.9, "unemployment": 0.3, "hardship": 0.9,
			"state_reach": 0.1, "party_support": {"a": 0.9}}, factions).a, 0.0, "%s leaves separatist ground to its hatch" % mode)
		t.truth(MapModes.title(mode) != "", "%s names itself" % mode)
	# U5 greyscale: every ramp steps luminance by 0.04 or more, always one way.
	for mode in MapModes.RAMPS:
		t.truth(_steps_in_grey(MapModes.RAMPS[mode]), "%s ramp reads as distinct steps in greyscale" % mode)
	var old_reach: Array[Color] = [Color("#8c8c8c"), Color("#80a07a"), Color("#68ac5e"), Color("#4cb444"), Color("#2c9c34")]
	t.truth(not _steps_in_grey(old_reach), "the old reach ramp, three equal greens, fails the check")
	quit(t.finish())


## Luminance as U5 measures it (sRGB 0-1, no linearising).
func _steps_in_grey(ramp: Array) -> bool:
	var sign := 0.0
	for i in range(1, ramp.size()):
		var a: Color = ramp[i - 1]
		var b: Color = ramp[i]
		var d := (0.2126 * b.r + 0.7152 * b.g + 0.0722 * b.b) - (0.2126 * a.r + 0.7152 * a.g + 0.0722 * a.b)
		if absf(d) < 0.04 or (sign != 0.0 and signf(d) != sign):
			return false
		sign = signf(d)
	return true
