extends SceneTree

## Fields the UI reads: a short party name for tight lists and the
## yearly autosave slot.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const NativeGameScript = preload("res://scripts/native/native_game.gd")


func _initialize() -> void:
	var t = TestSupportScript.new()
	var slots := SaveStore.player_slots()
	t.truth(slots.has("autosave_year"), "the yearly autosave is a player slot")
	t.equal(SaveStore.slot_label("autosave_year"), "Yearly autosave", "with its label")
	t.equal(SaveStore.slot_label("autosave"), "Autosave", "the monthly autosave keeps its label")
	var game = NativeGameScript.new()
	var snap: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none", "difficulty_id": "normal",
		"opening_role": "contextual", "seed": 424242}).snapshot
	var seen := 0
	for f: Dictionary in snap.factions:
		if String(f.id) == "national_conservatives":
			t.equal(String(f.short_name), "Conservatives", "a long party name has its short name")
			seen += 1
		else:
			t.equal(String(f.short_name), String(f.name), "a party with no short name falls back to its name (%s)" % f.id)
	t.equal(seen, 1, "the National Conservatives are in the snapshot")
	var s: GameState = game._state
	var restored := GameState.from_dict(s.to_dict())
	t.equal(restored.country.factions.filter(func(f): return f.id == "national_conservatives")[0].short_name, "Conservatives", "the short name survives a save")
	game.free()
	quit(t.finish())
