extends SceneTree

## Every wing has one named leader with a loyal and a restive stance, each naming
## the party leader through {leader}, which L2 fills with the party's current
## leader: the player, for the player's own party.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const MAX_STANCE := 88
## The longest surname a stance must still fit with.
const SURNAME := 12


func _initialize() -> void:
	var t = TestSupportScript.new()
	var content := ContentRepository.load_all()
	var rows: Array = content["catalogs"].get("bloc_leaders", {}).get("bloc_leaders", [])
	var wings := {}
	var party_leader := {}
	var party_names := []
	for c in content["countries"].values():
		if String(c.get("name", "")) != "Ardenia":
			continue
		for f in c.get("factions", []):
			party_names.append(String(f.get("leader", "")))
			for w in f.get("wings", []):
				wings[String(w["id"])] = true
				party_leader[String(w["id"])] = String(f.get("leader", "")).split(" ")[-1]
	t.equal(rows.size(), wings.size(), "one leader per wing")
	t.truth(wings.size() == 12, "and there are twelve wings")
	var bad := []
	var names := {}
	for row in rows:
		var wing := String(row["wing_id"])
		names[String(row["name"]).split(" ")[-1]] = true
		if not wings.has(wing):
			bad.append("%s: no such wing" % wing)
		if not (String(row["opening"]) in ["loyal", "restive"]) or not (String(row["gender"]) in ["f", "m"]):
			bad.append("%s: opening or gender" % wing)
		for key in ["stance_loyal", "stance_restive"]:
			var line := String(row[key])
			var named := party_leader.values().any(func(s: String) -> bool: return line.contains(s))
			if line.replace("{leader}", "X".repeat(SURNAME)).length() > MAX_STANCE or not line.contains("{leader}") or named:
				bad.append("%s: %s" % [wing, key])
		if String(row["name"]) in party_names:
			bad.append("%s: is a party leader" % wing)
	t.equal(bad, [], "each stance fits and names the leader through {leader}, never a lore name")
	t.truth(party_leader.values().any(func(s: String) -> bool: return "backs Roth for now".contains(s)), "and a lore name in a stance would be caught")
	t.equal(names.size(), rows.size(), "no two bloc leaders share a surname")
	quit(t.finish())
