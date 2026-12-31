class_name StatusNotice
extends Node

## One line of feedback for what the player just did: in the header for a few
## seconds, green or red, then gone; the footer keeps the last one. The header
## used to keep only a message's last word, so "SAVED / READY" showed "READY"
## and a save looked like nothing had happened.

## A notice took the footer line.
signal line_taken

var seconds := 3.0
var _header: Label
var _footer: Label
var _timer := Timer.new()


func bind(header: Label, footer: Label) -> void:
	_header = header
	_footer = footer
	_timer.one_shot = true
	_timer.timeout.connect(func() -> void: _header.text = "")
	add_child(_timer)
	_header.text = ""
	_footer.text = ""


## A line of news for the wire band alone; the next notice replaces it.
func wire(line: String) -> void:
	_footer.text = line


## The header shows `short`, or the message when it fits the header budget,
## or REFUSED / DONE; the footer keeps the whole sentence (U21), unless the
## notice is routine enough for the header alone (`line` false).
func say(message: String, failed: bool = false, short: String = "", line: bool = true) -> void:
	if short == "":
		short = message if TextBudget.fits(message, TextBudget.HEADER_NOTICE) else ("REFUSED" if failed else "DONE")
	_header.text = short
	_header.tooltip_text = message
	_header.add_theme_color_override("font_color", UiPalette.BAD if failed else UiPalette.GOOD)
	if line:
		_footer.text = message
		line_taken.emit()
	_timer.start(seconds)
