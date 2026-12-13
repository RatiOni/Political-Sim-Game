class_name NeedsMarks
extends RefCounted

## Which mark a Needs You row carries (visual polish, item 5): one small
## picture per kind of business, so a glance down the column says what each
## row is about before its words are read. The tag is the row's `tag_name`:
## an event's category, or the alert kinds `Alerts.rows` adds. The PNGs are
## 16x16, drawn by `tools/needs_marks_src.gd`; show them at 16 px, or 32 px
## with nearest filtering.

const PATH := "res://assets/ui/needs/%s.png"
const MARK_OF := {
	"Diplomatic": "diplomatic", "Approach": "diplomatic",
	"Economic": "economic", "Budget": "economic",
	"Political": "political", "Faction": "political", "Opposition": "political", "Confidence": "political",
	"Security": "security", "Incident": "security", "Armed clash": "security",
	"Social": "social", "Domestic": "social",
	"Cabinet": "cabinet", "Ministry": "cabinet",
	"Wildcard": "other",
}
const FALLBACK := "other"


static func mark_of(tag: String) -> String:
	return MARK_OF.get(tag, FALLBACK)


static func texture(tag: String) -> Texture2D:
	return load(PATH % mark_of(tag)) as Texture2D
