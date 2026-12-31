extends SceneTree

## The foreign ministry's wall map is the game's own world (before,
## it looked like Earth): its land is the world map's, each
## government is pinned on its own country, Ardenia is picked out where it
## really is, and the legend and compass keep to open sea.

const T = preload("res://scripts/native/testing/test_support.gd")

var _index: Image
var _ids: Array = []


func _initialize() -> void:
	var t = T.new()
	_index = (load(WorldMap.NATIONS) as Texture2D).get_image()
	_index.convert(Image.FORMAT_L8)
	_ids = (JSON.parse_string(FileAccess.get_file_as_string(WorldMap.DATA)) as Dictionary).keys()
	var foreign: Array = []
	for file in DirAccess.get_files_at("res://data/native/countries"):
		if file.ends_with(".json") and file != "ardenia.json":
			foreign.append(file.get_basename())
	t.truth(foreign.size() >= 30, "there are foreign governments to pin (%d)" % foreign.size())

	# Every pin stands on its own country, in the frame, and clear of the others.
	var astray := []
	var hidden := []
	var covered := []
	for id: String in foreign:
		var p := RoomForeign.place(id)
		if not RoomForeign.MAP.has_point(p) or _country_at(p) != id:
			astray.append("%s on '%s'" % [id, _country_at(p)])
		for card: Rect2 in [RoomForeign.LEGEND, RoomForeign.ROSE]:
			if card.intersects(RoomForeign.pin_head(p)):
				covered.append(id)
		for other: String in foreign + ["ardenia"]:
			if other != id and RoomForeign.pin_head(p).intersects(RoomForeign.pin_head(RoomForeign.place(other))):
				hidden.append("%s under %s" % [id, other])
	t.equal(astray, [], "every government's pin stands on its own country's land")
	t.equal(hidden, [], "and no two pins overlap")
	t.equal(covered, [], "and none is under the legend or the compass")
	t.equal(_country_at(RoomForeign.place("ardenia")), "ardenia", "Ardenia's marker is on Ardenia")
	t.truth(not RoomForeign.has_place("atlantis"), "a country the world does not have has no place")
	t.truth(RoomForeign.has_place("krasova"), "and one it has, does")

	# The printed land is the world's: land where it has land, sea where it has sea.
	var print_ := RoomForeign.world_print().get_image()
	var cell := RoomForeign.MAP.size / Vector2(print_.get_size())
	var land := 0
	var sea := 0
	var wrong := 0
	var under := 0
	var edge := 0
	for y in print_.get_height():
		for x in print_.get_width():
			var at := RoomForeign.MAP.position + (Vector2(x, y) + Vector2(0.5, 0.5)) * cell
			var id := _country_at(at)
			var ink := print_.get_pixel(x, y)
			land += int(id != "")
			sea += int(id == "")
			edge += int(id != "" and (x == 0 or y == 0 or x == print_.get_width() - 1 or y == print_.get_height() - 1))
			wrong += int((ink.a > 0.0) != (id != ""))
			under += int(id != "" and (RoomForeign.LEGEND.has_point(at) or RoomForeign.ROSE.has_point(at)))
			if id == "ardenia" and ink.to_rgba32() != RoomForeign.HOME_LAND.to_rgba32():
				wrong += 1
	t.truth(land > 1500 and sea > 1500, "the map has land and sea to compare (%d, %d)" % [land, sea])
	t.equal(wrong, 0, "the wall map's land is the world's own, with Ardenia in cream")
	t.equal(edge, 0, "and all of it is in the frame, with sea all round")
	t.near(RoomForeign.WORLD.size.aspect(), RoomForeign.MAP.size.aspect(), 0.01, "at its own proportions")
	t.equal(under, 0, "the legend and the compass lie on open sea")
	t.truth(RoomForeign.world_print() == RoomForeign.world_print(), "the print is made once and kept")
	quit(t.finish())


## The country the shipped world map has at a point of the room, "" for sea.
func _country_at(p: Vector2) -> String:
	var s := Vector2i((RoomForeign.WORLD.position + (p - RoomForeign.MAP.position) / RoomForeign.MAP.size * RoomForeign.WORLD.size).floor())
	if not Rect2i(Vector2i.ZERO, _index.get_size()).has_point(s):
		return ""
	var i := _index.get_pixelv(s).r8
	return "" if i == 0 else String(_ids[i - 1])
