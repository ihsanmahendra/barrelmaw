class_name MenuReveal
extends RefCounted
## The main menu fills up as the voyage goes on (design/gdd/first-session.md). A button appears once its step is
## reached and never disappears; bubbles and cards that introduce it are shown once.
##
## Keys: "crate" (daily crate button), "howto" (the text link), "treasury", "cargo", "daily" (Daily Haul),
## "log" (Captain's Log) and "bench" (the bench in the Cargo Hold; it has no button of its own).

const KEYS: Array = ["crate", "howto", "treasury", "cargo", "daily", "log", "bench"]
const LATE_STAGE: int = 10  # clearing it brings the Daily Haul and the Captain's Log
# Keys introduced by a one-line bubble, and by a card. The others need no introduction.
const BUBBLES: Dictionary = {
	"crate": "A crate a day. Open it.",
	"cargo": "A card is ready to merge!",
	"bench": "New: bench cards in the Cargo Hold.",
}
const CARDS: Array = ["daily", "log"]


## Whether the player has got to the step that brings `key`.
static func reached(key: String) -> bool:
	var st := SaveData.pack_state()
	match key:
		"crate", "howto":
			return SaveData.stars(0) > 0
		"treasury":  # the first chest has been opened
			return bool(st["first_crate_done"]) or int(st["daily"]["claimed"]) > 0 or not (st["pending"] as Array).is_empty() \
				or int(st["pity"]["since_epic"]) > 0 or int(st["pity"]["since_legendary"]) > 0
		"cargo":
			return Collection.ready_count(st, GameData.cards) > 0 or not (st["level"] as Dictionary).is_empty()
		"daily", "log":
			return SaveData.stars(LATE_STAGE - 1) > 0
		"bench":
			return Collection.bench_open(SaveData.highest_unlocked())
	return false


## Whether the menu shows `key`. Remembers it, so the button stays even if the state changes later.
static func visible(key: String) -> bool:
	if SaveData.menu_flag("show_" + key):
		return true
	if not reached(key):
		return false
	SaveData.set_menu_flag("show_" + key)
	return true


## True while a shown item still has to be introduced.
static func untold(key: String) -> bool:
	return visible(key) and not SaveData.menu_flag("told_" + key)


static func mark_told(key: String) -> void:
	SaveData.set_menu_flag("told_" + key)


## Shows every button with nothing left to introduce, as a long-standing player sees the menu (debug saves
## and tests). The Daily Haul and the bench still wait for their stages.
static func show_all() -> void:
	for key in KEYS:
		SaveData.set_menu_flag("show_" + key)
		SaveData.set_menu_flag("told_" + key)
