extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")
const STATUSES := ["pending", "delivering", "on_track", "lagging", "kept", "partly_kept", "broken", "abandoned"]
const KINDS := ["law", "programme", "budget", "appointment", "promise", "deal"]
const MAX_COLOURS := 6


func _initialize() -> void:
	var t = TestSupportScript.new()
	var seen := {}
	for name in STATUSES.map(func(s): return "status_" + s) + KINDS.map(func(k): return "kind_" + k):
		var path := "res://assets/ui/trail/%s.png" % name
		t.truth(ResourceLoader.exists(path), "%s exists" % name)
		if not ResourceLoader.exists(path):
			continue
		var image: Image = (load(path) as Texture2D).get_image()
		t.equal(image.get_size(), Vector2i(16, 16), "%s is 16x16" % name)
		var colours := {}
		var solid := 0
		var all_opaque := true
		for y in 16:
			for x in 16:
				var c := image.get_pixel(x, y)
				if c.a > 0.0:
					solid += 1
					all_opaque = all_opaque and c.a == 1.0
					colours[c.to_html()] = true
		t.truth(all_opaque, "%s has no half-transparent pixels" % name)
		t.truth(solid >= 12, "%s is not empty" % name)
		t.truth(colours.size() <= MAX_COLOURS, "%s uses at most %d colours (%d)" % [name, MAX_COLOURS, colours.size()])
		var key := str(hash(image.get_data()))
		t.truth(not seen.has(key), "%s differs from %s" % [name, seen.get(key, "")])
		seen[key] = name
	quit(t.finish())
