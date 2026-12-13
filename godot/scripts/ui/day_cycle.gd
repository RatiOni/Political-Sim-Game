class_name DayCycle
extends RefCounted

## One clock for daylight, shared by the map and every city view, so the
## country turns from day to night together as you play.
##
## A full day lasts PERIOD real seconds (7.5 min): long day, dusk, long night,
## dawn. `skip()` (the map's day/night button) moves half a day ahead over
## SKIP_SECONDS, so the light fades rather than snaps; the cycle keeps
## running from there.

const PERIOD := 450.0
const SKIP_SECONDS := 2.0

static var _offset := 0.0
static var _skip_at := -1.0e9


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Where the clock is heading: a skip counts at once.
static func target_phase() -> float:
	return fposmod(_now() / PERIOD + _offset, 1.0)


## Where the light is now: a skip eases in over SKIP_SECONDS.
static func phase() -> float:
	var lag := 0.5 * (1.0 - smoothstep(0.0, SKIP_SECONDS, _now() - _skip_at))
	return fposmod(_now() / PERIOD + _offset - lag, 1.0)


## 1 at full day, 0 at full night. Day centres on phase 0, night on 0.5;
## dusk and dawn each take about 6% of the cycle (~30 s).
static func daylight() -> float:
	return _light(phase())


## Day or night by where the clock is heading, so the button's icon and the
## map's state change on the click while the light itself fades.
static func is_night() -> bool:
	return _light(target_phase()) < 0.5


static func skip() -> void:
	_offset += 0.5
	_skip_at = _now()


static func _light(p: float) -> float:
	return smoothstep(-0.2, 0.2, cos(TAU * p))
