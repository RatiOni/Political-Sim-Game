extends Control

## The morning after: the new government at a round table. Click a party to seat
## it or send it away while the counter climbs to a majority; forming or
## declining is the politics desk's own call. The ministries then slide to their
## parties, and two can be traded. Escape leaves for the desk's list and decides
## nothing.

signal finished

const DomesticDesk = preload("res://scripts/ui/domestic_politics_desk.gd")

## The table's new words, in one place.
const TEXT := {
	"title": "The morning after",
	"of": "of %d",
	"seats": "%d seats",
	"you": "You",
	"refuses": "Will not join",
	"wants_ministry": "Wants a ministry",
	"wants_programme": "Programme in %s",
	"majority": "A majority",
	"short": "%d short of a majority",
	"spare": "Not needed: %s",
	"none": "No majority is open to you",
	"form": "Form government",
	"decline": "Stay in opposition",
	"leave": "Go into opposition",  # for a player who was in government
	"done": "Continue",
	"staying": "Staying on: %s",  # ministers from parties outside the new government
}
## The desk's mood words, drawn as a face: smiling, flat or frowning.
const FACES := {"Loyal": 1, "Open": 1, "Wary": 0, "Hostile": -1}
const CHIP_NAMES := {"Foreign Affairs": "Foreign"}

const BOARD := Vector2(1240, 660)
const CENTRE := Vector2(620, 312)
const CARD := Vector2(210, 196)
const CHIP := Vector2(96, 20)
const RADIUS := Vector2(440, 182)  # a seated card's centre, round the table
const PUSHED := 1.2                # and one that is not at it
const MOVE_S := 0.3
const PAPERS: Array[Vector2] = [Vector2(12, 24), Vector2(111, 28), Vector2(40, 7),
	Vector2(83, 6), Vector2(46, 48), Vector2(79, 49)]  # table pixels
const CUPS: Array[Vector2] = [Vector2(22, 36), Vector2(105, 16)]

static var _painted: ImageTexture

var host: Node  # app.gd, set by the feature
var done := false

var _board: Control  # made in _build, so a table never built leaks nothing
var _art: Control
var _counter: Label
var _status: Label
var _form_button: Button
var _decline_button: Button
var _done_button: Button
var _parties := {}  # id -> its faction row, plus what the table adds
var _order: Array[String] = []  # yours first, then round the table
var _own := ""
var _total := 0
var _majority := 0
var _options: Array = []  # the desk list's own offers
var _seated := {}
var _cards := {}
var _targets := {}  # id -> where its card is going
var _chips := {}
var _holders := {}  # portfolio -> party id
var _tweens := {}
var _selected := ""
var _forming := true
var _shown := 0.0


func _init() -> void:
	name = "CoalitionTable"


func _ready() -> void:
	if not host._formation_pending():
		skip.call_deferred()  # settled before the table could be shown
		return
	_read(host.snapshot)
	_build()
	resized.connect(_fit)
	_fit()


## Escape or Continue: leave the table. Leaving decides nothing.
func skip() -> void:
	if done:
		return
	done = true
	finished.emit()


func seats_seated() -> int:
	var seats := 0
	for id: String in _seated:
		if _seated[id]:
			seats += int(_parties[id].seats)
	return seats


func counter_shown() -> float:
	return _shown


func _read(snapshot: Dictionary) -> void:
	_own = String(snapshot.get("player", {}).get("party_id", ""))
	var model: Dictionary = snapshot.get("stage", {}).get("coalition_table", {})
	_total = int(model.get("total", 0))
	_majority = int(model.get("majority", 0))
	var domestic: Dictionary = snapshot.get("domestic", {})
	_options = domestic.get("formation", {}).get("options", [])
	var genders := {}  # the leader's face, as the desk draws it
	for row: Dictionary in domestic.get("counterparts", []):
		genders[String(row.get("id", ""))] = String(row.get("gender", ""))
	var others: Dictionary = model.get("parties", {})
	for f: Dictionary in snapshot.get("factions", []):
		var id := String(f.get("id", ""))
		if id != _own and not others.has(id):
			continue
		var party: Dictionary = f.duplicate()
		party.merge(others.get(id, {}))
		party.colour = Color.from_string(String(f.get("color", "")), UiPalette.TEXT_DIM)
		party.gender = genders.get("party:%s" % id, "")
		_parties[id] = party
		if id == _own:
			_order.push_front(id)
		else:
			_order.append(id)
	_seated[_own] = true


func _build() -> void:
	var back := ColorRect.new()
	back.color = UiPalette.WINDOW
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_board = Control.new()
	_board.size = BOARD
	add_child(_board)
	_art = Control.new()
	_art.size = BOARD
	_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_art.draw.connect(_draw_table)
	_board.add_child(_art)
	var centred := HORIZONTAL_ALIGNMENT_CENTER
	_label(_board, TEXT.title, Rect2(24, 4, 400, 30), 22, UiPalette.GOLD)
	_counter = _label(_board, "", Rect2(CENTRE.x - 100, CENTRE.y - 64, 200, 48), 40, UiPalette.TEXT, centred)
	_label(_board, TEXT.of % _total, Rect2(CENTRE.x - 100, CENTRE.y - 18, 200, 20), 15, UiPalette.TEXT_DIM, centred)
	for id in _order:
		_cards[id] = _card(id)
		_place(id, false)
	_status = _label(_board, "", Rect2(220, 596, 800, 24), 16, UiPalette.TEXT, centred)
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS  # many posts staying on
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 24)
	row.position = Vector2(320, 622)
	row.size = Vector2(600, 34)
	_board.add_child(row)
	_form_button = _button(row, "TableForm", TEXT.form, _form)
	_decline_button = _button(row, "TableDecline", TEXT.leave if host.snapshot.get("domestic", {}).get("formation", {}).get("leaving_office", false) else TEXT.decline, _decline)
	_decline_button.visible = bool(host.snapshot.get("domestic", {}).get("formation", {}).get("can_decline", false))
	_done_button = _button(row, "TableContinue", TEXT.done, skip)
	_done_button.visible = false
	_count(float(seats_seated()), false)
	_refresh()


func _card(id: String) -> Button:
	var party: Dictionary = _parties[id]
	var card := Button.new()
	card.name = "Seat_%s" % id
	card.set_meta("no_skin", true)
	card.custom_minimum_size = CARD
	card.size = CARD
	var refusal := String(party.get("refusal", ""))
	card.disabled = refusal != ""
	card.tooltip_text = _tooltip(id)
	card.pressed.connect(_toggle.bind(id))
	_board.add_child(card)
	var centred := HORIZONTAL_ALIGNMENT_CENTER
	_label(card, String(party.short_name), Rect2(6, 6, 198, 20), 15, party.colour.lightened(0.35), centred)
	var face := DossierPortrait.new()
	face.position = Vector2(10, 30)
	face.size = Vector2(64, 64)
	card.add_child(face)
	face.set_person("party:%s" % id, party.colour, "", String(party.gender))
	_label(card, TEXT.seats % int(party.seats), Rect2(86, 34, 120, 28), 20, UiPalette.TEXT)
	var mood := _mood(id)
	_label(card, mood[0], Rect2(86, 64, 120, 20), 15, mood[1])
	var mark := MoodMark.new(mood[2], mood[1])
	mark.position = Vector2(58, 78)
	card.add_child(mark)
	if refusal != "":
		_label(card, refusal, Rect2(10, 100, 190, 80), 13, UiPalette.TEXT_DIM, centred, true)
	elif id != _own:
		_label(card, _demand(party), Rect2(6, 96, 198, 34), 13, UiPalette.TEXT_DIM, centred, true).name = "Demand"
	return card


## [word, colour, face]: loyalty in the desk's own words; a refusal frowns.
func _mood(id: String) -> Array:
	var party: Dictionary = _parties[id]
	if id == _own:
		return [TEXT.you, UiPalette.GOLD, 1]
	if String(party.get("refusal", "")) != "":
		return [TEXT.refuses, UiPalette.BAD, -1]
	var word := DomesticDesk.person_mood(party, -1).get_slice(" · ", 0)
	var face: int = FACES.get(word, 0)
	return [word, [UiPalette.BAD, UiPalette.WARN, UiPalette.GOOD][face + 1], face]


## The one demand in a few words; the engine's sentence is on hover.
func _demand(party: Dictionary) -> String:
	var ask: Dictionary = party.get("demand", {})
	if ask.is_empty():
		return ""  # coming from opposition, known once the deal is recorded
	if String(ask.get("kind", "")) == "ministry":
		return TEXT.wants_ministry
	return TEXT.wants_programme % String(ask.get("region", ""))


func _tooltip(id: String) -> String:
	var party: Dictionary = _parties[id]
	if id == _own:
		return String(party.name)
	var lines := PackedStringArray(["%s · %s" % [party.name, party.get("leader", "")]])
	if String(party.get("refusal", "")) != "":
		lines.append(String(party.refusal))
	elif not (party.get("demand", {}) as Dictionary).is_empty():
		var ask: Dictionary = party.demand
		lines.append(String(ask.get("text", "")))
		lines.append(String(ask.get("if_unmet", "")))
	return "\n".join(lines)


## Yours at the foot of the table, the others round it.
func _seat_at(id: String, reach: float) -> Vector2:
	var angle := TAU * (0.25 + float(_order.find(id)) / _order.size())
	return CENTRE + Vector2(cos(angle), sin(angle)) * RADIUS * reach


func _place(id: String, animate: bool) -> void:
	var seated: bool = _seated.get(id, false)
	var at := (_seat_at(id, 1.0 if seated else PUSHED) - CARD / 2.0) \
		.clamp(Vector2(4, 4), Vector2(BOARD.x - CARD.x - 4, 592 - CARD.y)).floor()
	_targets[id] = at
	var card: Button = _cards[id]
	var colour: Color = _parties[id].colour
	var rest := _box(UiPalette.RAISED if seated else UiPalette.PANEL, colour if seated else UiPalette.EDGE,
		3 if seated else 1)
	for state: String in ["normal", "pressed", "disabled"]:
		card.add_theme_stylebox_override(state, rest)
	card.add_theme_stylebox_override("hover", _box(UiPalette.RAISED, colour.lightened(0.35), 3 if seated else 1))
	card.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, UiPalette.GOLD, 2))
	# Darkened, not see-through: the rug's border ran through the words.
	card.modulate = Color.WHITE if seated else Color(0.65, 0.65, 0.65)
	_move(card, at, animate)


func _move(node: Control, at: Vector2, animate: bool, delay := 0.0) -> void:
	if _tweens.has(node):
		(_tweens[node] as Tween).kill()
		_tweens.erase(node)
	if not animate or Overlay.reduced_motion(self):
		node.position = at
		return
	var tween := create_tween()
	tween.tween_property(node, "position", at, MOVE_S).set_delay(delay) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tweens[node] = tween


func _toggle(id: String) -> void:
	if done or not _forming or id == _own:
		return
	_seated[id] = not _seated.get(id, false)
	_place(id, true)
	_count(float(seats_seated()), true)
	_refresh()
	host._sfx_cue("selection")


func _count(to: float, animate: bool) -> void:
	if _tweens.has(_counter):
		(_tweens[_counter] as Tween).kill()
		_tweens.erase(_counter)
	if not animate or Overlay.reduced_motion(self):
		_show_count(to)
		return
	var tween := create_tween()
	tween.tween_method(_show_count, _shown, to, MOVE_S)
	_tweens[_counter] = tween


func _show_count(value: float) -> void:
	_shown = value
	_counter.text = str(roundi(value))
	_counter.add_theme_color_override("font_color",
		UiPalette.GOOD if roundi(value) >= _majority else UiPalette.TEXT)
	_art.queue_redraw()


## The desk list's own offer for exactly the parties at the table, or {}.
func _option() -> Dictionary:
	var chosen: Array = _seated.keys().filter(func(id: String) -> bool: return _seated[id])
	chosen.sort()
	for option: Dictionary in _options:
		var ids: Array = (option.get("faction_ids", []) as Array).duplicate()
		ids.sort()
		if ids == chosen and bool(option.get("willing", false)):
			return option
	return {}


func _refresh() -> void:
	var option := _option()
	_form_button.disabled = option.is_empty()
	_status.text = _standing(option)


func _standing(option: Dictionary) -> String:
	if not option.is_empty():
		return TEXT.majority
	if not _options.any(func(o: Dictionary) -> bool: return bool(o.get("willing", false))):
		return TEXT.none
	var seats := seats_seated()
	if seats < _majority:
		return TEXT.short % (_majority - seats)
	# Too many at the table: name the smallest partner it can do without.
	var spare := ""
	for id: String in _seated:
		if _seated[id] and id != _own and seats - int(_parties[id].seats) >= _majority \
				and (spare == "" or int(_parties[id].seats) < int(_parties[spare].seats)):
			spare = id
	if spare == "":
		return ""
	return TEXT.spare % String(_parties[spare].short_name)


func _form() -> void:
	var option := _option()
	if done or not _forming or option.is_empty():
		return
	host._on_politics_action("coalition", {"faction_ids": (option.faction_ids as Array).duplicate()})
	if host._formation_pending():
		return  # refused; the header's notice says why
	_forming = false
	host._sfx_cue("confirm")
	_show_ministries()


func _decline() -> void:
	if done or not _forming:
		return
	host._on_politics_action("decline", {})
	if not host._formation_pending():
		host._sfx_cue("confirm")
		skip()


## The ministries go from the middle of the table to their parties, as the
## cabinet was staffed.
func _show_ministries() -> void:
	_form_button.visible = false
	_decline_button.visible = false
	_done_button.visible = true
	for portfolio: String in CabinetActions.CORE_PORTFOLIOS:
		var chip := Button.new()
		chip.name = "Ministry_%s" % portfolio.replace(" ", "_")
		chip.set_meta("no_skin", true)
		chip.text = CHIP_NAMES.get(portfolio, PortfolioName.of(portfolio))
		chip.clip_text = true
		chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		chip.add_theme_font_size_override("font_size", 13)
		chip.position = CENTRE - CHIP / 2.0
		chip.pressed.connect(_pick.bind(portfolio))
		_board.add_child(chip)
		_chips[portfolio] = chip
		_style_chip(portfolio)
		chip.size = CHIP  # only now: styled, it can be this small
	_lay_chips(host.snapshot.get("cabinet", {}), true)
	_fill_demands()


## The asks as the recorded deal has them: from opposition they are known only now.
func _fill_demands() -> void:
	for row: Dictionary in host.snapshot.get("trail", {}).get("open", []):
		if String(row.get("kind", "")) != "deal":
			continue
		for ask: Dictionary in row.get("demands", []):
			var id := String(ask.get("faction_id", ""))
			if _cards.has(id):
				_parties[id].demand = ask
				(_cards[id] as Button).tooltip_text = _tooltip(id)
				((_cards[id] as Button).get_node("Demand") as Label).text = _demand(_parties[id])


## Each ministry's chip into its party's card, two to a row.
func _lay_chips(cabinet: Dictionary, stagger: bool) -> void:
	var names := {}
	for row: Dictionary in cabinet.get("portfolios", []):
		var portfolio := String(row.get("portfolio", ""))
		var incumbent: Variant = row.get("incumbent")
		_holders[portfolio] = String(incumbent.faction_id) if incumbent is Dictionary else ""
		names[portfolio] = String(incumbent.name) if incumbent is Dictionary else ""
	var held := {}  # party -> ministries it holds
	for id: String in _holders.values():
		held[id] = int(held.get(id, 0)) + 1
	var taken := {}  # party -> chips already in its card
	var sent := 0
	var staying := PackedStringArray()  # posts a party outside the government keeps
	for portfolio: String in CabinetActions.CORE_PORTFOLIOS:
		var chip: Button = _chips[portfolio]
		var id := String(_holders.get(portfolio, ""))
		chip.visible = _cards.has(id)
		if not chip.visible:
			continue
		var n: int = taken.get(id, 0)
		taken[id] = n + 1
		chip.tooltip_text = "%s: %s" % [PortfolioName.of(portfolio), names.get(portfolio, "")]
		chip.disabled = not _seated.get(id, false)  # only the government trades
		if chip.disabled:  # or it reads as a post given to a party that would not join
			staying.append("%s (%s)" % [chip.text, _parties[id].short_name])
		# The rows sit at the foot of the card, under its words.
		var top := CARD.y - 4.0 - ceilf(int(held[id]) / 2.0) * 22.0
		var at: Vector2 = _targets[id] + Vector2(6 + (n % 2) * 102, top + floorf(n / 2.0) * 22)
		_move(chip, at, true, sent * 0.08 if stagger else 0.0)
		sent += 1
	_status.text = "" if staying.is_empty() else TEXT.staying % ", ".join(staying)


## Two clicks on two parties' ministries trade them; the engine does it.
func _pick(portfolio: String) -> void:
	if done or _forming:
		return
	var from := _selected
	if from == "" or from == portfolio or _holders.get(from) == _holders.get(portfolio):
		_select("" if from == portfolio else portfolio)
		return
	var result: Dictionary = host._game.stage_action("coalition_table", "swap", {"a": from, "b": portfolio})
	_select("")
	if not result.get("ok", false):
		_status.text = String(result.get("error", ""))
		return
	host._sfx_cue("selection")
	_lay_chips(result.snapshot.get("cabinet", {}), false)


func _select(portfolio: String) -> void:
	var was := _selected
	_selected = portfolio
	for each: String in [was, portfolio]:
		if each != "":
			_style_chip(each)


func _style_chip(portfolio: String) -> void:
	var chip: Button = _chips[portfolio]
	var picked := portfolio == _selected
	var box := _box(UiPalette.TRACK, UiPalette.GOLD if picked else UiPalette.EDGE, 2 if picked else 1)
	for state: String in ["normal", "pressed", "disabled", "hover_pressed"]:
		chip.add_theme_stylebox_override(state, box)
	chip.add_theme_stylebox_override("hover",
		_box(UiPalette.RAISED, UiPalette.GOLD if picked else UiPalette.TEXT_DIM, 2 if picked else 1))
	chip.add_theme_stylebox_override("focus", _box(Color.TRANSPARENT, UiPalette.TEXT, 1))
	chip.add_theme_color_override("font_color", UiPalette.GOLD if picked else UiPalette.TEXT)


func _fit() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return  # not laid out yet; resized comes
	var by := minf(1.0, minf(size.x / BOARD.x, size.y / BOARD.y))
	_board.scale = Vector2(by, by)
	_board.position = ((size - BOARD * by) / 2.0).floor()


## The table from above, a chair for every party, and one pip per seat.
func _draw_table() -> void:
	var ink := MapPalette.DAY
	var rug := Rect2(CENTRE.x - 370, CENTRE.y - 165, 740, 330)
	_art.draw_rect(rug, ink[MapPalette.ROOF].darkened(0.7))
	_art.draw_rect(rug.grow(-8), ink[MapPalette.GOLD_DARK].darkened(0.3), false, 2.0)
	for id in _order:
		var chair := _seat_at(id, 0.62)
		_art.draw_rect(Rect2(chair.x - 24, chair.y - 28, 48, 56), ink[MapPalette.TRUNK])
		_art.draw_rect(Rect2(chair.x - 18, chair.y - 22, 36, 44),
			_parties[id].colour.darkened(0.2) if _seated.get(id, false) else ink[MapPalette.ROOF].darkened(0.4))
	var corner := CENTRE - Vector2(64.5, 28.5) * 4.0
	_art.draw_texture_rect(_table_texture(), Rect2(corner, Vector2(130, 62) * 4.0), false)
	var font := get_theme_default_font()
	for cup in CUPS:  # steam, the one glyph accent
		_art.draw_string(font, corner + cup * 4.0 + Vector2(2, -2), "~", HORIZONTAL_ALIGNMENT_LEFT, -1, 15,
			Color(UiPalette.TEXT, 0.5))
	# One pip per seat in the house, filled in the colours at the table; the gold
	# line is a majority.
	var colours: Array[Color] = []
	for id in _order:
		if _seated.get(id, false):
			for seat in int(_parties[id].seats):
				colours.append(_parties[id].colour)
	var origin := Vector2(CENTRE.x - 147, CENTRE.y + 10)
	var lit := mini(roundi(_shown), colours.size())
	for seat in _total:
		var at := origin + Vector2(floorf(seat / 3.0) * 5, (seat % 3) * 7)
		_art.draw_rect(Rect2(at, Vector2(4, 6)), colours[seat] if seat < lit else UiPalette.TRACK)
	var mark := origin.x + floorf((_majority - 1) / 3.0) * 5 + 4
	_art.draw_rect(Rect2(mark, origin.y - 4, 1, 28), ink[MapPalette.GOLD])


## Painted small and scaled up, so the table keeps the map's hard pixels.
static func _table_texture() -> ImageTexture:
	if _painted != null:
		return _painted
	var ink := MapPalette.DAY
	var image := Image.create_empty(130, 62, false, Image.FORMAT_RGBA8)
	for y in 62:
		for x in 130:
			var top := Vector2((x - 64.5) / 64.0, (y - 28.5) / 28.0).length()
			if top <= 0.9:
				image.set_pixel(x, y, ink[MapPalette.FOREST_DARK if (x * 7 + y * 13) % 17 == 0 else MapPalette.FOREST])
			elif top <= 1.0:
				image.set_pixel(x, y, ink[MapPalette.GOLD_DARK if top <= 0.93 else MapPalette.ROAD])
			elif Vector2((x - 64.5) / 64.0, (y - 31.5) / 28.0).length() <= 1.0:
				image.set_pixel(x, y, ink[MapPalette.TRUNK])  # the edge below the top
	for at in PAPERS:
		image.fill_rect(Rect2i(Vector2i(at), Vector2i(7, 5)), ink[MapPalette.WALL])
		image.fill_rect(Rect2i(Vector2i(at) + Vector2i(1, 1), Vector2i(5, 1)), ink[MapPalette.RAIL])
		image.fill_rect(Rect2i(Vector2i(at) + Vector2i(1, 3), Vector2i(4, 1)), ink[MapPalette.RAIL])
	for at in CUPS:
		image.fill_rect(Rect2i(Vector2i(at), Vector2i(4, 4)), ink[MapPalette.SNOW])
		image.fill_rect(Rect2i(Vector2i(at) + Vector2i(1, 1), Vector2i(2, 2)), ink[MapPalette.TRUNK])
	_painted = ImageTexture.create_from_image(image)
	return _painted


static func _box(fill: Color, edge: Color, width: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(width)
	box.set_content_margin_all(0)
	box.anti_aliasing = false
	return box


static func _label(parent: Control, text: String, rect: Rect2, font_size: int, colour: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var label := Label.new()
	label.text = text
	# Before the size, or the label first grows to its whole text and stays wide.
	label.clip_text = true
	if wrap:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.position = rect.position
	label.size = rect.size
	label.horizontal_alignment = align
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", colour)
	parent.add_child(label)
	return label


static func _button(parent: Control, node_name: String, text: String, on_press: Callable) -> Button:
	var button := Button.new()
	button.name = node_name
	button.text = text
	button.pressed.connect(on_press)
	parent.add_child(button)
	CellFit.fit(button)  # it draws as "[ TEXT ]" in capitals, wider than the words
	return button


## A partner's mood as a small pixel face.
class MoodMark extends Control:
	var _mouth := 0  # 1 smiles, 0 is flat, -1 frowns
	var _colour := Color.WHITE

	func _init(mouth: int, colour: Color) -> void:
		_mouth = mouth
		_colour = colour
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = Vector2(18, 18)

	func _draw() -> void:
		var ink := MapPalette.DAY[MapPalette.INK]
		draw_rect(Rect2(2, 0, 14, 18), _colour)
		draw_rect(Rect2(0, 2, 18, 14), _colour)
		for eye in [4, 11]:
			draw_rect(Rect2(eye, 5, 3, 3), ink)
		draw_rect(Rect2(6, 12, 6, 2), ink)
		for side in [4, 12]:
			draw_rect(Rect2(side, 12 - _mouth * 2, 2, 2), ink)
