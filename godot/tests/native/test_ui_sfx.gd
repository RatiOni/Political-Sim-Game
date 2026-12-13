extends SceneTree

var assertions := 0
var failures := 0


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var sfx = root.get_node("UiSfx") as Node
	_check(sfx._voices.is_empty(), "headless runs keep the audio backend inert")
	for cue in sfx.CUES:
		_check(sfx.has_method(cue), "%s is a public cue" % cue)
		var stream: AudioStream = load(sfx.cue_path(cue)) if ResourceLoader.exists(sfx.cue_path(cue)) else null
		# The three moment stings may run longer than an interface click.
		var cap := 25.0 if cue in ["election_result", "campaign_end"] else 3.0
		_check(stream != null and stream.get_length() > 0.01 and stream.get_length() < cap, "%s is a short recorded cue" % cue)
	var credits := FileAccess.get_file_as_string("res://assets/audio/CREDITS.md")
	for folder in ["ui", "beds", "music"]:
		for file in DirAccess.get_files_at("res://assets/audio/" + folder):
			if file.ends_with(".ogg"):
				_check(credits.contains("`%s/%s`" % [folder, file]) or (file.ends_with("_harbour.ogg") and credits.contains("`beds/*_harbour.ogg`")), "%s/%s is credited" % [folder, file])
	_check(not credits.contains("`ui/no_such.ogg`"), "the credit check can fail")
	sfx.enabled = false
	sfx.selection()
	_check(sfx._voices.is_empty(), "disabled headless sound service remains inert")
	print("UI SFX: %d assertions / %d FAIL" % [assertions, failures])
	quit(1 if failures > 0 else 0)

func _check(condition: bool, label: String) -> void:
	assertions += 1
	if condition:
		print("PASS: " + label)
	else:
		failures += 1
		push_error("FAIL: " + label)
