extends SceneTree

## The source of the Needs You category marks (visual polish, item 5): one
## 16x16 hand-pixelled mark per kind of business, drawn the way the trail's
## marks are (`trail_icons_src.gd`: "#" body, "+" light, "-" shade, "."
## clear, a 1-pixel dark outline round every solid pixel). Which tag takes
## which mark is `NeedsMarks.MARK_OF`. Re-run to rewrite the PNGs:
## godot --headless --path godot --script res://tools/needs_marks_src.gd

const Trail = preload("res://tools/trail_icons_src.gd")
const OUT := "res://assets/ui/needs/%s.png"

## A globe: meridians and parallels.
const DIPLOMATIC := [
	"................",
	".....######.....",
	"...##..##..##...",
	"..#...#..#...#..",
	".#...#....#...#.",
	".#...#....#...#.",
	".##############.",
	".#...#....#...#.",
	".#...#....#...#.",
	".##############.",
	".#...#....#...#.",
	"..#...#..#...#..",
	"...##..##..##...",
	".....######.....",
	"................",
	"................",
]
## A stack of coins.
const ECONOMIC := [
	"................",
	"................",
	"....########....",
	"...#++++++++#...",
	"...##########...",
	"...#--------#...",
	"...##########...",
	"...#++++++++#...",
	"...##########...",
	"...#--------#...",
	"...##########...",
	"...#++++++++#...",
	"...##########...",
	"....########....",
	"................",
	"................",
]
## The assembly's dome over its colonnade.
const POLITICAL := [
	"................",
	".......##.......",
	".......##.......",
	".....######.....",
	"....##++++##....",
	"...#++++++++#...",
	"..############..",
	"..#.#.#..#.#.#..",
	"..#.#.#..#.#.#..",
	"..#.#.#..#.#.#..",
	"..#.#.#..#.#.#..",
	".##############.",
	"################",
	"................",
	"................",
	"................",
]
## A quartered shield.
const SECURITY := [
	"................",
	"..############..",
	"..#++++##----#..",
	"..#++++##----#..",
	"..#++++##----#..",
	"..############..",
	"..#----##++++#..",
	"..#----##++++#..",
	"...#---##+++#...",
	"...#---##+++#...",
	"....#--##++#....",
	".....#-##+#.....",
	"......####......",
	".......##.......",
	"................",
	"................",
]
## Two people, side by side.
const SOCIAL := [
	"................",
	"................",
	"...##......##...",
	"..####....####..",
	"..####....####..",
	"...##......##...",
	"................",
	".######..######.",
	".######..######.",
	".######..######.",
	".######..######.",
	".######..######.",
	".##..##..##..##.",
	".##..##..##..##.",
	"................",
	"................",
]
## A minister's case.
const CABINET := [
	"................",
	"................",
	"................",
	"......####......",
	".....#....#.....",
	".##############.",
	".#++++++++++++#.",
	".#++++++++++++#.",
	".######++######.",
	".#-----##-----#.",
	".#------------#.",
	".#------------#.",
	".##############.",
	"................",
	"................",
	"................",
]
## Anything else: a mark of attention.
const OTHER := [
	"................",
	"......####......",
	"......#++#......",
	"......#++#......",
	"......#++#......",
	"......#++#......",
	".......##.......",
	".......##.......",
	".......##.......",
	"................",
	"......####......",
	"......####......",
	"................",
	"................",
	"................",
	"................",
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://assets/ui/needs"))
	var marks := {
		"diplomatic": [DIPLOMATIC, UiPalette.TEXT_DIM],
		"economic": [ECONOMIC, UiPalette.GOLD],
		"political": [POLITICAL, UiPalette.TEXT_DIM],
		"security": [SECURITY, UiPalette.BAD],
		"social": [SOCIAL, UiPalette.TEXT_DIM],
		"cabinet": [CABINET, UiPalette.TEXT_DIM],
		"other": [OTHER, UiPalette.WARN],
	}
	for name in marks:
		var err := Trail.paint(marks[name][0], marks[name][1]).save_png(OUT % name)
		if err != OK:
			push_error("could not write %s" % name)
	quit()
