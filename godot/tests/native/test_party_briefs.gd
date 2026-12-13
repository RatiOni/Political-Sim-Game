extends SceneTree

## Each party's opening brief and predecessor line (L8, approved by the review
## session 18 Nov) names that party's lore leader, and claims nothing the
## engine's openings own: no seat count, no month, no year, no office.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August",
	"September", "October", "November", "December"]
const OFFICE := ["seat", "majority", "Prime Minister", "in government", "in opposition", "coalition"]


static func _claims(text: String) -> Array:
	var out := []
	if RegEx.create_from_string("[0-9]").search(text) != null:
		out.append("a number")
	for word in MONTHS + OFFICE:
		if text.containsn(word):
			out.append(word)
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var leaders := {}
	for f in content["countries"]["ardenia"]["factions"]:
		leaders[String(f["id"])] = String(f["leader"])
	var rows: Array = content["catalogs"].get("party_briefs", {}).get("party_briefs", [])
	t.equal(rows.map(func(r: Dictionary) -> String: return String(r["party_id"])), leaders.keys(), "a brief for every party")
	var bad := []
	for row in rows:
		var leader := String(leaders.get(String(row["party_id"]), "?"))
		for key in ["predecessor", "brief"]:
			if not String(row[key]).contains(leader):
				bad.append("%s.%s does not name %s" % [row["party_id"], key, leader])
			for claim in _claims(String(row[key])):
				bad.append("%s.%s claims %s" % [row["party_id"], key, claim])
	t.equal(bad, [], "each names its predecessor and claims no seats, dates or office")
	t.equal(_claims("Roth led 130 seats in March as Prime Minister."), ["a number", "March", "seat", "Prime Minister"], "and a claim is caught")
	quit(t.finish())
