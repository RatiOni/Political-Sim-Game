class_name LegislationDeskController
extends RefCounted

## The legislation desk (U2): wires the scene's LegislationPanel and its
## LegislationExtras to the game and draws them from the snapshot. The app
## keeps when the desk is open, the repeal and confidence calls (shared with
## the opposition desk) and the extras' other signals.

var selected_bill_id := ""
var selected_clauses: Array = []
var preview: Dictionary = {}

var _app: Node
var _panel: Control
var _extras: LegislationExtras


func _init(app: Node, panel: Control, extras: LegislationExtras) -> void:
	_app = app
	_panel = panel
	_extras = extras


func build() -> void:
	_panel.find_child("BillBody").add_child(_extras)
	# Item 2: every effect in its colour, good green and bad red (EffectText, monospace like the other lists).
	var old: Label = _panel.find_child("BillEffects")
	var effects := EffectText.new()
	effects.name = "BillEffects"
	effects.fit_content = true
	effects.separator = "\n"  # one effect per line, in sentence case (typography ruling, 14 Nov)
	effects.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	effects.add_theme_color_override("default_color", UiPalette.TEXT_DIM)
	old.replace_by(effects)
	old.free()
	_build_bill_sections()
	# U6: the bill's prose follows the reading size, inside the bill scroll.
	ReadingText.mark(_panel.find_child("BillDescription"))
	_extras.clauses_changed.connect(_on_clauses_changed)
	_panel.find_child("BillChoice").item_selected.connect(_on_bill_choice_selected)
	_panel.find_child("ProposeBillButton").pressed.connect(propose)
	_panel.find_child("VoteBillButton").pressed.connect(call_vote)
	_panel.find_child("WithdrawBillButton").pressed.connect(withdraw)
	_panel.find_child("LobbyButton").pressed.connect(lobby)
	_panel.find_child("LobbyChoice").item_selected.connect(_on_lobby_selected)


func set_status(message: String) -> void:
	# One elided line, so a long message never pushes the desk; the hover has it whole.
	var status: Label = _panel.find_child("LegislationStatus")
	status.text = message
	status.tooltip_text = message
	status.mouse_filter = Control.MOUSE_FILTER_PASS


func refresh(snapshot: Dictionary) -> void:
	var model: Dictionary = snapshot.get("legislation", {})
	var choice: OptionButton = _panel.find_child("BillChoice")
	choice.clear()
	if not model.get("ok", false):
		choice.disabled = true
		set_status(str(model.get("error", "Legislation is unavailable.")))
		_apply_actions(snapshot, {})
		return
	var pending: Variant = model.get("pending")
	if pending is Dictionary:
		selected_bill_id = str(pending.get("id", ""))
	var selected_index := 0
	# A law in force lives under "On the books" with its repeal, not among
	# the bills: offering it again only to refuse it was the confusion.
	var enacted_ids := {}
	for law in model.get("enacted", []):
		enacted_ids[str(law.get("id", ""))] = true
	var first_bill := -1
	var selected_found := false
	for bill in model.get("bills", []):
		if enacted_ids.has(str(bill.get("id", ""))):
			continue
		var index := choice.item_count
		choice.add_item(str(bill.get("name", bill.get("id", "Bill"))))
		choice.set_item_metadata(index, bill)
		var eligible := bool(bill.get("eligible", false))
		choice.set_item_disabled(index, not eligible)
		if eligible and first_bill < 0:
			first_bill = index
		if str(bill.get("id", "")) == selected_bill_id:
			selected_index = index
			selected_found = eligible or pending is Dictionary
	if not selected_found and first_bill >= 0:
		selected_index = first_bill
	choice.disabled = choice.item_count == 0 or model.get("pending") is Dictionary
	if choice.item_count > 0:
		choice.select(selected_index)
		if pending is Dictionary and model.get("pending_preview") is Dictionary:
			var selected_bill: Dictionary = choice.get_item_metadata(selected_index)
			_name_bill(selected_bill)
			_panel.find_child("BillDescription").text = str(selected_bill.get("description", ""))
			preview = model["pending_preview"].duplicate(true)
			_display_preview(preview)
		else:
			_on_bill_selected(selected_index)
	var lobby_choice: OptionButton = _panel.find_child("LobbyChoice")
	var keep_bill_lobby: String = _app._selected_id(lobby_choice)
	lobby_choice.clear()
	var first_eligible := -1
	for faction in model.get("lobby_factions", []):
		var index := lobby_choice.item_count
		lobby_choice.add_item("%s — %.0f PC" % [faction.get("name", "Faction"), faction.get("cost", 0.0)])
		lobby_choice.set_item_metadata(index, faction)
		var eligible := bool(faction.get("eligible", false))
		lobby_choice.set_item_disabled(index, not eligible)
		if first_eligible < 0 and eligible:
			first_eligible = index
	if lobby_choice.item_count > 0 and not _app._reselect(lobby_choice, keep_bill_lobby):
		lobby_choice.select(first_eligible if first_eligible >= 0 else 0)
	var enacted_names: Array[String] = []
	for law in model.get("enacted", []):
		enacted_names.append(str(law.get("name", law.get("id", "Law"))))
	_panel.find_child("ActiveLaws").text = "Enacted / %s" % ", ".join(enacted_names) if not enacted_names.is_empty() else "No laws enacted during this campaign."
	_apply_actions(snapshot, model.get("actions", {}))
	_update_lobby_control()
	_extras.show_repeal(model.get("repeal", []))
	_extras.confidence.show_model(snapshot.get("confidence", {}), _app._in_government())
	_show_clauses(model)
	if pending is Dictionary:
		set_status("%s is before parliament." % pending.get("name", "The bill"))


func propose() -> void:
	var result: Dictionary = _app._game.propose_law(selected_bill_id, selected_clauses)
	if result.get("ok", false):
		selected_clauses.clear()
	_app._flush_snapshot()
	set_status(str(result.get("message", "Proposal refused: %s" % result.get("error", "Unknown error"))))
	_app._sfx_result(result)


func lobby() -> void:
	var choice: OptionButton = _panel.find_child("LobbyChoice")
	if choice.selected < 0:
		return
	var faction: Variant = choice.get_item_metadata(choice.selected)
	if faction is Dictionary:
		var result: Dictionary = _app._game.lobby_law(str(faction.get("id", "")))
		_app._flush_snapshot()
		set_status(str(result.get("message", "Lobbying refused: %s" % result.get("error", "Unknown error"))))
		_app._sfx_result(result)


func call_vote() -> void:
	if _panel.find_child("VoteBillButton").disabled:
		return
	var result: Dictionary = _app._game.call_law_vote()
	_app._flush_snapshot()
	if result.get("ok", false):
		announce_vote(result)
		return
	set_status("Vote refused: %s" % result.get("error", "Unknown error"))
	_app._sfx_result(result, true)


## A vote decided by hand or by the clock: the desk and the guide hear it, and
## unless Options has votes quiet, so do the header and the player. `also` ends
## the notice's sentence with what else the day brought.
func announce_vote(result: Dictionary, aloud := true, also := "") -> void:
	var passed := bool(result.get("passed", false))
	set_status("Law enacted — now in force, listed under On the books" if passed else "Bill defeated")
	_app.ui_event.emit("bill_voted", "")
	if not aloud:
		return
	_app._notice.say(("Law enacted" if passed else "Bill defeated") + also, not passed, "ENACTED" if passed else "DEFEATED")
	_app._sfx_result(result, true)


func withdraw() -> void:
	var result: Dictionary = _app._game.withdraw_law()
	_app._flush_snapshot()
	set_status(str(result.get("message", "Withdrawal refused: %s" % result.get("error", "Unknown error"))))
	_app._sfx_result(result)


func _on_bill_choice_selected(index: int) -> void:
	_app._sfx_cue("selection")
	_on_bill_selected(index)


## A Find result: an open bill is picked in the choice, one that cannot be tabled
## says why, and a law in force is shown on its row on the books.
func show_law(id: String) -> void:
	var choice: OptionButton = _panel.find_child("BillChoice")
	for index in choice.item_count:
		var bill: Dictionary = choice.get_item_metadata(index)
		if str(bill.get("id", "")) != id:
			continue
		if choice.disabled:
			return  # a tabled bill holds the desk
		if choice.is_item_disabled(index):
			set_status("%s: %s" % [bill.get("name", id), bill.get("disabled_reason", "")])
			return
		choice.select(index)
		_on_bill_selected(index)
		return
	var row: Control = _panel.find_child("Repeal_%s" % id, true, false)
	if row != null:
		row.grab_focus()
		await row.get_tree().process_frame  # rows are laid out at the end of the frame
		(_panel.find_child("BillScroll") as ScrollContainer).ensure_control_visible(row)


func _on_bill_selected(index: int) -> void:
	var choice: OptionButton = _panel.find_child("BillChoice")
	if index < 0 or index >= choice.item_count:
		return
	var bill: Variant = choice.get_item_metadata(index)
	if not (bill is Dictionary):
		return
	if str(bill.get("id", "")) != selected_bill_id:
		selected_clauses.clear()
	selected_bill_id = str(bill.get("id", ""))
	_show_clauses(_app.snapshot.get("legislation", {}))
	_name_bill(bill)
	_panel.find_child("BillDescription").text = str(bill.get("description", ""))
	var result: Dictionary = _app._game.preview_bill(selected_bill_id, selected_clauses)
	if not result.get("ok", false):
		preview.clear()
		set_status(str(result.get("error", "This bill cannot be previewed.")))
		return
	preview = result.get("preview", {}).duplicate(true)
	_display_preview(preview)


## The bill's name leads the desk in the selector; this label keeps it for readers of the tree.
func _name_bill(bill: Dictionary) -> void:
	var title: Label = _panel.find_child("BillTitle")
	title.text = str(bill.get("name", "Bill"))


func _display_preview(shown: Dictionary) -> void:
	# "CONSEQUENCES" in capitals like the desk's other headings; each effect on its line, in sentence case.
	var parts := toned_effects(shown, _app.snapshot.get("legislation", {}))
	if parts.is_empty():
		parts = [{"text": "No immediate quantified effect.", "tone": 0}]
	(_panel.find_child("BillEffects") as EffectText).show_effects("CONSEQUENCES\n", parts)
	var passes := bool(shown.get("passed", false))
	var projection: Label = _panel.find_child("BillProjection")
	projection.theme_type_variation = &"Headline"
	projection.add_theme_font_size_override("font_size", 19 if _app._is_compact() else 24)
	projection.add_theme_color_override("font_color", UiPalette.GOOD if passes else UiPalette.BAD)
	projection.text = "%s: %s for, %s against, %s needed" % ["Likely to pass" if passes else "Likely to fail", shown.get("votes_for", 0), shown.get("votes_against", 0), shown.get("threshold", 0)]
	_panel.find_child("ProposeBillButton").text = "Table — %.0f PC" % shown.get("political_capital_cost", 0.0)
	_fill_bill_sections(shown)
	_show_record_rule()


## Tabling opens a record: the Table button says how Records will judge the law.
func _show_record_rule() -> void:
	var button: Button = _panel.find_child("ProposeBillButton")
	EffectTooltip.attach(button, "", button.tooltip_text, [preview["record_rule"]] if preview.has("record_rule") else [])


## A previewed bill's effects as the engine's toned rows {text, tone}: the
## bill's own, then each clause it carries (clause effects add to the bill's).
static func toned_effects(shown: Dictionary, legislation: Dictionary) -> Array:
	var law: Dictionary = shown.get("bill", {})
	var out: Array = []
	for row in legislation.get("bills", []):
		if String(row.get("id", "")) == String(law.get("id", "")):
			out.append_array(row.get("effects_preview", []))
	for id in law.get("clause_ids", []):
		for clause in legislation.get("clauses", []):
			if String(clause.get("id", "")) == String(id):
				out.append_array(clause.get("effects_preview", []))
	return out


func _apply_actions(snapshot: Dictionary, actions: Dictionary) -> void:
	for pair in [["ProposeBillButton", "propose"], ["VoteBillButton", "vote"], ["WithdrawBillButton", "withdraw"]]:
		var button: Button = _panel.find_child(pair[0])
		var action: Dictionary = actions.get(pair[1], {})
		button.disabled = not bool(action.get("eligible", false))
		button.tooltip_text = str(action.get("disabled_reason", ""))
	_show_record_rule()
	# A dated vote is a wait, not a refusal.
	var pending: Variant = snapshot.get("legislation", {}).get("pending")
	var date := str(pending.get("vote_date_text", "")) if pending is Dictionary else ""
	_panel.find_child("VoteBillButton").text = "Vote on %s" % date if date != "" else "Call vote"


func _on_lobby_selected(index: int) -> void:
	_app._sfx_cue("selection")
	_update_lobby_control(index)


func _update_lobby_control(_index: int = -1) -> void:
	var choice: OptionButton = _panel.find_child("LobbyChoice")
	var button: Button = _panel.find_child("LobbyButton")
	if choice.item_count == 0 or choice.selected < 0:
		choice.disabled = true
		button.disabled = true
		return
	var faction: Variant = choice.get_item_metadata(choice.selected)
	var eligible := faction is Dictionary and bool(faction.get("eligible", false))
	choice.disabled = false
	button.disabled = not eligible
	button.tooltip_text = "" if eligible else str(faction.get("disabled_reason", ""))


## The selected bill's fitting clauses; a tabled bill shows its own, locked.
func _show_clauses(model: Dictionary) -> void:
	var pending: Variant = model.get("pending")
	var locked := pending is Dictionary
	var bill_id := str(pending.get("id", "")) if locked else selected_bill_id
	var chosen: Array = pending.get("clause_ids", []) if locked else selected_clauses
	for bill in model.get("bills", []):
		if str(bill.get("id", "")) == bill_id:
			# The bill dropdown hovers the chosen bill's effects.
			EffectTooltip.attach(_panel.find_child("BillChoice"), str(bill.get("name", "")), str(bill.get("description", "")), (bill.get("effects_preview", []) as Array) + LegislationExtras.delivery_rows(bill.get("delivery", [])))
			_extras.show_clauses(bill, model.get("clauses", []), int(model.get("max_clauses", 3)), chosen, locked)
			return
	_extras.show_clauses({}, [], 0, [], true)


func _on_clauses_changed(ids: Array) -> void:
	selected_clauses = ids
	var result: Dictionary = _app._game.preview_bill(selected_bill_id, selected_clauses)
	if result.get("ok", false):
		preview = result.get("preview", {}).duplicate(true)
		_display_preview(preview)
	else:
		set_status(str(result.get("error", "")))


## The bill in decision order: what it does, who gets it
## and when, what it costs, who votes for it; the raw effect list folds behind
## "Details". Built once; the order is the same at every size.
func _build_bill_sections() -> void:
	var body: Container = _panel.find_child("BillBody")
	# Three one-line rows (Covers, Gets it, When), each trimmed, whole on hover:
	# wrapped, they pushed the cost below the fold at 720.
	var gets := VBoxContainer.new()
	gets.name = "BillGetsIt"
	gets.add_theme_constant_override("separation", 0)
	for i in 3:
		var line := Label.new()
		line.name = "GetsLine%d" % i
		line.set_meta("keep_case", true)
		line.clip_text = true
		line.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		line.mouse_filter = Control.MOUSE_FILTER_STOP
		line.add_theme_color_override("font_color", UiPalette.TEXT_DIM)  # the detail under the name and the verdict
		gets.add_child(line)
	var cost := Label.new()
	cost.name = "BillCost"
	cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var details := CellToggle.new()
	details.name = "BillDetailsToggle"
	details.text = "Details: every effect, by figure and party"
	details.custom_minimum_size = Vector2(0, 28)
	details.toggled.connect(func(on: bool) -> void: (body.find_child("BillEffects") as Control).visible = on)
	for node in [gets, cost, details]:
		body.add_child(node)
	var order := ["BillTitle", "BillDescription", "BillGetsIt", "BillCost", "BillProjection", "BillDetailsToggle", "BillEffects"]
	for i in order.size():
		body.move_child(body.find_child(order[i], false, false), i)
	(body.find_child("BillEffects") as Control).visible = false


func _fill_bill_sections(shown: Dictionary) -> void:
	var body: Node = _panel.find_child("BillBody")
	var bill: Dictionary = {}
	for row in _app.snapshot.get("legislation", {}).get("bills", []):
		if String(row.get("id", "")) == selected_bill_id:
			bill = row
	var gets: Control = body.find_child("BillGetsIt", false, false)
	var delivery: Array = bill.get("delivery", [])
	for i in 3:
		var line: Label = gets.get_child(i)
		line.text = "%s: %s" % [delivery[i]["label"], delivery[i]["text"]] if i < delivery.size() else ""
		line.tooltip_text = line.text
	# Who a law covers is the longest line: with room it has two.
	var covers: Label = gets.get_child(0)
	covers.autowrap_mode = TextServer.AUTOWRAP_OFF if _app._is_compact() else TextServer.AUTOWRAP_WORD_SMART
	covers.clip_text = _app._is_compact()  # a wrapped label that clips has no height of its own
	covers.max_lines_visible = -1 if _app._is_compact() else 2
	gets.visible = not delivery.is_empty()
	(body.find_child("BillCost", false, false) as Label).text = cost_text(shown)


## "To table it: 10 political capital. Spending +120 M a year." Money read
## from the preview's own effect rows; nothing is restated by hand.
static func cost_text(shown: Dictionary) -> String:
	var parts := PackedStringArray(["To table it: %.0f political capital." % float(shown.get("political_capital_cost", 0.0))])
	for effect in shown.get("effects", []):
		if not effect is Dictionary:
			continue
		var key := String(effect.get("key", ""))
		var value := float(effect.get("value", 0.0))
		if key.begins_with("budget_expenditure"):
			parts.append("Spending %+.0f M a year." % value)
		elif key.begins_with("budget_revenue"):
			parts.append("Revenue %+.0f M a year." % value)
		elif key == "one_time_debt_pct_delta":
			parts.append("Debt %+.1f%% of GDP, once." % (value * 100.0))
	return " ".join(parts)
