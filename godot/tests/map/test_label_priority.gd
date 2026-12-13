extends SceneTree

## Map labels at 1280 (bug hunt on 4f27099): "Duvins" overprinted "D A R E V"
## and pushed Vetrenka's SEPARATIST badge away from its name. A city name now
## avoids the spot a region name or badge wants when another slot is free,
## and a non-capital city name gives way to a region name or badge that has
## nowhere else to go. The capital never gives way.

const TestSupportScript = preload("res://scripts/native/testing/test_support.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t = TestSupportScript.new()
	var labels := MapLabels.new()
	root.add_child(labels)
	var dot := Rect2(100, 100, 4, 4)

	# A free slot away from the wanted spot is taken over the nearest one.
	labels._wanted.append(Rect2(104, 90, 120, 24))   # right of the dot
	labels._place_beside("Duvinsk", dot, 13, Color.WHITE, false, true)
	t.equal(labels._pending.size(), 1, "the city name is placed")
	var placed: Rect2 = labels._pending[0][4]
	t.truth(not placed.intersects(labels._wanted[0]), "it avoids the spot the region name wants")
	labels._pending.clear()
	labels._taken.clear()
	labels._wanted.clear()

	# Without a wanted spot the nearest slot (right of the dot) is used.
	labels._place_beside("Duvinsk", dot, 13, Color.WHITE, false, true)
	t.truth((labels._pending[0][4] as Rect2).position.x > dot.end.x, "with nothing wanted it sits right of its dot")
	labels._pending.clear()
	labels._taken.clear()

	# A region name over pending names: the town yields, the capital stays.
	labels._place_beside("Duvinsk", dot, 13, Color.WHITE, false, true)
	labels._place_beside("Vashtera", Rect2(100, 140, 4, 4), 15, Color.WHITE, true, true)
	var town_rect: Rect2 = labels._pending[0][4]
	var capital_rect: Rect2 = labels._pending[1][4]
	labels.dropped = 0
	labels._yield_cities(town_rect.merge(capital_rect))
	t.equal(labels._pending.size(), 1, "only one city name is left")
	t.equal(String(labels._pending[0][0]), "Vashtera", "the capital never gives way")
	t.equal(labels.dropped, 1, "the yielded name is counted as dropped")
	t.truth(not labels._taken.has(town_rect), "and its space is freed")

	# Padding alone does not cost a name its place.
	labels._yield_cities(Rect2(capital_rect.end.x + 1.0, capital_rect.position.y, 40, 10))
	t.equal(labels._pending.size(), 1, "a rect only touching a name's padding takes nothing")
	quit(t.finish())
