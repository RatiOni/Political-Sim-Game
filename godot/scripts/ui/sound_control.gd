class_name SoundControl
extends HBoxContainer

## A mute toggle and a master volume slider, bound to the `Ambience` autoload.
## Every instance (menu, header) stays in step through `settings_changed`.

var mute_button := CellToggle.new()
var slider := CellSlider.new()
var _ambience: Node


func _ready() -> void:
	_ambience = get_node_or_null("/root/Ambience")
	add_theme_constant_override("separation", 6)
	mute_button.toggle_mode = true
	# The header has no room to spare (test_header_fits); everywhere else the label fits whole.
	var in_header := get_parent() != null and get_parent().name == "Header"
	mute_button.focus_mode = Control.FOCUS_NONE if in_header else Control.FOCUS_ALL
	mute_button.custom_minimum_size = Vector2(80 if in_header else 104, 44)
	mute_button.tooltip_text = "Mute all sound"
	mute_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.tooltip_text = "Volume"
	add_child(mute_button)
	slider.custom_minimum_size.x = 150 if in_header else 220
	add_child(slider)
	if _ambience == null:
		return
	_sync()
	mute_button.toggled.connect(_ambience.set_muted)
	slider.value_changed.connect(_ambience.set_volume)
	_ambience.settings_changed.connect(_sync)


func _sync() -> void:
	mute_button.set_pressed_no_signal(_ambience.muted)
	mute_button.text = "MUTE"
	slider.set_value_no_signal(_ambience.volume)
	slider.mouse_filter = Control.MOUSE_FILTER_IGNORE if _ambience.muted else Control.MOUSE_FILTER_STOP
	slider.focus_mode = Control.FOCUS_NONE if _ambience.muted else Control.FOCUS_ALL
	slider.modulate.a = 0.5 if _ambience.muted else 1.0
