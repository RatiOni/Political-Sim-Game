class_name InitiativeLook
extends RefCounted

## One colour, one two-letter mark and one thread style per initiative kind: the
## page's chips and the foreign room's threads both read this, so a trade
## negotiation is the same green dashed line everywhere.

const KINDS: Array[String] = ["improve", "meet", "trade", "aid", "bloc", "guarantee", "sanction", "play_off", "withdraw", "isf"]
const LOOK := {
	"improve": [Color(0.89, 0.60, 0.23), "IM", "solid"],
	"meet": [Color(0.93, 0.90, 0.78), "ME", "solid"],
	"trade": [Color(0.56, 0.66, 0.38), "TR", "dashed"],
	"aid": [Color(0.45, 0.62, 0.78), "AI", "solid"],
	"bloc": [Color(0.62, 0.50, 0.78), "BL", "double"],
	"guarantee": [Color(0.40, 0.70, 0.66), "DG", "double"],
	"sanction": [Color(0.83, 0.32, 0.25), "SN", "cut"],
	"play_off": [Color(0.85, 0.72, 0.35), "PO", "fork"],
	"withdraw": [Color(0.55, 0.52, 0.48), "EN", "cut"],
	"isf": [Color(0.55, 0.62, 0.50), "IS", "solid"],
}


static func colour(kind: String) -> Color:
	return LOOK[kind][0] if LOOK.has(kind) else UiPalette.TEXT_DIM


static func mark(kind: String) -> String:
	return LOOK[kind][1] if LOOK.has(kind) else "??"


static func style(kind: String) -> String:
	return LOOK[kind][2] if LOOK.has(kind) else "solid"
