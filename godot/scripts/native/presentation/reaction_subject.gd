class_name ReactionSubject
extends RefCounted
## Review S8: the subject a same-day reaction names. Every phrase is lower-case
## at the start, begins with "the" and is at most MAX characters;
## anything longer falls back to the generic phrase given.

const MAX := 40


static func phrase(name: String, fallback: String) -> String:
	var n := name.strip_edges()
	if n == "":
		return fallback
	if n.begins_with("The "):
		n = "t" + n.substr(1)
	elif not n.begins_with("the "):
		n = "the " + n
	return n if n.length() <= MAX else fallback


## "the repeal of the Land Act" (head "the repeal of") when it fits, else the fallback.
static func of(head: String, name: String, fallback: String) -> String:
	var inner := phrase(name, "")
	var whole := "%s %s" % [head, inner]
	return whole if inner != "" and whole.length() <= MAX else fallback


static func bill(bill_id: String, fallback: String) -> String:
	var law := LawActions.catalog_law(bill_id)
	return phrase(law.name if law != null else "", fallback)


static func pending(state: GameState, fallback: String) -> String:
	return phrase(state.pending_law.name if state != null and state.pending_law != null else "", fallback)


static func enacted(state: GameState, law_id: String) -> String:
	if state != null:
		for law in state.enacted_laws:
			if law.id == law_id:
				return of("the repeal of", law.name, "the repeal")
	return "the repeal"


static func situation(state: GameState, event_id: String) -> String:
	if state != null:
		for s in state.pending_situations:
			if s.event_id == event_id:
				var event := EventsSim.event_by_id(event_id)
				var title := EventsSim.worded(state, event, "title", s.target_country_id, s.subject)
				var whole := "the answer to \"%s\"" % title
				if title != "" and whole.length() <= MAX:
					return whole
	return "the answer to the crisis"


static func programme(content: Dictionary, program_id: String) -> String:
	var regional: Dictionary = content.get("catalogs", {}).get("regions_and_programs", {})
	var definition: Dictionary = regional.get("regional_programs", {}).get(program_id, {})
	return phrase(String(definition.get("name", "")), "the regional programme")
