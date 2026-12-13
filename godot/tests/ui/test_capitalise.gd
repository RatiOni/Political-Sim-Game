extends SceneTree

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var before := root.get_tree().node_added.get_connections().size()
	for i in 3:
		var host := Control.new()
		root.add_child(host)
		TerminalFrame.capitalise(host)
		host.queue_free()
	t.equal(root.get_tree().node_added.get_connections().size(), before + 1, "capitalising once per campaign adds one tree hook, not one per campaign")
	quit(t.finish())
