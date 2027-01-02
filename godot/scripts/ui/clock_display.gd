class_name ClockDisplay
extends Node

## The clock at a glance. The play button names the action it will take; the
## date's second line carries the state; the speed pips light as a ladder only
## while time runs; and a stopped clock pulses until someone starts it. A lit
## speed pip on a stopped clock used to read as "running".

const PULSE_SECONDS := 0.6
## The paused date dims to this and back; at 0.45 it read 3.2:1, under the
## 4.5:1 every text holds (test_palette checks the floor).
const PULSE_LOW := 0.85

var _play: Button
var _date: Label
var _pips: Array[Button] = []
var _pulse: Tween


func bind(play: Button, date: Label, pips: Array[Button]) -> void:
	_play = play
	_date = date
	_pips = pips


## `held`: why something other than the player is holding a running clock ("" when nothing is).
func show_state(date_text: String, paused: bool, speed: int, ready: bool, held: String = "") -> void:
	_play.text = "▶ Play" if paused else "❚❚ Pause"
	_play.tooltip_text = "Start the clock (Space)" if paused else "Stop the clock (Space)"
	_play.set_meta("wants", paused)  # amber while the game waits on the player
	var state_line := "❚❚ Paused" if paused else held if held != "" else "%s Speed %d" % ["▸".repeat(speed), speed]
	_date.text = "%s\n%s" % [date_text, state_line]
	for i in _pips.size():
		_pips[i].set_pressed_no_signal(ready and not paused and held == '' and i < speed)
		# The chosen speed's number stays gold even on a stopped clock, so the
		# setting is always readable without a lit pip saying "running".
		var chosen := i == speed - 1
		if _pips[i].get_meta("active", false) != chosen:
			_pips[i].set_meta("active", chosen)
			_pips[i].queue_redraw()
	_set_pulse(ready and paused)


func is_pulsing() -> bool:
	return _pulse != null and _pulse.is_valid() and _pulse.is_running()


func _set_pulse(on: bool) -> void:
	if on == is_pulsing():
		return
	if _pulse != null and _pulse.is_valid():
		_pulse.kill()
	_pulse = null
	_date.modulate.a = 1.0
	if not on:
		return
	_pulse = create_tween().set_loops()
	_pulse.tween_property(_date, "modulate:a", PULSE_LOW, PULSE_SECONDS)
	_pulse.tween_property(_date, "modulate:a", 1.0, PULSE_SECONDS)
