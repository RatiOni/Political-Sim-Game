extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _world(ardenia: Dictionary) -> Dictionary:
	return {"spheres": {"countries": {
		"ardenia": ardenia,
		"krasova": {"status": "power", "sphere": "krasova", "rival": ""},
		"ulgar": {"status": "aligned", "sphere": "krasova", "rival": ""},
		"merova": {"status": "non_aligned", "sphere": "", "rival": ""},
	}}}


func _run() -> void:
	var t = TestSupportScript.new()
	var red: Color = MapModes.SPHERE_COLOURS["krasova"]
	var blue: Color = MapModes.SPHERE_COLOURS["concert"]
	var paint := Color("#123456")
	var plain := WorldMap.sphere_fill({"status": "aligned", "sphere": "krasova", "rival": ""}, paint)
	t.equal(plain[0], red, "an aligned country is its sphere's colour")
	t.equal(plain[1].a, 0.0, "with no stripe")
	var striped := WorldMap.sphere_fill({"status": "contested", "sphere": "concert", "rival": "krasova"}, paint)
	t.equal(striped[0], blue, "a contested country is its leading power's colour")
	t.equal(striped[1], red, "striped with the other's")
	t.equal(WorldMap.sphere_fill({"status": "non_aligned", "sphere": "", "rival": ""}, paint)[0], MapModes.SPHERE_COLOURS["non_aligned"], "non-aligned is grey")
	t.equal(WorldMap.sphere_fill({}, paint)[0], paint, "a place outside the spheres keeps its own paint")

	var map := WorldMap.new()
	root.add_child(map)
	var contested := {"status": "contested", "sphere": "concert", "rival": "krasova"}
	map.apply_snapshot(_world(contested), "")
	var index := map._ids.find("ardenia") + 1
	var ulgar := map._ids.find("ulgar") + 1
	var material: ShaderMaterial = map._material
	t.equal(Color(material.get_shader_parameter("nation_tint")[ulgar], 1.0), red, "the map paints Ulgar in Krasova's colour")
	t.equal(material.get_shader_parameter("nation_stripe")[index], red, "and stripes contested Ardenia")
	t.equal(material.get_shader_parameter("nation_stripe")[ulgar].a, 0.0, "but not Ulgar")
	map.set_view("relations")
	t.equal(material.get_shader_parameter("nation_stripe")[index].a, 0.0, "stripes belong to the political view only")
	map.set_view("political")
	map.apply_snapshot(_world({"status": "aligned", "sphere": "concert", "rival": ""}), "")
	t.equal(material.get_shader_parameter("nation_stripe")[index].a, 0.0, "a country that picks a side loses its stripes")
	t.truth(FileAccess.get_file_as_string("res://shaders/ascii_terrain.gdshader").contains("nation_stripe[n]"), "the shader draws them")
	map.queue_free()
	quit(t.finish())
