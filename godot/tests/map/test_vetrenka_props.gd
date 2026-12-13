extends SceneTree

## Vetrenka's visible states: each status puts its own props by Vetrenka's
## city, other regions get none, and the props reach the drawn map.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var map := ArdeniaMap.new()
	root.add_child(map)
	await process_frame
	var geo: MapGeometry = map._geo
	var tiles: Dictionary = map._tiles

	for status in VetrenkaProps.PROPS:
		var got := VetrenkaProps.sites([{"id": "vetrenka", "vetrenka_status": status}], geo, tiles, {})
		var want: Array = VetrenkaProps.PROPS[status]
		var have := got.values()
		have.sort()
		want = want.duplicate()
		want.sort()
		t.equal(have, want, "status '%s' shows its props" % status)
	var held := VetrenkaProps.sites([{"id": "vetrenka", "vetrenka_status": ""}], geo, tiles, {}).values()
	var settled := VetrenkaProps.sites([{"id": "vetrenka", "vetrenka_status": "settled"}], geo, tiles, {}).values()
	t.truth(held.has("barricade") and not settled.has("barricade"), "barricades stand while held, go once settled")
	t.equal(VetrenkaProps.sites([{"id": "vetrenka", "vetrenka_status": "no_such"}], geo, tiles, {}).size(), 0, "an unknown status shows nothing")
	var other: String = geo.region_ids[0] if geo.region_ids[0] != "vetrenka" else geo.region_ids[1]
	t.equal(VetrenkaProps.sites([{"id": other, "vetrenka_status": ""}], geo, tiles, {}).size(), 0, "other regions get no props")
	var first := VetrenkaProps.sites([{"id": "vetrenka", "vetrenka_status": "talks_failed"}], geo, tiles, {})
	var blocked := VetrenkaProps.sites([{"id": "vetrenka", "vetrenka_status": "talks_failed"}], geo, tiles, first)
	t.truth(not blocked.is_empty() and blocked.keys().all(func(c: Vector2i) -> bool: return not first.has(c)), "taken cells are left alone")

	map.apply_snapshot([{"id": "vetrenka", "control": "separatist", "vetrenka_status": "routed"}], "")
	t.truth(map.vetrenka_props.values().has("rubble"), "props reach the map")
	t.truth(map.construction.is_empty(), "props do not go up in scaffolding")
	map.apply_snapshot([{"id": "vetrenka", "control": "autonomous", "vetrenka_status": "settled"}], "")
	t.truth(map.vetrenka_props.values().has("customs") and not map.vetrenka_props.values().has("rubble"), "the map follows a status change")
	var at: Vector2i = map.vetrenka_props.keys()[0]
	t.equal(map.ascii.overlay_image().get_pixelv(at + AsciiTerrain.PAD).b8, AsciiTerrain.overlay_code(String(map.vetrenka_props[at])), "and are drawn")
	quit(t.finish())
