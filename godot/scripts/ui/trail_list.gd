class_name TrailList
extends VBoxContainer

## COMMITMENTS at the top of the Record desk: open commitments, then settled
## ones; a row opens its trail beneath it. Rebuilt only when its inputs change.

signal selected(id: int)
signal lever_requested(desk: String, target: String)

var _model: Dictionary = {}
var _compact := false
var _selected := 0
var _key := 0
## A kind filter (S2-7: a dropdown, never arrow cycles). "" shows every kind.
var _kind := ""
var _filter := OptionButton.new()
## A who filter: a region, party or group the commitment touches ("kind:id").
var _who := ""
var _who_filter := OptionButton.new()
var _who_keys: Array = [""]
const KINDS := [["", "Every kind"], ["law", "Laws"], ["programme", "Programmes"], ["deal", "Coalition deals"], ["promise", "Promises"]]


func _init() -> void:
	name = "TrailList"
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	_filter.name = "TrailKindFilter"
	_filter.custom_minimum_size = Vector2(220, 28)
	_filter.fit_to_longest_item = false
	_filter.tooltip_text = "Show one kind of commitment"
	for kind in KINDS:
		_filter.add_item(kind[1])
	_filter.item_selected.connect(func(index: int) -> void:
		_kind = String(KINDS[index][0])
		_rebuild())
	_who_filter.name = "TrailWhoFilter"
	_who_filter.custom_minimum_size = Vector2(220, 28)
	_who_filter.fit_to_longest_item = false
	_who_filter.tooltip_text = "Show what touches one region, party or group"
	_who_filter.item_selected.connect(func(index: int) -> void:
		_who = String(_who_keys[index])
		_rebuild())


func refresh(model: Dictionary, compact: bool) -> void:
	_model = model
	_compact = compact
	_fill_who()
	_rebuild()


## Open (or close, when already open) the commitment with this id.
func select(id: int) -> void:
	_selected = 0 if id == _selected else id
	_rebuild()
	selected.emit(_selected)


## Open this commitment, never toggling it shut (a link from another desk or
## Find). A kept filter must not hide it.
func open(id: int) -> void:
	_kind = ""
	_filter.select(0)
	_who = ""
	if _who_filter.item_count > 0:
		_who_filter.select(0)
	if id != _selected:
		select(id)
	else:
		_rebuild()


func _rebuild() -> void:
	var key := [_model, _compact, _selected, _kind, _who].hash()
	if key == _key:
		return
	_key = key
	# The filter outlives a rebuild (it keeps its choice); lift it out first.
	for f: Control in [_filter, _who_filter]:
		if f.get_parent() != null:
			f.get_parent().remove_child(f)
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var open: Array = filtered(order(_model.get("open", []), bool(_model.get("in_government", true))), _kind).filter(touches.bind(_who))
	var settled: Array = filtered(_model.get("settled", []), _kind).filter(touches.bind(_who))
	var top := HBoxContainer.new()
	top.name = "TrailTop"
	var heading := Label.new()
	heading.name = "TrailHeading"
	heading.theme_type_variation = &"Section"
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.text = "COMMITMENTS  /  %d of %d" % [int(_model.get("open_count", _model.get("open", []).size())), int(_model.get("limit", 12))]
	top.add_child(heading)
	top.add_child(_who_filter)
	top.add_child(_filter)
	add_child(top)
	if open.is_empty() and settled.is_empty():
		add_child(_muted("Nothing committed yet. A bill you table becomes a commitment."))
	for row: Dictionary in open:
		_add_row(row, "TrailRow")
	if not settled.is_empty():
		add_child(_muted("Settled"))
		for row: Dictionary in settled:
			_add_row(row, "TrailSettled")


## The regions, parties and groups any commitment names, as {"kind:id": name}.
static func touched(rows: Array) -> Dictionary:
	var out := {}
	for r: Dictionary in rows:
		for w: Dictionary in r.get("who", []):
			if String(w.get("kind", "")) in ["party", "group"]:
				out["%s:%s" % [w.kind, w.id]] = String(w.get("name", w.id))
		for p: Dictionary in r.get("where", []):
			out["region:%s" % p.get("id", "")] = String(p.get("name", ""))
	return out


static func touches(row: Dictionary, who: String) -> bool:
	return who == "" or touched([row]).has(who)


## Refill the who dropdown from the model, keeping the choice while it still exists.
func _fill_who() -> void:
	var names := touched(_model.get("open", []) + _model.get("settled", []))
	var keys: Array = names.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return [a.get_slice(":", 0), names[a]] < [b.get_slice(":", 0), names[b]])
	keys.push_front("")
	if keys == _who_keys and _who_filter.item_count > 0:
		return
	_who_keys = keys
	if not names.has(_who):
		_who = ""
	_who_filter.clear()
	for k: String in keys:
		_who_filter.add_item("Everyone, everywhere" if k == "" else String(names[k]))
	_who_filter.select(_who_keys.find(_who))


static func filtered(rows: Array, kind: String) -> Array:
	return rows if kind == "" else rows.filter(func(r: Dictionary) -> bool: return String(r.get("kind", "")) == kind)


## Out of office, promises come first; the order is otherwise newest first, as given.
static func order(rows: Array, in_government: bool) -> Array:
	if in_government:
		return rows
	var out := rows.filter(func(r: Dictionary) -> bool: return String(r.get("kind", "")) == "promise")
	out.append_array(rows.filter(func(r: Dictionary) -> bool: return String(r.get("kind", "")) != "promise"))
	return out


## Open rows are TrailRow<id>, settled ones TrailSettled<id>, so "the open
## commitments" is a name search.
func _add_row(row: Dictionary, prefix: String) -> void:
	var line := TrailRow.new()
	line.setup(row, _compact)
	line.name = "%s%d" % [prefix, int(row["id"])]
	line.picked.connect(select)
	add_child(line)
	if int(row["id"]) == _selected:
		var view := TrailView.new()
		view.setup(row)
		view.lever_requested.connect(func(desk: String, target: String) -> void: lever_requested.emit(desk, target))
		add_child(view)


static func _muted(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = &"Muted"
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	return label
