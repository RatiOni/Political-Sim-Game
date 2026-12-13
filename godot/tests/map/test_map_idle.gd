extends SceneTree

## The map when nothing moves (18 November review, V4): steady light writes no
## shading each frame, a hidden world map sets nothing, and the reduced-motion
## setting stops the trains and the terrain shader's own motion.

const T = preload("res://scripts/native/testing/test_support.gd")
const SCRATCH := "user://test_harness_settings.cfg"


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _motion(mat: Material) -> float:
	return float((mat as ShaderMaterial).get_shader_parameter("motion"))


func _run() -> void:
	var t := T.new()
	var settings: Node = root.get_node("Settings")
	settings.path = SCRATCH
	settings.load_from_disk()
	settings.set_value("display/reduced_motion", false)

	var map := ArdeniaMap.new()
	map.size = Vector2(1280, 720)
	root.add_child(map)
	await _frames(6)
	# Hold the light steady: the clock sits in the middle of the long day.
	DayCycle._offset = -fposmod(DayCycle._now() / DayCycle.PERIOD, 1.0)
	await _frames(3)
	var writes: int = map.shade_writes
	await _frames(20)
	t.equal(map.shade_writes, writes, "steady daylight writes no shading frame to frame")
	DayCycle._offset += 0.5
	DayCycle._skip_at = -1.0e9
	await _frames(2)
	t.truth(map.shade_writes > writes, "a change of light still shades the map")
	DayCycle._offset = 0.0

	# Trains run with motion on and stand still with reduced motion.
	var trains: MapTrains = map.trains
	t.truth(not trains.trains.is_empty(), "the map has trains to test")
	var before: float = trains._time
	await _frames(5)
	t.truth(trains._time > before, "trains move with motion on")
	t.near(_motion(map.ascii.material), 1.0, 0.001, "the terrain shader moves with motion on")
	settings.set_value("display/reduced_motion", true)
	await _frames(1)
	before = trains._time
	await _frames(5)
	t.near(trains._time, before, 0.0001, "reduced motion stops the trains")
	t.near(_motion(map.ascii.material), 0.0, 0.001, "and the terrain shader's own motion")
	settings.set_value("display/reduced_motion", false)
	await _frames(1)
	t.near(_motion(map.ascii.material), 1.0, 0.001, "turning it off restores the motion")
	map.queue_free()

	# The world map sets nothing while hidden.
	var world := WorldMap.new()
	world.size = Vector2(1280, 720)
	root.add_child(world)
	await _frames(4)
	world.visible = false
	var sets: int = world.dusk_writes
	DayCycle._offset += 0.5
	await _frames(10)
	t.equal(world.dusk_writes, sets, "a hidden world map sets no shader parameter")
	world.visible = true
	await _frames(2)
	t.truth(world.dusk_writes > sets, "shown again, it catches up with the light")
	settings.set_value("display/reduced_motion", true)
	await _frames(1)
	t.near(_motion(world._material), 0.0, 0.001, "reduced motion stills the world map's shader too")
	DayCycle._offset = 0.0
	world.queue_free()

	DirAccess.remove_absolute(settings.path)
	settings.path = settings.get_script().PATH
	settings.load_from_disk()
	quit(t.finish())
