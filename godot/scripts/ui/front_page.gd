class_name FrontPage
extends Overlay

## The month's newspaper, built from `Press.front_page`: the nameplate between
## two ═ rules, the lead story (with room for a woodcut cut beside it when one
## exists), then the other headlines and the briefs in two columns ruled with
## │. Opened from the dispatches column; the clock holds while it is open.

const WIDTH := 1000.0
const SIDE_MARGIN := 120.0
const CUT_SCRIPT := "res://scripts/ui/ascii/front_page_cut.gd"
const CUT_SIZE := Vector2(320, 160)
const RULE_CHARS := 160
const QUOTE_FACE := Vector2(64, 64)


static func open(host: Node, page: Dictionary) -> FrontPage:
	var paper := FrontPage.new()
	var masthead := String(page.get("masthead", "")).to_upper()
	paper.set_title(masthead)
	var width := WIDTH
	if host is Control and (host as Control).is_inside_tree():
		width = minf(WIDTH, (host as Control).get_viewport_rect().size.x - SIDE_MARGIN)
	paper.body.custom_minimum_size.x = width
	paper._build(page, masthead)
	host.add_child(paper)
	paper.find_child("ContinueButton", true, false).grab_focus.call_deferred()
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
	button.custom_minimum_size = Vector2(160, 28)
	button.tooltip_text = "Read this month's newspaper (%s)" % Keys.label("front_page")
	button.disabled = true
	button.pressed.connect(on_press)
	row.add_child(button)
	parent.add_child(row)
	parent.move_child(row, index)
	return button


func _build(page: Dictionary, masthead: String) -> void:
	body.add_child(_rule("═"))
	var nameplate := _label(masthead, &"Title")
	nameplate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(nameplate)
	var dateline := _label(String(page.get("dateline", "")).to_upper(), &"Muted")
	dateline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(dateline)
	body.add_child(_rule("═"))

	var lead: Dictionary = page.get("lead", {})
	var lead_row := HBoxContainer.new()
	lead_row.add_theme_constant_override("separation", 16)
	var lead_text := VBoxContainer.new()
	lead_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead_text.add_child(_label(String(lead.get("headline", "")), &"Title", true))
	if String(lead.get("body", "")) != "":
		lead_text.add_child(_label(String(lead.get("body", "")), &"", true))
	if String(lead.get("quote", "")) != "":
		lead_text.add_child(_quote(lead))
	lead_row.add_child(lead_text)
	if ResourceLoader.exists(CUT_SCRIPT):
		var cut: Control = load(CUT_SCRIPT).new()
		cut.name = "FrontPageCut"
		cut.custom_minimum_size = CUT_SIZE
		cut.call("set_story", String(lead.get("key", "")))
		if cut.has_method("set_trend"):
			cut.call("set_trend", String(lead.get("trend", "")))
		lead_row.add_child(cut)
	body.add_child(lead_row)

	body.add_child(_rule("─"))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	var left := VBoxContainer.new()
	var right := VBoxContainer.new()
	for column in [left, right]:
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var headlines: Array = page.get("headlines", [])
	var briefs: Array = page.get("briefs", [])
	for i in headlines.size():
		(left if i % 2 == 0 else right).add_child(_label(String(headlines[i]), &"Section", true))
	for i in briefs.size():
		(left if (headlines.size() + i) % 2 == 0 else right).add_child(_label(String(briefs[i]), &"Muted", true))
	columns.add_child(left)
	columns.add_child(CharRule.new())
	columns.add_child(right)
	body.add_child(columns)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	var cont := CellButton.new()
	cont.name = "ContinueButton"
	cont.text = "Continue"
	cont.custom_minimum_size = Vector2(160, 44)
	cont.pressed.connect(close)
	footer.add_child(cont)
	body.add_child(footer)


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
	row.add_child(_label("\"%s\" — %s" % [lead["quote"], lead.get("speaker", "")], &"Section", true))
	return row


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
	if wraps:
		ReadingText.mark(label)  # after the style: an unstyled article takes the serif
	if wraps:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label


func _rule(glyph: String) -> Label:
	var rule := _label(glyph.repeat(RULE_CHARS), &"Muted")
	rule.clip_text = true
	rule.custom_minimum_size.x = 1.0
	return rule
