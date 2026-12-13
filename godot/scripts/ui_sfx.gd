extends Node

## Interface cues: short recordings in `res://assets/audio/ui/` (Kenney's CC0
## Interface Sounds, a clock tick and a register bell; see CREDITS.md),
## softened and played quietly on the Effects bus.

const DIR := "res://assets/audio/ui/"
const CUES := ["navigation", "selection", "confirm", "deny", "clock_tick", "month_rollover", "alert",
	"law_passed", "election_result", "campaign_end"]
const VOICE_COUNT := 4
const VOLUME_DB := -14.0

var enabled := true
var _voices: Array[AudioStreamPlayer] = []
var _next_voice := 0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	for _index in range(VOICE_COUNT):
		var player := AudioStreamPlayer.new()
		player.bus = AudioBuses.ensure(&"Effects")
		player.volume_db = VOLUME_DB
		add_child(player)
		_voices.append(player)


func _exit_tree() -> void:
	for player in _voices:
		player.stop()
		player.stream = null
	_voices.clear()


static func cue_path(cue: String) -> String:
	return DIR + cue + ".ogg"


func navigation() -> void:
	_play("navigation")


func selection() -> void:
	_play("selection")


func confirm() -> void:
	_play("confirm")


func deny() -> void:
	_play("deny")


func clock_tick() -> void:
	_play("clock_tick")


func month_rollover() -> void:
	_play("month_rollover")


func alert() -> void:
	_play("alert")


func law_passed() -> void:
	_play("law_passed")


func election_result() -> void:
	_play("election_result")


func campaign_end() -> void:
	_play("campaign_end")


func _play(cue: String) -> void:
	if not enabled or _voices.is_empty():
		return
	var player := _voices[_next_voice]
	_next_voice = (_next_voice + 1) % _voices.size()
	player.stream = load(cue_path(cue))
	player.play()
