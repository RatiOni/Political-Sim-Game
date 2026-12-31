class_name FrontPage
extends Overlay

## The month's newspaper, built from `Press.front_page` and set as print: ink on
## warm paper, the nameplate, the lead story beside its picture, the other
## headlines and the briefs in two columns, and the month's figures along the
## foot. Opened from the dispatches column; the clock holds while it is open.

const WIDTH := 1120.0
## A month with one story prints a narrower sheet, not a wide empty one.
const LONE_WIDTH := 880.0
const SIDE_MARGIN := 120.0
const RULE_CHARS := 160
const QUOTE_FACE := Vector2(64, 64)
## A printed page is a picture, not part of a colour scheme: these match no
## `UiPalette` role, so a scheme change leaves them alone.
const PAPER := Color("#efe6d0")
const INK := Color("#1d1813")
const FADED_INK := Color("#574c3e")
## Style -> [the dashboard style whose font it takes, size, colour].
const TYPE := {
	&"PaperName": [&"Headline", 54, INK],
	&"PaperLead": [&"Headline", 38, INK],
	&"PaperHead": [&"Headline", 20, INK],
	&"PaperFigure": [&"Headline", 22, INK],
	&"PaperBody": [&"Prose", 18, INK],
	&"PaperBrief": [&"Prose", 16, INK],
	&"PaperSmall": [&"Prose", 15, FADED_INK],
	&"PaperRule": [&"Label", 15, INK],
}
## How much of the type size comes off the gap between lines: print sets tight.
const LEADING := 0.2
## The month's figures, as `MonthlyDigest.capture` keys them.
const FIGURES := {"approval": "Approval", "stability": "Stability", "growth": "Growth",
	"unemployment": "Unemployment", "inflation": "Inflation", "debt": "Debt / GDP"}
const FLAG_CELL := 6.0
## Kept in capitals, and kept small, when a headline is set in print case.
const CAPITALS := ["ISF", "II", "III", "IV"]
const SMALL_WORDS := ["a", "an", "and", "as", "at", "but", "by", "for", "from", "in", "of", "on", "or", "the", "to", "with"]

static var _type: Theme

var _briefs: Array[Label] = []


static func open(host: Node, page: Dictionary) -> FrontPage:
	var paper := FrontPage.new()
	paper.set_title(String(page.get("masthead", "")))  # names the overlay; the page prints it
	var lone: bool = page.get("headlines", []).is_empty() and page.get("briefs", []).is_empty()
	var width := LONE_WIDTH if lone else WIDTH
	if host is Control and (host as Control).is_inside_tree():
		width = minf(width, (host as Control).get_viewport_rect().size.x - SIDE_MARGIN)
	paper.body.custom_minimum_size.x = width
	paper._build(page)
	host.add_child(paper)
	paper.find_child("ContinueButton", true, false).grab_focus.call_deferred()
	paper._cut_to_fit()
	return paper


## Wraps the dispatches heading in a row with a FRONT PAGE button.
static func attach_button(heading: Label, on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	var parent := heading.get_parent()
	var index := heading.get_index()
	parent.remove_child(heading)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(heading)
	var button := CellButton.new()
	button.name = "FrontPageButton"
	button.text = "Front page"
	button.custom_minimum_size = Vector2(142, 28)
	button.tooltip_text = "Read this month's newspaper (%s)" % Keys.label("front_page")
	button.disabled = true
	button.pressed.connect(on_press)
	row.add_child(button)
	parent.add_child(row)
	parent.move_child(row, index)
	return button


func _build(page: Dictionary) -> void:
	body.theme = _type_theme()
	body.add_theme_constant_override("separation", 6)
	var sheet := StyleBoxFlat.new()
	sheet.bg_color = PAPER
	_panel.add_theme_stylebox_override("panel", sheet)
	var nameplate := _label(String(page.get("masthead", "")), &"PaperName", true)
	nameplate.name = "Nameplate"
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(nameplate)
	body.add_child(_rule("═"))
	var dateline := _label(String(page.get("dateline", "")), &"PaperSmall")
	dateline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(dateline)
	body.add_child(_rule("─"))
	body.add_child(_lead(page.get("lead", {})))
	var stories: Array[Label] = []
	for headline in page.get("headlines", []):
		stories.append(ReadingText.mark(_label(print_case(String(headline)), &"PaperHead", true)))
	for brief in page.get("briefs", []):
		_briefs.append(ReadingText.mark(_label(String(brief), &"PaperBrief", true)))
	stories.append_array(_briefs)
	if not stories.is_empty():
		body.add_child(_rule("─"))
		body.add_child(_columns(stories))
	body.add_child(_rule("═"))
	body.add_child(_foot(page.get("numbers", [])))


func _lead(lead: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	var text := VBoxContainer.new()
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 8)
	text.add_child(_label(print_case(String(lead.get("headline", ""))), &"PaperLead", true))
	if String(lead.get("body", "")) != "":
		text.add_child(ReadingText.mark(_label(String(lead.get("body", "")), &"PaperBody", true)))
	if String(lead.get("quote", "")) != "":
		text.add_child(_quote(lead))
	row.add_child(text)
	var picture := _picture(lead)
	if picture != null:
		picture.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(picture)
	return row


## The town scene that fits the story, or for news from abroad the flags of the
## countries it names; null when neither fits, and the words take the width.
func _picture(lead: Dictionary) -> Control:
	var key := String(lead.get("key", ""))
	var story := "%s %s %s" % [lead.get("headline", ""), lead.get("body", ""), lead.get("speaker", "")]
	# A situation can be a foreign leader's approach: no march in Zavost for that.
	if FrontPageCut.motif_for(key) != FrontPageCut.ABROAD \
			and not (key.begins_with("situation") and names_foreign_leader(story)):
		var cut := FrontPageCut.new()
		cut.name = "FrontPageCut"
		cut.trend = String(lead.get("trend", ""))
		cut.set_story(key)
		return cut
	var ids := countries_in(story)
	if ids.is_empty():
		return null
	var row := HBoxContainer.new()
	row.name = "LeadFlags"
	row.add_theme_constant_override("separation", 16)
	for id in ids:
		var flag := FlagView.new()
		flag.cell = FLAG_CELL if ids.size() > 1 else FLAG_CELL * 1.5
		flag.country_id = id
		var plate := PanelContainer.new()  # ink behind the cells, so their gaps print dark
		var ink := StyleBoxFlat.new()
		ink.bg_color = INK
		ink.set_content_margin_all(3)
		plate.add_theme_stylebox_override("panel", ink)
		plate.add_child(flag)
		var column := VBoxContainer.new()
		column.add_child(plate)
		var caption := _label(_country_names()[id], &"PaperSmall")
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(caption)
		row.add_child(column)
	return row


## The first two countries (or the Concert) a story names, itself or by its
## leader, in the order it names them.
static func countries_in(text: String) -> Array[String]:
	var found: Array = []
	var names := _country_names()
	for id in names:
		var at := _first_named(text, [names[id]] + _leader_names(id))
		if at >= 0 and FlagView.has_flag(id):
			found.append([at, id])
	found.sort()
	var out: Array[String] = []
	for row in found.slice(0, 2):
		out.append(row[1])
	return out


static func names_foreign_leader(text: String) -> bool:
	return LeaderSim.catalog().keys().any(func(id: String) -> bool: return _first_named(text, _leader_names(id)) >= 0)


## Where the first of `names` stands in `text` as whole words, in any case; -1 if none does.
static func _first_named(text: String, names: Array) -> int:
	if names.is_empty():
		return -1
	# Lowered first: the engine's own caseless match does not fold "Ç".
	var hit := RegEx.create_from_string("\\b(%s)\\b" % "|".join(names).to_lower()).search(text.to_lower())
	return hit.get_start() if hit != null else -1


## Everyone who can lead a foreign country: its first leader and the successors.
static func _leader_names(id: String) -> Array:
	var row: Dictionary = LeaderSim.catalog().get(id, {})
	if row.is_empty():
		return []
	return [String(ContentRepository.load_all()["countries"][id].get("default_player", {}).get("name", ""))] \
		+ row.get("successors", []).map(func(s: Array) -> String: return String(s[0]))


static func _country_names() -> Dictionary:
	var out := {"concert": "Concert"}
	var countries: Dictionary = ContentRepository.load_all().get("countries", {})
	for id in countries:
		out[id] = String(countries[id].get("name", id))
	return out


func _columns(stories: Array[Label]) -> Control:
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	var sides: Array[VBoxContainer] = []
	for i in mini(2, stories.size()):
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 6)
		if i == 1:
			var rule := CharRule.new()
			rule.self_modulate = INK  # it draws in the scheme's grey
			columns.add_child(rule)
		columns.add_child(column)
		sides.append(column)
	for i in stories.size():
		sides[i % sides.size()].add_child(stories[i])
	return columns


## A page too long for the window drops its last briefs, as a paper does:
## they rank below every headline. Waits for the first layout, while the page
## is still fading in, because a wrapped label has no height before it.
func _cut_to_fit() -> void:
	for _i in 2:
		await get_tree().process_frame
	while not _briefs.is_empty() and _margin.get_combined_minimum_size().y > get_viewport_rect().size.y - WINDOW_GAP:
		_briefs.pop_back().hide()


## The month's figures and what each did, with the way out beside them.
func _foot(numbers: Array) -> Control:
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 16)
	var figures := HBoxContainer.new()
	figures.name = "Figures"
	figures.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(figures)
	if numbers.size() == 2:
		for key in FIGURES:
			if not (numbers[0].has(key) and numbers[1].has(key)):
				continue
			var now := snappedf(float(numbers[1][key]) * 100.0, 0.1)
			var moved := snappedf(now - snappedf(float(numbers[0][key]) * 100.0, 0.1), 0.1)
			var column := VBoxContainer.new()
			column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			column.add_theme_constant_override("separation", 0)
			column.add_child(_label(FIGURES[key], &"PaperSmall"))
			column.add_child(_label("%.1f%%" % now, &"PaperFigure"))
			column.add_child(_label("unchanged" if is_zero_approx(moved)
				else "%s %.1f" % ["up" if moved > 0.0 else "down", absf(moved)], &"PaperSmall"))
			figures.add_child(column)
	var cont := CellButton.new()
	cont.name = "ContinueButton"
	cont.text = "Continue"
	cont.custom_minimum_size = Vector2(160, 44)
	cont.size_flags_vertical = Control.SIZE_SHRINK_END
	cont.flat = false  # an ink block, so its light lettering reads on the paper
	var block := StyleBoxFlat.new()
	block.bg_color = INK
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		cont.add_theme_stylebox_override(state, block)
	cont.pressed.connect(close)
	foot.add_child(cont)
	return foot


func _quote(lead: Dictionary) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var person: Dictionary = lead.get("portrait", {})
	if not person.is_empty():
		var face := DossierPortrait.new()
		face.name = "QuoteFace"
		face.custom_minimum_size = QUOTE_FACE
		face.set_person(String(person["seed"]), MapModes.SPHERE_COLOURS.get(String(person["sphere"]), UiPalette.TEXT_DIM), "", String(person["gender"]))
		row.add_child(face)
	row.add_child(ReadingText.mark(_label("\"%s\" — %s" % [lead["quote"], lead.get("speaker", "")], &"PaperHead", true)))
	return row


## Ink rules round the sheet, in place of the terminal frame and its cut-in title.
func _draw_frame() -> void:
	_panel.draw_rect(Rect2(Vector2.ZERO, _panel.size).grow(-5), INK, false, 1.0)
	_panel.draw_rect(Rect2(Vector2.ZERO, _panel.size).grow(-8), INK, false, 1.0)


## Older saves hold headlines in capitals; the paper sets those "Like This One".
## Every word but the small ones takes a capital, so no name can lose its own.
static func print_case(text: String) -> String:
	if text != text.to_upper():
		return text
	var out := ""
	var at := 0
	for hit in RegEx.create_from_string("\\p{L}[\\p{L}'’]*").search_all(text):
		var before := text.substr(at, hit.get_start() - at)
		var word := hit.get_string()
		var opens := at == 0 or before.ends_with("\"") or before.ends_with("'") \
			or [".", ":", ";", "?", "!"].any(func(stop: String) -> bool: return before.contains(stop))
		if CAPITALS.has(word.trim_suffix("'S")):
			word = word.replace("'S", "'s")
		else:
			word = word.to_lower()
			if opens or not SMALL_WORDS.has(word):
				word = word.left(1).to_upper() + word.substr(1)
		out += before + word
		at = hit.get_end()
	return out + text.substr(at)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		close()
		return
	super(event)


func _label(text: String, variation: StringName, wraps: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.set_meta("keep_case", true)  # print, not a control-room label
	if wraps:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _rule(glyph: String) -> Label:
	var rule := _label(glyph.repeat(RULE_CHARS), &"PaperRule")
	rule.clip_text = true
	rule.custom_minimum_size.x = 1.0
	return rule


## The page's own type: the dashboard's fonts, in print sizes and ink. A theme
## rather than overrides, because ReadingText sizes a label from its style.
static func _type_theme() -> Theme:
	if _type == null:
		_type = Theme.new()
		var base: Theme = load("res://theme/ardenia_theme.tres")
		for style in TYPE:
			_type.set_type_variation(style, &"Label")
			var from: StringName = TYPE[style][0]
			_type.set_font(&"font", style, base.get_font(&"font", from) if base.has_font(&"font", from) else base.default_font)
			_type.set_font_size(&"font_size", style, TYPE[style][1])
			_type.set_color(&"font_color", style, TYPE[style][2])
			_type.set_constant(&"line_spacing", style, -int(TYPE[style][1] * LEADING))
	return _type
