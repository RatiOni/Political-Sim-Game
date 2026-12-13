class_name RegionCity
extends RefCounted

## A region's figures read for the parts of the app that only need a summary
## of its town (the ambience bed picks a street sound by size and harbour).
## The picture itself is `RegionView` → `RegionScene` / `RegionBake`.


static func is_harbour(id: String) -> bool:
	return id in ["kelvet", "vetrenka"]


static func _f(region: Dictionary, key: String, fallback: float = 0.0) -> float:
	return clampf(float(region.get(key, fallback)), 0.0, 1.0)


static func data_from(region: Dictionary) -> Dictionary:
	var id := String(region.get("id", ""))
	var population := 0.5
	if region.has("population_share"):
		population = clampf(float(region["population_share"]) / 0.22 * 0.9, 0.15, 1.3)
	var program := ""
	if region.get("active_program") is Dictionary:
		program = String((region["active_program"] as Dictionary).get("program_id", ""))
	var pressure := _f(region, "pressure")
	return {
		"id": id,
		"seed": absi(hash(id)),
		"development": _f(region, "development", 0.5),
		"reach": _f(region, "state_reach", 0.5),
		"pressure": pressure,
		"unemployment": _f(region, "unemployment", 0.1),
		"population": population,
		"trouble": clampf(maxf(pressure, _f(region, "insurgency")) + (0.25 if bool(region.get("civil_war", false)) else 0.0), 0.0, 1.0),
		"program": program,
		"control": String(region.get("control", "full")),
	}


## The mood the figures put the street in.
static func mood(d: Dictionary) -> String:
	var trouble := float(d.get("trouble", 0.0))
	if trouble >= 0.65:
		return "unrest"
	if trouble >= 0.35:
		return "restless"
	return "calm"
