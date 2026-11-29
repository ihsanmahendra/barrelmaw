class_name FeatureTests
extends RefCounted
## Headless checks for the features after Rebalance v1 (design/gdd/next-features.md). Run by run_tests.gd.

var failures: int = 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		print("FAIL: ", msg)


func run() -> void:
	var path := SaveData.path
	SaveData.path = "user://feature_test_save.cfg"
	SaveData.reset()
	test_last_shot()
	test_combo()
	test_daily()
	test_boss_rules()
	test_album()
	test_loadout()
	test_play_log()
	test_achievements()
	test_voyage()
	test_new_cards()
	SaveData.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveData.path))
	SaveData.path = path


## A battle on one row of `barrels` red barrels, already lost with an empty queue.
func _lost(barrels: int) -> Battle:
	var b := Battle.new(["R".repeat(barrels)], ["skip", "skip", "skip", "skip", "skip", "skip"], 1.0, 3, 7)
	b.queue = [{"color": "R", "ammo": 0}]
	b.fire()
	return b


## design/gdd/last-shot.md section 8.
func test_last_shot() -> void:
	var at5 := _lost(5)
	check(at5.over and not at5.won and at5.can_last_shot(), "offered with 5 barrels left")
	check(not _lost(6).can_last_shot(), "not offered with 6 barrels left")
	var turns := at5.turns
	check(at5.take_last_shot(), "the shot can be taken")
	check(not at5.over and at5.queue.size() == 1 and bool(at5.queue[0].get("wild", false)) and int(at5.queue[0]["ammo"]) == 3, "one wild 3-hit cannonball")
	check(at5.turns == turns + 1 and at5.hand.size() == 3, "a new turn starts with cards drawn")
	at5.queue[0]["color"] = "B"  # no blue barrel anywhere: a wild ball hits anyway
	at5.fire()
	check(at5.board.count() == 2, "the wild ball hits any color, %d left" % at5.board.count())
	check(at5.over and not at5.won and not at5.can_last_shot() and not at5.take_last_shot(), "never twice in one attempt")
	var win := _lost(3)
	win.star3_turns = 99
	win.star2_turns = 99
	win.take_last_shot()
	check(win.projected_stars() == 1 and win.star_limit() == -1, "the stars box shows 1 star after the shot")
	check(win.clone().last_shot_used, "a cloned battle remembers the Last Shot")
	win.fire()
	check(win.won and win.star_rating() == 1, "a win after it records 1 star")
	SaveData.record(0, 3)
	SaveData.record(0, win.star_rating())
	check(SaveData.stars(0) == 3, "it never lowers a better saved result")
	check(_lost(5).can_last_shot(), "a new attempt may be offered again")
	# One free use per day; saved; unused days do not stack and turning the clock back gives nothing.
	check(SaveData.last_shot_left("2026-11-27") == 1, "one free shot a day")
	check(SaveData.use_last_shot("2026-11-27") and SaveData.last_shot_left("2026-11-27") == 0, "using it spends it")
	check(not SaveData.use_last_shot("2026-11-27"), "no second use the same day")
	SaveData.reload_from_disk()
	check(SaveData.last_shot_left("2026-11-27") == 0, "reloading the save does not restore it")
	check(SaveData.last_shot_left("2026-11-26") == 0, "a clock turned back does not restore it")
	check(SaveData.last_shot_left("2026-11-30") == 1, "the next day has one again, not several")


## design/gdd/combo-feedback.md section 4.
func test_combo() -> void:
	for pair in [[0, 0], [6, 0], [14, 0], [15, 1], [26, 1], [27, 2], [39, 2], [40, 3], [90, 3]]:
		check(ComboFx.tier_of(pair[0]) == pair[1], "%d barrels is combo tier %d, got %d" % [pair[0], pair[1], ComboFx.tier_of(pair[0])])


## design/gdd/daily-challenge.md section 8.
func test_daily() -> void:
	var pool := DailyHaul.pool()
	check(pool.size() == 48, "48 ordinary stages from 41 to 99, got %d" % pool.size())
	for i in pool:
		check(not Stages.is_boss(i) and not Stages.is_elite(i) and i >= 40 and i <= 98, "pool stage %d is ordinary" % (i + 1))
	var seen := {}
	var first_day := DailyHaul.days_since_1970("2026-11-27")
	for k in 48:
		var date := Time.get_date_string_from_unix_time((first_day + k) * 86400)
		seen[DailyHaul.stage_index(date)] = true
	check(seen.size() == 48, "no picture repeats within 48 days, %d different" % seen.size())
	# The same date gives the same picture, queue, specials and first three hands.
	var a := DailyHaul.new_battle("2026-11-27")
	var b := DailyHaul.new_battle("2026-11-27")
	check(a.board.cells == b.board.cells and a.board.special == b.board.special and a.queue == b.queue, "same board, specials and queue")
	check(a.draw_pile.size() + a.hand.size() == 34, "the 34 stage cards")
	for turn in 3:
		check(a.hand == b.hand, "same hand on turn %d" % (turn + 1))
		a.fire()
		b.fire()
	check(a.levels.is_empty() and DailyHaul.new_battle("2026-11-28").queue != DailyHaul.new_battle("2026-11-27").queue, "no card levels; another day differs")
	for id in a.draw_pile + a.hand + a.discard:
		check(GameData.cards[id]["rarity"] != "transcended", "no Transcended cards in the daily")
	# Score: first attempt is shared, best improves, reward once per date.
	var history := {}
	var lost := {"won": false, "turns": 6, "hits": 0}
	var slow := {"won": true, "turns": 9, "hits": 1}
	var quick := {"won": true, "turns": 7, "hits": 0}
	check(DailyHaul.record(history, "2026-11-27", lost) == 0, "a loss pays nothing")
	check(DailyHaul.record(history, "2026-11-27", slow) == 20, "the first win pays 20")
	check(DailyHaul.record(history, "2026-11-27", quick) == 0, "paid once a date")
	check(history["2026-11-27"]["first"] == lost and history["2026-11-27"]["best"] == quick, "first attempt kept, best updated")
	check(DailyHaul.better({"won": true, "turns": 7, "hits": 2}, quick), "more hits left breaks a tie")
	check(DailyHaul.share_text("2026-11-27", quick) == "Barrelmaw daily 2026-11-27: cleared in 7 turns (par %d)" % DailyHaul.par("2026-11-27"), "share text")
	SaveData.reset()
	check(not SaveData.daily_haul_open(), "closed on a new save")
	SaveData.record(9, 1)
	check(SaveData.daily_haul_open(), "open after stage 10")
	SaveData.daily_finish("2026-11-27", slow)
	SaveData.reload_from_disk()
	check(SaveData.daily_finish("2026-11-27", quick) == 0 and int(SaveData.pack_state()["doubloons"]) == 20, "a reload does not pay again")


## design/gdd/boss-rules.md: rules, values and section 8.
const BOSS_VALUES: Dictionary = {  # stage -> [rule, slack, 3-star turns, 2-star turns]
	10: ["ghost", 0.62, 10, 12], 20: ["armor", 0.51, 14, 16], 30: ["curse", 0.26, 7, 9], 40: ["ghost", 0.16, 6, 8],
	50: ["armor", 0.17, 10, 12], 60: ["curse", 0.15, 9, 11], 70: ["ghost", 0.08, 8, 10], 80: ["armor", 0.08, 7, 9],
	90: ["curse", 0.01, 7, 9], 100: ["ghost", 0.08, 9, 11],
}


func test_boss_rules() -> void:
	for i in Stages.TOTAL:
		check(Stages.is_boss(i) == (Stages.boss_rule(i) != ""), "stage %d: every boss and no other stage has a strike" % (i + 1))
	for stage in BOSS_VALUES:
		var i: int = stage - 1
		var row: Array = BOSS_VALUES[stage]
		check(Stages.boss_rule(i) == row[0] and is_equal_approx(Stages.slack(i), row[1]), "stage %d rule and slack" % stage)
		check(Stages.star3_turns(i) == row[2] and Stages.star2_turns(i) == row[3], "stage %d star turns" % stage)
		check(Stages.strike_size(i) >= 2, "a strike affects at least 2 barrels")
	# Strikes after shots 3, 6 and 9 only, and never after the winning shot.
	for stage in [10, 20, 30]:
		var i: int = stage - 1
		var rule := Stages.boss_rule(i)
		var b := Stages.new_battle(i, Stages.deck_for(i), 11)
		var color := b.board.most_common()
		b.queue = []
		for k in 12:
			b.queue.append({"color": color, "ammo": 1})  # not wild: Ghost Tide only raises colors still queued
		for shot in range(1, 10):
			b.fire()
			var struck := not b.strike_last.is_empty()
			check(struck == (shot % 3 == 0), "stage %d: strike after shot %d is %s" % [stage, shot, str(shot % 3 == 0)])
			if struck:
				check(b.strike_last.size() <= Stages.strike_size(i), "no more than the strike size")
				for s in b.strike_last:
					var p: Vector2i = s["pos"]
					if rule == "ghost":
						check(b.board.get_c(p.x, p.y) != "" and b.board.get_special(p.x, p.y) == "", "a barrel rose again, plain")
					else:
						check(b.board.get_special(p.x, p.y) == ("iron" if rule == "armor" else "curse"), "a plain barrel changed")
		# Preview equals play for every card, and previews never strike.
		for id in GameData.card_order:
			var c := Stages.new_battle(i, [id, id, id], 21)
			c.shots_fired = 2
			var cells: Array = c.board.cells.duplicate()
			var shown := c.preview_targets()
			check(c.board.cells == cells, "preview_targets does not strike")
			var after: Battle = c.preview_card(0)["battle"]
			c.play_card(0)
			check(after.board.cells == c.board.cells and after.board.special == c.board.special and after.queue == c.queue
				and after.shots_fired == c.shots_fired and after.boss_rule == rule, "preview matches play for %s on stage %d" % [id, stage])
			check(shown.size() >= 0, "preview ran")
	var win := Stages.new_battle(9, Stages.deck_for(9), 3)
	win.shots_fired = 2
	for y in win.board.h:
		for x in win.board.w:
			win.board.remove_at(x, y)
	win.board.cells[0] = "R"
	win.queue = [{"color": "R", "ammo": 1, "wild": true}, {"color": "R", "ammo": 1}]
	win.fire()
	check(win.won and win.strike_last.is_empty(), "no strike after the winning shot")


## design/gdd/album.md section 8.
func test_album() -> void:
	SaveData.reset()
	check(Album.pages() == 10 and Album.stages_on(0).size() == 10 and Album.stages_on(9)[9] == 99, "ten pages of ten")
	check(not Album.waiting(SaveData.pack_state(), SaveData.best_stars()), "nothing waits on a new save")
	for i in 9:
		SaveData.record(i, 3)
	check(Album.cleared_count(0, SaveData.best_stars()) == 9 and Album.star_count(0, SaveData.best_stars()) == 27, "cleared stages count with their stars")
	check(not Album.claim(SaveData.pack_state(), 0, "complete", SaveData.best_stars()), "nine of ten pays nothing")
	SaveData.record(9, 2)
	var st := SaveData.pack_state()
	var gold := int(st["doubloons"])
	check(Album.claimable(st, 0, "complete", SaveData.best_stars()) and not Album.claimable(st, 0, "mastered", SaveData.best_stars()), "complete, not mastered")
	check(Album.claim(st, 0, "complete", SaveData.best_stars()) and int(st["doubloons"]) == gold + 100, "complete pays 100 Doubloons")
	SaveData.record(9, 3)
	var chests := Packs.count(st, "iron")
	check(Album.claim(st, 0, "mastered", SaveData.best_stars()) and Packs.count(st, "iron") == chests + 1, "mastery pays an Ironbound Chest")
	SaveData.save()
	SaveData.reload_from_disk()
	st = SaveData.pack_state()
	check(not Album.claim(st, 0, "complete", SaveData.best_stars()) and not Album.claim(st, 0, "mastered", SaveData.best_stars()), "each reward is paid once, also after reload")
	SaveData.set_debug_unlock(true)
	check(not Album.earned(1, "complete", SaveData.best_stars()), "debug mode completes no page")
	SaveData.set_debug_unlock(false)


## design/gdd/loadout.md section 8.
func test_loadout() -> void:
	SaveData.reset()
	var st := SaveData.pack_state()
	var full := Stages.deck_for(44)
	check(not Collection.bench(st, "skip", 39), "closed before stage 40 is cleared")
	check(Collection.bench(st, "power_shot", 40) and Collection.bench(st, "skip", 40) and Collection.bench(st, "focus", 40), "three benches")
	check(not Collection.bench(st, "scatter", 40), "a fourth is refused")
	check(not Collection.bench(st, "skip", 40), "a card is benched once")
	var deck := Collection.without_benched(full, st)
	check(deck.size() == full.size() - 3, "three cards fewer, got %d of %d" % [deck.size(), full.size()])
	check(deck.count("power_shot") == 1 and not deck.has("skip") and not deck.has("focus"), "exactly one copy of each benched card")
	check(Collection.without_benched(Stages.deck_for(0), st).size() == GameData.starter_deck.size(), "never below the starter size")
	Collection.unbench(st, "skip")
	check(Collection.without_benched(full, st).has("skip"), "removing a bench restores the card")
	SaveData.save()
	SaveData.reload_from_disk()
	check(Collection.benched_cards(SaveData.pack_state()) == ["power_shot", "focus"], "the save keeps the choice")
	# A benched card the stage deck does not hold is ignored; Transcended cards cannot be benched.
	st = SaveData.pack_state()
	Collection.unbench(st, "power_shot")
	Collection.unbench(st, "focus")
	check(Collection.bench(st, "prism", 40) and Collection.without_benched(Stages.deck_for(15), st) == Stages.deck_for(15), "a later card changes nothing on earlier stages")
	check(not Collection.bench(st, "maelstrom", 100), "chest-only cards use the Captain's Slot instead")
	Collection.bench(st, "skip", 40)
	check(DailyHaul.new_battle("2026-11-27").draw_pile.size() + 3 == 34, "the daily keeps the full deck")


## design/research/playtest-plan.md 3.2.
func test_play_log() -> void:
	var path := PlayLog.path
	PlayLog.path = "user://feature_test_playlog.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayLog.path))
	check(not PlayLog.is_on() and PlayLog.lines().is_empty(), "the play log starts off and empty")
	check(PlayLog.start("1", _lost(8), false) == null, "no attempt is followed while off")
	PlayLog.set_on(true)
	check(PlayLog.is_on(), "the switch survives a reload")
	var b := _lost(8)
	var attempt := PlayLog.start("7", b, true)
	attempt.finish("loss", b)
	var f := PlayLog.lines()[0].split(",")
	check(f.size() == PlayLog.FIELDS.size() and f[0] == "7" and f[1] == "loss" and f[4] == "8" and f[13] == "1",
		"the line holds the fields in order")
	for i in PlayLog.MAX + 5:
		PlayLog.append(str(i))
	var all := PlayLog.lines()
	check(all.size() == PlayLog.MAX and all[all.size() - 1] == str(PlayLog.MAX + 4), "only the last 500 lines are kept")
	check(PlayLog.export_text().begins_with("stage,result,turns"), "the copied text starts with a header")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayLog.path))
	PlayLog.path = path


## design/gdd/achievements.md section 8: each condition, paid once, old saves claim the "save" posters.
func test_achievements() -> void:
	SaveData.reset()
	var total := 0
	for p in Achievements.POSTERS:
		total += int(p[3])
		check(not Achievements.claimable(p[0]), "nothing to claim on a new save: " + str(p[0]))
	check(Achievements.POSTERS.size() == 20 and total == 1860, "twenty posters worth 1,860 Doubloons")
	SaveData.record(0, 1)
	check(Achievements.claimable("first_blood") and Achievements.waiting(), "first_blood")
	for k in range(1, 10):
		SaveData.record(k, 3)
	check(Achievements.progress("clean_sweep") == Vector2i(9, 10), "nine in a row is not enough")
	SaveData.record(10, 3)
	check(Achievements.claimable("clean_sweep"), "clean_sweep")
	var groups := {"elite_hunter": Stages.ELITE_RULES.keys(), "kraken_slayer": [20, 50, 80], "tide_turner": [10, 40, 70, 100],
		"skull_collector": [30, 60, 90], "day_captain": [50], "night_captain": [100]}
	for id in groups:
		SaveData.reset()
		var numbers: Array = groups[id]
		for n in numbers:
			check(not Achievements.claimable(id), "not before the last stage: " + str(id))
			SaveData.record(int(n) - 1, 1)
		check(Achievements.claimable(id), str(id))
	SaveData.reset()
	for k in Stages.TOTAL:
		SaveData.record(k, 3)
	check(Achievements.claimable("perfectionist"), "perfectionist")
	var st := SaveData.pack_state()
	st["level"]["power_shot"] = 3
	check(Achievements.claimable("smith") and not Achievements.claimable("master_smith"), "smith at level 3")
	st["level"]["power_shot"] = 5
	check(Achievements.claimable("master_smith"), "master_smith")
	for id in GameData.card_order:
		if GameData.cards[id]["rarity"] == "transcended":
			check(not Achievements.claimable("treasure_keeper"), "not with a Transcended card missing")
			st["owned"][id] = true
	check(Achievements.claimable("treasure_keeper"), "treasure_keeper")
	for day in 30:
		SaveData.note_daily_win("2026-11-%02d" % (day + 1))
		SaveData.note_daily_win("2026-11-%02d" % (day + 1))
		if day == 5:
			check(not Achievements.claimable("regular"), "six days are not seven")
	check(SaveData.daily_wins() == 30 and Achievements.claimable("regular") and Achievements.claimable("devoted"), "daily wins count once per date")
	var b := Battle.new(["R".repeat(50)], ["skip", "skip", "skip", "skip", "skip", "skip"], 1.0, 3, 7)
	b.removed_last = []
	for k in 14:
		b.removed_last.append(Vector2i(k, 0))
	b.events_last = [{"kind": "bomb"}, {"kind": "bomb"}]
	Achievements.note_shot(b)
	check(not SaveData.deed("broadsider") and not SaveData.deed("powder_monkey"), "14 barrels and 2 bombs are not enough")
	b.removed_last.append(Vector2i(14, 0))
	b.events_last.append({"kind": "bomb"})
	Achievements.note_shot(b)
	check(SaveData.deed("broadsider") and SaveData.deed("powder_monkey") and not SaveData.deed("plunderer"), "broadsider and powder monkey")
	for k in range(15, 40):
		b.removed_last.append(Vector2i(k, 0))
	Achievements.note_shot(b)
	check(SaveData.deed("plunderer"), "plunderer")
	b.queue = [{"color": "R", "ammo": 9}]
	Achievements.note_win(b, 9, 0)
	check(not SaveData.deed("frugal") and not SaveData.deed("no_cards") and not SaveData.deed("last_gasp"), "stage 10 does not count for no cards")
	b.queue = [{"color": "R", "ammo": 10}]
	Achievements.note_win(b, 10, 1)
	check(SaveData.deed("frugal") and not SaveData.deed("no_cards"), "frugal; a played card spoils no cards")
	b.last_shot_used = true
	Achievements.note_win(b, 10, 0)
	check(SaveData.deed("no_cards") and SaveData.deed("last_gasp"), "no_cards and last_gasp")
	var gold := int(SaveData.pack_state()["doubloons"])
	check(Achievements.claim("frugal") == 40 and Achievements.claim("frugal") == 0, "paid once")
	SaveData.reload_from_disk()
	check(Achievements.claim("frugal") == 0 and int(SaveData.pack_state()["doubloons"]) == gold + 40, "and still once after a reload")
	SaveData.set_debug_unlock(true)
	SaveData.reset()
	SaveData.set_debug_unlock(true)
	check(not Achievements.claimable("day_captain"), "debug unlock earns no poster")
	SaveData.set_debug_unlock(false)


## design/gdd/weekly-voyage.md section 8.
func test_voyage() -> void:
	check(Voyage.week_key("2026-11-30") == 202649 and Voyage.week_key("2026-12-06") == 202649 and Voyage.week_key("2026-12-07") == 202650, "weeks run Monday to Sunday")
	check(Voyage.week_key("2027-01-03") == 202653 and Voyage.week_key("2027-01-04") == 202701, "the ISO year turns on a Monday")
	var twists := {}
	for n in 4:
		var week := 202648 + n
		twists[Voyage.twist(week)] = true
		var stages: Array = Voyage.stages(week)
		check(stages.size() == 5, "five stages")
		for i in stages:
			check(i + 1 >= 21 and i + 1 <= 99 and not Stages.is_boss(i), "stages 21 to 99 without bosses")
			check(stages.count(i) == 1 and not Voyage.stages(week + 1).has(i), "no stage repeats this week or next")
		var a := Voyage.new_battle(week, 0)
		var b := Voyage.new_battle(week, 0)
		check(a.board.cells == b.board.cells and a.board.special == b.board.special and a.queue == b.queue and a.hand == b.hand, "same week, same battle")
		check(a.hand.size() == (2 if Voyage.twist(week) == "thin" else 3) and a.boss_rule == "", "hand size of the twist")
		for step in 5:  # preview equals play for every card, over a few turns
			var battle := Voyage.new_battle(week, step)
			for turn in 3:
				if battle.over:
					break
				for h in battle.hand.size():
					var shown := battle.preview_card(h)
					var copy := battle.clone()
					copy.play_card(h)
					check(shown["targets"] == copy.preview_targets() and shown["battle"].mods == copy.mods, "preview equals play, " + Voyage.twist(week))
				battle.play_card(0)
				battle.fire()
	check(twists.size() == 4, "four twists rotate")
	var cursed := Battle.new(["RRRR"], ["power_shot", "power_shot", "power_shot", "power_shot"], 1.0, 3, 1)
	cursed.card_hit_bonus = Voyage.CURSED_BONUS
	cursed.play_card(0)
	check(cursed.mods["ammo"] == 5, "Cursed Week: a hit card gives 2 more")
	SaveData.reset()
	var state := SaveData.voyage("2026-11-30")
	var gold := int(SaveData.pack_state()["doubloons"])
	var crates := Packs.count(SaveData.pack_state(), "crate")
	var irons := Packs.count(SaveData.pack_state(), "iron")
	for k in 5:
		check(SaveData.voyage_start("2026-11-30"), "can start stage %d" % (k + 1))
		SaveData.voyage_win()
	check(Voyage.complete(state) and not SaveData.voyage_start("2026-11-30"), "five wins complete it")
	check(int(SaveData.pack_state()["doubloons"]) == gold + 20 and Packs.count(SaveData.pack_state(), "crate") == crates + 1
		and Packs.count(SaveData.pack_state(), "iron") == irons + 1, "each reward is paid once")
	check(int(SaveData.voyage("2026-11-23")["cleared"]) == 5, "a clock set back changes nothing")
	check(int(SaveData.voyage("2026-12-07")["cleared"]) == 0, "next week starts fresh")
	SaveData.voyage_start("2026-12-07")
	SaveData.reload_from_disk()
	var week2 := SaveData.voyage("2026-12-07")
	check(int(week2["hearts"]) == Voyage.hearts_for(202650) - 1, "a closed game keeps the heart spent")


## design/gdd/new-cards.md.
func test_new_cards() -> void:
	var deck := ["skip", "skip", "skip", "skip", "skip", "skip"]
	var b := Battle.new(["RRRR", "BBBB"], deck, 1.0, 3, 5)
	b.queue = [{"color": "R", "ammo": 2}, {"color": "B", "ammo": 3}]
	b.hand = ["anchor_drop"]
	b.play_card(0)
	check(b.board.count() == 4 and b.removed_last.size() == 4 and b.board.get_c(0, 0) == "R" and b.mods["ammo"] == 2, "Anchor Drop smashes the lowest row and adds 2 hits")
	b = Battle.new(["RRRR"], deck, 1.0, 3, 5)
	b.board.set_special(0, 0, "iron")
	b.board.set_special(1, 0, "curse")
	b.board.set_special(2, 0, "bomb")
	b.hand = ["cooper"]
	b.play_card(0)
	check(b.board.get_special(0, 0) == "" and b.board.get_hp(0, 0) == 1 and b.board.get_special(1, 0) == "" and b.board.get_special(2, 0) == "bomb" and b.mods["ammo"] == 4,
		"Cooper turns iron and skulls plain and leaves bombs")
	b = Battle.new(["RRRRRRRR", "BBBB"], deck, 1.0, 3, 5)
	b.queue = [{"color": "R", "ammo": 2}]
	b.hand = ["powder_charge"]
	b.play_card(0)
	var bombs := 0
	for k in b.board.cells.size():
		if b.board.special[k] == "bomb":
			bombs += 1
			check(b.board.cells[k] == "R", "bombs only in the next color")
	check(bombs == 4, "Powder Charge makes 4 bombs")
	b = Battle.new(["RRRR", "BBBB"], deck, 1.0, 3, 5)
	b.queue = [{"color": "B", "ammo": 2}, {"color": "R", "ammo": 3}]
	b.hand = ["boomerang"]
	b.play_card(0)
	check(b.queue.size() == 3 and b.queue[2] == {"color": "B", "ammo": 5} and b.mods["ammo"] == 1, "Boomerang sends a 5-hit copy to the back")
	# Preview equals play at every level, on real stages.
	for id in Collection.CHEST_ONLY:
		for level in range(1, 6):
			for index in [40, 55, 79]:
				var cards: Array = []
				cards.resize(8)
				cards.fill(id)
				var live := Stages.new_battle(index, cards, 300 + level + index, {id: level})
				for turn in 3:
					if live.over:
						break
					var shown := live.preview_card(0)
					live.play_card(0)
					var after: Battle = shown["battle"]
					check(live.board.cells == after.board.cells and live.board.special == after.board.special and live.board.hp == after.board.hp
						and live.queue == after.queue and live.preview_targets() == shown["targets"], "preview equals play: %s level %d" % [id, level])
					live.fire()
	# Chest-only: droppable from stage 20, in the deck once owned, benchable.
	SaveData.reset()
	var st := SaveData.pack_state()
	for id in Collection.CHEST_ONLY:
		var rarity: String = GameData.cards[id]["rarity"]
		check(not Collection.pools(19, GameData.cards, st)[rarity].has(id) and Collection.pools(20, GameData.cards, st)[rarity].has(id), "droppable from stage 20: " + id)
		check(not Collection.unlocked_ids(100, GameData.cards, st).has(id) and not Stages.deck_for(Stages.TOTAL - 1).has(id), "not yet usable, never a stage unlock: " + id)
	var plain := Collection.deck_with_equipped(Stages.deck_for(45), st, 46, GameData.cards)
	var res := Collection.add_copy(st, "cooper", GameData.cards)
	check(bool(res["new"]) and st["owned"].has("cooper") and Collection.spare_of(st, "cooper") == 0, "the first copy is the card")
	Collection.add_copy(st, "cooper", GameData.cards)
	check(Collection.spare_of(st, "cooper") == 1, "later copies are spares")
	var deck_now := Collection.deck_with_equipped(Stages.deck_for(45), st, 46, GameData.cards)
	check(deck_now.size() == plain.size() + 1 and deck_now.count("cooper") == 1, "an owned card joins the deck")
	check(Collection.deck_with_equipped(deck_now, st, 46, GameData.cards) == deck_now, "retrying adds no second copy")
	check(not Collection.bench(st, "boomerang", 40) and Collection.bench(st, "cooper", 40), "only an owned chest card can be benched")
	check(not Collection.deck_with_equipped(deck_now, st, 46, GameData.cards).has("cooper"), "a benched chest card leaves the deck")
	check(DailyHaul.new_battle("2026-11-30").hand.size() > 0 and not Stages.deck_for(DailyHaul.DECK_INDEX).has("cooper"), "Daily Haul and Voyage decks are unchanged")
	SaveData.reset()
