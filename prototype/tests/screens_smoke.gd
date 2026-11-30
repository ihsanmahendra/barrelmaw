extends SceneTree
## Opens every pack screen in a real Main scene to catch runtime errors (headless, no pictures).
## Run: godot --headless --path prototype --script res://tests/screens_smoke.gd

var failures: int = 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	GameData.ensure_loaded()
	SaveData.path = "user://smoke_save.cfg"
	Prefs.path = "user://smoke_prefs.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.path))
	Prefs.set_value("language", "en")  # the checks read English text
	SaveData.reset()
	SaveData.tutorial_done = true
	for k in 62:
		SaveData.record(k, 2)
	var st := SaveData.pack_state()
	for c in PackConfig.chests:
		Packs.grant(st, str(c["id"]), 2)
	st["doubloons"] = 5000
	st["pearls"] = 500
	for id in ["power_shot", "row_strike", "prism"]:
		st["spare"][id] = 4
	for id in GameData.card_order:
		if GameData.cards[id]["rarity"] == "transcended":
			Collection.add_copy(st, id, GameData.cards)
	SaveData.save()
	MenuReveal.show_all()
	var scene: PackedScene = load(str(ProjectSettings.get_setting("application/run/main_scene")))
	var main: Control = scene.instantiate()
	root.add_child(main)
	for i in 3:
		await process_frame
	var packs: PackScreens = main.packs
	check(packs != null, "Main builds the pack screens")
	packs.show_treasury()
	await process_frame
	await process_frame
	packs.show_market()
	await process_frame
	await process_frame
	for f in ["all", "ready", "common", "rare", "epic", "legendary", "transcended"]:
		packs.show_cargo(Callable(), f)
		await process_frame
	packs.show_cargo()
	await process_frame
	packs._show_detail("prism")
	await process_frame
	packs._show_detail("maelstrom")
	await process_frame
	packs._show_detail("blast")  # a card that is not unlocked yet at this progress is also fine
	await process_frame
	packs._close_detail()
	main.show_menu()
	await process_frame
	main.show_map(10)
	await process_frame
	# Elite stages: pop-up, first-time explanation (once) and the two-card hand of Short Hand.
	for i in [4, 14, 24]:
		main._open_popup(i)
		await process_frame
		main._close_popup()
	main._begin_stage(24, Stages.deck_for(24))
	await process_frame
	await process_frame
	check(main.battle.hand.size() == 2, "Short Hand deals two cards")
	check(main._intro_open != null and SaveData.special_seen("rule_short"), "the rule is explained the first time")
	main._intro_closed.emit()
	await process_frame
	check(main._intro_open == null, "the explanation closes")
	main._begin_stage(24, Stages.deck_for(24))
	await process_frame
	await process_frame
	check(main._intro_open == null, "the rule is explained only once")
	await _check_voyage_restart(main)
	main.show_menu()
	await process_frame
	# Open a chest and let the reveal run on its own (--auto-tap is read from the command line).
	var res := Packs.open_saved("coffer")
	check(bool(res["ok"]), "a coffer opens")
	packs.show_opening()
	for i in 3:
		await process_frame
	main.show_menu()
	await process_frame
	await _last_shot(main)
	await _daily(main)
	await _boss(main)
	await _album(main)
	await _loadout(main)
	await _play_log(main)
	await _color_symbols(main)
	await _first_session(main)
	await _indonesian(main)
	await _posters(main)
	await _voyage(main)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://smoke_save.cfg"))
	print("Screens smoke test failures: ", failures)
	quit(1 if failures > 0 else 0)


## design/research/playtest-plan.md 3.2: every finished attempt adds exactly one line while the log is on.
func _play_log(main: Control) -> void:
	PlayLog.path = "user://smoke_playlog.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayLog.path))
	main._begin_stage(0, Stages.deck_for(0))
	await process_frame
	check(main._attempt == null and PlayLog.lines().is_empty(), "nothing is logged while the switch is off")
	main.show_menu()
	PlayLog.set_on(true)
	main._begin_stage(0, Stages.deck_for(0))
	await process_frame
	main._on_card_pressed(0)
	main._on_fire_pressed()  # plays the previewed card
	while main.busy:  # the player cannot leave while the card is still animating
		await process_frame
	main.show_map(0)
	await process_frame
	var lines := PlayLog.lines()
	check(lines.size() == 1, "leaving a battle logs it once")
	if lines.size() == 1:
		var f := lines[0].split(",")
		check(f.size() == PlayLog.FIELDS.size() and f[0] == "1" and f[1] == "quit" and f[6] == "1" and f[8] == "1",
			"a quit line has every field: " + lines[0])
	main.busy = false
	main._begin_stage(0, Stages.deck_for(0))
	await process_frame
	main.battle.board.cells.fill("")
	main.battle._check_end()
	main._on_battle_over()
	await process_frame
	main.show_menu()
	await process_frame
	lines = PlayLog.lines()
	check(lines.size() == 2 and lines[1].split(",")[1] == "win", "a win logs one line and the menu adds none")
	PlayLog.set_on(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayLog.path))
	PlayLog.path = "user://playlog.cfg"


## design/accessibility/color-symbols.md: off by default, changes the battle at once, survives a restart.
func _color_symbols(main: Control) -> void:
	check(not Prefs.color_symbols(), "color symbols are off by default")
	main._begin_stage(0, Stages.deck_for(0))
	await process_frame
	check(not main._hint_symbol.visible, "no hint symbol while off")
	var button: Button = main._symbols_button()
	button.pressed.emit()
	await process_frame
	await process_frame
	check(Prefs.color_symbols() and main._hint_symbol.visible, "switching on shows the symbols at once")
	Prefs.forget()
	check(Prefs.color_symbols(), "the setting survives a restart")
	for letter in GameData.palette:
		check(ColorSymbols.ORDER.contains(letter) and ColorSymbols.letter_of(GameData.color_of(letter)) == letter,
			"every palette color has a symbol: " + letter)
	button.pressed.emit()
	check(not Prefs.color_symbols() and not main._hint_symbol.visible, "switching off hides them")
	button.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Prefs.path))
	main.show_menu()
	await process_frame


## design/gdd/first-session.md section 8.
func _menu_texts(main: Control) -> Array:
	await process_frame
	await process_frame
	var out: Array = []
	for n in main.screen.find_children("*", "Button", true, false):
		out.append((n as Button).text)
	return out


## The menu's entries that can be used (locked ones are left out).
func _open_texts(main: Control) -> Array:
	await process_frame
	await process_frame
	var out: Array = []
	for n in main.screen.find_children("*", "Button", true, false):
		if not n.has_meta("locked"):
			out.append((n as Button).text)
	return out


func _first_session(main: Control) -> void:
	main._intro_closed.emit()
	await process_frame
	SaveData.reset()
	main.show_menu()
	var texts: Array = await _open_texts(main)
	check(texts == ["Play"] and main.gear_button.visible, "on a new save only Play and the gear work: " + str(texts))
	var all: Array = await _menu_texts(main)
	for wanted in ["Claim your daily crate", "Daily Haul", "Captain's Log", "Weekly Voyage", "Treasury", "Cargo Hold", "How to play"]:
		check(all.has(wanted), "every entry is on the menu from the start: " + wanted)
	for n in main.screen.find_children("*", "Button", true, false):
		if n.has_meta("locked"):
			check(n.get_node_or_null("lock") != null and str(n.get_meta("locked")) != "", "a locked entry has a lock and a reason")
			n.pressed.emit()
	await process_frame
	check((await _menu_texts(main)) == all, "tapping a locked entry opens nothing")
	SaveData.record(0, 1)
	main.show_menu()
	texts = await _open_texts(main)
	check(texts.has("Claim your daily crate") and texts.has("How to play") and not texts.has("Treasury") and not texts.has("Captain's Log"),
		"after stage 1 the daily crate appears: " + str(texts))
	check(SaveData.menu_flag("told_crate"), "its bubble is shown once")
	var st := SaveData.pack_state()
	Rewards.daily_claim(st, SaveData.today())
	SaveData.save()
	main.show_menu()
	texts = await _open_texts(main)
	check(texts.has("Treasury"), "the first crate brings the Treasury")
	for k in range(1, 10):
		SaveData.record(k, 1)
	main.show_menu()
	await process_frame
	check(main._intro_open != null, "stage 10 introduces the Daily Haul with a card")
	main._intro_closed.emit()
	await process_frame
	await process_frame
	check(main._intro_open != null, "then the Captain's Log")
	main._intro_closed.emit()
	await process_frame
	texts = await _open_texts(main)
	check(texts.has("Daily Haul") and texts.has("Captain's Log"), "both buttons are open: " + str(texts))
	main.show_menu()
	await process_frame
	check(main._intro_open == null, "each card appears once")
	SaveData.reset()
	main.show_menu()
	texts = await _open_texts(main)
	check(texts == ["Play"], "reset locks them again")
	# A save from before the staged menu keeps its buttons and gets no introductions.
	var old := ConfigFile.new()
	var stars := {}
	for k in 45:
		stars[str(k)] = 2
	old.set_value("progress", "stars", stars)
	old.set_value("progress", "tutorial_done", true)
	old.save(SaveData.path)
	SaveData.reload_from_disk()
	main.show_menu()
	texts = await _open_texts(main)
	for wanted in ["Daily Haul", "Captain's Log", "Treasury", "Cargo Hold", "Continue", "How to play"]:
		check(texts.has(wanted), "an old save shows " + wanted)
	check(main._intro_open == null and main.find_children("bubble*", "Button", false, false).is_empty(), "and no bubble")
	# Stuck: two losses without a preview bring the hint, four bring advice.
	SaveData.note_attempt(44, false, false)
	check(not SaveData.wants_preview_hint(44), "one loss: no hint")
	SaveData.note_attempt(44, false, false)
	check(SaveData.wants_preview_hint(44) and not SaveData.wants_preview_hint(43), "two losses on a stage: hint")
	main._begin_stage(44, Stages.deck_for(44))
	await process_frame
	await process_frame
	check(main._hint_bubble.size() == 1, "the hint points at the hand")
	main._intro_closed.emit()
	await process_frame
	main._on_card_pressed(0)
	check(main._hint_bubble.is_empty(), "tapping a card closes it")
	SaveData.note_attempt(44, false, true)
	SaveData.note_attempt(44, false, true)
	check(SaveData.losses_in_row(44) == 4 and not SaveData.wants_preview_hint(44), "four losses, and they have previewed since")
	check(main._stuck_advice(44).begins_with("Stuck?"), "advice after four losses")
	SaveData.note_attempt(44, true, true)
	check(SaveData.losses_in_row(44) == 0, "a win starts over")
	main.show_menu()
	await process_frame


## design/localization/indonesian.md: the whole file is usable, and the game builds its text in either language.
func _placeholders(text: String) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("%[sd]")
	for m in re.search_all(text):
		out.append(m.get_string())
	return out


func _indonesian(main: Control) -> void:
	var strings: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Lang.FILE))["strings"]
	for key in strings:
		check(_placeholders(key) == _placeholders(strings[key]), "same %s and %d in the translation of: " + key)
	for id in GameData.card_order:
		check(strings.has(GameData.cards[id]["desc"]), "card description translated: " + id)
		check(str(strings.get(GameData.cards[id]["desc"], "")).length() <= 62, "translation fits on a card: " + id)
		check(not strings.has(GameData.cards[id]["name"]), "card names stay English: " + id)
	for i in Stages.TOTAL:
		check(strings.has(Stages.picture(i)["name"]), "picture name translated: " + str(Stages.picture(i)["name"]))
	for kept in ["Barrelmaw", "Ghost Tide", "Iron Kraken", "Skull Storm", "Powder Keg", "Iron Hull", "Short Hand"]:
		check(not strings.has(kept), "kept in English: " + kept)
	check(Lang.t("Play") == "Play" and Lang.num(2000) == "2000" and Lang.s(2) == "s", "English by choice")
	Lang.set_language("id")
	check(Lang.t("Play") == "Main" and Lang.num(1234567) == "1.234.567" and Lang.s(2) == "", "Indonesian words and numbers")
	check(Lang.t("Not a known line") == "Not a known line", "a missing line stays English")
	check(DailyScreens.date_words("2026-11-27", true) == "Jumat, 27 November", "dates in Indonesian")
	check(Stages.title(0) == "Stage 1  -  Hati", "stage title in Indonesian")
	# Build every kind of screen once: a bad format string would print a script error.
	main.show_menu()
	await process_frame
	main.show_map(10)
	await process_frame
	main._open_popup(9)
	await process_frame
	main._close_popup()
	main._begin_stage(9, Stages.deck_for(9))
	await process_frame
	await process_frame
	if main._intro_open != null:
		main._intro_closed.emit()
		await process_frame
	main._on_card_pressed(0)
	await process_frame
	check(main.hint_label.text.begins_with("Intip: "), "preview line in Indonesian: " + main.hint_label.text)
	main.battle.pruned_balls_last = [{"color": "R", "ammo": 2}, {"color": "B", "ammo": 1}]
	main._announce_removed_balls()
	check(main._removed_note.contains("merah atau biru"), "removed note in Indonesian: " + main._removed_note)
	main.show_stage_result(true)
	await process_frame
	main.show_stage_result(false)
	await process_frame
	main.packs.show_treasury()
	await process_frame
	main.packs.show_market()
	await process_frame
	main.packs.show_cargo()
	await process_frame
	main.packs._show_detail("power_shot")
	await process_frame
	main.packs._close_detail()
	main.daily.show_start()
	await process_frame
	main.album.show()
	await process_frame
	Lang.set_language("en")
	check(Lang.t("Play") == "Play", "and back to English")
	main.show_menu()
	await process_frame


## design/gdd/achievements.md: the screen builds, claims pay, and a battle records its deeds.
func _posters(main: Control) -> void:
	SaveData.reset()
	MenuReveal.show_all()
	for k in 10:
		SaveData.record(k, 3)
	for p in Album.pages():
		for kind in Album.KINDS:
			Album.claim(SaveData.pack_state(), p, kind, SaveData.best_stars())
	main.show_menu()
	await process_frame
	await process_frame
	main.album.show()
	await process_frame
	var claim: Button = null
	for n in main.screen.find_children("poster_first_blood", "PanelContainer", true, false):
		claim = n.find_child("claim", true, false)
	check(claim != null, "with only a poster waiting, the Log opens on the posters")
	var before := int(SaveData.pack_state()["doubloons"])
	if claim != null:
		claim.pressed.emit()
		await process_frame
	check(int(SaveData.pack_state()["doubloons"]) == before + 20, "claiming First Blood pays 20")
	main._begin_stage(11, Stages.deck_for(11))
	await process_frame
	await process_frame
	if main._intro_open != null:
		main._intro_closed.emit()
		await process_frame
	main.battle.board.cells.fill("")
	main.battle.board.cells[0] = main.battle.queue[0]["color"]
	main.battle.queue.append({"color": "R", "ammo": 12})
	main._on_fire_pressed()
	main._on_battle_over()
	await process_frame
	check(main.battle.won and SaveData.deed("no_cards"), "a win without a card is noted")
	main.show_menu()
	await process_frame


## design/gdd/weekly-voyage.md: hearts, results and rewards through the real screens.
func _voyage(main: Control) -> void:
	SaveData.reset()
	MenuReveal.show_all()
	for k in 19:
		SaveData.record(k, 2)
	main.show_menu()
	await process_frame
	await process_frame
	check(main.screen.find_child("voyage", true, false).has_meta("locked"), "the voyage is locked before stage 20")
	SaveData.record(19, 2)
	main.show_menu()
	await process_frame
	await process_frame
	check(not main.screen.find_child("voyage", true, false).has_meta("locked"), "the voyage opens after stage 20")
	main.voyage.show_start()
	await process_frame
	var state := SaveData.voyage()
	var full: int = int(state["hearts"])
	main._begin_voyage()
	await process_frame
	await process_frame
	check(main._voyage_step == 0 and int(state["hearts"]) == full - 1, "starting takes a heart")
	if main._intro_open != null:
		main._intro_closed.emit()
		await process_frame
	var gold := int(SaveData.pack_state()["doubloons"])
	main.battle.board.cells.fill("")
	main.battle._check_end()
	main._on_battle_over()
	await process_frame
	check(int(state["cleared"]) == 1 and int(state["hearts"]) == full, "a win gives the heart back")
	check(int(SaveData.pack_state()["doubloons"]) == gold + 20 and SaveData.stars(main.stage) <= 2, "stage 1 pays 20, and no stars")
	main._begin_voyage()
	await process_frame
	main._options_quit()
	await process_frame
	check(int(state["hearts"]) == full - 1 and int(state["cleared"]) == 1, "quitting costs a heart")
	while Voyage.can_start(state):
		main._begin_voyage()
		await process_frame
		_lose_with(main, 9)
		main._on_battle_over()
		await process_frame
	check(int(state["hearts"]) == 0 and main.screen.find_child("sail", true, false) == null, "no hearts, no more stages")
	main._begin_voyage()
	await process_frame
	check(main._voyage_step == -1, "starting without hearts shows the voyage instead")
	SaveData.reload_from_disk()
	check(int(SaveData.voyage()["hearts"]) == 0 and int(SaveData.voyage()["cleared"]) == 1, "hearts and progress survive a restart")
	main.show_menu()
	await process_frame


func _lose_with(main: Control, barrels: int) -> void:
	var b: Battle = main.battle
	var standing := 0
	for y in b.board.h:
		for x in b.board.w:
			if b.board.get_c(x, y) != "":
				standing += 1
				if standing > barrels:
					b.board.remove_at(x, y)
	b.queue = []
	b.over = true
	main.busy = true
	main._on_battle_over()


## Loadout: bench from the card detail, the stamp, the deck of a stage and of a restart.
func _loadout(main: Control) -> void:
	var packs: PackScreens = main.packs
	packs.show_cargo()
	await process_frame
	packs._show_detail("power_shot")
	await process_frame
	var button: Node = main._overlay_layer.find_child("bench", true, false)
	check(button != null, "the card detail offers the bench after stage 40")
	if button != null:
		button.pressed.emit()
	await process_frame
	await process_frame
	check(Collection.benched_cards(SaveData.pack_state()) == ["power_shot"], "the card is benched")
	packs._close_detail()
	check(main.screen.find_child("benched", true, false) != null, "and stamped in the grid")
	var full := Stages.deck_for(44).size()
	main._start_stage(44)
	await process_frame
	var held: int = main._stage_deck.count("power_shot")
	var size_before: int = main._stage_deck.size()
	main._options_restart()
	await process_frame
	check(held == 1 and main._stage_deck.count("power_shot") == 1 and main._stage_deck.size() == size_before, "one copy stays, also after a restart")
	check(main.stage_deck(44).size() == full - 1, "the stage deck lacks one card")
	Collection.unbench(SaveData.pack_state(), "power_shot")
	SaveData.save()
	main.show_menu()
	await process_frame


## Captain's Log: every page builds, a cleared picture opens the stage pop-up, a reward is claimed once.
func _album(main: Control) -> void:
	for p in Album.pages():
		main.album.show(p)
		await process_frame
	main.album.show(0)
	await process_frame
	var tiles: Array = main.screen.find_children("*", "Button", true, false).filter(func(n): return n.has_meta("stage"))
	check(tiles.size() == 10 and int(tiles[0].get_meta("stars")) == SaveData.stars(0), "page 1 shows ten pictures with their stars")
	tiles[0].pressed.emit()
	await process_frame
	check(main.popup != null, "a cleared picture opens the stage pop-up")
	main._close_popup()
	var gold := int(SaveData.pack_state()["doubloons"])
	var claim: Node = main.screen.find_child("claim_complete", true, false)
	check(claim != null, "a full page offers its reward")
	if claim != null:
		claim.pressed.emit()
		await process_frame
		await process_frame
		check(int(SaveData.pack_state()["doubloons"]) == gold + Album.COMPLETE_DOUBLOONS, "claiming pays 100")
		check(main.screen.find_child("claim_complete", true, false) == null, "and only once")
	main.show_menu()
	await process_frame


## Boss stage: explanation once, the bar, and a strike after the third shot.
func _boss(main: Control) -> void:
	main._begin_stage(9, Stages.deck_for(9))
	await process_frame
	check(main.boss_bar != null and main._intro_open != null, "a boss stage has its bar and explains the rule")
	main._intro_closed.emit()
	await process_frame
	var b: Battle = main.battle
	b.queue = [{"color": b.board.most_common(), "ammo": 1}]
	for k in 12:
		b.queue.append({"color": b.board.most_common(), "ammo": 1})
	for shot in 3:
		main.selected = -1
		main.busy = false
		main._on_fire_pressed()
		while main.busy:
			if main._intro_open != null:
				main._intro_closed.emit()
			await process_frame
	check(b.shots_fired == 3, "three shots fired")
	check(main.boss_bar.words() == "strikes in 3 shots", "the counter starts again after the strike: " + main.boss_bar.words())
	main._begin_stage(1, Stages.deck_for(1))
	await process_frame
	check(main.boss_bar == null, "no bar on an ordinary stage")
	main.show_menu()
	await process_frame


## Daily Haul: start screen, a battle, restart, and the score screen.
func _daily(main: Control) -> void:
	main.daily.show_start()
	await process_frame
	var today := SaveData.today()
	main._begin_daily(today)
	await process_frame
	check(main._daily_date == today and main.battle.hand.size() == 3, "the daily battle starts")
	main._options_restart()
	await process_frame
	check(main._daily_date == today, "restarting stays in the daily")
	var gold := int(SaveData.pack_state()["doubloons"])
	var stars := SaveData.total_stars()
	_lose_with(main, 3)
	await process_frame
	check(main._offer == null and not SaveData.daily_entry(today).is_empty(), "no Last Shot in the daily; the score is kept")
	check(int(SaveData.pack_state()["doubloons"]) == gold and SaveData.total_stars() == stars, "a loss pays nothing and no stars change")
	main._begin_daily(today)
	await process_frame
	main.battle.won = true
	main.battle.over = true
	main._on_battle_over()
	await process_frame
	check(int(SaveData.pack_state()["doubloons"]) == gold + DailyHaul.REWARD and SaveData.total_stars() == stars, "the first win pays 20 and no stars change")
	main._begin_stage(1, Stages.deck_for(1))
	await process_frame
	check(main._daily_date == "", "a stage is not a daily")
	main.show_menu()
	await process_frame


## Last Shot: offered after a close loss, taken once, then the free use of the day is gone.
func _last_shot(main: Control) -> void:
	main._begin_stage(1, Stages.deck_for(1))
	await process_frame
	_lose_with(main, 3)
	await process_frame
	check(main._offer != null, "a close loss offers the Last Shot")
	main._take_last_shot()
	await process_frame
	check(main._offer == null and not main.battle.over and not main.busy and main.battle.queue.size() == 1, "taking it resumes the battle")
	check(SaveData.last_shot_left() == 0, "the daily use is spent")
	main._begin_stage(1, Stages.deck_for(1))
	await process_frame
	_lose_with(main, 3)
	await process_frame
	check(main._offer == null, "no offer once the day's shot is used")
	main.show_menu()
	await process_frame


## Restart in a Weekly Voyage spends a heart: it takes two taps, and with no heart left it does nothing.
func _check_voyage_restart(main: Control) -> void:
	main._begin_voyage()
	await process_frame
	var hearts := int(SaveData.voyage_now()["hearts"])
	var battle: Battle = main.battle
	main._open_options()
	await process_frame
	var again: Button = main.options_layer.find_child("voyage_restart", true, false)
	again.pressed.emit()
	check(main.battle == battle and int(SaveData.voyage_now()["hearts"]) == hearts, "one tap does not restart a voyage stage")
	again.pressed.emit()
	await process_frame
	check(main.battle != battle and int(SaveData.voyage_now()["hearts"]) == hearts - 1, "the second tap restarts and spends a heart")
	SaveData.voyage_now()["hearts"] = 0
	main._open_options()
	await process_frame
	again = main.options_layer.find_child("voyage_restart", true, false)
	check(again.disabled, "no restart without a heart")
	main._close_options()

