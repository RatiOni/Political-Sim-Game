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
	return {
		"id": id,
		"seed": absi(hash(id)),
		"development": _f(region, "development", 0.5),
		"reach": _f(region, "state_reach", 0.5),
		"pressure": _f(region, "pressure"),
		"unemployment": _f(region, "unemployment", 0.1),
		"population": population,
		"trouble": RegionScene.trouble_of(region),
		"program": program,
		"control": String(region.get("control", "full")),
	}


## One line under the dossier's picture, saying what the picture shows and why. It
## reads the scene's own steps, so it cannot name what is not there.
static func caption(region: Dictionary) -> String:
	var parts: Array[String] = []
	var development := _f(region, "development")
	if development > 0.7:
		parts.append("a well-kept street")
	elif development < 0.35:
		parts.append("little has been built here")
	var unemployment := _f(region, "unemployment")
	if unemployment >= RegionScene.WORK_STOPS:
		parts.append("shuttered windows where the work went")
	elif unemployment < 0.08:
		parts.append("few are out of work")
	var trouble := RegionScene.trouble_of(region)
	if trouble > RegionScene.BARRICADE:
		parts.append("barricades on the road")
	elif trouble > RegionScene.PROTEST:
		parts.append("a crowd in the street")
	elif trouble > GrowthLayers.TROUBLE_FLOOR:
		parts.append("smoke over the roofs")
	elif trouble > 0.4:
		parts.append("an uneasy quiet")
	if String(region.get("control", "")) == "separatist":
		parts.append("another flag over the town hall")
	elif _f(region, "state_reach") <= RegionScene.HALL_OPEN:
		parts.append("the town hall is shut")
	if parts.is_empty():
		return "An ordinary month."
	var text := "; ".join(parts)
	return text.substr(0, 1).to_upper() + text.substr(1) + "."


## The mood the figures put the street in.
static func mood(d: Dictionary) -> String:
	var trouble := float(d.get("trouble", 0.0))
	if trouble >= 0.65:
		return "unrest"
	if trouble >= 0.35:
		return "restless"
	return "calm"
