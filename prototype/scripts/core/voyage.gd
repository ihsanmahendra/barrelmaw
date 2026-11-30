class_name Voyage
extends RefCounted
## The Weekly Voyage (design/gdd/weekly-voyage.md): five stages with a twist, the same for everyone in an ISO
## week, played with every stage card at level 1 and a few hearts. Pure rules; no UI and no saving.
##
## A week's state is {week, cleared, hearts, paid}. A heart is taken when a stage is started and given back
## when it is won, so losing, quitting, restarting and closing the game all cost exactly one.

const UNLOCK_STAGE: int = 20  # stage number that has to be cleared
const STAGES: int = 5
const HEARTS: int = 3
const THIN_HEARTS: int = 4
const FIRST_STAGE: int = 21
const LAST_STAGE: int = 99
const STRIDE: int = 29  # as in the Daily Haul

const TWISTS: Array = ["gunpowder", "thin", "cursed", "rich"]  # week number modulo 4
# Cannonballs relative to the stage's own number, tuned per twist (voyage_sim.gd in the design folder).
const SLACK: Dictionary = {"gunpowder": 1.05, "thin": 1.5, "cursed": 1.0, "rich": 0.2}
const TEXT: Dictionary = {
	"gunpowder": ["Gunpowder Week", "Twice as many bombs."],
	"thin": ["Thin Crew", "2 cards each turn instead of 3, and 4 hearts."],
	"cursed": ["Cursed Week", "Twice as many skulls. Every card that gives hits gives 2 more."],
	"rich": ["Rich Waters", "Twice as many supply crates, but very few cannonballs."],
}
const CURSED_BONUS: int = 2

# Voyage stage number -> what clearing it pays.
const REWARDS: Dictionary = {1: {"doubloons": 20}, 3: {"chest": "crate"}, 5: {"chest": "iron"}}


## The ISO week of a date as year * 100 + week, e.g. 202649. Weeks run Monday to Sunday.
static func week_key(date: String) -> int:
	var unix := int(Time.get_unix_time_from_datetime_string(date))
	var weekday := int(Time.get_datetime_dict_from_unix_time(unix)["weekday"])  # 0 is Sunday
	var thursday := unix + (3 - posmod(weekday - 1, 7)) * 86400
	var year := int(Time.get_datetime_dict_from_unix_time(thursday)["year"])
	var first := int(Time.get_unix_time_from_datetime_string("%d-01-01" % year))
	return year * 100 + (thursday - first) / (7 * 86400) + 1


static func twist(week: int) -> String:
	return TWISTS[(week % 100) % TWISTS.size()]


## 0-based indexes of the stages a voyage can use: 21 to 99 without bosses.
static func pool() -> Array:
	var out: Array = []
	for n in range(FIRST_STAGE, LAST_STAGE + 1):
		if n % 10 != 0:
			out.append(n - 1)
	return out


## The week's five stages. Each week takes the next five steps, so neighbouring weeks share none.
static func stages(week: int) -> Array:
	var p := pool()
	var out: Array = []
	for k in STAGES:
		out.append(p[posmod((week * STAGES + k) * STRIDE, p.size())])
	return out


static func hearts_for(week: int) -> int:
	return THIN_HEARTS if twist(week) == "thin" else HEARTS


static func fresh(week: int) -> Dictionary:
	return {"week": week, "cleared": 0, "hearts": hearts_for(week), "paid": []}


## The state to use now: a new one once a later week has begun. A clock set back changes nothing.
static func sync(state: Dictionary, week: int) -> Dictionary:
	return fresh(week) if state.is_empty() or week > int(state["week"]) else state


static func complete(state: Dictionary) -> bool:
	return int(state["cleared"]) >= STAGES


static func can_start(state: Dictionary) -> bool:
	return not complete(state) and int(state["hearts"]) > 0


## Takes a heart for the next stage. Returns false when none is left or the voyage is done.
static func start(state: Dictionary) -> bool:
	if not can_start(state):
		return false
	state["hearts"] = int(state["hearts"]) - 1
	return true


## Records a won stage: gives its heart back and returns the reward it pays now ({} when none).
static func win(state: Dictionary) -> Dictionary:
	state["hearts"] = int(state["hearts"]) + 1
	state["cleared"] = int(state["cleared"]) + 1
	var number := int(state["cleared"])
	var paid: Array = state["paid"]
	if not REWARDS.has(number) or paid.has(number):
		return {}
	paid.append(number)
	return REWARDS[number]


## The battle for voyage stage `step` (0-based) of a week. Progress and card levels have no part in it.
static func new_battle(week: int, step: int) -> Battle:
	var i: int = stages(week)[step]
	var kind := twist(week)
	var specials: Dictionary = Stages.specials_for(i).duplicate()
	var doubled: String = {"gunpowder": "bomb", "cursed": "curse", "rich": "ammo"}.get(kind, "")
	if doubled != "":
		specials[doubled] = int(specials.get(doubled, 0)) * 2
	var hand := Stages.SHORT_HAND_SIZE if kind == "thin" else GameData.hand_size
	var b := Battle.new(Stages.picture(i)["rows"], Stages.deck_for(DailyHaul.DECK_INDEX), Stages.slack(i) * float(SLACK[kind]), hand,
		week * 10 + step, {}, specials)
	if kind == "cursed":
		b.card_hit_bonus = CURSED_BONUS
	return b
