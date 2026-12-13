extends Node

## Music and place. A quiet piano programme plays under the whole game; over
## it each scene keeps its own looping bed — a ministry's room tone, the
## chamber's murmur, a street sized to its town, a harbour's water —
## crossfaded as the player moves, with a crowd rising over a street in trouble.
##
## Every sound is a recording in `res://assets/audio/` (sources and licences in
## its CREDITS.md). Beds are pre-cut seamless loops; one player per scene, so
## leaving a scene always fades that scene's own player out.

const DIR := "res://assets/audio/"
const MUSIC := [
	"music/chopin_nocturne_op62.ogg", "music/chopin_mazurka_op17_no4.ogg",
	"music/rachmaninoff_concerto2_adagio.ogg", "music/chopin_etude_op25_no1.ogg",
]
const CROWD := "beds/crowd.ogg"
# Gentle on purpose: the files are levelled to about -24 LUFS already.
const MUSIC_DB := -14.0
const BED_DB := -8.0
const CROWD_DB := -10.0
const SILENT_DB := -60.0
const FADE_SECONDS := 2.5

## Desk rooms and streets. "menu" is the title screen's own bed (a night
## building) and is not a room the desk can open.
const SCENES := [
	"desk", "treasury", "parliament", "cabinet", "foreign", "situation", "records", "opposition",
	"town", "city", "metropolis", "town_harbour", "city_harbour", "metropolis_harbour",
]
const MENU := "menu"

var _music: AudioStreamPlayer
var _crowd: AudioStreamPlayer
var _beds := {}
var _targets := {}
var _track := 0
var _scene := ""
var _crowd_level := 0.0
var _tweens := {}

## The player's master volume (0..1) and mute, applied to the Master bus so the
## UI sounds follow too, and kept in `SETTINGS_PATH` between sessions.
const SETTINGS_PATH := "user://audio.cfg"
signal settings_changed
var volume := 0.8
var muted := false


func _ready() -> void:
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		volume = clampf(float(config.get_value("audio", "volume", volume)), 0.0, 1.0)
		muted = bool(config.get_value("audio", "muted", muted))
	_apply_settings()
	_music = _player()
	_music.finished.connect(_next_track)
	_crowd = _player()
	if DisplayServer.get_name() != "headless":
		_play_track()


func _player() -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = AudioBuses.ensure(&"Music")
	player.volume_db = SILENT_DB
	add_child(player)
	return player


## The bed file for a scene id, or "" if the id has none.
static func bed_path(scene: String) -> String:
	return DIR + "beds/%s.ogg" % scene if scene == MENU or scene in SCENES else ""


## The scene on screen: "menu", "desk" (the minister's office), a desk room
## (`SCENES`) or a street from `scene_for_region`. `unrest` (0..1) raises a
## crowd over the bed. Every other scene's bed fades out and stops.
func set_scene(scene: String, unrest: float = 0.0) -> void:
	_set_crowd(unrest)
	if scene == _scene:
		return
	_scene = scene
	for id in _beds:
		if id != scene:
			_fade(_beds[id], SILENT_DB, true)
	var path := bed_path(scene)
	if path == "":
		return
	if not _beds.has(scene):
		var player := _player()
		var stream: AudioStream = load(path)
		stream.set("loop", true)
		player.stream = stream
		_beds[scene] = player
	var bed: AudioStreamPlayer = _beds[scene]
	if not bed.playing:
		# Start anywhere in the loop so returning to a room never replays its opening.
		bed.play(randf() * bed.stream.get_length())
	_fade(bed, BED_DB)


## Scene ids whose bed is playing and not on its way to silence.
func audible_scenes() -> Array:
	return _beds.keys().filter(func(id: String) -> bool:
		return _beds[id].playing and _targets.get(_beds[id], SILENT_DB) > SILENT_DB)


func set_volume(value: float) -> void:
	volume = clampf(value, 0.0, 1.0)
	_save_settings()


func set_muted(value: bool) -> void:
	muted = value
	_save_settings()


func _save_settings() -> void:
	_apply_settings()
	var config := ConfigFile.new()
	config.set_value("audio", "volume", volume)
	config.set_value("audio", "muted", muted)
	config.save(SETTINGS_PATH)
	settings_changed.emit()


func _apply_settings() -> void:
	var bus := AudioServer.get_bus_index(&"Master")
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(bus, muted or volume <= 0.0)


## A street sized to its region: population is `RegionCity.data_from`'s.
static func scene_for_region(population: float, harbour: bool) -> String:
	var size := "metropolis" if population >= 0.9 else ("city" if population >= 0.45 else "town")
	return size + ("_harbour" if harbour else "")


func _play_track() -> void:
	_music.stream = load(DIR + MUSIC[_track])
	_music.play()
	_fade(_music, MUSIC_DB)


func _next_track() -> void:
	_track = (_track + 1) % MUSIC.size()
	_play_track()


func _set_crowd(unrest: float) -> void:
	var level := clampf((unrest - 0.35) / 0.4, 0.0, 1.0)
	if is_equal_approx(level, _crowd_level):
		return
	_crowd_level = level
	if level <= 0.01:
		_fade(_crowd, SILENT_DB, true)
		return
	if _crowd.stream == null:
		_crowd.stream = load(DIR + CROWD)
		_crowd.stream.set("loop", true)
	if not _crowd.playing:
		_crowd.play(randf() * _crowd.stream.get_length())
	_fade(_crowd, CROWD_DB + linear_to_db(level))


func _fade(player: AudioStreamPlayer, db: float, stop_after: bool = false) -> void:
	var running: Tween = _tweens.get(player)
	if running != null and running.is_valid():
		running.kill()
	_targets[player] = db
	var tween := create_tween()
	tween.tween_property(player, "volume_db", db, FADE_SECONDS)
	if stop_after:
		tween.tween_callback(player.stop)
	_tweens[player] = tween
