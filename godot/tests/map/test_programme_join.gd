extends SceneTree

## The sim's finished programmes reach the map: a programme run to completion
## in Anera puts its building by Anera's city, and none stands before
## (living map step 4 joined to programmes_done).

const T = preload("res://scripts/native/testing/test_support.gd")
const P = preload("res://tests/native/test_regional_program_actions.gd")

const REGION := "anera"
const PROGRAMME := "public_works"


func _initialize() -> void:
	_run.call_deferred()


func _row(region: RegionState) -> Dictionary:
	return {"id": region.id, "control": region.control, "unemployment": 0.0,
		"programmes_done": region.programmes_done.duplicate(true)}


func _run() -> void:
	var t := T.new()
	var content := ContentRepository.load_all()
	var state := P._state(content)
	var programmes: Array = RegionsSim._program_definitions().keys()
	var sprites := {}
	for id in programmes:
		t.truth(ProgrammeSites.BUILDING.has(id), "%s has a building on the map" % id)
		var sprite: String = ProgrammeSites.BUILDING.get(id, "")
		t.truth(AsciiTerrain.OVERLAY.has(sprite), "%s's building %s is drawn by the terrain" % [id, sprite])
		sprites[sprite] = true
	# Each programme reads as itself on the map: no two share a building.
	t.equal(sprites.size(), programmes.size(), "%d programmes, %d distinct buildings" % [programmes.size(), sprites.size()])
	t.truth(sprites.size() >= 15, "all fifteen programmes are on the map")
	var geo := MapGeometry.load_world()
	var tiles := TileBaker.load_tiles()
	var region: RegionState = state.regions[REGION]
	t.truth(bool(RegionalProgramActions.start(state, REGION, PROGRAMME, content).get("ok", false)), "the programme starts")
	var duration: int = state.regional_programs[-1].duration
	for i in duration - 1:
		state.turn += 1
		RegionsSim.simulate(state)
	t.equal(ProgrammeSites.sites([_row(region)], geo, tiles, {}).size(), 0, "a running programme has no building yet")
	state.turn += 1
	RegionsSim.simulate(state)
	var built := ProgrammeSites.sites([_row(region)], geo, tiles, {})
	t.equal(built.values(), ["works"], "once finished, its crane and new housing stand")
	var cell: Vector2i = built.keys()[0] if not built.is_empty() else Vector2i(-1, -1)
	t.equal(TileBaker.region_at_tile(tiles, cell), geo.region_ids.find(REGION), "inside Anera")
	quit(t.finish())
