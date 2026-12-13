class_name Nations
extends RefCounted

## The real countries round Ardenia on its own map (`tools/bake_nations.gd`):
## which one owns each foreign sample, their colours and where their names go.

const PNG := "res://data/map/baked/nations.png"
const JSON_PATH := "res://data/map/baked/nations.json"
const WORLD := "res://data/map/world_countries.json"

var image: Image
var ids: Array = []
## id -> Vector2, normalised to the map (may lie outside 0..1, in the pad).
var labels: Dictionary = {}
var _colours: Dictionary = {}


static func load_baked() -> Nations:
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(JSON_PATH))
	var world: Variant = JSON.parse_string(FileAccess.get_file_as_string(WORLD))
	var tex := load(PNG) as Texture2D
	if not (doc is Dictionary) or not (world is Dictionary) or tex == null:
		return null
	var out := Nations.new()
	out.image = tex.get_image()
	out.image.convert(Image.FORMAT_L8)
	out.ids = doc["ids"]
	for id in doc["labels"]:
		out.labels[String(id)] = Vector2(float(doc["labels"][id][0]), float(doc["labels"][id][1]))
	for id in world:
		out._colours[String(id)] = Color.html(String(world[id]["paint"]))
	return out


## One colour per index (0 none), for the terrain shader.
func tints() -> PackedColorArray:
	var out := PackedColorArray()
	out.resize(40)
	for i in ids.size():
		if i + 1 < out.size():
			out[i + 1] = _colours.get(String(ids[i]), Color.BLACK)
	return out
