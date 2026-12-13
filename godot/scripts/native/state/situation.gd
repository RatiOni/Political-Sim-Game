class_name Situation
extends RefCounted


var event_id: String = ""
var arrived_turn: int = 0
var deadline_day_index: int = -1
var target_country_id: String = ""
## Who or what it is about (EventSubject): saved, and carried to its follow-ups.
var subject: Dictionary = {}


func to_dict() -> Dictionary:
	return {"event_id": event_id, "arrived_turn": arrived_turn,
		"deadline_day_index": deadline_day_index, "target_country_id": target_country_id, "subject": subject.duplicate(true)}


static func from_dict(data: Variant) -> Situation:
	if not (data is Dictionary):
		push_error("Situation.from_dict: expected a Dictionary, got %s" % [data])
		return null
	var s := Situation.new()
	s.event_id = String(data.get("event_id", ""))
	s.arrived_turn = int(data.get("arrived_turn", 0))
	s.deadline_day_index = int(data.get("deadline_day_index", -1))
	s.target_country_id = String(data.get("target_country_id", ""))
	var subject: Variant = data.get("subject", {})
	s.subject = (subject as Dictionary).duplicate(true) if subject is Dictionary else {}
	if s.event_id == "":
		push_error("Situation.from_dict: missing event_id")
		return null
	return s
