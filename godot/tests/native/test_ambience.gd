extends SceneTree

var assertions := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var ambience = root.get_node("Ambience") as Node
	for id in ambience.SCENES + [ambience.MENU]:
		var path: String = ambience.bed_path(id)
		_check(path != "" and ResourceLoader.exists(path), "%s resolves to a bed asset" % id)
	_check(ambience.bed_path("nowhere") == "", "an unknown scene has no bed")
	_check(ResourceLoader.exists(ambience.DIR + ambience.CROWD), "the crowd layer exists")
	for track in ambience.MUSIC:
		_check(ResourceLoader.exists(ambience.DIR + track), "music %s exists" % track)
	var bed: AudioStream = load(ambience.bed_path("desk"))
	_check(bed.get_length() >= 45.0 and bed.get_length() <= 90.0, "beds are 45-90 s loops")

	# The reported bug: the title screen kept playing the treasury bed.
	ambience.set_scene("treasury")
	_check(ambience.audible_scenes() == ["treasury"], "the treasury bed plays in the treasury")
	ambience.set_scene("menu")
	_check(not ("treasury" in ambience.audible_scenes()), "leaving for the menu silences the treasury")
	_check(ambience.audible_scenes() == ["menu"], "the menu plays its own bed")
	await create_timer(ambience.FADE_SECONDS + 0.5).timeout
	_check(not ambience._beds["treasury"].playing, "the treasury player stops once faded")
	ambience.set_scene("treasury")
	_check(ambience.audible_scenes() == ["treasury"], "returning to the treasury plays it again")
	ambience.set_scene("parliament", 0.9)
	_check(ambience._crowd.playing, "unrest raises a crowd")
	ambience.set_scene("parliament", 0.0)

	_check(ambience.scene_for_region(0.2, false) == "town", "a small region is a town")
	_check(ambience.scene_for_region(0.6, false) == "city", "a mid region is a city")
	_check(ambience.scene_for_region(1.1, true) == "metropolis_harbour", "a large port is a metropolis with a harbour")
	var bus := AudioServer.get_bus_index(&"Master")
	var before: Array = [ambience.volume, ambience.muted]
	ambience.set_volume(0.5)
	_check(is_equal_approx(AudioServer.get_bus_volume_db(bus), linear_to_db(0.5)), "volume drives the master bus")
	ambience.set_muted(true)
	_check(AudioServer.is_bus_mute(bus), "mute silences the master bus")
	var saved := ConfigFile.new()
	_check(saved.load(ambience.SETTINGS_PATH) == OK and saved.get_value("audio", "muted") == true \
		and is_equal_approx(saved.get_value("audio", "volume"), 0.5), "audio settings persist")
	var control := SoundControl.new()
	root.add_child(control)
	_check(control.mute_button.button_pressed and control.mute_button.text == "MUTE", "the control reflects mute")
	ambience.set_muted(false)
	_check(not control.mute_button.button_pressed and is_equal_approx(control.slider.value, 0.5), "controls follow settings changes")
	control.slider.value = 0.3
	_check(is_equal_approx(ambience.volume, 0.3), "the slider sets the volume")
	control.free()
	ambience.set_volume(before[0])
	ambience.set_muted(before[1])
	print("AMBIENCE: %d assertions / %d FAIL" % [assertions, failures])
	quit(1 if failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	assertions += 1
	if condition:
		print("PASS: " + label)
	else:
		failures += 1
		push_error("FAIL: " + label)
