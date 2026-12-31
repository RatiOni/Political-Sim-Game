extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const KEYS := ["election", "vetrenka_offensive", "vasca_dead", "protest", "scandal", "minister_appointed", "vetrenka_talks", "economy_move", "quiet"]


func _initialize() -> void:
	_run.call_deferred()


func _colours(img: Image) -> int:
	var seen := {}
	var data := img.get_data()
	for i in range(0, data.size(), 4):
		seen[data.decode_u32(i)] = true
	return seen.size()


func _count(img: Image, c: Color) -> int:
	var probe := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	probe.set_pixel(0, 0, c)
	var want := probe.get_data()
	var data := img.get_data()
	var n := 0
	for i in range(0, data.size(), 4):
		if data[i] == want[0] and data[i + 1] == want[1] and data[i + 2] == want[2]:
			n += 1
	return n


func _run() -> void:
	var t = TestSupportScript.new()
	t.equal(FrontPageCut.motif_for("election"), "ELECTION", "an election shows the hall")
	t.equal(FrontPageCut.motif_for("vetrenka_offensive"), "WAR", "an offensive shows the front")
	t.equal(FrontPageCut.motif_for("vetrenka_talks"), "WORLD", "talks are diplomacy, not war")
	t.equal(FrontPageCut.motif_for("vasca_captured"), "INSURGENCY", "Vasca's capture is an insurgency story")
	# UI review of 31 Dec 2026: news from abroad stood beside a picture of an Ardenian town.
	for key in ["world_feud", "world_condemn", "world_civil_war_out", "power_sanction", "leader_coup", "leader_statement", "summit", "sanctions_imposed"]:
		t.equal(FrontPageCut.motif_for(key), FrontPageCut.ABROAD, "%s is news from abroad" % key)
	for key in ["civil_war_out", "leader_ousted", "vetrenka_talks"]:
		t.truth(FrontPageCut.motif_for(key) != FrontPageCut.ABROAD, "%s is home news" % key)
	t.truth(not FrontPageCut.TOWNS.has(FrontPageCut.ABROAD), "and no town stands for abroad")
	t.equal(FrontPageCut.motif_for("nonsense_key"), "QUIET", "unknown keys fall back to a quiet street")
	# An appointment is cabinet news, not a scandal.
	t.equal(FrontPageCut.motif_for("minister_appointed"), "CABINET", "an appointment shows the cabinet, not a scandal")
	t.equal(FrontPageCut.motif_for("minister_dismissed"), "CABINET", "and so does a dismissal")
	t.equal(FrontPageCut.motif_for("minister_restless"), "SCANDAL", "a restless minister is still a scandal")
	t.equal(FrontPageCut.MOTIFS.size(), 9, "nine motifs")

	var cut := FrontPageCut.new()
	cut.set_story("election")  # before the tree, as front_page.gd does
	t.truth(cut.picture() != null, "a story set before the tree already has a picture")
	root.add_child(cut)
	t.equal(cut.get_combined_minimum_size(), Vector2(320, 160), "the cut is a fixed 320x160")
	t.equal(cut.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the cut never takes input")

	var seen := {}
	for key in KEYS:
		cut.set_story(key)
		var img := cut.picture()
		var m := FrontPageCut.motif_for(key)
		seen[m] = true
		t.equal(img.get_size(), Vector2i(320, 160), "%s: the picture is 320x160" % key)
		t.truth(_colours(img) >= 12, "%s: at least 12 colours, never flat (%d)" % [key, _colours(img)])
		cut.set_story(key)
		t.equal(cut.picture().get_data(), img.get_data(), "%s: the same story draws the same picture" % key)
	t.equal(seen.size(), 9, "the keys cover all nine motifs")
	cut.set_story("minister_appointed")
	t.truth(cut._flashes.is_empty(), "the cabinet picture has no camera flashes")
	cut.set_story("scandal")
	t.truth(not cut._flashes.is_empty(), "the scandal picture keeps them")

	cut.set_story("vetrenka_offensive")
	t.truth(_count(cut.picture(), UiPalette.BAD) > 0, "war carries the alarm-red ceasefire line")
	cut.set_story("quiet")
	t.equal(_count(cut.picture(), UiPalette.BAD), 0, "a quiet night has no alarm red")

	cut.set_trend("up")
	cut.set_story("economy_move")
	var up := cut.picture().get_data()
	cut.set_trend("down")
	t.truth(cut.picture().get_data() != up, "a rising and a falling economy draw differently")
	cut.set_story("world_feud")
	t.truth(cut.picture() == null, "a story from abroad draws no town")
	cut.set_story("quiet")
	t.truth(cut.picture() != null, "and the next home story draws again")
	quit(t.finish())
