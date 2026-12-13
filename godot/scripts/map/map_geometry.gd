class_name MapGeometry
extends RefCounted

const WORLD_PATH := "res://data/map/ardenia_world.json"

var extent_m := Vector2.ZERO
var region_ids: Array[String] = []
var seeds: Dictionary = {}
var weights: Dictionary = {}
## Extra growth points for a region beyond its seed: id -> Array of Vector2.
var anchors: Dictionary = {}
var cities: Array[Dictionary] = []
var routes: Array[Dictionary] = []
var ceasefire := PackedVector2Array()
var kesla := PackedVector2Array()
## The export's other rivers in the frame: {"points": PackedVector2Array, "discharge": float}.
var rivers: Array[Dictionary] = []
## Lesser named places: {"name", "point", and optional "coast", "harbour"}.
var towns: Array[Dictionary] = []
var byroads: Array[PackedVector2Array] = []
## Decoration sites by kind (marshes, parks, forts, estates): rows of [u, v, ...].
var details: Dictionary = {}


static func load_world(path: String = WORLD_PATH) -> MapGeometry:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		push_error("MapGeometry: %s is not a JSON object" % path)
		return null
	var data: Dictionary = parsed
	for key in ["extent_m", "regions", "cities", "routes", "ceasefire", "kesla"]:
		if not data.has(key):
			push_error("MapGeometry: %s is missing '%s'" % [path, key])
			return null
	var geo := MapGeometry.new()
	geo.extent_m = Vector2(float(data["extent_m"][0]), float(data["extent_m"][1]))
	for id in data["regions"]:
		geo.region_ids.append(String(id))
		geo.seeds[String(id)] = _vec(data["regions"][id])
	for id in data.get("weights", {}):
		geo.weights[String(id)] = float(data["weights"][id])
	for id in data.get("anchors", {}):
		geo.anchors[String(id)] = Array(_line(data["anchors"][id]))
	for c in data["cities"]:
		geo.cities.append({"name": String(c["name"]), "region": String(c["region"]),
			"point": _vec(c["point"]), "capital": bool(c.get("capital", false))})
	for r in data["routes"]:
		geo.routes.append({"kind": String(r["kind"]), "points": _line(r["points"])})
	geo.ceasefire = _line(data["ceasefire"])
	geo.kesla = _line(data["kesla"])
	for r in data.get("rivers", []):
		geo.rivers.append({"points": _line(r["points"]), "discharge": float(r.get("discharge", 0.0))})
	for t in data.get("towns", []):
		var town: Dictionary = t.duplicate()
		town["point"] = _vec(t["point"])
		geo.towns.append(town)
	for road in data.get("byroads", []):
		geo.byroads.append(_line(road))
	geo.details = data.get("details", {})
	return geo


static func _vec(v: Array) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))


static func _line(points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(_vec(p))
	return out
