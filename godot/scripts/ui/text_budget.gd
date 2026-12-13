class_name TextBudget
extends RefCounted

## The published character budgets for fixed slots at 1280x720 (the HUD
## rules). Tests check new text
## against these. A slot's text that carries a cost, deadline or lapse is never
## cut: it fits, or has a short form, or a taller fixed block.

const NEEDS_DETAIL := 30
const PARTY_NAME := 17
const VERDICT := 22
const HEADER_NOTICE := 12
const CAUSE_LABEL := 30


static func fits(text: String, budget: int) -> bool:
	return text.length() <= budget
