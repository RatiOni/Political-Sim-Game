extends SceneTree

## The title menu has one solid block: Continue when there is a campaign to go
## on with, else New Campaign; and its plate leaves the picture's middle clear.

const T = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = T.new()
	var saved: bool = SaveStore.most_recent_slot(SaveStore.player_slots()) != ""
	for size in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = size
		var menu: Node = (load("res://scenes/menu.tscn") as PackedScene).instantiate()
		root.add_child(menu)
		for i in 4:
			await process_frame
		var layout: Node = menu.get_node("Side/Plate/Layout")
		var lead := layout.find_children("*", "Button", false, false).filter(func(b: Button) -> bool: return b.theme_type_variation == &"PrimaryButton")
		t.equal(lead.map(func(b: Button) -> String: return String(b.name)), ["ContinueButton" if saved else "NewCampaignButton"], "%d: one button leads (a save: %s)" % [size.y, saved])
		t.equal(layout.find_children("*", "Button", false, false)[0], lead[0], "%d: and it is the first" % size.y)
		var plate: Control = menu.get_node("Side/Plate")
		t.truth(plate.get_global_rect().end.x < size.x * 0.5, "%d: the plate leaves the picture's middle clear (ends at %.0f)" % [size.y, plate.get_global_rect().end.x])
		t.truth(Rect2(Vector2.ZERO, Vector2(size)).encloses(plate.get_global_rect()), "%d: and is whole on screen" % size.y)
		root.remove_child(menu)
		menu.free()
	quit(t.finish())
