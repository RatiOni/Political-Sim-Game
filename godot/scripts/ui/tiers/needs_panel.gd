class_name NeedsPanel
extends TierFrame

## NEEDS YOU: at most four decisions or deadlines, soonest first, each a serif
## headline over a dim detail line with a red due marker; a fifth row reads
## `+N more` and opens the full decision list (`more_requested`). The soonest
## one takes the room the empty rows leave and says what is asked and what
## each choice costs (UI review of 31 Dec 2026: one decision left the box bare).

signal more_requested

const WIDE_ROWS := 4  # Relevance.NEEDS_ROWS: the engine sends four
const ROWS := 4
const EMPTY_TEXT := "Nothing needs you."
const FACE := Vector2(32, 32)
const FACE_ROOM := 36.0
const ROW_HEIGHT := 36.0  # 44 in the spec; 36 is what fits 1280x720 with THIS MONTH
## The kind's mark (visual polish item 5), always 16 px: beside a face it is a
## badge in the slot's lower right corner; alone it takes a narrow column,
## so the detail line keeps its 30-character budget at 1280x720.
const BADGE := Vector2(16, 16)
const MARK_ROOM := 20.0
const COMPACT_CLOSE_UP := -5
const COMPACT_ROW := 41.0  # a headline over its line at 720, neither touching
const COMPACT_TITLE := 17
## The soonest decision's title, wide: the largest words in the column. At 720
## any larger and the question under it loses its last words.
const LEAD_TITLE := 24
const COMPACT_ASKED := 15

## Choices the lead decision lists; the most any event has is four.
const CHOICES := 5
## How much more than an empty row's share the lead takes: the others need
## only their two lines.
const LEAD_SHARE := 1.5
## One line of the lapse costs, after "30 days:", at either size (213 px wide, 217 at 720).
const LAPSE_CHARS := 21
## Two lines of it, where the row has the room: wrapping at a word can waste a few.
const LAPSE_CHARS_TWO_LINES := 38

var _more := Button.new()
var _lead := Control.new()
var _wide := true
var _showing: Array = []  # what `show_items` was last given


func _init() -> void:
	_setup("NeedsPanel", "Needs you", UiPalette.BAD, ROWS, ROW_HEIGHT, WIDE_ROWS)  # always red, the one red box
	for row in _rows:
		var stack := VBoxContainer.new()
		stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		stack.add_theme_constant_override("separation", 0)
		stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(stack)
		var portrait := DossierPortrait.new()
		portrait.name = "Portrait"
		portrait.position = Vector2(0, 2)
		portrait.size = FACE
		portrait.visible = false
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE  # the row keeps its click and hover
		row.add_child(portrait)
		var mark := TextureRect.new()
		mark.name = "Mark"
		mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mark.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		mark.visible = false
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(mark)
		TierFrame.line(stack, "Title", &"Headline", UiPalette.TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var under := HBoxContainer.new()
		under.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stack.add_child(under)
		under.size_flags_vertical = Control.SIZE_EXPAND_FILL
		under.add_theme_constant_override("separation", 8)
		# A clipped label asks for no width, and beside the expanding detail it got
		# 1 px: the deadline was never on screen. It keeps its own width, always.
		var due := TierFrame.line(under, "Due", &"", UiPalette.BAD)
		due.clip_text = false
		due.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		due.size_flags_vertical = Control.SIZE_FILL
		var detail := TierFrame.line(under, "Detail", &"", UiPalette.TEXT_DIM)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		wrap_line(detail)  # the lapse line reads whole when the row has room
	_lead.name = "Lead"
	_lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lead.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows[0].get_child(0).add_child(_lead)
	var asked := TierFrame.line(_lead, "Asked", &"Prose", UiPalette.TEXT)
	asked.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for i in CHOICES:
		var choice := TierFrame.line(_lead, "Choice%d" % i, &"Prose", UiPalette.TEXT)
		choice.set_meta("keep_case", true)
		# The price on its own label at the right edge, so a long choice never cuts
		# it: beside the choice, not in it, for a clipping label hides its children.
		var price := TierFrame.line(_lead, "Price%d" % i, &"", UiPalette.TEXT)
		price.clip_text = false
		price.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_lead.resized.connect(_fit_lead)
	_more.name = "More"
	_more.text = " "
	_more.flat = true
	_more.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_more.custom_minimum_size = Vector2(0, 20)
	_more.focus_mode = Control.FOCUS_NONE
	_more.add_theme_color_override("font_color", UiPalette.BAD)
	_more.pressed.connect(func() -> void: more_requested.emit())
	_rows[0].get_parent().add_child(_more)


func set_wide(wide: bool) -> void:
	super(wide)
	# As tall as four waiting decisions and "+N more", however many there are.
	custom_minimum_size.y = _frame.content_margin_top * 2.0 + _heading.get_combined_minimum_size().y + ROWS * (ROW_HEIGHT + 1.0) + _more.get_combined_minimum_size().y + 1.0
	for row in _rows:
		var title := row.find_child("Title", true, false) as Label
		title.remove_theme_font_size_override("font_size")
		if not wide:
			title.add_theme_font_size_override("font_size", COMPACT_TITLE)
	var asked := _lead.get_child(0) as Label
	asked.remove_theme_font_size_override("font_size")
	asked.remove_theme_constant_override("line_spacing")
	if not wide:
		asked.add_theme_font_size_override("font_size", COMPACT_ASKED)
		asked.add_theme_constant_override("line_spacing", 0)
	_wide = wide
	_size_lead(_rows[0].get_meta("waiting", false))
	_fit_lead()
	# The rows are laid out by what they hold, and this runs whenever a desk opens
	# or closes: without it every row came back, closed up, until the next day.
	if not _showing.is_empty():
		callv("show_items", _showing)


## `items`: rows with title, detail, due_text, route, and optionally lapse_text (the row) with lapse_lines (the hover); `more`: how many wait
## beyond these four. The rows keep their size when empty.
## `invitation` (snapshot["invitation"]): with nothing to decide,
## the first row offers its finished line in place of "Nothing needs you."
## and opens that region.
## `ahead`: with nothing waiting, the dates that come next, as a lead.
func show_items(items: Array, more: int, invitation: Dictionary = {}, ahead: Dictionary = {}) -> void:
	_showing = [items, more, invitation, ahead]
	_routes = []
	_show_lead(items[0].get("lead", {}) if not items.is_empty() else ahead)
	for i in _rows.size():
		var row := _rows[i]
		# Empty rows give their room to the lead; the panel keeps its size.
		row.visible = i < maxi(items.size(), 1)
		row.size_flags_stretch_ratio = float(_rows.size() - maxi(items.size(), 1)) * LEAD_SHARE + 1.0 if i == 0 else 1.0
		var item: Dictionary = items[i] if i < items.size() else {}
		_routes.append(item.get("route", {}))
		row.disabled = item.is_empty()
		var person: Dictionary = item.get("portrait", {})
		var portrait := row.find_child("Portrait", true, false) as DossierPortrait
		portrait.visible = not person.is_empty()
		var tag := String(item.get("tag_name", ""))
		var mark := row.find_child("Mark", true, false) as TextureRect
		mark.visible = tag != ""
		if mark.visible:
			mark.texture = NeedsMarks.texture(tag)
			mark.size = BADGE
			mark.position = portrait.position + (FACE - BADGE if portrait.visible else Vector2(0, 2))
		(row.get_child(0) as Control).offset_left = FACE_ROOM if portrait.visible else (MARK_ROOM if mark.visible else 0.0)
		if portrait.visible:
			portrait.set_person(String(person["seed"]), MapModes.SPHERE_COLOURS.get(String(person["sphere"]), UiPalette.TEXT_DIM), "", String(person["gender"]))
		# What letting it lapse costs takes the detail line; the detail moves to the hover.
		var lapse := String(item.get("lapse_text", ""))
		var detail := String(item.get("detail", ""))
		var hover: Array = [String(item.get("title", "")), detail]
		var lines: Array = item.get("lapse_lines", [])
		hover.append_array(lines.map(func(l: Variant) -> String: return "If it lapses: " + String(l)) if not lines.is_empty() else [lapse])
		row.tooltip_text = "\n".join(PackedStringArray(hover.filter(func(s: String) -> bool: return s != "")))
		(row as TierFrame.TipRow).effect_lines = item.get("effect_lines", item.get("effects_preview", []))
		(row.find_child("Title", true, false) as Label).text = String(item.get("title", EMPTY_TEXT if i == 0 else ""))
		# "18 days left  Political", or what the deadline brings: "18 days:  Growth
		# -0.5 pts". Red only at three days or fewer. A row that is no countdown
		# (a ministry overload, a first-year task) says its own words instead.
		var days := int(item.get("days_left", -1))
		var line := row.find_child("Detail", true, false) as Label
		var due := row.find_child("Due", true, false) as Label
		var words := String(item.get("due_text", ""))
		# The soonest decision has room for two lines of costs; the rows under it have one.
		# With four waiting it has one too: the headline takes the rest.
		var roomy := i == 0 and (items.size() == 1 or _lead.visible) and items.size() < ROWS
		var cost := _lapse_words(lapse, lines, LAPSE_CHARS_TWO_LINES if roomy else LAPSE_CHARS) if lapse != "" and days >= 0 else ""
		var two_lines := roomy and cost.length() > LAPSE_CHARS
		due.text = "" if days < 0 else (words if cost == "" else "1 day:" if days == 1 else "%d days:" % days)
		due.visible = due.text != ""
		due.add_theme_color_override("font_color", UiPalette.BAD if days <= 3 else UiPalette.WARN)
		line.text = cost if cost != "" else (lapse if lapse != "" and days < 0 else (words if days < 0 and words != "" else detail))
		line.add_theme_color_override("font_color", UiPalette.BAD if cost != "" or (lapse != "" and days < 0) else UiPalette.TEXT_DIM)
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _wide or two_lines else TextServer.AUTOWRAP_OFF
		line.custom_minimum_size.y = 2.0 * line.get_line_height() + line.get_theme_constant("line_spacing") + 2.0 if two_lines else (float(line.get_line_height()) if line.text != "" else 0.0)
		# The lead sits right under its two lines; a row alone keeps them together at the top.
		(due.get_parent() as Control).size_flags_vertical = Control.SIZE_FILL if i == 0 and _lead.visible else Control.SIZE_EXPAND_FILL
		for label in [due, line]:
			label.vertical_alignment = VERTICAL_ALIGNMENT_TOP if i == 0 else VERTICAL_ALIGNMENT_CENTER
	_rows[0].set_meta("waiting", not items.is_empty())
	_size_lead(not items.is_empty())
	if _wide and not items.is_empty():
		_fit_title.call_deferred(String(items[0].get("title", "")), [LEAD_TITLE, 22] if items.size() == 1 else [LEAD_TITLE, 22, 19, 17], items.size() == 1)
	set_quiet(items.is_empty(), _rows[0].find_child("Title", true, false), &"Headline", UiPalette.TEXT)
	if items.is_empty() and String(invitation.get("text", "")) != "" and String(invitation.get("region_id", "")) != "":
		var title := _rows[0].find_child("Title", true, false) as Label
		# The figure on the headline line, the question on the detail line, so
		# the question reads whole at 1280 (the question is the point).
		var text := String(invitation["text"])
		var cut := text.find(". ")
		title.text = text if cut < 0 else text.substr(0, cut + 1)
		title.add_theme_color_override("font_color", UiPalette.TEXT)
		var question := _rows[0].find_child("Detail", true, false) as Label
		question.text = "" if cut < 0 else text.substr(cut + 2)
		question.add_theme_color_override("font_color", UiPalette.TEXT)
		# A clipped, wrapping label has no height of its own: with the dates under it, it vanished.
		question.custom_minimum_size.y = float(question.get_line_height()) if question.text != "" else 0.0
		# Wide, a quiet month opens on this line.
		if _wide:
			_fit_title.call_deferred(title.text, [22, 19], false)
		_rows[0].disabled = false
		# It can be taken up, so the box is lit like any other that wants the player.
		_quiet = false
		_shade(_colour)
		_rows[0].tooltip_text = String(invitation["text"])
		_routes[0] = {"region_id": String(invitation["region_id"])}
	# At 720 four rows over "+N more" get 38 px each: only then do a headline and
	# its line close up, so the deadline stays inside its own row.
	var tight := not _wide and items.size() >= ROWS and more > 0
	for row in _rows:
		(row.get_child(0) as Control).add_theme_constant_override("separation", COMPACT_CLOSE_UP if tight else 0)
		row.custom_minimum_size.y = ROW_HEIGHT if _wide or tight else COMPACT_ROW
	_more.text = "+%d more" % more if more > 0 else " "  # a blank still holds the line's height
	_more.disabled = more <= 0
	_more.visible = more > 0


## What lapsing costs, after its days, in `room` characters: the whole line when
## it fits, else as many whole costs as fit (without their explanations) and "…".
## "" when not even the first fits: a cost is shown whole or not at all, and the
## hover and the decision itself have every one.
## Counts characters, not pixels; measure the wrapped label if a cost is ever cut.
static func _lapse_words(lapse: String, lines: Array, room: int) -> String:
	var whole := lapse.trim_prefix("Lapse: ")
	if whole.length() <= room:
		return whole
	var out := ""
	for l in lines:
		var next := (out + ", " if out != "" else "") + String(l).get_slice(": ", 0)
		if next.length() + 2 > room:
			break
		out = next
	return out + " …" if out != "" else ""


## The first row's title in the headline face, at the largest of `sizes` that its
## row holds. When none does it keeps the smallest, or with `wrap` (a decision
## with the panel to itself) takes a second line. Called after the layout pass:
## before it the row has no width to fit.
func _fit_title(words: String, sizes: Array, wrap: bool) -> void:
	var title := _rows[0].find_child("Title", true, false) as Label
	if not _wide or title.text != words or title.size.x < 1.0:
		return
	var face := title.get_theme_font("font", &"Headline")
	var fitting := sizes.filter(func(px: int) -> bool: return face.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= title.size.x)
	title.theme_type_variation = &"Headline"
	title.add_theme_font_size_override("font_size", fitting[0] if not fitting.is_empty() else sizes[-1])
	if fitting.is_empty() and wrap:
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.max_lines_visible = 2
		title.custom_minimum_size.y = 2.0 * title.get_line_height() + title.get_theme_constant("line_spacing")


## Only a waiting decision speaks up; the quiet line keeps its plain size.
func _size_lead(waiting: bool) -> void:
	var title := _rows[0].find_child("Title", true, false) as Label
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size.y = 0.0
	if not _wide:
		return
	if waiting:
		title.add_theme_font_size_override("font_size", LEAD_TITLE)
	else:
		title.remove_theme_font_size_override("font_size")


## `lead`: {text, choices: [[label, price]]}.
func _show_lead(lead: Dictionary) -> void:
	(_lead.get_child(0) as Label).text = String(lead.get("text", ""))
	var choices: Array = lead.get("choices", [])
	for i in CHOICES:
		(_lead.get_child(i * 2 + 1) as Label).text = String(choices[i][0]) if i < choices.size() else ""
		(_lead.get_child(i * 2 + 2) as Label).text = String(choices[i][1]) if i < choices.size() else ""
	_lead.visible = _lead.get_children().any(func(l: Label) -> bool: return l.text != "")
	_fit_lead()


## The choices show when all of them fit under a line of the question;
## otherwise the question takes the room. Placed by hand, so the words never
## size the row.
func _fit_lead() -> void:
	var asked := _lead.get_child(0) as Label
	var asked_h := float(asked.get_line_height() + asked.get_theme_constant("line_spacing"))
	var choices := range(CHOICES).filter(func(i: int) -> bool: return (_lead.get_child(i * 2 + 1) as Label).text != "")
	var choice_h := float((_lead.get_child(1) as Label).get_line_height())
	var fits := choices.size() * choice_h + (asked_h if asked.text != "" else 0.0) <= _lead.size.y
	var lines := maxi(0, floori((_lead.size.y - (choices.size() * choice_h if fits else 0.0)) / asked_h))
	asked.visible = asked.text != "" and lines > 0
	asked.max_lines_visible = maxi(lines, 1)
	asked.size = Vector2(_lead.size.x, asked_h)
	var y := 0.0
	if asked.visible:
		y = mini(asked.get_line_count(), lines) * asked_h
		asked.size.y = y
		# A little air before the choices where there is room for it.
		y += clampf(_lead.size.y - y - choices.size() * choice_h, 0.0, 6.0) if fits else 0.0
	for i in CHOICES:
		var label := _lead.get_child(i * 2 + 1) as Label
		var price := _lead.get_child(i * 2 + 2) as Label
		label.visible = fits and label.text != ""
		price.visible = label.visible and price.text != ""
		if label.visible:
			label.position.y = y
			var price_w := price.get_minimum_size().x if price.visible else 0.0
			label.size = Vector2(_lead.size.x - (price_w + 8.0 if price_w > 0.0 else 0.0), choice_h)
			price.size = Vector2(price_w, choice_h)
			price.position = Vector2(_lead.size.x - price_w, y + 2.0)
			y += choice_h
