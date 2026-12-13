extends SceneTree

## Lesson L1 in play: 24 months in each role, with the player acting. Every
## figure adds up to its reasons at the end of every month, the lists under the
## figures sum to the figures, and the bloc's memory holds what was done to it.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


static func _sums(state: GameState) -> bool:
	for row in CauseLedger.actors(state):
		for field in row[2]:
			var e := CauseLedger.explain(state, row[1], String(field))
			var total := int(e["start"]["value"]) + int(e["drift"]) + int(e["earlier"])
			for c in e["causes"]:
				total += int(c["amount"])
			if total != int(e["now"]):
				return false
	return true


func _role(t, role: String) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": 424242})
	var state: GameState = game._state
	t.equal(CauseLedger.gaps(state), [], "%s: a new campaign adds up" % role)
	var promised := false
	var withdrawn := false
	var worst: Array = []
	var lists_sum := true
	for month in range(24):
		if month == 1:
			for cp in DomesticPolitics.counterpart_rows(state):
				if String(cp["wing_id"]) == "":
					continue
				for offer in DomesticPolitics.offers(state, cp):
					if game.domestic_action("promise", {"counterpart_id": cp["id"], "offer_id": offer["id"]}).get("ok", false):
						promised = CauseLedger.memory(state, DomesticPolitics.counterpart_target(state, cp)).any(
							func(m: Dictionary) -> bool: return String(m["kind"]) == "promised")
						break
				if promised:
					break
		if month == 2 and role == "government":
			for law in LawActions.catalog_laws():
				if game.propose_law(law.id).get("ok", false):
					var pleased: Dictionary = law.effects.get("faction_loyalty_deltas", {})
					game.withdraw_law()
					for key in pleased:
						var f := EffectBundle.resolve_faction(state, String(key))
						if f != null and float(pleased[key]) > 0.0:
							withdrawn = withdrawn or CauseLedger.memory(state, f).any(
								func(m: Dictionary) -> bool: return String(m["kind"]) == "withdrew")
					break
		NativeGameScript.next_month(state)
		var gaps := CauseLedger.gaps(state)
		if not gaps.is_empty() and worst.is_empty():
			worst = [month, gaps]
		lists_sum = lists_sum and _sums(state)
	t.equal(worst, [], "%s: every figure adds up at the end of every month" % role)
	t.truth(lists_sum, "%s: and every list under a figure sums to the figure" % role)
	t.truth(promised, "%s: a bloc remembers a promise made to it" % role)
	if role == "government":
		t.truth(withdrawn, "%s: a party the bill was written for remembers its withdrawal" % role)
	game.invalidate_snapshot()
	var snap: Dictionary = game.snapshot()
	t.truth((snap["factions"] as Array).all(func(f: Dictionary) -> bool: return f.has("why") and (f["why"] as Dictionary).has("support")),
		"%s: every party row carries its lists" % role)
	t.truth((snap["domestic"]["counterparts"] as Array).all(func(c: Dictionary) -> bool: return c.has("why")),
		"%s: every Politics card carries its list" % role)
	var incumbents: Array = (snap["cabinet"]["portfolios"] as Array).filter(func(p: Dictionary) -> bool: return p["incumbent"] != null)
	t.truth(not incumbents.is_empty() and incumbents.all(func(p: Dictionary) -> bool: return (p["incumbent"] as Dictionary).has("why")),
		"%s: every minister carries theirs" % role)
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_role(t, "government")
	_role(t, "opposition")
	quit(t.finish())
