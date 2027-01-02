class_name BigFigures
extends HBoxContainer

## The header's few figures that keep the player in office, chosen by the
## situation: approval and stability in government, polling and credibility
## in opposition, and a live crisis gauge in the second slot.
## Serif figure over a mono key, with a trend glyph against last month.

const SLOT_WIDTH := 76.0
const SLOT_HEIGHT := 44.0
const CRISIS_SLOT := "crisis"

var _last: Dictionary = {}
var _prev: Dictionary = {}
var _month := -1


func _init() -> void:
	name = "BigFigures"
	add_theme_constant_override("separation", 10)


## Which figures the situation calls for: [[id, key, value 0..1], ...].
static func figures_for(snapshot: Dictionary) -> Array:
	var player: Dictionary = snapshot.get("player", {})
	var out: Array = []
	if bool(player.get("in_government", true)):
		out.append(["approval", "approval", float(player.get("approval", 0.0))])
		out.append(["stability", "stability", float(snapshot.get("headline", {}).get("value", 0.0))])
	else:
		var polling := 0.0
		for f in snapshot.get("factions", []):
			if String(f.get("id", "")) == String(player.get("party_id", "")):
				polling = float(f.get("support", 0.0))
		out.append(["polling", "polling", polling])
		out.append(["credibility", "credibility", float(snapshot.get("opposition", {}).get("credibility", 0.0))])
	var crisis := _crisis(snapshot)
	# Two slots always: a third widened the header past the window and slid the
	# whole dashboard left. The state panel keeps stability.
	if not crisis.is_empty():
		out[1] = crisis
	return out


## A live crisis takes a slot: an armed clash or a civil war.
static func _crisis(snapshot: Dictionary) -> Array:
	var escalation: Dictionary = snapshot.get("escalation", {})
	if bool(escalation.get("clash", false)):
		return [CRISIS_SLOT, "tension", float(escalation.get("tension", 0.0))]
	for region in snapshot.get("regions", []):
		if bool(region.get("civil_war", false)):
			return [CRISIS_SLOT, "civil war", 1.0]
	return []


func show_snapshot(snapshot: Dictionary) -> void:
	var month := int(snapshot.get("date", {}).get("turn", 0))
	if month != _month:
		_prev = _last.duplicate()
		_month = month
	var figures := figures_for(snapshot)
	while get_child_count() > figures.size():
		var extra := get_child(get_child_count() - 1)
		remove_child(extra)
		extra.queue_free()
	while get_child_count() < figures.size():
		add_child(_slot())
	for i in figures.size():
		var f: Array = figures[i]
		var slot := get_child(i)
		slot.name = "Figure_%s" % f[0]
		var value := float(f[2])
		_last[f[0]] = value
		var shown := "%.0f%%" % (value * 100.0) if f[0] != CRISIS_SLOT or f[1] == "tension" else "!"
		(slot.get_node("Value") as Label).text = shown
		var key := slot.get_node("Key") as Label
		key.text = String(f[1]).capitalize()
		var trend := ""
		if _prev.has(f[0]) and f[0] != CRISIS_SLOT:
			var delta := value - float(_prev[f[0]])
			if absf(delta) >= 0.005:
				trend = " ▲" if delta > 0.0 else " ▼"
				key.add_theme_color_override("font_color", UiPalette.GOOD if delta > 0.0 else UiPalette.BAD)
			else:
				key.remove_theme_color_override("font_color")
		(slot.get_node("Value") as Label).add_theme_color_override("font_color", UiPalette.BAD if f[0] == CRISIS_SLOT else UiPalette.good_scale(value) if f[0] in ["approval", "stability"] else UiPalette.TEXT)
		key.text += trend


func _slot() -> Control:
	var slot := VBoxContainer.new()
	slot.custom_minimum_size = Vector2(SLOT_WIDTH, SLOT_HEIGHT)
	slot.add_theme_constant_override("separation", -4)
	var value := Label.new()
	value.name = "Value"
	value.theme_type_variation = &"BigFigure"
	value.clip_text = true
	slot.add_child(value)
	var key := Label.new()
	key.name = "Key"
	key.theme_type_variation = &"Muted"
	key.add_theme_font_size_override("font_size", 11)
	key.clip_text = true
	slot.add_child(key)
	return slot
