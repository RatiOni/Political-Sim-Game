extends SceneTree

## The ground round Ardenia belongs to its real neighbours, laid out as on
## the world map (Lorvaury, 22 Nov 2026 brief): Veldoria along the north and
## round the north-western shore, Ozmara to the south, Krasova north-east,
## Merova east, and Marisca's shore across the Aster Sea to the west. Those
## five, the countries inside the frame, are named; Borynia, wholly beyond
## it, is not.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _owner(n: Nations, at: Vector2) -> String:
	var per := n.image.get_width() / (TileBaker.GRID.x + AsciiTerrain.PAD.x * 2)
	var cell := (at * Vector2(TileBaker.GRID) + Vector2(AsciiTerrain.PAD)) * per
	var code := n.image.get_pixelv(Vector2i(cell)).r8
	return String(n.ids[code - 1]) if code > 0 else ""


func _run() -> void:
	var t = TestSupportScript.new()
	var n := Nations.load_baked()
	t.truth(n != null, "the neighbour bake loads")
	if n == null:
		quit(t.finish())
		return
	var named := n.labels.keys()
	named.sort()
	t.equal(named, ["krasova", "marisca", "merova", "ozmara", "veldoria"], "every country inside the frame is named, and no other")
	t.equal(_owner(n, Vector2(0.30, 0.06)), "veldoria", "Veldoria holds the north-western shore")
	t.equal(_owner(n, Vector2(0.55, 0.06)), "veldoria", "north of Ardenia is Veldoria")
	t.equal(_owner(n, Vector2(0.60, 0.95)), "ozmara", "south of Ardenia is Ozmara")
	t.equal(_owner(n, Vector2(0.05, 0.60)), "marisca", "across the Aster Sea to the west is Marisca")
	t.equal(_owner(n, Vector2(0.9, 0.2)), "krasova", "north-east is Krasova")
	t.equal(_owner(n, Vector2(0.85, 0.8)), "merova", "south-east is Merova")
	var tints := n.tints()
	t.truth(tints[n.ids.find("veldoria") + 1] != tints[n.ids.find("ozmara") + 1], "neighbours keep their own colours")
	quit(t.finish())
