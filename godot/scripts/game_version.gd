class_name GameVersion
extends RefCounted

## The build's version, from project.godot (application/config/version). That
## line is the one place to change it; the export preset's Windows file and
## product versions must carry its numbers (test_version checks they do).

static var LABEL := String(ProjectSettings.get_setting("application/config/version", ""))


static func text() -> String:
	return "Version %s" % LABEL
