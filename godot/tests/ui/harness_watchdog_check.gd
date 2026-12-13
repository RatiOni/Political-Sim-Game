extends SceneTree

## Not a test_*: it is meant to hang, and must end with "TEST TIMED OUT ... 3 s"
## and exit code 1 after about 3 seconds. The 1 s allowance is replaced by the
## later 3 s one, which is how a long scenario raises its limit.
## Run: godot --headless --path godot --script res://tests/ui/harness_watchdog_check.gd

const AppHarness = preload("res://tests/ui/app_harness.gd")


func _initialize() -> void:
	var h = AppHarness.new(self, "harness_watchdog_check")
	h.allow(1.0)
	h.allow(3.0)
