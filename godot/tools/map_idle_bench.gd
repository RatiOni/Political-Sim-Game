extends SceneTree

## Per-frame process cost of the maps when nothing changes (V4): the Ardenia
## map shown in steady daylight, the world map built but hidden. Headless, so
## this is CPU-side script work only; GPU frame time is not measured.
## Usage: --headless --script res://tools/map_idle_bench.gd -- [--reduced]

const FRAMES := 600


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var settings: Node = root.get_node("Settings")
	settings.path = "user://zz_bench_settings.cfg"
	settings.load_from_disk()
	settings.set_value("display/reduced_motion", OS.get_cmdline_user_args().has("--reduced"))
	var map := ArdeniaMap.new()
	map.size = Vector2(1920, 1080)
	root.add_child(map)
	var world := WorldMap.new()
	world.size = Vector2(1920, 1080)
	root.add_child(world)
	world.visible = false
	DayCycle._offset = -fposmod(DayCycle._now() / DayCycle.PERIOD, 1.0)
	for _i in 30:
		await process_frame
	var total := 0.0
	var worst := 0.0
	for _i in FRAMES:
		await process_frame
		var t: float = Performance.get_monitor(Performance.TIME_PROCESS) * 1000000.0
		total += t
		worst = maxf(worst, t)
	print("BENCH idle maps: %d frames, process mean %.1f us, worst %.1f us" % [FRAMES, total / FRAMES, worst])
	DirAccess.remove_absolute(settings.path)
	quit(0)
