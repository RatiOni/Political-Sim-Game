extends RefCounted

## The campaign bus as the dashboard sees it: empty outside the month before a
## vote. Rebuilt every day, so it reads only what the strip and the map draw.

const Bus = preload("res://scripts/native/actions/stage/campaign_bus.gd")
const Roads = preload("res://scripts/map/bus_roads.gd")
## The rival's tour is drawn only: a day's rally at each of these many stops.
const RIVAL_STOPS := 8


static func read_model(state: GameState) -> Dictionary:
	if Bus.closed_reason(state) != "":
		return {}
	var names := _names()
	var own := state.player.faction_id
	var planned := Bus.stops(state)
	var stops: Array = []
	for stop in planned:
		var region: RegionState = state.regions[String(stop.region_id)]
		stops.append({"region_id": region.id, "name": names.get(region.id, region.id),
			"depart": int(stop.depart), "arrive": int(stop.arrive), "date": Bus.date_text(state, int(stop.arrive)),
			"arrived": int(stop.arrive) <= state.day_index, "removable": Bus.removable(state, stop),
			"before": float(Elections.base_support(state, region).get(own, 0.0)),
			"after": float(Elections.local_support(state, region).get(own, 0.0))})
	var ids: Array = state.regions.keys()
	ids.sort()
	var choices: Array = []
	for id: String in ids:
		var region: RegionState = state.regions[id]
		if Elections.access(region) <= 0.0 or planned.any(func(s): return String(s.region_id) == id):
			continue
		var arrive := int(Bus.next_stop(state, planned, id).arrive)
		choices.append({"region_id": id, "name": names.get(id, id), "arrive": arrive,
			"date": Bus.date_text(state, arrive) if arrive <= Bus.last_day(state) else Bus.TEXT.after_vote,
			"reason": Bus.route_reason(state, id),
			"poll": float(Elections.local_support(state, region).get(own, 0.0))})
	var capital := Roads.capital()
	return {"day_index": state.day_index, "days_left": Bus.last_day(state) - state.day_index + 1,
		"max_stops": Bus.MAX_STOPS, "capital": names.get(capital, capital), "own": own, "stops": stops,
		"choices": choices, "rival": _rival(state)}


## The regions the rival is strongest in, from the month's first day.
static func _rival(state: GameState) -> Dictionary:
	var rival: Faction = ReactionsSim._rival(state)
	if rival == null:
		return {}
	var strength := func(id: String) -> float:
		return float(state.regions[id].support_anchor.get(rival.id, rival.support)) * RegionsSim.population_weight(state, id)
	var ids: Array = state.regions.keys().filter(func(id): return Elections.access(state.regions[id]) > 0.0)
	ids.sort_custom(func(a: String, b: String) -> bool:
		var x: float = strength.call(a)
		var y: float = strength.call(b)
		return x > y or (x == y and a < b))
	var stops: Array = []
	var from := Roads.capital()
	var depart := state.day_index - (state.day - 1)
	for id: String in ids.slice(0, RIVAL_STOPS):
		var arrive := depart + Bus.leg_days(from, id)
		stops.append({"region_id": id, "depart": depart, "arrive": arrive})
		depart = arrive + 1
		from = id
	return {"party": rival.id, "stops": stops}


static func _names() -> Dictionary:
	var profiles: Dictionary = ContentRepository.load_all().get("catalogs", {}).get("regions_and_programs", {}).get("region_profiles", {})
	var out := {}
	for id in profiles:
		out[id] = String(profiles[id].get("name", String(id).capitalize()))
	return out
