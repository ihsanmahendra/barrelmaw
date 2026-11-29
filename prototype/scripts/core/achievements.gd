class_name Achievements
extends RefCounted
## Wanted Posters (design/gdd/achievements.md): twenty goals that each pay Doubloons once, claimed by a tap.
## Goals about progress count from the save, so old saves can claim them at once; goals about how a battle
## went ("deeds") count from the moment they are first done with this version.

# [id, name, goal, Doubloons]
const POSTERS: Array = [
	["first_blood", "First Blood", "Clear stage 1.", 20],
	["powder_monkey", "Powder Monkey", "Set off 3 bombs in one shot.", 40],
	["broadsider", "Broadsider", "Smash 15 barrels in one shot.", 40],
	["plunderer", "Plunderer", "Smash 40 barrels in one shot.", 100],
	["frugal", "Frugal", "Win with 10 or more cannonball hits left.", 40],
	["no_cards", "No Cards Needed", "Win a stage after stage 10 without playing a card.", 60],
	["last_gasp", "Last Gasp", "Win with a Last Shot.", 40],
	["clean_sweep", "Clean Sweep", "3 stars on 10 stages in a row.", 80],
	["elite_hunter", "Elite Hunter", "Clear all 10 elite stages.", 100],
	["kraken_slayer", "Kraken Slayer", "Beat all 3 Iron Kraken bosses.", 80],
	["tide_turner", "Tide Turner", "Beat all 4 Ghost Tide bosses.", 80],
	["skull_collector", "Skull Collector", "Beat all 3 Skull Storm bosses.", 80],
	["smith", "Smith", "Merge a card to level 3.", 40],
	["master_smith", "Master Smith", "Merge a card to level 5.", 100],
	["treasure_keeper", "Treasure Keeper", "Own all 4 Transcended cards.", 150],
	["regular", "Regular", "Win 7 Daily Hauls.", 60],
	["devoted", "Devoted", "Win 30 Daily Hauls.", 150],
	["day_captain", "Day Captain", "Clear stage 50.", 100],
	["night_captain", "Night Captain", "Clear stage 100.", 200],
	["perfectionist", "Perfectionist", "Earn all 300 stars.", 300],
]
const BIG_SHOT: int = 15
const HUGE_SHOT: int = 40
const POWDER_BOMBS: int = 3
const FRUGAL_HITS: int = 10
const NO_CARDS_AFTER: int = 10  # the stage number has to be above this


static func poster(id: String) -> Array:
	for p in POSTERS:
		if p[0] == id:
			return p
	return []


## How far along a poster is, as (done, needed).
static func progress(id: String) -> Vector2i:
	var best := SaveData.best_stars()
	var st := SaveData.pack_state()
	match id:
		"first_blood":
			return _cleared(best, [1])
		"powder_monkey", "broadsider", "plunderer", "frugal", "no_cards", "last_gasp":
			return Vector2i(int(SaveData.deed(id)), 1)
		"clean_sweep":
			var run := 0
			var longest := 0
			for s in best:
				run = run + 1 if int(s) == 3 else 0
				longest = maxi(longest, run)
			return Vector2i(mini(longest, 10), 10)
		"elite_hunter":
			return _cleared(best, Stages.ELITE_RULES.keys())
		"kraken_slayer":
			return _cleared(best, _bosses("armor"))
		"tide_turner":
			return _cleared(best, _bosses("ghost"))
		"skull_collector":
			return _cleared(best, _bosses("curse"))
		"smith", "master_smith":
			var need := 3 if id == "smith" else 5
			var top := 1
			for card in st["level"]:
				top = maxi(top, Collection.level_of(st, str(card)))
			return Vector2i(mini(top, need), need)
		"treasure_keeper":
			var have := 0
			var all := 0
			for card in GameData.card_order:
				if GameData.cards[card]["rarity"] == "transcended":
					all += 1
					if st["owned"].has(card):
						have += 1
			return Vector2i(have, all)
		"regular", "devoted":
			var wins := 7 if id == "regular" else 30
			return Vector2i(mini(SaveData.daily_wins(), wins), wins)
		"day_captain":
			return _cleared(best, [50])
		"night_captain":
			return _cleared(best, [100])
		"perfectionist":
			var stars := 0
			for s in best:
				stars += int(s)
			return Vector2i(stars, Stages.TOTAL * 3)
	return Vector2i(0, 1)


static func _bosses(rule: String) -> Array:
	return Stages.BOSS_RULES.keys().filter(func(n: int) -> bool: return Stages.BOSS_RULES[n] == rule)


## How many of these stage numbers are cleared.
static func _cleared(best: Array, numbers: Array) -> Vector2i:
	var have := 0
	for n in numbers:
		if int(best[int(n) - 1]) > 0:
			have += 1
	return Vector2i(have, numbers.size())


static func claimed(id: String) -> bool:
	return SaveData.pack_state()["claimed"].has("poster_" + id)


static func claimable(id: String) -> bool:
	if claimed(id):
		return false
	var p := progress(id)
	return p.x >= p.y


## True when any poster has a reward waiting.
static func waiting() -> bool:
	for p in POSTERS:
		if claimable(p[0]):
			return true
	return false


## Pays a poster once and returns the Doubloons paid (0 when it is not earned or already paid).
static func claim(id: String) -> int:
	if not claimable(id):
		return 0
	var st := SaveData.pack_state()
	var pay := int(poster(id)[3])
	st["claimed"]["poster_" + id] = true
	st["doubloons"] = int(st["doubloons"]) + pay
	SaveData.save()
	return pay


## Notes the deeds of one shot: how many barrels it smashed and how many bombs went off.
static func note_shot(battle: Battle) -> void:
	var bombs := 0
	for ev in battle.events_last:
		if ev["kind"] == "bomb":
			bombs += 1
	if bombs >= POWDER_BOMBS:
		SaveData.note_deed("powder_monkey")
	if battle.removed_last.size() >= BIG_SHOT:
		SaveData.note_deed("broadsider")
	if battle.removed_last.size() >= HUGE_SHOT:
		SaveData.note_deed("plunderer")


## Notes the deeds of a won map stage.
static func note_win(battle: Battle, index: int, cards_played: int) -> void:
	if battle.shots_left() >= FRUGAL_HITS:
		SaveData.note_deed("frugal")
	if index + 1 > NO_CARDS_AFTER and cards_played == 0:
		SaveData.note_deed("no_cards")
	if battle.last_shot_used:
		SaveData.note_deed("last_gasp")
