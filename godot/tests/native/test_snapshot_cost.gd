extends SceneTree

## Review S11: the cheaper snapshot shows exactly what a full rebuild shows, and
## shares nothing with the state it was built from. Both branches.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")
## Reused on an ordinary day, as before S11 (see NativeGame._refresh_day). The diplomacy
## desk is not among them: it is rebuilt after a silent world beat, and checked below.
const WORLD_SECTIONS := ["foreign", "initiatives", "spheres", "leaders", "world_moves", "world_crises", "defections"]


## Every dictionary and array inside `v`, changed in place.
static func _scribble(v: Variant) -> void:
	if v is Dictionary:
		for k in (v as Dictionary).keys():
			var inner: Variant = v[k]
			if inner is Dictionary or inner is Array:
				_scribble(inner)
			else:
				v[k] = "scribbled"
		(v as Dictionary)["_scribbled"] = true
	elif v is Array:
		for i in (v as Array).size():
			var inner: Variant = v[i]
			if inner is Dictionary or inner is Array:
				_scribble(inner)
			else:
				v[i] = "scribbled"
		var only_dicts := (v as Array).get_typed_builtin() == TYPE_DICTIONARY
		(v as Array).append({"_scribbled": true} if only_dicts else "scribbled")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var game = NativeGameScript.new()
	game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "government", "seed": 424242})
	# Ordinary days, with and without an open situation: the reused snapshot equals a rebuild.
	var checked_open := 0
	var checked_quiet := 0
	var same := true
	var plans_seen := 0
	var stale_diplomacy: Variant = null
	for day in range(150):
		var r: Dictionary = game.advance_day()
		if bool(r.get("month_rolled", false)) or bool(r.get("ran", false)):
			continue
		var reused: Dictionary = (r["snapshot"] as Dictionary).duplicate()
		if bool(r.get("world_moved", false)) and JSON.stringify((r["snapshot"] as Dictionary)["diplomacy"]) != JSON.stringify(stale_diplomacy):
			plans_seen += 1
		stale_diplomacy = (r["snapshot"] as Dictionary)["diplomacy"]
		var full: Dictionary = NativeGameScript._build_snapshot(game._state)
		for k in WORLD_SECTIONS:
			reused.erase(k)
			full.erase(k)
		if JSON.stringify(reused) != JSON.stringify(full):
			same = false
			for k in full:
				if JSON.stringify(full[k]) != JSON.stringify(reused.get(k)):
					t.truth(false, "day %d: section '%s' differs from a rebuild" % [day, k])
					break
			break
		if game._state.pending_situations.is_empty():
			checked_quiet += 1
		else:
			checked_open += 1
	t.truth(plans_seen > 0, "a silent world beat made a plan on %d days, and the diplomacy desk showed it that day" % plans_seen)
	t.truth(same, "every reused snapshot equals a full rebuild (the world sections aside)")
	t.truth(checked_open > 0 and checked_quiet > 0, "checked on days with an open situation (%d) and without (%d)" % [checked_open, checked_quiet])
	# Without the second deep copy, the snapshot must still share nothing with the state.
	var before: String = JSON.stringify(game._state.to_dict())
	game.invalidate_snapshot()
	_scribble(game.snapshot())
	t.equal(JSON.stringify(game._state.to_dict()), before, "changing everything in a snapshot leaves the state untouched")
	var probe := {"inner": {"x": 1}}
	var copy := probe.duplicate()
	_scribble(copy)
	t.truth(probe["inner"].has("_scribbled"), "the check would catch a section shared with its source")
	game.free()
	quit(t.finish())
