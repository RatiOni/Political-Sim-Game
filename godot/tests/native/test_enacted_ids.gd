extends SceneTree

## The snapshot lists enacted law ids in order, so the UI can hear a law pass
## in either role (the AI government's bills included). Read model only.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _role(t, role: String) -> void:
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": role, "seed": 424242})
	var before: Array = game.snapshot()["enacted_law_ids"]
	var passed := ""
	var failed := ""
	for law in LawActions.catalog_laws():
		if before.has(law.id):
			continue
		var r := LawActions.resolve(game._state, law)
		if bool(r.get("passed", false)) or law.status == "enacted":
			passed = law.id
			break
		failed = law.id
	t.truth(passed != "", "%s: sanity, some bill passes" % role)
	game.invalidate_snapshot()
	var after: Array = game.snapshot()["enacted_law_ids"]
	t.equal(after.size(), before.size() + 1, "%s: the list grows by one when a bill passes" % role)
	t.equal(after.back() if not after.is_empty() else "", passed, "%s: and the newest id is last" % role)
	if failed != "":
		t.truth(not after.has(failed), "%s: a defeated bill is not listed" % role)
	game.free()


func _initialize() -> void:
	var t = TestSupportScript.new()
	_role(t, "government")
	_role(t, "opposition")
	quit(t.finish())
