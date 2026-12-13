extends SceneTree

## The player may lead any party, so text the player reads
## never casts a named party as the opposition, and the minister news lines use
## only the fields CabinetActions passes: minister, party and portfolio.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NEUTRAL_EVENTS := ["vetrenka_partition", "vetrenka_backlash"]
const MINISTER_FIELDS := ["minister", "party", "portfolio"]


static func _names_party(text: String, parties: Array) -> bool:
	return parties.any(func(p: String) -> bool: return text.contains(p))


static func _stray_fields(lines: Array) -> Array:
	var out := []
	var token := RegEx.create_from_string("[{]([a-z_]+)[}]")
	for line in lines:
		for m in token.search_all(String(line)):
			if not MINISTER_FIELDS.has(m.get_string(1)):
				out.append(m.get_string(1))
		if String(line).replace("the {party}", "").contains("{party}"):
			out.append("bare {party}")
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var parties := []
	for f in content["countries"]["ardenia"]["factions"]:
		parties.append(String(f["name"]))
	var named := []
	for id in NEUTRAL_EVENTS:
		var e := EventsSim.event_by_id(id)
		if _names_party(String(e["description"]), parties):
			named.append(id)
	t.equal(named, [], "the Vetrenka events name no party as the opponent")
	t.truth(_names_party("The National Conservatives call it treason.", parties), "and a named party is caught")
	var lines: Array = Voice.templates().get("minister_appointed", []) + Voice.templates().get("minister_dismissed", []) \
		+ Press.headlines().get("minister_dismissed", [])
	t.truth(Voice.templates().get("minister_dismissed", []).size() >= 3, "a dismissal has its own lines")
	t.equal(_stray_fields(lines), [], "minister lines use only minister, party and portfolio")
	t.equal(_stray_fields(["{name} of {party} joins {bloc}."]), ["name", "bloc", "bare {party}"], "a missing field or bare party is caught")
	quit(t.finish())
