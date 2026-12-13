class_name Guide
extends Node

## The director of the guided first year. Reads snapshots and UI events,
## keeps its record through NativeGame.update_guide, holds the app's clock
## while the offer, a scripted step or a briefing is up, and speaks through
## GuideCard. Guidance only: it never calls a player operation. Any failure
## to store its record turns it off for the session.

var app: Node
var game: Node
var card := GuideCard.new()
var _content: Dictionary = {}
var _record: Dictionary = {"mode": "off"}
var _events: Dictionary = {}
var _snapshot: Dictionary = {}
var _briefing := ""


func _ready() -> void:
	add_child(card)
	card.hide_card()
	card.continued.connect(_on_continue)
	card.skip_requested.connect(_on_skip)


## A new campaign gets the offer; a loaded one resumes its record, and a save
## without one stays off.
func start(snapshot: Dictionary, role: String, new_campaign: bool) -> void:
	_content = GuideRules.load_content()
	_events.clear()
	_briefing = ""
	_snapshot = snapshot
	var stored: Dictionary = snapshot.get("guide", {})
	if not stored.is_empty():
		_record = stored.duplicate(true)
	elif new_campaign and not _content.is_empty():
		_record = {"mode": "offered", "step": 0, "done": [], "seen": [], "role": role}
		_store()
	else:
		_record = {"mode": "off", "step": 0, "done": [], "seen": [], "role": role}
	_show()


## Silences the guide for this campaign (tests, and the confirmed skip).
func turn_off() -> void:
	_record["mode"] = "off"
	_briefing = ""
	_store()
	card.hide_card()


func mode() -> String:
	return String(_record.get("mode", "off"))


func holds_clock() -> bool:
	return card.is_showing() and (mode() in ["offered", "opening"] or _briefing != "")


func on_ui_event(kind: String, arg: String) -> void:
	_events[kind] = true
	if arg != "":
		_events["%s:%s" % [kind, arg]] = true
	_advance()


func on_snapshot(snapshot: Dictionary) -> void:
	_snapshot = snapshot
	_retire_stale_offer()
	_advance()


## An offer nobody answered goes once its first month is over.
func _retire_stale_offer() -> void:
	if mode() != "offered":
		return
	var date: Dictionary = _snapshot.get("date", {})
	var month := int(date.get("year", 0)) * 12 + int(date.get("month", 0))
	if month == 0:
		return
	if not _record.has("offered_on"):
		_record["offered_on"] = month
		_store()
	elif month > int(_record["offered_on"]):
		turn_off()


## The agenda as desk-rail rows (the Alerts shape), ticked items included.
func agenda_rows(snapshot: Dictionary) -> Array:
	if not mode() in ["opening", "year"]:
		return []
	var rows: Array = []
	var done: Array = _record.get("done", [])
	for item in _year().get("agenda", []):
		var finished := done.has(String(item["id"]))
		var due := String(item.get("due", ""))
		var note := "done" if finished else ("by %s" % _due_words(due) if due != "" else "this year")
		rows.append({"tag": "First year", "title": GuideRules.fill(String(item["text"]), snapshot),
			"due_text": note, "days_left": 9998 if finished else 9997,
			"event_id": "", "region_id": "", "desk": String(item.get("opens", ""))})
	return rows


func _due_words(date: String) -> String:
	var parts := date.split("-")
	return "%d %s %s" % [int(parts[2]), Press.MONTHS[clampi(int(parts[1]), 1, 12) - 1], parts[0]]


func _year() -> Dictionary:
	return _content.get(String(_record.get("role", "government")), {})


func _advance() -> void:
	if _content.is_empty() or mode() in ["off", "done", "offered"]:
		return
	if mode() == "opening":
		var steps: Array = _year().get("opening", [])
		while int(_record["step"]) < steps.size():
			var until := String(steps[int(_record["step"])]["until"])
			if until == "continue" or not GuideRules.holds(until, _snapshot, _events):
				break
			_record["step"] = int(_record["step"]) + 1
			_events.clear()
		if int(_record["step"]) >= steps.size():
			_record["mode"] = "year"
	if mode() == "year":
		for item in _year().get("agenda", []):
			if not (_record["done"] as Array).has(String(item["id"])) \
					and GuideRules.holds(String(item["done_when"]), _snapshot, _events):
				(_record["done"] as Array).append(String(item["id"]))
		if _briefing == "":
			for briefing in _year().get("briefings", []):
				if not (_record["seen"] as Array).has(String(briefing["id"])) \
						and GuideRules.holds(String(briefing["when"]), _snapshot, _events):
					_briefing = String(briefing["id"])
					break
	_store()
	_show()


func _show() -> void:
	var date := String(_snapshot.get("date", {}).get("text", ""))
	match mode():
		"offered":
			_label(true)
			card.show_step(date, String(_content.get("offer", "")), null, true)
			if bool(_setting("guide/completed_year", false)) or not bool(_setting("guide/default", true)):
				(card.find_child("GuideSkip", true, false) as Control).grab_focus.call_deferred()
			return
		"opening":
			_label(false)
			var step: Dictionary = _year()["opening"][int(_record["step"])]
			card.show_step(date, GuideRules.fill(String(step["text"]), _snapshot),
				_node(String(step["point_at"])), String(step["until"]) == "continue",
				"Step %d / %d" % [int(_record["step"]) + 1, (_year()["opening"] as Array).size()])
			return
	if _briefing != "":
		_label(false)
		for briefing in _year().get("briefings", []):
			if String(briefing["id"]) == _briefing:
				card.show_step(date, GuideRules.fill(String(briefing["text"]), _snapshot), null, true)
		return
	card.hide_card()


func _label(offer: bool) -> void:
	(card.find_child("GuideContinue", true, false) as Button).text = "Guide me" if offer else "Continue"
	(card.find_child("GuideSkip", true, false) as Button).text = "I know the job" if offer else "Skip the guide"


func _on_continue() -> void:
	match mode():
		"offered":
			_record["mode"] = "opening" if not (_year().get("opening", []) as Array).is_empty() else "year"
			_record["step"] = 0
			_events.clear()
		"opening":
			_record["step"] = int(_record["step"]) + 1
			_events.clear()
			if int(_record["step"]) >= (_year()["opening"] as Array).size():
				_record["mode"] = "year"
		_:
			if _briefing != "":
				(_record["seen"] as Array).append(_briefing)
				if _briefing == "year_end":
					_record["mode"] = "done"
					_set_setting("guide/completed_year", true)
					if app != null and app.has_method("_go_to_desk"):
						app._go_to_desk("records")
				_briefing = ""
	_store()
	_advance()
	_show()


func _on_skip() -> void:
	if mode() == "offered":
		_record["mode"] = "off"
		_store()
		card.hide_card()
		return
	var prompt := ConfirmPrompt.ask(app, "Skip the guide?",
		"Baran will not speak again this campaign. You can offer the guide to new campaigns in Options.",
		[["skip", "Skip the guide"], ["stay", "Keep the guide"]])
	var choice: String = await prompt.chosen
	if choice == "skip":
		_record["mode"] = "off"
		_briefing = ""
		_store()
		card.hide_card()


func _store() -> void:
	if game == null:
		return
	if not game.update_guide(_record).get("ok", false):
		push_warning("Guide: could not store its record; turning it off for this session.")
		_record["mode"] = "off"
		card.hide_card()


func _node(node_name: String) -> Control:
	return app.find_child(node_name, true, false) as Control if node_name != "" and app != null else null


func _setting(key: String, fallback: Variant) -> Variant:
	var settings := get_node_or_null("/root/Settings")
	return settings.get_value(key) if settings != null else fallback


func _set_setting(key: String, value: Variant) -> void:
	var settings := get_node_or_null("/root/Settings")
	if settings != null:
		settings.set_value(key, value)
