extends SceneTree

## Faces match names: a person's `gender` picks the hair
## set and rules out beards on women; the rest of the face still comes from
## the id, and anyone without the field looks as before.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var women_ok := true
	var men_ok := true
	var rest_same := true
	var unset_same := true
	var long_hair := 0
	for i in 200:
		var id := "minister_%d" % i
		var f := PortraitGen.features(id, "f")
		var m := PortraitGen.features(id, "m")
		women_ok = women_ok and f["hair_style"] in PortraitGen.FEMALE_HAIR and f["facial_hair"] == "none"
		men_ok = men_ok and m["hair_style"] in PortraitGen.MALE_HAIR and m["hair_style"] not in ["long", "bun"]
		long_hair += 1 if f["hair_style"] in ["long", "bun"] else 0
		for key in f:
			if key not in ["hair_style", "facial_hair"]:
				rest_same = rest_same and f[key] == m[key]
		unset_same = unset_same and PortraitGen.features(id) == PortraitGen.features(id, "")
	t.truth(women_ok, "women draw only from the women's hair and never a beard")
	t.truth(men_ok, "men never draw long hair or a bun")
	t.truth(long_hair > 40, "long hair and buns are common among women (%d of 200)" % long_hair)
	t.truth(rest_same, "gender moves only hair and facial hair; the rest of the face is the id's")
	t.truth(unset_same, "no gender keeps today's face")
	var a := PortraitGen.generate("minister_7", Color.RED, "f")
	var b := PortraitGen.generate("minister_7", Color.RED, "m")
	t.truth(a.get_data() != b.get_data(), "the same id draws differently as a woman and a man")
	quit(t.finish())
