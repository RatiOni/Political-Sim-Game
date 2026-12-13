extends SceneTree

## The application icon is the assembly dome:
## the project and the Windows export point at files that exist, and the .ico
## holds exactly the sizes Windows asks for. Company and copyright stay blank
## until they are chosen.

const T = preload("res://scripts/native/testing/test_support.gd")
const SIZES := [16, 24, 32, 48, 64, 128, 256]


func _initialize() -> void:
	var t := T.new()
	var project := ConfigFile.new()
	t.equal(project.load("res://project.godot"), OK, "project.godot loads")
	var png := String(project.get_value("application", "config/icon", ""))
	t.truth(png.ends_with(".png") and FileAccess.file_exists(png), "the project icon %s exists" % png)
	var presets := ConfigFile.new()
	t.equal(presets.load("res://export_presets.cfg"), OK, "export_presets.cfg loads")
	var ico := String(presets.get_value("preset.0.options", "application/icon", ""))
	t.truth(ico.ends_with(".ico") and FileAccess.file_exists(ico), "the export icon %s exists" % ico)
	t.equal(String(presets.get_value("preset.0.options", "application/company_name", "x")), "", "company name left blank")
	t.equal(String(presets.get_value("preset.0.options", "application/copyright", "x")), "", "copyright left blank")
	var bytes := FileAccess.get_file_as_bytes(ico)
	t.truth(bytes.size() > 6 and bytes.decode_u16(2) == 1, "the .ico is an icon file")
	var found := []
	for i in (bytes.decode_u16(4) if bytes.size() > 6 else 0):
		var dim := bytes[6 + 16 * i]
		found.append(256 if dim == 0 else dim)
	t.equal(found, SIZES, "the .ico holds exactly 16 to 256")
	t.truth(not FileAccess.file_exists(ico.get_basename() + "_missing.ico"), "a path that is not there is not found")
	quit(t.finish())
