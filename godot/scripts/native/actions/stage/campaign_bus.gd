extends RefCounted

## The campaign bus, in the month before a scheduled vote: the player sends it
## to regions, it drives the roads, and from the day it arrives the player's
## local share there is up a little until the vote is held
## (Elections.local_support). At most four stops, one a region, none in a
## separatist one. Only the plan is stored (campaign_meta, Elections.BUS_KEY),
## days as day_index; with no stops nothing is written.

const Roads = preload("res://scripts/map/bus_roads.gd")
const MAX_STOPS := 4
const KM_PER_DAY := 30.0

## Every word the bus shows, to read and change in one place.
const TEXT := {
	"title": "Campaign bus",
	"vote_in": "Vote in %d days",
	"vote_tomorrow": "Vote tomorrow",
	"pick": "Pick on map",
	"add": "Add a stop",
	"hide": "Hide",
	"waiting": "Waiting in %s.",
	"driving": "%s: arriving %s",
	"there": "In %s.",
	"poll": "%s: your poll %.1f%% → %.1f%%",
	"hover": "%s: your poll %.1f%%, bus there %s",
	"hover_stop": "%s is stop %d. Click to drop it.",
	"hover_driving": "%s is stop %d. The bus is on its way.",
	"hover_done": "%s: the bus has been there.",
	"pick_hint": "Click a region to send the bus.",
	"stop": "%d %s",
	"stop_date": "%s · %s",
	"drop": " ×",
	"free": "%d ·",
	"choice": "%s · %s · %d%%",
	"after_vote": "after the vote",
	"closed": "The bus runs only in the month before a vote.",
	"unknown": "Choose a known region.",
	"no_vote": "No vote is held there.",
	"twice": "The bus already has that stop.",
	"full": "Four stops a campaign.",
	"late": "The bus cannot get there before the vote.",
	"not_planned": "That stop is not planned.",
	"under_way": "The bus is already on the way.",
	"visited": "The bus has already been there.",
}


static func act(state: GameState, kind: String, args: Dictionary) -> Dictionary:
	var id := String(args.get("region_id", ""))
	match kind:
		"route":
			return _route(state, id)
		"cancel":
			return _cancel(state, id)
	return _error(TEXT.unknown)


## "" while the bus can be used.
static func closed_reason(state: GameState) -> String:
	if (state.domestic != null and not state.domestic.pending_formation.is_empty()) \
			or state.regions.is_empty() or Elections.months_until(state) != 1:
		return TEXT.closed
	return ""


static func stops(state: GameState) -> Array:
	return (state.campaign_meta.get(Elections.BUS_KEY, {}) as Dictionary).get("stops", []).duplicate(true)


static func leg_days(from_region: String, to_region: String) -> int:
	return maxi(1, ceili(Roads.km(from_region, to_region) / KM_PER_DAY))


## The last day_index before the count (the month's last day).
static func last_day(state: GameState) -> int:
	return state.day_index + Calendar.days_in_month(state.year, state.month) - state.day


## "9 Mar" for a day of this month.
static func date_text(state: GameState, day_index: int) -> String:
	return "%d %s" % [state.day + day_index - state.day_index, Agenda.MONTHS[state.month - 1]]


## Where a stop added now would fit: after the last one, by road.
static func next_stop(state: GameState, planned: Array, region_id: String) -> Dictionary:
	var from := Roads.capital()
	var depart := state.day_index
	if not planned.is_empty():
		from = String(planned[-1].region_id)
		depart = maxi(depart, int(planned[-1].arrive))
	return {"region_id": region_id, "depart": depart, "arrive": depart + leg_days(from, region_id)}


static func route_reason(state: GameState, region_id: String) -> String:
	var closed := closed_reason(state)
	if closed != "":
		return closed
	if not state.regions.has(region_id):
		return TEXT.unknown
	if Elections.access(state.regions[region_id]) <= 0.0:
		return TEXT.no_vote
	var planned := stops(state)
	if planned.any(func(s): return String(s.region_id) == region_id):
		return TEXT.twice
	if planned.size() >= MAX_STOPS:
		return TEXT.full
	if int(next_stop(state, planned, region_id).arrive) > last_day(state):
		return TEXT.late
	return ""


## A stop the bus has not set off towards: it leaves today or later.
static func removable(state: GameState, stop: Dictionary) -> bool:
	return int(stop.depart) >= state.day_index


static func _route(state: GameState, region_id: String) -> Dictionary:
	var reason := route_reason(state, region_id)
	if reason != "":
		return _error(reason)
	var planned := stops(state)
	planned.append(next_stop(state, planned, region_id))
	_store(state, planned)
	return {"ok": true, "quiet": true}


static func _cancel(state: GameState, region_id: String) -> Dictionary:
	var closed := closed_reason(state)
	if closed != "":
		return _error(closed)
	var planned := stops(state)
	var at := planned.find_custom(func(s): return String(s.region_id) == region_id)
	if at < 0:
		return _error(TEXT.not_planned)
	if not removable(state, planned[at]):
		return _error(TEXT.visited if int(planned[at].arrive) <= state.day_index else TEXT.under_way)
	var kept := planned.slice(0, at)
	for stop in planned.slice(at + 1):
		kept.append(next_stop(state, kept, String(stop.region_id)))
	_store(state, kept)
	return {"ok": true, "quiet": true}


static func _store(state: GameState, planned: Array) -> void:
	if planned.is_empty():
		state.campaign_meta.erase(Elections.BUS_KEY)
	else:
		state.campaign_meta[Elections.BUS_KEY] = {"stops": planned}


static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message}
