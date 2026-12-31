extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const AppHarness = preload("res://tests/ui/app_harness.gd")

const PAGE := {
	"masthead": "The Vashtera Courier", "dateline": "April 1993",
	"lead": {"key": "situation", "headline": "BANKS SHUT THEIR DOORS", "body": "Queues formed before dawn."},
	"headlines": ["MINISTER RESIGNS", "STRIKE AT THE WORKS", "HARVEST IN"],
	"briefs": ["The Senate sat late.", "Rain in Sela."],
}


const FOREIGN := {
	"masthead": "The Vashtera Courier", "dateline": "April 1993",
	"lead": {"key": "world_feud", "headline": "HARAVAN AND TURAZ NOW OPEN RIVALS",
		"body": "Tension between Haravan and Turaz has turned into open hostility."},
	"headlines": [], "briefs": [],
	"numbers": [{"approval": 0.48, "debt": 0.641}, {"approval": 0.484, "debt": 0.641}],
}


func _initialize() -> void:
	_run.call_deferred()


func _texts(node: Node) -> String:
	var out := ""
	for label in node.find_children("*", "Label", true, false):
		out += (label as Label).text + "\n"
	return out


func _printed(page: Node) -> Array:
	return page.find_children("*", "Label", true, false).filter(func(l): return (l as Label).is_visible_in_tree())


func _luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


func _contrast(a: Color, b: Color) -> float:
	var hi := maxf(_luminance(a), _luminance(b))
	return (hi + 0.05) / (minf(_luminance(a), _luminance(b)) + 0.05)


func _paper(page: FrontPage) -> Color:
	return (page._panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color


func _inks(page: FrontPage) -> Array:
	return _printed(page).map(func(l): return (l as Label).get_theme_color("font_color"))


func _close(h, page: FrontPage) -> void:
	page.close()
	page.free()
	await h.frames(2)


func _print_checks(t, h, app: Node) -> void:
	var page := FrontPage.open(app, FOREIGN)
	await h.frames(3)
	var printed := _printed(page)
	t.equal(printed.filter(func(l): return l.text.to_lower() == "the vashtera courier").size(), 1, "the nameplate is printed once")
	t.equal((page.find_child("OverlayTitle", true, false) as Label).text, "The Vashtera Courier", "and still names the overlay")
	var serif: Font = page.get_theme_font("font", "Headline")
	var name_label := page.find_child("Nameplate", true, false) as Label
	t.truth(name_label.get_theme_font("font") == serif and name_label.get_theme_font_size("font_size") >= 48, "large, in the serif")
	t.truth(printed.any(func(l): return l.text == "Haravan and Turaz Now Open Rivals"), "the lead is set in print case")
	t.truth(printed.all(func(l): return not l.uppercase), "nothing on the page is forced into capitals")
	t.truth(_paper(page).get_luminance() > 0.75, "the page is pale paper")
	for ink in _inks(page):
		t.truth(_contrast(ink, _paper(page)) >= 4.5, "ink %s reads on the paper" % ink.to_html(false))
	t.truth(page.find_child("FrontPageCut", true, false) == null, "a story from abroad gets no Ardenian town")
	t.equal(page.find_children("*", "FlagView", true, false).map(func(f): return f.country_id), ["haravan", "turaz"], "but the flags of the two countries")
	t.truth(printed.any(func(l): return l.text == "48.4%") and printed.any(func(l): return l.text == "up 0.4"), "the month's figures, and what each did")
	t.truth(printed.any(func(l): return l.text == "unchanged"), "one that held says so")
	var cont := page.find_child("ContinueButton", true, false) as Button
	t.truth(cont.has_focus(), "Continue has the focus")
	t.truth(_contrast(cont.ink(), (cont.get_theme_stylebox("normal") as StyleBoxFlat).bg_color) >= 4.5, "and reads on its block")

	# A printed page keeps its colours when the scheme changes under it.
	var before := [_paper(page)] + _inks(page)
	for scheme in ["burgundy", "terminal"]:
		UiPalette.apply(scheme, app.theme, self)
		await h.frames(1)
		t.equal([_paper(page)] + _inks(page), before, "paper and ink stand under %s" % scheme)
		t.truth(_contrast(cont.ink(), FrontPage.INK) >= 4.5, "Continue reads under %s" % scheme)
	await _close(h, page)

	var home := FrontPage.open(app, PAGE)
	await h.frames(2)
	t.truth(home.find_child("FrontPageCut", true, false) != null, "a home story keeps its town scene")
	t.truth(home.find_children("*", "FlagView", true, false).is_empty(), "and no flags")
	t.equal(home.find_child("Figures", true, false).get_child_count(), 0, "a page with no figures prints none")
	await _close(h, home)

	var unnamed := FOREIGN.duplicate(true)
	unnamed["lead"] = {"key": "leader_statement", "headline": "A LEADER RESPONDS", "body": ""}
	var bare := FrontPage.open(app, unnamed)
	await h.frames(2)
	t.truth(bare.find_child("FrontPageCut", true, false) == null and bare.find_child("LeadFlags", true, false) == null,
		"news from abroad that names no country runs without a picture")
	await _close(h, bare)

	for key in [KEY_ENTER, KEY_ESCAPE]:
		var read := FrontPage.open(app, PAGE)
		await h.frames(2)
		var press := InputEventKey.new()
		press.keycode = key
		press.physical_keycode = key
		press.pressed = true
		root.push_input(press)
		t.truth(not read.is_in_group(Overlay.GROUP), "%s puts the paper down" % OS.get_keycode_string(key))
		read.free()
		await h.frames(1)

	# A situation is a march in Zavost unless a foreign leader is behind it.
	var approach := PAGE.duplicate(true)
	approach["lead"]["headline"] = "FRANÇOIS DAUBIGNY WARNS ARDENIA ABOUT ITS FRIENDS"
	var warned := FrontPage.open(app, approach)
	await h.frames(2)
	t.truth(warned.find_child("FrontPageCut", true, false) == null, "a foreign leader's approach gets no march")
	t.equal(warned.find_children("*", "FlagView", true, false).map(func(f): return f.country_id), ["valcourt", "ardenia"], "but the leader's flag and ours")
	await _close(h, warned)

	t.equal(FrontPage.print_case("\"LAND ACT\" IS LAW: THE ISF'S 3 TERMS"), "\"Land Act\" Is Law: The ISF's 3 Terms", "print case keeps openings, quotes and initials")
	t.equal(FrontPage.print_case("Already set in type"), "Already set in type", "a headline already in mixed case is left alone")


## Everything printed, and the way out, inside the window with nothing scrolled away.
func _fits(t, h, app: Node, page: Dictionary, what: String) -> void:
	var paper := FrontPage.open(app, page)
	await h.frames(4)
	var window := paper.get_viewport_rect()
	t.truth(window.encloses(paper._panel.get_global_rect()), "%s: the sheet is inside %s" % [what, window.size])
	t.truth(paper._margin.size.y <= paper._frame_scroll.size.y + 0.5, "%s: nothing is scrolled away (%d of %d px)" % [what, paper._frame_scroll.size.y, paper._margin.size.y])
	var sheet: Rect2 = paper._panel.get_global_rect()
	for node in _printed(paper) + [paper.find_child("ContinueButton", true, false)]:
		t.truth(sheet.encloses((node as Control).get_global_rect()), "%s: %s is on the sheet" % [what, node.text.left(24)])
	await _close(h, paper)


func _size_checks(t, h, app: Node) -> void:
	var settings: Node = root.get_node("Settings")
	var full := PAGE.duplicate(true)
	full["numbers"] = FOREIGN["numbers"]
	full["headlines"].append("KRASOVA PUTS SANCTIONS ON MARISCA")
	var long := full.duplicate(true)
	for i in 12:
		long["briefs"].append("Brief number %d runs to a line and a half of the column so that it has to wrap onto a second one." % i)
	var window := root.size
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		await h.frames(2)
		var body := 0
		for scale in [1.0, 1.3]:
			settings.set_value("display/text_size", scale)
			await _fits(t, h, app, FOREIGN, "one story, text x%.1f" % scale)
			await _fits(t, h, app, full, "a full page, text x%.1f" % scale)
			await _fits(t, h, app, long, "an overlong page, text x%.1f" % scale)
			var paper := FrontPage.open(app, PAGE)
			await h.frames(2)
			var prose := _printed(paper).filter(func(l): return l.text == "Queues formed before dawn.")[0] as Label
			t.truth(prose.get_theme_font_size("font_size") > body, "the story grows with the reading size (%d)" % prose.get_theme_font_size("font_size"))
			body = prose.get_theme_font_size("font_size")
			await _close(h, paper)
		settings.set_value("display/text_size", 1.0)
	root.size = window
	await h.frames(2)


func _run() -> void:
	var t = TestSupportScript.new()
	var h = AppHarness.new(self, "test_front_page")
	var app: Node = await h.fresh()

	var button: Button = app.find_child("FrontPageButton", true, false)
	t.truth(button != null, "the dispatches column offers the front page")
	t.truth(button.disabled, "with no paper yet, it is unavailable")

	var page := FrontPage.open(app, PAGE)
	await h.frames(2)
	var text := _texts(page)
	t.truth(text.contains("THE VASHTERA COURIER") or text.to_upper().contains("THE VASHTERA COURIER"), "the nameplate prints the masthead")
	t.truth(text.contains("Banks Shut Their Doors") and text.contains("Queues formed before dawn."), "the lead story and its paragraph")
	for headline in PAGE["headlines"]:
		t.truth(text.to_upper().contains(headline), "secondary headline %s" % headline)
	t.truth(text.contains("Rain in Sela."), "the briefs")
	t.truth(page.find_children("*", "", true, false).any(func(n): return n is CharRule), "columns are ruled with characters")
	t.truth(app._clock_held(), "the clock holds while the paper is open")
	var cont: Button = page.find_child("ContinueButton", true, false)
	t.truth(cont != null, "it can be put down")
	cont.pressed.emit()
	await h.frames(2)
	t.truth(not Overlay.any_open(self), "continue closes it")

	var quoted := PAGE.duplicate(true)
	quoted["lead"]["quote"] = "Marisca chose this."
	quoted["lead"]["speaker"] = "Chairman Valen"
	quoted["lead"]["portrait"] = {"seed": "krasova:Chairman Valen", "gender": "m", "sphere": "krasova"}
	var paper := FrontPage.open(app, quoted)
	await h.frames(2)
	var printed := _texts(paper)
	t.truth(printed.contains("Marisca chose this.") and printed.contains("Chairman Valen"), "the lead carries the quote and its speaker")
	t.truth(paper.find_child("QuoteFace", true, false) != null, "with the speaker's face")
	(paper.find_child("ContinueButton", true, false) as Button).pressed.emit()
	await h.frames(2)
	var plain := FrontPage.open(app, PAGE)
	await h.frames(2)
	t.truth(plain.find_child("QuoteFace", true, false) == null, "a story with no speaker has no quote block")
	(plain.find_child("ContinueButton", true, false) as Button).pressed.emit()
	await h.frames(2)

	await _print_checks(t, h, app)
	await _size_checks(t, h, app)

	# Once a month has turned, the button opens the month's paper.
	app.apply_snapshot(app.snapshot.merged({"front_page": PAGE}, true))
	await h.frames(1)
	t.truth(not button.disabled, "with a paper, the button is live")
	button.pressed.emit()
	await h.frames(2)
	t.truth(get_nodes_in_group(Overlay.GROUP).size() == 1 and get_nodes_in_group(Overlay.GROUP)[0] is FrontPage, "and opens the front page")
	h.finish()
	quit(t.finish())
