class_name DomesticPoliticsDesk
extends PanelContainer

## A presentation-only view of the domestic politics read model. Selection
## belongs to the view; all eligibility, costs and consequences come from
## the model and every change is requested through action_requested.
signal close_requested
signal action_requested(kind: String, args: Dictionary)

var _model: Dictionary = {}
var _key := 0
var _priority := OptionButton.new()
var _region := OptionButton.new()
## One card per counterpart (Politics
## leads with people), in place of the counterpart dropdown.
var _people := VBoxContainer.new()
var _factions: Array = []
## A person's face on their card (visual polish item 6, placement spec 3):
## beside the card's lines, inside its height.
const FACE := Vector2(64, 64)
## Dealings shown at most (the engine sends six).
const MAX_DEALINGS := 8
## The name line's height on every card, so a [ DEALINGS ] button never makes
## one card taller than another.
const NAME_ROW := 28.0
var _campaign := Button.new()
var _formation := VBoxContainer.new()
var _promises := VBoxContainer.new()
var _record := VBoxContainer.new()
var _explanation := Label.new()
var _close_button := Button.new()
var _updating := false
var _bill_pending := false


## A promise button: while it cannot be pressed its hover is plain words, still
## wrapped and with the terms they use explained.
class OfferButton extends CellButton:
	func _make_custom_tooltip(for_text: String) -> Object:
		return EffectTooltip.make("", for_text, [])

func _init() -> void:
	name = "DomesticPoliticsDesk"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 6)
	add_child(content)
	var header := HBoxContainer.new()
	header.name = "Header"
	var title := Label.new()
	title.text = "People"  # the window's frame already says Politics and elections
	title.theme_type_variation = &"Title"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_close_button.name = "CloseDomesticPolitics"
	_close_button.text = "Close"
	_close_button.pressed.connect(func(): close_requested.emit())
	header.add_child(_close_button)
	_close_button.ready.connect(func() -> void: CellFit.fit(_close_button), CONNECT_ONE_SHOT)
	content.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.name = "DomesticPoliticsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	scroll.add_child(body)
	_explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_explanation.theme_type_variation = &"Muted"
	body.add_child(_explanation)
	_formation.name = "FormationOptions"
	body.add_child(_formation)
	_people.name = "Counterparts"
	_people.add_theme_constant_override("separation", 10)
	body.add_child(_people)
	body.add_child(_heading("Campaign priority"))
	_priority.name = "PriorityChoice"
	_priority.fit_to_longest_item = false
	_priority.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_priority.item_selected.connect(_on_priority_selected)
	body.add_child(_priority)
	body.add_child(_heading("Campaign in a region"))
	_region.name = "CampaignRegionChoice"
	_region.fit_to_longest_item = false
	_region.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_region.item_selected.connect(func(_index: int): _refresh_campaign())
	body.add_child(_region)
	_campaign.name = "CampaignButton"
	_campaign.pressed.connect(_campaign_pressed)
	body.add_child(_campaign)
	body.add_child(_heading("Commitments"))
	_promises.name = "PromiseRows"
	body.add_child(_promises)
	body.add_child(_heading("Political record"))
	_record.name = "PoliticalRecord"
	body.add_child(_record)

## `factions` (the snapshot's party rows) gives each card its party's seats;
## `bill_pending` says whether a favour has a vote to act on.
func apply_snapshot(model: Dictionary, factions: Array = [], bill_pending := false) -> void:
	_factions = factions
	_bill_pending = bill_pending
	var key := [model, factions, bill_pending].hash()
	if key == _key:
		return
	_key = key
	var old_region := _selected_id(_region)
	_model = model.duplicate(true)
	_close_button.disabled = not (model.get("formation", {}) as Dictionary).is_empty()
	_close_button.tooltip_text = "Choose the next government before you carry on." if _close_button.disabled else "Close politics"
	_updating = true
	_explanation.text = String(model.get("explanation", ""))
	_fill_choice(_priority, model.get("priorities", []), String(model.get("priority_bill_id", "")), "Choose a priority")
	_fill_choice(_region, model.get("regions", []), old_region, "Choose a region")
	_priority.disabled = not (model.get("formation", {}) as Dictionary).is_empty()
	_updating = false
	_refresh_campaign()
	_refresh_people()
	_refresh_formation()
	_clear(_promises)
	var promises: Array = model.get("promises", [])
	if promises.is_empty():
		_promises.add_child(_line("No commitments made."))
	for row: Dictionary in promises:
		var left := int(row.get("months_left", 0))
		_promises.add_child(_line("%s — %s: %s%s (%d month%s remaining)" % [row.get("counterpart_name", "Counterpart"), String(row.get("status", "open")).capitalize(), row.get("label", ""), promise_progress(row), left, "" if left == 1 else "s"]))
	_clear(_record)
	var record: Array = model.get("record", [])
	if record.is_empty():
		_record.add_child(_line("No election or promise verdict recorded yet."))
	for item in record:
		_record.add_child(_line(String(item)))

## How far an open promise has got, as the ledger counted it at the last close.
static func promise_progress(row: Dictionary) -> String:
	if String(row.get("status", "")) != "open":
		return ""
	var done := int(row.get("progress", 0))
	match String(row.get("kind", "")):
		"campaign":
			# Only the region brief's campaigns count, not a platform pledge's.
			return ", %d of %d regional campaigns counted" % [done, int(row.get("threshold", 0))]
		"budget":
			return ", %d of %d funded months counted" % [done, DomesticPolitics.REQUIRED_FUNDING_MONTHS]
	return ""

func _fill_choice(choice: OptionButton, rows: Array, selected_id: String, placeholder: String) -> void:
	choice.clear()
	choice.add_item(placeholder)
	choice.set_item_metadata(0, "")
	var chosen := 0
	for row: Dictionary in rows:
		var text := String(row.get("name", ""))
		choice.add_item(text)
		var i := choice.item_count - 1
		choice.set_item_metadata(i, String(row.get("id", "")))
		if String(row.get("id", "")) == selected_id and selected_id != "":
			chosen = i
	choice.select(chosen)

func _selected_id(choice: OptionButton) -> String:
	return "" if choice.selected < 0 else String(choice.get_item_metadata(choice.selected))

func _on_priority_selected(_index: int) -> void:
	var id := _selected_id(_priority)
	if not _updating and id != "":
		action_requested.emit("priority", {"bill_id": id})

func _refresh_campaign() -> void:
	var id := _selected_id(_region)
	_campaign.disabled = true
	_campaign.text = "Choose a region"
	var why := ""
	var preview: Array = []
	for row: Dictionary in _model.get("regions", []):
		if String(row.get("id", "")) == id:
			_campaign.text = "Campaign in %s — %.0f political capital" % [row.get("name", id), float(row.get("cost", 0.0))]
			_campaign.disabled = not bool(row.get("enabled", false))
			why = String(row.get("reason", ""))
			preview = row.get("effects_preview", [])
			break
	EffectTooltip.attach(_campaign, "", why, preview)

func _campaign_pressed() -> void:
	var id := _selected_id(_region)
	if id != "":
		action_requested.emit("campaign", {"region_id": id})

## A card per counterpart: who they are, what they ask (their first offer),
## how they feel about you, and the promises you can make them, each a real
## "promise" action with its cost and refusal reason.
func _refresh_people() -> void:
	_clear(_people)
	for row: Dictionary in _model.get("counterparts", []):
		_people.add_child(_person_card(row))
	if _people.get_child_count() == 0:
		_people.add_child(_line("There is nobody to bargain with."))


func _person_card(row: Dictionary) -> Control:
	var id := String(row.get("id", ""))
	var outer := HBoxContainer.new()
	outer.name = "Counterpart_%s" % id.replace(":", "_")
	outer.add_theme_constant_override("separation", 8)
	# The face: a bloc leader's carries the bloc's detail.
	var leader: Variant = row.get("leader")
	var face := DossierPortrait.new()
	face.name = "Face"
	face.custom_minimum_size = FACE
	face.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var colour := party_colour(_factions, String(row.get("faction_id", "")))
	if leader is Dictionary:
		face.set_person(String(leader.get("id", id)), colour, "", String(leader.get("gender", "")), String(leader.get("bloc_id", "")))
	else:
		face.set_person(id, colour, "", String(row.get("gender", "")))
	outer.add_child(face)
	var card := VBoxContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_constant_override("separation", 2)
	outer.add_child(card)
	var who := HBoxContainer.new()
	who.add_theme_constant_override("separation", 8)
	who.custom_minimum_size.y = NAME_ROW
	var name_label := Label.new()
	name_label.name = "PersonName"
	name_label.theme_type_variation = &"Headline"
	name_label.text = String(row.get("name", ""))
	_keep_case(name_label)
	who.add_child(name_label)
	var party := Label.new()
	party.name = "PersonParty"
	party.theme_type_variation = &"Muted"
	party.text = "· %s" % String(row.get("title", ""))
	party.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	party.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	party.clip_text = true
	_keep_case(party)
	who.add_child(party)
	if leader is Dictionary:
		# L2: what passed between you, pinned in the cause-list frame.
		var dealings := CellButton.new()
		dealings.name = "DealingsButton"
		dealings.text = "Dealings"
		dealings.custom_minimum_size = Vector2(0, 24)
		var memory: Array = leader.get("memory", [])
		dealings.disabled = memory.is_empty()
		CauseList.set_lines(dealings, String(row.get("name", "")), dealing_rows(memory))
		dealings.pressed.connect(func() -> void: CauseList.pin(dealings))
		who.add_child(dealings)
	card.add_child(who)
	var offers: Array = row.get("offers", [])
	var asks := _sentence_line("PersonAsks", "Asks: %s." % String(offers[0].get("label", "")) if not offers.is_empty() else "Asks nothing of you yet.")
	card.add_child(asks)
	var mood := _sentence_line("PersonMood", person_mood(row, _seats(String(row.get("faction_id", "")), String(row.get("wing_id", "")))), true)
	card.add_child(mood)
	# L1: the mood line opens why the loyalty stands where it does; for a
	# bloc the list leads with who leads it (L2).
	CauseList.attach_row(mood, "Loyalty", row, "loyalty", lead_line(row))
	var buttons := HBoxContainer.new()
	buttons.name = "Offers"
	buttons.add_theme_constant_override("separation", 8)
	for offer: Dictionary in offers:
		var button := OfferButton.new()
		button.name = "Offer_" + String(offer.get("id", ""))
		button.text = "%s · %.0f PC" % [offer_verb(String(offer.get("kind", ""))), float(offer.get("cost", 0.0))]
		button.custom_minimum_size = Vector2(0, 28)
		button.disabled = not bool(offer.get("enabled", false))
		# What keeping and breaking it would do: coloured rows while it can be made,
		# the same words under the reason while it cannot.
		var preview: Array = offer.get("effects_preview", [])
		var words := PackedStringArray([String(offer.get("reason", ""))])
		if button.disabled:
			words.append_array(PackedStringArray(preview.map(func(r: Dictionary) -> String: return String(r["text"]))))
		EffectTooltip.attach(button, String(offer.get("label", "")), "\n".join(words).strip_edges(), preview)
		var offer_id := String(offer.get("id", ""))
		button.pressed.connect(func(): action_requested.emit("promise", {"counterpart_id": id, "offer_id": offer_id}))
		buttons.add_child(button)
		# Fitted once in the tree, where the game font is known.
		button.ready.connect(func() -> void: CellFit.fit(button), CONNECT_ONE_SHOT)
	card.add_child(buttons)
	if row.get("favours") is Dictionary:
		card.add_child(_favour_row(String(row.get("wing_id", "")), row["favours"]))
	return outer


## L3: where you stand with this bloc, and the two favour moves on the pending
## government bill. One line of one height on every bloc card; the refusals are
## the engine's own.
func _favour_row(wing_id: String, favours: Dictionary) -> Control:
	var line := HBoxContainer.new()
	line.name = "Favours"
	line.add_theme_constant_override("separation", 8)
	var where := _sentence_line("FavourState", favour_state(favours), true)
	where.tooltip_text = favour_why(favours)
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(where)
	var ask: Dictionary = favours.get("ask", {})
	var owed: Variant = favours.get("owed_to_you")
	# While a government is being formed the engine refuses every move.
	var forming := not (_model.get("formation", {}) as Dictionary).is_empty()
	var why := "They owe you nothing."
	if owed is Dictionary:
		if owed.get("called_in", false):
			why = "Already called in on this bill."
		elif String(owed.get("reason_if_not", "")) != "":
			why = String(owed["reason_if_not"])
		else:
			# With no bill up, the ask's refusal is the engine's "no bill" line.
			why = "" if _bill_pending else String(ask.get("reason", ""))
	var ask_why := "" if ask.get("enabled", false) else String(ask.get("reason", ""))
	if forming:
		why = "Choose a government first."
		ask_why = why
	line.add_child(_favour_button("CallInButton", "Call in favour", why, String(favours.get("call_in_label", "")), "favour_call_in", wing_id))
	line.add_child(_favour_button("AskButton", String(ask.get("label", "Ask for a favour")), ask_why,
		"They lean towards the bill, but you owe them, so their loyalty falls %.1f points a month until you repay it.\nIf it is still unpaid after %d months, the favour is broken and their loyalty drops %.0f points more." % [Favours.UNPAID_COST * 100.0, Favours.UNPAID_MONTHS, Favours.BROKEN_COST * 100.0],
		"favour_ask", wing_id))
	return line


## Disabled with `why` when there is one, else hovering `hint`.
func _favour_button(node_name: String, text: String, why: String, hint: String, kind: String, wing_id: String) -> CellButton:
	var button := CellButton.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = Vector2(0, 28)
	button.disabled = why != ""
	button.tooltip_text = why if why != "" else hint
	button.pressed.connect(func(): action_requested.emit(kind, {"wing_id": wing_id}))
	button.ready.connect(func() -> void: CellFit.fit(button), CONNECT_ONE_SHOT)
	return button


## "They owe you since March 1993 · You owe them since May 1993, for this bill".
static func favour_state(favours: Dictionary) -> String:
	var parts := PackedStringArray()
	for spec in [["owed_to_you", ", called in on this bill"], ["you_owe", ", for this bill"]]:
		var item: Variant = favours.get(spec[0])
		if item is Dictionary:
			parts.append("%s since %s%s" % [item.get("heading", ""), item.get("since", ""), spec[1] if item.get("called_in", false) else ""])
	return "No favour owed." if parts.is_empty() else " · ".join(parts)


## The hover on that line: how each favour came about, and what is left to repay.
static func favour_why(favours: Dictionary) -> String:
	var lines := PackedStringArray()
	for key in ["owed_to_you", "you_owe"]:
		var item: Variant = favours.get(key)
		if item is Dictionary:
			var months := int(item.get("months_left", -1))
			var left := " %d month%s left to repay." % [months, "" if months == 1 else "s"] if months >= 0 else ""
			lines.append("%s: %s%s" % [item.get("heading", ""), item.get("reason", ""), left])
	return "No favour owed." if lines.is_empty() else "\n".join(lines)


## The party's own colour for a face, from the snapshot's faction rows.
static func party_colour(factions: Array, faction_id: String) -> Color:
	for f: Dictionary in factions:
		if String(f.get("id", "")) == faction_id and String(f.get("color", "")) != "":
			return Color(String(f["color"]))
	return UiPalette.TEXT_DIM


## What passed between you and a bloc's leader, newest first (L1's memory rows,
## L2): the label and its month, a kept promise or a favour given inked good, a
## broken promise, a refusal or a withdrawal inked bad.
static func dealing_rows(memory: Array) -> Array:
	var out: Array = []
	for m: Dictionary in memory.slice(0, MAX_DEALINGS):
		var kind := String(m.get("kind", ""))
		var tone := 1 if kind in ["kept", "gave"] else (-1 if kind in ["broke", "refused", "withdrew"] else 0)
		var day := String(m.get("day", ""))
		var text := CauseList._fit(String(m.get("label", "")), TextBudget.CAUSE_LABEL).rpad(TextBudget.CAUSE_LABEL)
		out.append({"text": (text + CauseList.GAP + (CauseList.date_text(day) if day != "" else "")).rstrip(" "), "tone": tone})
	return out


## "Led by Mara Veska", then the stance on its own line (a stance
## runs to 82 characters and is the point of the line), for a bloc whose row
## carries its leader (L2); "" for a party's negotiator.
static func lead_line(row: Dictionary) -> String:
	var leader: Variant = row.get("leader", {})
	if not (leader is Dictionary) or String((leader as Dictionary).get("stance", "")) == "":
		return ""
	return "Led by %s\n%s" % [String((leader as Dictionary).get("name", row.get("name", ""))), String(leader["stance"])]


## The engine's promise kinds as the verbs on their buttons.
static func offer_verb(kind: String) -> String:
	match kind:
		"law":
			return "Promise the law"
		"campaign":
			return "Promise to campaign"
		"budget":
			return "Promise the funding"
		"representation":
			return "Promise a minister"
	return "Make an offer"


## "Wary · loyalty 42% · 57 seats": how they feel about you, in a word and a
## figure, and what their support is worth.
static func person_mood(row: Dictionary, seats: int) -> String:
	var loyalty := float(row.get("loyalty", 0.0))
	var word := "loyal" if loyalty >= 0.6 else ("open" if loyalty >= 0.4 else ("wary" if loyalty >= 0.2 else "hostile"))
	var text := "%s · loyalty %.0f%%" % [word.capitalize(), loyalty * 100.0]
	if seats >= 0:
		text += " · %d seats" % seats
	return text


## Seats behind a party's negotiator; -1 for a wing (its share is not split out).
func _seats(faction_id: String, wing_id: String) -> int:
	if wing_id != "":
		return -1
	for f: Dictionary in _factions:
		if String(f.get("id", "")) == faction_id:
			return int(f.get("seats", 0))
	return -1


static func _sentence_line(node_name: String, text: String, muted := false) -> Label:
	var label := Label.new()
	label.name = node_name
	label.text = text
	label.tooltip_text = text
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.clip_text = true
	if muted:
		label.theme_type_variation = &"Muted"
	_keep_case(label)
	return label


## Names and sentences keep their case (TerminalFrame's `keep_case`).
static func _keep_case(label: Label) -> void:
	label.set_meta("keep_case", true)

func _refresh_formation() -> void:
	_clear(_formation)
	var formation: Dictionary = _model.get("formation", {})
	if formation.is_empty():
		return
	_formation.add_child(_heading(String(formation.get("title", "Choose a government"))))
	_formation.add_child(_line("%s  Turnout %.1f%%." % [formation.get("count", ""), float(formation.get("turnout", 0.0)) * 100.0]))
	var options: Array = formation.get("options", [])
	if options.is_empty():
		_formation.add_child(_line("You cannot lead a majority. Go into opposition to carry on." if formation.get("leaving_office", false) else "You cannot lead a majority. Stay in opposition to carry on."))
	for option: Dictionary in options:
		var button := Button.new()
		button.name = "CoalitionOption"
		button.text = String(option.get("label", ""))
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		# The label is trimmed to fit; the whole offer is on hover.
		button.tooltip_text = button.text
		var ids: Array = option.get("faction_ids", []).duplicate()
		button.pressed.connect(func(): action_requested.emit("coalition", {"faction_ids": ids}))
		_formation.add_child(button)
		# Each pivotal partner's one demand, beside the offer (trail S2-9): what
		# joining costs you, before you choose.
		for demand: Dictionary in option.get("demands", []):
			var ask := Label.new()
			ask.name = "CoalitionDemand"
			ask.theme_type_variation = &"Muted"
			ask.text = "%s asks: %s" % [demand.get("party", ""), demand.get("text", "")]
			ask.tooltip_text = ask.text + ("" if String(demand.get("if_unmet", "")) == "" else "\n" + String(demand.get("if_unmet", "")))
			ask.clip_text = true
			ask.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			ask.mouse_filter = Control.MOUSE_FILTER_STOP
			ask.set_meta("keep_case", true)
			_formation.add_child(ask)
		# A partner that refuses says why, under the offer, which cannot be chosen.
		var refusals: Array = option.get("refusals", [])
		if not bool(option.get("willing", true)):
			button.disabled = true
			var why := Label.new()
			why.name = "CoalitionRefusal"
			why.theme_type_variation = &"Muted"
			why.text = " ".join(PackedStringArray(refusals))
			why.clip_text = true
			why.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			why.tooltip_text = "\n".join(PackedStringArray(refusals))
			why.mouse_filter = Control.MOUSE_FILTER_STOP
			button.tooltip_text = why.tooltip_text
			_formation.add_child(why)
	if bool(formation.get("can_decline", false)):
		var decline := Button.new()
		decline.name = "DeclineOffice"
		decline.text = "Go into opposition" if formation.get("leaving_office", false) else "Remain in opposition"
		decline.pressed.connect(func(): action_requested.emit("decline", {}))
		_formation.add_child(decline)
	elif String(formation.get("decline_reason", "")) != "":
		_formation.add_child(_line(String(formation.decline_reason)))

static func _clear(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

static func _line(value: String) -> Label:
	var label := Label.new()
	label.text = value
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return label

static func _heading(value: String) -> Label:
	var label := _line(value)
	label.theme_type_variation = &"Section"
	return label
