extends SceneTree

## Lesson L1: no loyalty or support figure is written outside the cause ledger.
## Allowed: the ledger itself, the loaders (from_dict / from_json), campaign
## setup (folded into the opening value) and lines marked "CauseLedger: opening
## value" where a new minister's first value is made, not shifted.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")

const WRITE := "\\.(loyalty|support)\\s*(\\+|-|\\*|/)?=[^=]|\\[\"(loyalty|support)\"\\]\\s*=[^=]|\\.set\\(\"(loyalty|support)\""
const ALLOWED_FILES := ["res://scripts/native/sim/cause_ledger.gd", "res://scripts/native/state/campaign_setup.gd",
	"res://scripts/native/state/faction.gd", "res://scripts/native/state/minister.gd", "res://scripts/native/state/game_factory.gd"]
const ALLOWED_DIRS := ["res://scripts/native/presentation"]


static func _files(dir: String, out: Array) -> void:
	for name in DirAccess.get_files_at(dir):
		if name.ends_with(".gd"):
			out.append(dir.path_join(name))
	for sub in DirAccess.get_directories_at(dir):
		_files(dir.path_join(sub), out)


static func bypasses(paths: Array) -> Array:
	var write := RegEx.create_from_string(WRITE)
	var out: Array = []
	for path in paths:
		if path in ALLOWED_FILES or ALLOWED_DIRS.any(func(d: String) -> bool: return String(path).begins_with(d)):
			continue
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var line: String = lines[i]
			if line.strip_edges().begins_with("#") or line.contains("CauseLedger: ") or line.contains("from_dict") or line.contains("from_json"):
				continue
			if write.search(line) != null:
				out.append("%s:%d %s" % [path, i + 1, line.strip_edges()])
	return out


func _initialize() -> void:
	var t = TestSupportScript.new()
	var files: Array = []
	_files("res://scripts/native", files)
	t.truth(files.size() > 50, "sanity: the scan sees the native scripts (%d)" % files.size())
	t.equal(bypasses(files), [], "every loyalty and support change goes through the cause ledger")
	# The other branch: the scan does catch each form of a direct write.
	var probe := "user://l1_sites_probe.gd"
	var f := FileAccess.open(probe, FileAccess.WRITE)
	f.store_string("func a(f):\n\tf.loyalty = 0.5\n\tf.support += 0.1\n\tf[\"loyalty\"] = 1.0\n\tf.set(\"support\", 0.2)\n\tif f.loyalty == 0.5:\n\t\tpass\n")
	f.close()
	t.equal(bypasses([probe]).size(), 4, "the scan catches each form of a direct write, and not a comparison")
	DirAccess.remove_absolute(probe)
	quit(t.finish())
