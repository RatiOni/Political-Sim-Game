extends SceneTree

## Records what the map grows from each region's day-one population: every
## city's town tiles, each region's hamlets, houses per hamlet and lit share,
## at the day-one population and at the GROWTH multiples of it. Run before a
## change to the country's population to write the baseline that
## tests/map/test_population_rescale.gd holds the map to.

const NativeGameScript = preload("res://scripts/native/native_game.gd")
const OUT := "res://tests/map/data/growth_baseline.json"
const GROWTH: Array[float] = [1.0, 1.15, 1.3, 1.6, 2.0, 3.0]


func _initialize() -> void:
	_run.call_deferred()


static func day_one_rows(tree: SceneTree) -> Array:
	var game = NativeGameScript.new()
	tree.root.add_child(game)
	var r: Dictionary = game.new_campaign({"country_id": "ardenia", "background_id": "none",
		"difficulty_id": "normal", "opening_role": "contextual", "seed": 424242})
	assert(r.get("ok", false), "campaign starts")
	var rows: Array = game.snapshot()["regions"]
	game.queue_free()
	return rows


## Everything the map draws from population, region by region.
static func measure(rows: Array) -> Dictionary:
	var geo := MapGeometry.load_world()
	var out := {}
	for row in rows:
		var rid := String(row["id"])
		var base := float(row["population"])
		var stages := []
		for g in GROWTH:
			var p := base * g
			var towns := []
			for city in GrowthLayers._cities_in_claim_order(geo):
				if city["region"] == rid:
					towns.append(GrowthLayers.town_tiles(p * GrowthLayers._city_share(city, geo), city["capital"]))
			var houses := []
			for i in GrowthLayers.hamlet_count(p):
				houses.append(GrowthLayers._hamlet_houses(p, i))
			stages.append({"towns": towns, "hamlets": GrowthLayers.hamlet_count(p), "houses": houses,
				"lit": snappedf(GrowthLayers.lit_share(0.5, p), 0.0001)})
		out[rid] = stages
	return out


func _run() -> void:
	var data := measure(day_one_rows(self))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT.get_base_dir()))
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t", true))
	f.close()
	print("baseline: %d regions -> %s" % [data.size(), OUT])
	quit(0)
