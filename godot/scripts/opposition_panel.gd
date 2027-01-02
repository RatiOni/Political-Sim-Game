extends PanelContainer

## A loyal bloc would refuse the courting and rally to the government (the row's `listens`).
const WOULD_REFUSE := "Would refuse you and rally to the government."
const CALL_HINTS := {"confidence": "Saved for the next confidence vote, which means no bill can use it.", "bill": "Spent when this bill is voted on."}

signal requested(action: String, argument: String)
signal close_requested

const PLEDGE_SLOTS := 3
const CLAIM_SLOTS := 3
const NO_CLAIM := "No claim yet"
const RESPONSE_BUTTONS := {"support": "SupportButton", "oppose": "OpposeButton", "amend": "AmendButton"}
const NO_BILL := "No government bill is before parliament."
## The desk opens on the platform.
const EMPTY_SLOT := "No pledge yet"

var _pledge_ids: Array[String] = ["", "", ""]


func _ready() -> void:
	find_child("CloseOppositionButton").pressed.connect(func() -> void: close_requested.emit())
	for response in RESPONSE_BUTTONS:
		_button(RESPONSE_BUTTONS[response]).pressed.connect(func() -> void: requested.emit("respond", response))
	for slot in range(1, PLEDGE_SLOTS + 1):
		_button("CampaignButton%d" % slot).pressed.connect(func() -> void: requested.emit("campaign", _pledge_ids[slot - 1]))
		_button("DropButton%d" % slot).pressed.connect(func() -> void: requested.emit("drop", _pledge_ids[slot - 1]))
	_button("AddPledgeButton").pressed.connect(func() -> void: requested.emit("pledge", _selected_id("PledgeChoice")))
	_button("AppointShadowButton").pressed.connect(func() -> void: requested.emit("shadow", _selected_id("ShadowChoice")))
	for pair in [["CourtButton", "court"], ["CallConfidenceButton", "call_confidence"], ["CallBillButton", "call_bill"]]:
		_button(pair[0]).pressed.connect(func() -> void: requested.emit(pair[1], _selected_id("CourtChoice")))
	_choice("PledgeChoice").item_selected.connect(func(_i: int) -> void: _sync_choice_buttons())
	_choice("ShadowChoice").item_selected.connect(func(_i: int) -> void: _sync_choice_buttons())
	_choice("CourtChoice").item_selected.connect(func(_i: int) -> void: _sync_court())


## `factions` is the snapshot's list: it names the party of each government bloc.
## `digest` is this month's, for the government's move on one of your claims.
func show_model(model: Dictionary, factions: Array = [], digest: Array = []) -> void:
	_label("Standing").theme_type_variation = &"Headline"
	_label("Standing").text = "Your credibility is %d%%, worth %+.1f points at the next election." % [
		roundi(float(model.get("credibility", 0.5)) * 100.0), float(model.get("electoral_edge", 0.0)) * 100.0]
	_show_bill(model.get("government_bill"))
	_show_pledges(model.get("pledges", []))
	_show_claims(model.get("claims", []))
	var counter := counter_line(digest)
	_label("CounterLine").text = counter
	_label("CounterLine").tooltip_text = counter
	_fill_choice("PledgeChoice", model.get("pledge_options", []), "id",
		func(row: Dictionary) -> String: return "%s  · %.0f PC" % [row["name"], float(row["cost"])])
	_fill_choice("ShadowChoice", model.get("portfolios", []), "portfolio",
		func(row: Dictionary) -> String: return "Shadow %s  · %.0f PC" % [row["portfolio"], float(row["cost"])])
	var lines: Array[String] = []
	for row in model.get("portfolios", []):
		lines.append("%s — %s" % [row["portfolio"], row["holder"] if String(row["holder"]) != "" else "vacant"])
	_label("ShadowList").text = "\n".join(lines)
	var parties := {}
	for f in factions:
		parties[String(f["id"])] = String(f["short_name"])
	_fill_choice("CourtChoice", model.get("court", []), "wing_id",
		func(row: Dictionary) -> String: return "%s  · %s" % [row["name"], parties.get(String(row["party_id"]), "")])
	_sync_choice_buttons()
	_sync_court()


func set_status(text: String) -> void:
	_label("OppositionStatus").text = text


func _show_bill(bill: Variant) -> void:
	if not (bill is Dictionary):
		_label("BillName").text = NO_BILL
		for response in RESPONSE_BUTTONS:
			_set_button(RESPONSE_BUTTONS[response], false, NO_BILL)
		return
	var declared := String(bill.get("response", ""))
	_label("BillName").text = "%s%s" % [bill["name"], "" if declared == "" else "  — you chose to %s" % declared]
	for row in bill.get("responses", []):
		_set_button(RESPONSE_BUTTONS[row["response"]], bool(row["eligible"]), String(row["disabled_reason"]))
		var answer := _button(RESPONSE_BUTTONS[row["response"]])
		EffectTooltip.attach(answer, answer.text, answer.tooltip_text, row.get("effects_preview", []))


func _show_pledges(pledges: Array) -> void:
	for slot in range(PLEDGE_SLOTS):
		var row: Dictionary = pledges[slot] if slot < pledges.size() else {}
		_pledge_ids[slot] = String(row.get("bill_id", ""))
		var number := slot + 1
		var name_label := _label("PledgeName%d" % number)
		name_label.theme_type_variation = &"Muted" if row.is_empty() else &""
		if row.is_empty():
			name_label.text = EMPTY_SLOT
			_set_button("CampaignButton%d" % number, false, "An empty place in the platform.")
			_set_button("DropButton%d" % number, false, "An empty place in the platform.")
			_preview("CampaignButton%d" % number, [])
			_preview("DropButton%d" % number, [])
			continue
		var cooldown := int(row.get("cooldown", 0))
		_label("PledgeName%d" % number).text = "%s  · %s, %d campaign%s" % [row["name"], row["status"],
			int(row["campaigns"]), "" if int(row["campaigns"]) == 1 else "s"]
		_set_button("CampaignButton%d" % number, cooldown == 0,
			"" if cooldown == 0 else "Rests for %d more month%s." % [cooldown, "" if cooldown == 1 else "s"])
		_set_button("DropButton%d" % number, true, "")
		_preview("CampaignButton%d" % number, row.get("campaign_preview", []))
		_preview("DropButton%d" % number, row.get("drop_preview", []))


## The button's hover shows what the click will change, from the engine's rows.
func _preview(name: String, rows: Array) -> void:
	var button := _button(name)
	EffectTooltip.attach(button, button.text, button.tooltip_text, rows)


## The issues you have made yours, the engine's heaviest first. The bar is how
## far the claim is built (0 to 1); the tooltip adds how strong the problem is now.
func _show_claims(claims: Array) -> void:
	for slot in range(CLAIM_SLOTS):
		var number := slot + 1
		var row: Dictionary = claims[slot] if slot < claims.size() else {}
		var name_label := _label("ClaimName%d" % number)
		var bar: StatBar = find_child("ClaimBar%d" % number)
		name_label.theme_type_variation = &"Muted" if row.is_empty() else &""
		if row.is_empty():
			name_label.text = NO_CLAIM
			name_label.tooltip_text = ""
			bar.set_figure("", "")
			bar.tooltip_text = ""
			continue
		var built := float(row["weight"])
		var tip := "Built up to %d%%. The problem is %d%% strong now, and the claim counts for less as it eases.\nIt fades each month, and campaigning on it again rebuilds it." % [
			roundi(built * 100.0), roundi(float(row["salience"]) * 100.0)]
		name_label.text = String(row["label"])
		name_label.tooltip_text = "%s\n%s" % [row["label"], tip]
		bar.subject = String(row["signal"])
		bar.set_meter("", built, "%d%%" % roundi(built * 100.0), UiPalette.GOLD)
		bar.tooltip_text = tip


## The government's move on one of your claims this month, in the engine's
## words, or "" when it made none.
static func counter_line(digest: Array) -> String:
	var ends := OppositionSim.words("claims.counter").split("{issue}")
	for line in digest:
		if String(line).begins_with(ends[0]) and String(line).ends_with(ends[ends.size() - 1]):
			return String(line)
	return ""


func _fill_choice(name: String, rows: Array, id_key: String, label: Callable) -> void:
	var choice := _choice(name)
	var keep := _selected_id(name)
	choice.clear()
	for row in rows:
		choice.add_item(label.call(row))
		var index := choice.item_count - 1
		choice.set_item_metadata(index, {"id": String(row[id_key]), "eligible": bool(row["eligible"]),
			"reason": String(row["disabled_reason"]), "label": label.call(row), "effects_preview": row.get("effects_preview", []), "row": row})
		if String(row[id_key]) == keep:
			choice.select(index)
	if choice.selected < 0 and choice.item_count > 0:
		choice.select(0)


func _sync_choice_buttons() -> void:
	for pair in [["PledgeChoice", "AddPledgeButton"], ["ShadowChoice", "AppointShadowButton"]]:
		var choice := _choice(pair[0])
		var meta: Variant = choice.get_item_metadata(choice.selected) if choice.selected >= 0 else null
		var ok: bool = meta is Dictionary and bool(meta["eligible"])
		_set_button(pair[1], ok, "" if ok or not (meta is Dictionary) else String(meta["reason"]))
		if meta is Dictionary:
			EffectTooltip.attach(_button(pair[1]), String(meta.get("label", meta.get("name", ""))), _button(pair[1]).tooltip_text, meta.get("effects_preview", []))


## The chosen government bloc: court it, see where it stands, call in its favour.
func _sync_court() -> void:
	var choice := _choice("CourtChoice")
	var meta: Variant = choice.get_item_metadata(choice.selected) if choice.selected >= 0 else null
	var row: Dictionary = meta["row"] if meta is Dictionary else {}
	_button("CourtButton").text = "Court" if row.is_empty() else "Court  · %.0f PC" % float(row["cost"])
	_set_button("CourtButton", bool(row.get("eligible", false)), WOULD_REFUSE if _would_refuse(row) else String(row.get("disabled_reason", "")))
	var state_line := court_state(row)
	_label("CourtState").text = state_line
	_label("CourtState").tooltip_text = state_line  # a narrow desk trims it
	var calls: Dictionary = row.get("call_in", {})
	for pair in [["CallConfidenceButton", "confidence"], ["CallBillButton", "bill"]]:
		var reason := String(calls.get(pair[1], ""))
		# A favour is spent once, so an open button says on what before the click.
		var held: String = reason if reason != "" or not calls.has(pair[1]) else CALL_HINTS[pair[1]]
		_set_button(pair[0], calls.has(pair[1]) and reason == "", held)


## What this bloc will do and what it owes, from the engine's row.
static func court_state(row: Dictionary) -> String:
	if row.is_empty():
		return ""
	var parts: Array[String] = []
	# First, so a narrow desk never trims it: said before the capital is spent.
	if _would_refuse(row):
		parts.append(WOULD_REFUSE)
	if bool(row.get("defects", false)):
		parts.append("Will vote against the government on a confidence vote.")
	var called := String(row.get("called_on", ""))
	match String(row.get("favour", "")):
		"owed":
			if called == "":
				parts.append("Owes you a favour.")
			else:
				parts.append("Favour called in on the %s." % ("next confidence vote" if called == "confidence" else "government bill"))
		"spent":
			parts.append("Their favour is spent.")
		_:
			parts.append("Owes you no favour.")
	return "  ".join(parts)


static func _would_refuse(row: Dictionary) -> bool:
	return bool(row.get("eligible", false)) and not bool(row.get("listens", true))


func _selected_id(name: String) -> String:
	var choice := _choice(name)
	if choice.selected < 0:
		return ""
	var meta: Variant = choice.get_item_metadata(choice.selected)
	return String(meta["id"]) if meta is Dictionary else ""


func _set_button(name: String, enabled: bool, reason: String) -> void:
	var button := _button(name)
	button.disabled = not enabled
	button.tooltip_text = reason


func _button(name: String) -> Button:
	return find_child(name) as Button


func _label(name: String) -> Label:
	return find_child(name) as Label


func _choice(name: String) -> OptionButton:
	return find_child(name) as OptionButton
