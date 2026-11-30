extends Control
## Screen manager. Every screen is built in code so the project has a single scene.
## A turn is two steps: pick a card (or skip), then press FIRE.

const BG_COLOR := Color("1d1f33")
const PANEL_COLOR := Color("4b3322")
const TEXT_COLOR := Color("fff4dc")
const MUTED_COLOR := Color("f3e3c3")
const WOOD := Color("6b4a2f")
const GOLD := Color("ffd166")
const RARITY_COLORS := {
	"common": Color("8d93b5"),
	"rare": Color("4cc9f0"),
	"epic": Color("9b5de5"),
	"legendary": Color("ffd166"),
	"transcended": Color("3de0c8"),
}
const COLOR_NAMES := {"R": "Red", "O": "Orange", "Y": "Yellow", "G": "Green", "B": "Blue",
	"P": "Purple", "K": "Dark", "W": "White", "N": "Brown", "S": "Pink"}

# Guided practice picture: a red ring around four blue blocks.
const TUTORIAL_ROWS: Array = [".RRRR.", "RRBBRR", "RRBBRR", ".RRRR."]
const TUTORIAL_QUEUE: Array = [
	{"color": "R", "ammo": 4}, {"color": "R", "ammo": 4}, {"color": "B", "ammo": 4},
	{"color": "R", "ammo": 4}, {"color": "R", "ammo": 4},
]
const TUTORIAL_HANDS: Array = [
	["power_shot", "skip", "wildcard"],
	["row_strike", "quick_draw", "reload"],
	["scatter", "power_shot", "skip"],
]
# Each step: text, advance_on ("next" button, "card" played or "fire" pressed), what to outline,
# which card may be tapped ("" none, "*" any) and whether FIRE works.
const TUTORIAL_STEPS: Array = [
	{"text": "Welcome! Your goal: remove every colored barrel from the board.", "advance": "next", "look": "board", "card": "", "fire": false},
	{"text": "These are your cannonballs. The NEXT one goes into the cannon first. It only hits barrels of its own color, and the number is how many it smashes.", "advance": "next", "look": "queue", "card": "", "fire": false},
	{"text": "Each turn you may play ONE card. Tap Power Shot to preview what it does.", "advance": "card", "look": "card", "card": "power_shot", "fire": false},
	{"text": "Power Shot added +3 hits. The white outlines show the barrels that will be removed. Now press FIRE!", "advance": "fire", "look": "fire", "card": "", "fire": true},
	{"text": "Nice! Some cards clear more than one barrel per hit. Tap Row Strike to preview it: each hit clears a whole row of its color.", "advance": "card", "look": "card", "card": "row_strike", "fire": false},
	{"text": "Outlined barrels are what will go. Press FIRE!", "advance": "fire", "look": "fire", "card": "", "fire": true},
	{"text": "Last cannonball: blue. Pick any card (or skip), then press FIRE to finish the picture.", "advance": "fire", "look": "none", "card": "*", "fire": true},
]

var battle: Battle
var stage: int = 0  # index of the stage being played (0-19)
var _stage_deck: Array = []
var _prev_best: int = 0
var map_view: MapView
var map_scroll: ScrollContainer
var popup: Control
var deck_view: DeckView
var beach: BeachBackground
var _on_menu: bool = false
var _menu_extras: Array = []  # nodes added for the menu only (gulls, version label), freed with the screen
var gear_button: Button
var options_layer: Control
var _options_holder: CenterContainer
var _quit_armed: bool = false
var _last_special_sfx: Dictionary = {}
var _removed_note: String = ""  # shown in the hint panel after cannonballs were removed, until the next action
var _intro_queue: Array = []  # special kinds that triggered for the first time during the latest action
var _intro_open: Control

signal _intro_closed
var _overlay_layer: CanvasLayer
var boss_bar: BossBar  # on boss stages only
var _offer: LastShotOffer  # the "So close!" panel while it is open
var _menu_stage: PirateStage
var packs: PackScreens  # Treasury, chest opening, Cargo Hold, Port Market
var voyage: VoyageScreens
var _voyage_step: int = -1  # 0-based voyage stage while a Weekly Voyage battle is on the screen, else -1
var daily: DailyScreens
var album: AlbumScreen  # Captain's Log
var _previewed: bool = false  # a card was previewed in this attempt
var _cards_played: int = 0  # cards played in this attempt (for a Wanted Poster)
var _hint_bubble: Array = []  # the "tap a card" bubble over the hand, while it shows
var _attempt: PlayLog  # the attempt the play log follows (null when it is off or no stage is being played)
var _daily_date: String = ""  # set while a Daily Haul battle is on the screen (the date it belongs to)
var _last_rewards: Dictionary = {}  # what the latest win paid (Doubloons and chests), for the results screen
var screen: Control
var board_view: BoardView
var queue_view: QueueView
var hand_box: HBoxContainer
var hint_label: Label
var _hint_symbol: Control  # the next cannonball's color symbol, beside the hint (Color symbols setting)
var _hint_letter: String = ""
var hud: HudView
var draw_icon: PileIcon
var discard_icon: PileIcon
var _battle_title: String = ""
var fire_button: Button
var highlight: Highlight
var sfx: Sfx
var music: Music
var mute_button: Button
var busy: bool = false
var selected: int = -1  # index in hand of the card being previewed, or -1
var _preview: Dictionary = {}
var _seen_drawn: int = 0
var _deal_delay: float = 0.0

# Tutorial state.
var tutorial: bool = false
var tut_step: int = 0
var tut_label: Label
var tut_next: Button


func _ready() -> void:
	GameData.ensure_loaded()
	for a in OS.get_cmdline_user_args():  # debug: --lang=id or --lang=en, without touching the player's settings
		if a.begins_with("--lang="):
			Prefs.path = "user://debug_prefs.cfg"
			Prefs.forget()
			Prefs.set_value("language", a.get_slice("=", 1))
	Lang.setup()
	beach = BeachBackground.new()
	add_child(beach)
	sfx = Sfx.new()
	add_child(sfx)
	music = Music.new()
	add_child(music)
	highlight = Highlight.new()
	add_child(highlight)
	_make_mute_button()
	packs = PackScreens.new(self)
	daily = DailyScreens.new(self)
	voyage = VoyageScreens.new(self)
	album = AlbumScreen.new(self)
	var args := OS.get_cmdline_user_args()
	if args.has("--symbols"):  # debug: color symbols on, without touching the player's own settings
		Prefs.path = "user://debug_prefs.cfg"
		Prefs.forget()
		Prefs.set_value("color_symbols", true)
	for a in args:  # debug: --safe=left,top,right,bottom pretends the phone keeps that space (viewport units)
		if a.begins_with("--safe="):
			var v := a.get_slice("=", 1).split(",")
			if v.size() == 4:
				SafeArea.debug_insets = Vector4(float(v[0]), float(v[1]), float(v[2]), float(v[3]))
	get_viewport().size_changed.connect(_apply_safe_area)
	var debug_stage := 0
	for a in args:  # debug flags: --progress=N (fake clears), --stage=N (1-based)
		if a.begins_with("--progress="):
			SaveData.path = "user://debug_save.cfg"
			SaveData.reset()
			SaveData.tutorial_done = true
			for k in int(a.get_slice("=", 1)):
				SaveData.record(k, 1 + (k * 7) % 3)
			if not args.has("--fresh-specials"):  # debug runs skip the first-time pop-ups
				for kind in Board.SPECIALS:
					SaveData.mark_special_seen(kind)
				for mod in Stages.ELITE_TEXT:
					SaveData.mark_special_seen(RULE_SEEN_PREFIX + String(mod))
				for boss in Stages.BOSS_TEXT:
					SaveData.mark_special_seen(BOSS_SEEN_PREFIX + String(boss))
		if a.begins_with("--stage="):
			debug_stage = int(a.get_slice("=", 1)) - 1
	if SaveData.path == "user://debug_save.cfg" and not args.has("--fresh-menu"):
		MenuReveal.show_all()
	for a in args:  # debug: --packs=N gives N of every chest, Doubloons, Pearls, some spare copies and the Transcended cards
		if a.begins_with("--packs="):
			if not args.has("--progress=" + str(a.get_slice("=", 1))) and SaveData.path != "user://debug_save.cfg":
				SaveData.path = "user://debug_save.cfg"
				SaveData.reset()
				SaveData.tutorial_done = true
			_debug_packs(int(a.get_slice("=", 1)))
	if args.has("--gift"):
		SaveData.reset()
		SaveData.tutorial_done = true
	if args.has("--giftplay"):  # debug: claim a gift, then start stage 1 and print what the deck holds
		SaveData.path = "user://debug_save.cfg"
		SaveData.reset()
		SaveData.claim_daily("blast")
		var base := Stages.deck_for(0).size()
		_begin_stage(0, Stages.deck_for(0))
		print("GIFTPLAY deck=", _stage_deck.size(), " base=", base, " has_blast=", _stage_deck.has("blast"), " pending_after=", SaveData.pending_gift())
		_begin_stage(1, Stages.deck_for(1))
		print("GIFTPLAY second stage deck=", _stage_deck.size(), " base=", Stages.deck_for(1).size())
		return
	if args.has("--voyage"):  # debug: the Weekly Voyage screen
		voyage.show_start()
		return
	if args.has("--voyage-battle"):  # debug: start the voyage's next stage
		_begin_voyage()
		return
	if args.has("--posters"):  # debug: the Wanted Posters tab
		album.show_posters()
		return
	if args.has("--album"):  # debug: the Captain's Log (--page=N picks a page)
		var p := -1
		for a in args:
			if a.begins_with("--page="):
				p = int(a.get_slice("=", 1)) - 1
		album.show(p)
	elif args.has("--daily"):  # debug: today's Daily Haul screen
		daily.show_start()
	elif args.has("--daily-result"):  # debug: a finished Daily Haul score
		var made := {"won": true, "turns": DailyHaul.par(SaveData.today()) + 2, "hits": 3}
		daily.show_result(SaveData.today(), made, SaveData.daily_finish(SaveData.today(), made))
	elif args.has("--treasury"):
		packs.show_treasury()
	elif args.has("--cargo"):
		var filter := "all"
		for a in args:
			if a.begins_with("--filter="):
				filter = a.get_slice("=", 1)
		packs.show_cargo(Callable(), filter)
		for a in args:  # debug: --bench=a,b,c benches those cards (needs --progress=40 or more)
			if a.begins_with("--bench="):
				for id in a.get_slice("=", 1).split(",", false):
					Collection.bench(SaveData.pack_state(), id, SaveData.highest_unlocked())
				packs.show_cargo(Callable(), filter)
		for a in args:
			if a.begins_with("--detail="):
				packs._show_detail(a.get_slice("=", 1))
	elif args.has("--market"):
		packs.show_market()
	elif args.has("--claim-crate"):  # debug: claim the daily crate and open it
		_claim_daily_crate()
	elif args.has("--chest-gallery"):  # debug: every chest shut and open, to check the art
		var gbox := _new_screen(6)
		var closed_row := HBoxContainer.new()
		var open_row := HBoxContainer.new()
		for id in ["crate", "iron", "coffer", "gilded", "vault"]:
			var cv1 := ChestView.new(id, true)
			cv1.custom_minimum_size = Vector2(98, 120)
			cv1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			closed_row.add_child(cv1)
			var cv2 := ChestView.new(id, true)
			cv2.custom_minimum_size = Vector2(98, 120)
			cv2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cv2.open_t = 1.0
			open_row.add_child(cv2)
		gbox.add_child(closed_row)
		gbox.add_child(open_row)
		for step in [0.3, 0.6]:
			var mid_row := HBoxContainer.new()
			for id in ["crate", "iron", "coffer", "gilded", "vault"]:
				var cv3 := ChestView.new(id, true)
				cv3.custom_minimum_size = Vector2(98, 120)
				cv3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				cv3.open_t = step
				mid_row.add_child(cv3)
			gbox.add_child(mid_row)
		var compare := Control.new()  # a barrel and a cannonball beside a chest, to compare the painting style
		compare.custom_minimum_size = Vector2(0, 220)
		compare.draw.connect(func() -> void:
			PirateArt.draw_barrel(compare, Vector2(70, 120), 110.0, 130.0, Color("ef476f"))
			PirateArt.draw_cannonball(compare, Vector2(170, 140), 40.0, Color("4cc9f0"), "3", 34)
			ChestArt.draw(compare, Vector2(330, 120), 200.0, "crate", 0.0, 0.0)
			ChestArt.draw(compare, Vector2(480, 130), 90.0, "iron", 0.0, 0.0))
		gbox.add_child(compare)
		for row_big in ["gilded", "vault"]:
			var big := ChestView.new(row_big, true)
			big.custom_minimum_size = Vector2(0, 200)
			gbox.add_child(big)
	elif args.has("--opening"):
		for a in args:
			if a.begins_with("--open-chest="):
				packs.open_and_show(a.get_slice("=", 1))
	elif args.has("--howto"):
		show_howto()
	elif args.has("--settings"):
		show_menu()
		await get_tree().create_timer(0.3).timeout
		_open_options()
	elif args.has("--giftpopup"):
		show_menu()
		await get_tree().create_timer(0.3).timeout
		_claim_daily_gift()
	elif args.has("--map"):
		show_map()
		if args.has("--map-top"):
			await get_tree().create_timer(0.3).timeout
			map_scroll.scroll_vertical = 0
	elif args.has("--popup"):
		show_map()
		_open_popup(debug_stage)
	elif args.has("--unlock"):
		stage = debug_stage
		show_unlock(debug_stage)
	elif args.has("--result") or args.has("--lose"):
		stage = debug_stage
		_stage_deck = Stages.deck_for(stage)
		battle = Stages.new_battle(stage, _stage_deck, 1)
		battle.queue = [{"color": "R", "ammo": 9}]
		battle.over = true
		battle.won = args.has("--result")
		_prev_best = 1
		if args.has("--rewards"):  # debug: show what a win can pay
			_last_rewards = {"doubloons": 100, "chests": {"iron": 2, "crate": 1}}
		show_stage_result(battle.won)
	elif args.has("--tutorial"):
		start_tutorial()
		if args.has("--autoplay"):  # debug: walk through the tutorial for screenshots
			await get_tree().create_timer(0.5).timeout
			_tut_next_pressed()
			_tut_next_pressed()
			await get_tree().create_timer(1.0).timeout
			_on_card_pressed(0)
			await get_tree().create_timer(1.0).timeout
			_on_fire_pressed()
	elif args.has("--autostart"):
		_begin_stage(debug_stage, Stages.deck_for(debug_stage))
		if args.has("--specials-demo"):  # debug: a bomb next to the first target, so one shot shows the blast
			await get_tree().create_timer(0.3).timeout
			var tgt: Vector2i = battle.preview_targets()[0]
			battle.board.set_special(tgt.x, tgt.y, "bomb")  # the first cannonball lands right on a bomb
			board_view.set_battle(battle)
			_refresh()
			await get_tree().create_timer(0.3).timeout
			_on_fire_pressed()
			if args.has("--close-intro"):  # debug: dismiss the pop-up by emitting its signal, then play on
				await get_tree().create_timer(3.0).timeout
				_intro_closed.emit()
				await get_tree().create_timer(1.0).timeout
				print("RESUMED busy=", busy, " intro_open=", _intro_open != null)
		if args.has("--prune-demo"):  # debug: leave a single barrel of the front color, so firing clears the color
			await get_tree().create_timer(0.3).timeout
			var col: String = battle.queue[0]["color"]
			battle.queue.insert(2, {"color": col, "ammo": 3})  # leftovers that will have nothing to hit
			battle.queue.insert(3, {"color": col, "ammo": 2})
			var keep := false
			for y in battle.board.h:
				for x in battle.board.w:
					if battle.board.get_c(x, y) == col:
						if keep:
							battle.board.remove_at(x, y)
						else:
							keep = true
			board_view.set_battle(battle)
			_refresh()
			await get_tree().create_timer(0.3).timeout
			_on_fire_pressed()
		if args.has("--botplay"):  # debug: an auto-player that plays whole stages through the real screens
			await get_tree().create_timer(0.5).timeout
			var guard := 0
			while screen != null and battle != null and not battle.over and guard < 60:
				guard += 1
				while busy:
					await get_tree().create_timer(0.1).timeout
				var best := -1
				var bs := -1.0
				for i in battle.hand.size():
					var s := 0.0
					for e in GameData.cards[battle.hand[i]]["effects"]:
						if ["ammo", "clear_random", "clear_color", "shape", "wild", "double"].has(e["kind"]):
							s += 3.0
					if s > bs:
						bs = s
						best = i
				if best >= 0 and randf() < 0.6:
					_on_card_pressed(best)
					_on_fire_pressed()  # confirms the previewed card
					while busy:
						await get_tree().create_timer(0.1).timeout
				if not battle.over:
					_on_fire_pressed()
				while busy:
					await get_tree().create_timer(0.1).timeout
			print("BOTPLAY done: won=", battle.won, " turns=", battle.turns)
		if args.has("--win-demo"):  # debug: clear the whole board and play the win celebration
			await get_tree().create_timer(0.4).timeout
			for y in battle.board.h:
				for x in battle.board.w:
					battle.board.remove_at(x, y)
			_refresh()
			board_view.celebrate()
		if args.has("--cheer"):
			await get_tree().create_timer(0.5).timeout
			queue_view.cheer(8)  # debug: show the grin without having to land a big hit
		if args.has("--strike-demo"):  # debug: a boss strike, held half way for a screenshot
			await get_tree().create_timer(0.3).timeout
			if _intro_open != null:
				_intro_closed.emit()
			battle.shots_fired = Battle.STRIKE_EVERY - 1
			battle.queue = battle.queue.slice(0, 1) + battle.queue
			battle.fire()
			board_view.strike_hold_at = 0.45
			_after_action("fire")
		for a in args:  # debug: --combo=N shows the shout for a shot that removed N barrels
			if a.begins_with("--combo="):
				await get_tree().create_timer(0.3).timeout
				_combo(int(a.get_slice("=", 1)))
				for fx in board_view.get_children():
					if fx is ComboFx:
						fx.hold_at = 0.45  # stays on screen for a screenshot
		if args.has("--lastshot"):  # debug: lose with 3 barrels left, so the Last Shot offer appears
			await get_tree().create_timer(0.4).timeout
			var standing := 0
			for y in battle.board.h:
				for x in battle.board.w:
					if battle.board.get_c(x, y) != "":
						standing += 1
						if standing > 3:
							battle.board.remove_at(x, y)
			battle.queue = []
			battle.over = true
			board_view.queue_redraw()
			busy = true
			_on_battle_over()
		for a in args:  # debug: --intro=bomb|ammo|iron|curse shows that first-time pop-up
			if a.begins_with("--intro="):
				await get_tree().create_timer(0.4).timeout
				_show_special_intro(a.get_slice("=", 1))
		if args.has("--options"):
			await get_tree().create_timer(0.4).timeout
			_open_options()
			if args.has("--howto-view"):
				_options_show("howto")
		for a in args:  # debug: --hand=N forces a hand of N cards to check card layout
			if a.begins_with("--hand="):
				var forced: Array = ["column_strike", "color_bomb", "wild_cross", "overclock", "pierce_blast", "double_blast"]
				var spec := a.get_slice("=", 1)
				if spec.is_valid_int():
					battle.hand = forced.slice(0, int(spec))
				else:  # --hand=card_a,card_b names the cards
					battle.hand = Array(spec.split(",", false))
				_seen_drawn = battle.drawn_total
				_refresh()
		for a in args:  # debug: --select=N previews that card of the hand
			if a.begins_with("--select="):
				_on_card_pressed(int(a.get_slice("=", 1)))
		if args.has("--autoplay"):
			await get_tree().create_timer(0.4).timeout
			var pick := 0
			for k in battle.hand.size():
				if ["scatter", "pick_off", "color_bomb", "tidy_up"].has(battle.hand[k]):
					pick = k  # debug: prefer a card that removes barrels itself
			_on_card_pressed(pick)
			await get_tree().create_timer(1.2).timeout
			_on_fire_pressed()
			await get_tree().create_timer(1.6).timeout
			_on_fire_pressed()
	else:
		show_menu()


# ---------- helpers ----------

func _make_mute_button() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	mute_button = Button.new()
	mute_button.tooltip_text = "Sound on"
	mute_button.focus_mode = Control.FOCUS_NONE
	mute_button.flat = true
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		mute_button.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	mute_button.position = Vector2(8, 2)
	mute_button.size = Vector2(44, 29)
	mute_button.draw.connect(_draw_mute)
	mute_button.pressed.connect(_toggle_mute)
	layer.add_child(mute_button)
	# Options (gear) button, shown on the battle screen only.
	gear_button = Button.new()
	gear_button.focus_mode = Control.FOCUS_NONE
	gear_button.flat = true
	gear_button.visible = false
	gear_button.anchor_left = 1.0
	gear_button.anchor_right = 1.0
	gear_button.offset_left = -58.0
	gear_button.offset_right = -10.0
	gear_button.offset_top = 3.0
	gear_button.offset_bottom = 51.0
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		gear_button.add_theme_stylebox_override(state, empty)
	gear_button.draw.connect(_draw_gear)
	gear_button.pressed.connect(_open_options)
	layer.add_child(gear_button)
	_overlay_layer = CanvasLayer.new()  # options menu sits above everything
	_overlay_layer.layer = 20
	add_child(_overlay_layer)


## Moves content in from the phone's notch, status bar and home bar. Called for every new screen and whenever
## the window changes shape (turning the phone).
func _apply_safe_area() -> void:
	var ins := SafeArea.insets(get_viewport_rect().size)
	if screen is MarginContainer:
		screen.add_theme_constant_override("margin_left", 16 + int(ins.x))
		screen.add_theme_constant_override("margin_right", 16 + int(ins.z))
		screen.add_theme_constant_override("margin_top", 30 + int(ins.y))  # 30 leaves room for the sound toggle
		screen.add_theme_constant_override("margin_bottom", 16 + int(ins.w))
	if mute_button != null:
		mute_button.position = Vector2(8.0 + ins.x, 2.0 + ins.y)
	if gear_button != null:
		gear_button.offset_right = -10.0 - ins.z
		gear_button.offset_left = -58.0 - ins.z
		gear_button.offset_top = 3.0 + ins.y
		gear_button.offset_bottom = 51.0 + ins.y


func _toggle_mute() -> void:
	Sfx.muted = not Sfx.muted
	mute_button.tooltip_text = "Sound off" if Sfx.muted else "Sound on"
	mute_button.queue_redraw()
	music.refresh()
	sfx.play("click")


## Small wooden plank with a speaker: sound waves when on, a red cross when off.
func _draw_mute() -> void:
	var b := mute_button
	var pressed := b.is_pressed() and b.is_hovered()
	var back := StyleBoxFlat.new()  # too small for the plank texture
	back.bg_color = WOOD.darkened(0.2) if pressed else WOOD
	back.border_color = Color("3a1f12")
	back.set_border_width_all(2)
	back.border_width_bottom = 4
	back.set_corner_radius_all(9)
	b.draw_style_box(back, Rect2(Vector2.ZERO, b.size))
	var c := b.size / 2.0 + Vector2(-5, -1)
	b.draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -4), c + Vector2(-3, -4), c + Vector2(4, -10), c + Vector2(4, 10), c + Vector2(-3, 4), c + Vector2(-8, 4)]), UiKit.CREAM)
	if Sfx.muted:
		var x := c + Vector2(12, 0)
		for d in [Vector2(4, 4), Vector2(4, -4)]:
			b.draw_line(x - d, x + d, Color("ff6b6b"), 3.0, true)
	else:
		for r in [7.0, 12.0]:
			b.draw_arc(c + Vector2(4, 0), r, -0.75, 0.75, 10, UiKit.CREAM, 2.4, true)


## Wooden square with a gear icon.
func _draw_gear() -> void:
	var b := gear_button
	var pressed := b.is_pressed() and b.is_hovered()
	b.draw_style_box(UiKit.plank_style(WOOD, pressed), Rect2(Vector2.ZERO, b.size))
	var c := b.size / 2.0 + Vector2(0, -2)
	for k in 8:
		var a := float(k) * TAU / 8.0
		var d := Vector2(cos(a), sin(a))
		var n := Vector2(-d.y, d.x)
		b.draw_colored_polygon(PackedVector2Array([c + d * 9.0 + n * 4.0, c + d * 14.0 + n * 3.0, c + d * 14.0 - n * 3.0, c + d * 9.0 - n * 4.0]), UiKit.CREAM)
	b.draw_circle(c, 10.5, UiKit.CREAM)
	b.draw_circle(c, 4.5, WOOD.darkened(0.2))


func _new_screen(separation: int = 12) -> VBoxContainer:
	_log_attempt("quit")  # leaving an unfinished battle; a finished one was logged before its results screen
	_clear_hint_bubble()
	highlight.clear()
	_close_options()
	_close_offer()
	gear_button.visible = false
	mute_button.visible = true
	music.play_track("menu")
	if deck_view != null and is_instance_valid(deck_view):
		deck_view.queue_free()
	deck_view = null
	_on_menu = false
	for n in _menu_extras:
		if is_instance_valid(n):
			n.queue_free()
	_menu_extras.clear()
	if beach != null:
		beach.modulate = Color.WHITE
	PirateArt.night_tint = Color.WHITE
	if screen != null:
		screen.queue_free()
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(margin)
	move_child(highlight, get_child_count() - 1)  # keep outlines above the screen
	screen = margin
	_apply_safe_area()
	margin.modulate.a = 0.0
	create_tween().tween_property(margin, "modulate:a", 1.0, 0.22)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	margin.add_child(box)
	return box


func _label(text: String, size: int = 20, color: Color = TEXT_COLOR, align: int = HORIZONTAL_ALIGNMENT_CENTER, bold: bool = false, outlined: bool = true) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align as HorizontalAlignment
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", UiKit.bold_font())
	if outlined:
		l.add_theme_color_override("font_outline_color", Color(0.1, 0.07, 0.05, 0.9))
		l.add_theme_constant_override("outline_size", 8 if size >= 40 else (6 if size >= 18 else 4))
	return l


func _box_style(color: Color, border: Color = Color.TRANSPARENT, border_w: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(18)
	s.set_border_width_all(border_w)
	s.border_color = border
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


func _set_button_color(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", UiKit.plank_style(color))
	b.add_theme_stylebox_override("hover", UiKit.plank_style(color.lightened(0.1)))
	b.add_theme_stylebox_override("pressed", UiKit.plank_style(color.darkened(0.1), true))
	b.add_theme_stylebox_override("disabled", UiKit.plank_style(color.darkened(0.3)))  # the default is a flat see-through bar
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _button(text: String, callback: Callable, color: Color = Color("ef476f")) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 66)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 25)
	b.add_theme_font_override("font", UiKit.bold_font())
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.93, 0.93, 0.93))
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03, 0.8))
	b.add_theme_constant_override("outline_size", 5)
	_set_button_color(b, color)
	b.pressed.connect(func() -> void: sfx.play("click"))
	b.pressed.connect(callback)
	return b


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


func _card_button(id: String, callback: Callable, level: int = 1) -> Button:
	var card_view := CardView.new().setup(id).set_level(level)
	card_view.pressed.connect(callback)
	return card_view


# ---------- settings ----------

# ---------- menu and info screens ----------

## Hour of day (0-24) used for the menu's sky tint; --hour=N overrides it for testing.
func _menu_hour() -> float:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hour="):
			return float(a.get_slice("=", 1))
	var d := Time.get_time_dict_from_system()
	return float(d["hour"]) + float(d["minute"]) / 60.0


## Color that tints the beach picture: warm at dawn and dusk, dark blue at night.
func _tod_color(h: float) -> Color:
	var night := Color(0.34, 0.42, 0.74)
	var warm := Color(1.0, 0.8, 0.66)
	if h < 5.0 or h >= 20.0:
		return night
	if h < 7.0:
		return night.lerp(warm, (h - 5.0) / 2.0) if h < 6.0 else warm.lerp(Color.WHITE, h - 6.0)
	if h < 17.0:
		return Color.WHITE
	if h < 19.0:
		return Color.WHITE.lerp(warm, (h - 17.0) / 2.0)
	return warm.lerp(night, h - 19.0)


func show_menu() -> void:
	tutorial = false
	_voyage_step = -1
	var box := _new_screen(10)
	_on_menu = true
	gear_button.visible = true  # settings
	mute_button.visible = false
	music.play_track("menu")
	# Sky: tinted by the time of day, with gulls, water glints and (at night) stars and a moon.
	var hour := _menu_hour()
	beach.modulate = _tod_color(hour)
	var life := SkyLife.new()
	life.night = hour < 5.5 or hour >= 19.5
	add_child(life)
	move_child(life, 1)
	_menu_extras.append(life)
	var logo := FlatLogo.new()
	logo.custom_minimum_size = Vector2(0, 150)
	box.add_child(logo)
	var stage_view := PirateStage.new()
	stage_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_view.custom_minimum_size = Vector2(0, 250)
	stage_view.tapped.connect(func() -> void: sfx.play("cannon"))
	box.add_child(stage_view)
	_menu_stage = stage_view
	deck_view = DeckView.new()
	add_child(deck_view)
	move_child(deck_view, 1)
	# Next goal.
	var all_done := SaveData.cleared_count() >= Stages.TOTAL
	var next_index := mini(SaveData.highest_unlocked(), Stages.TOTAL - 1)
	var plaque := MenuPlaque.new()
	plaque.set_info(next_index, String(Stages.picture(next_index)["name"]), SaveData.total_stars(), Stages.TOTAL * 3, all_done, SaveData.pending_gift())
	box.add_child(plaque)
	# Every entry has its place from the start; one not reached yet is dimmed with a lock (see _lock_entry).
	stage_view.custom_minimum_size = Vector2(0, 150)  # the rows take their room from the pirate
	# Daily crate: locked before its step, then shown only while it is waiting to be claimed. The check also lets
	# unclaimed days stack up while it is locked.
	var targets := {}  # menu key -> the button its bubble points at
	var crate_waiting := Rewards.daily_available(SaveData.pack_state(), SaveData.today())
	var crate_open := MenuReveal.visible("crate")
	if crate_waiting or not crate_open:
		var gift_btn := _button("Claim your daily crate", _claim_daily_crate, Color("e0a020"))
		gift_btn.custom_minimum_size = Vector2(0, 52)
		gift_btn.add_theme_font_size_override("font_size", 21)
		box.add_child(gift_btn)
		if crate_open:
			targets["crate"] = gift_btn
		else:
			_lock_entry(gift_btn, "Clear stage 1")
	box.add_child(_menu_features())
	var sail := _button("Weekly Voyage", func() -> void: voyage.show_start(), Color("1f7a8c"))
	sail.name = "voyage"
	sail.custom_minimum_size = Vector2(0, 52)
	sail.add_theme_font_size_override("font_size", 21)
	box.add_child(sail)
	if not SaveData.voyage_open():
		_lock_entry(sail, "Clear stage 20")
	else:
		var week_state := SaveData.voyage()
		if int(week_state["cleared"]) == 0 and int(week_state["hearts"]) == Voyage.hearts_for(int(week_state["week"])):
			_add_red_dot(sail)  # this week's voyage has not been started
	# Treasury and Cargo Hold, with a red dot when something is waiting.
	var pack_row := HBoxContainer.new()
	pack_row.add_theme_constant_override("separation", 8)
	var st_packs := SaveData.pack_state()
	var treasury_btn := _button("Treasury", func() -> void: packs.show_treasury(), Color("2a9d8f"))
	treasury_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	treasury_btn.custom_minimum_size = Vector2(0, 52)
	treasury_btn.add_theme_font_size_override("font_size", 21)
	pack_row.add_child(treasury_btn)
	if not MenuReveal.visible("treasury"):
		_lock_entry(treasury_btn, "Open your first chest")
	elif packs.openable_count() > 0 or not (st_packs["pending"] as Array).is_empty():
		_add_red_dot(treasury_btn)
	var cargo_btn := _button("Cargo Hold", func() -> void: packs.show_cargo(), Color("6a4c93"))
	cargo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cargo_btn.custom_minimum_size = Vector2(0, 52)
	cargo_btn.add_theme_font_size_override("font_size", 21)
	pack_row.add_child(cargo_btn)
	if MenuReveal.visible("cargo") or MenuReveal.visible("bench"):
		targets["cargo"] = cargo_btn
		targets["bench"] = cargo_btn
		if Collection.ready_count(st_packs, GameData.cards) > 0:
			_add_red_dot(cargo_btn)
	else:
		_lock_entry(cargo_btn, "Opens when a card is ready to merge")
	box.add_child(pack_row)
	var play := _button("Play" if SaveData.cleared_count() == 0 else "Continue", _on_play_pressed)
	play.custom_minimum_size = Vector2(0, 84)
	play.add_theme_font_size_override("font_size", 34)
	box.add_child(play)
	# How to play is a small text link, not a second big button.
	var link := Button.new()
	link.text = "How to play"
	link.flat = true
	link.focus_mode = Control.FOCUS_NONE
	link.custom_minimum_size = Vector2(0, 38)
	link.add_theme_font_size_override("font_size", 19)
	link.add_theme_font_override("font", UiKit.bold_font())
	for st in ["font_color", "font_hover_color", "font_pressed_color"]:
		link.add_theme_color_override(st, UiKit.CREAM)
	link.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03, 0.95))
	link.add_theme_constant_override("outline_size", 6)
	link.pressed.connect(func() -> void:
		sfx.play("click")
		show_howto())
	box.add_child(link)
	if not MenuReveal.visible("howto"):
		link.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		link.custom_minimum_size = Vector2(230, 38)
		_lock_entry(link, "Clear stage 1")
	# Version number, small and faint in the corner.
	var ver := Label.new()
	ver.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", "0.1.0"))
	ver.add_theme_font_size_override("font_size", 13)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	ver.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	ver.add_theme_constant_override("outline_size", 3)
	ver.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ver.z_index = 5
	add_child(ver)
	ver.anchor_left = 1.0
	ver.anchor_right = 1.0
	ver.anchor_top = 1.0
	ver.anchor_bottom = 1.0
	ver.offset_left = -70.0
	ver.offset_right = -10.0
	var ver_inset := SafeArea.insets(get_viewport_rect().size)
	ver.offset_top = -22.0 - ver_inset.w
	ver.offset_bottom = -4.0 - ver_inset.w
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_menu_extras.append(ver)
	_sync_menu_deck()
	_introduce_menu(targets)


## Turns a menu button into a locked entry: dimmed, with a padlock; a tap only says how to open it.
func _lock_entry(b: Button, reason: String) -> void:
	for c in b.pressed.get_connections():
		b.pressed.disconnect(c["callable"])
	b.set_meta("locked", reason)
	b.modulate = Color(0.66, 0.66, 0.7)
	b.pressed.connect(func() -> void:
		sfx.play("click", 0.6)
		_toast(reason))
	var lock := Control.new()
	lock.name = "lock"
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.anchor_left = 1.0  # on the top right corner, clear of the words
	lock.anchor_right = 1.0
	lock.offset_left = -26.0
	lock.offset_right = -4.0
	lock.offset_top = -8.0
	lock.offset_bottom = 16.0
	lock.draw.connect(func() -> void:
		var body := UiKit.panel_style(Color(1.0, 0.9, 0.6), Color("5a3a22"), 2, 4)
		body.shadow_size = 0
		lock.draw_arc(Vector2(11.0, 10.0), 6.0, PI, TAU, 14, Color("5a3a22"), 6.0)
		lock.draw_arc(Vector2(11.0, 10.0), 6.0, PI, TAU, 14, Color(1.0, 0.9, 0.6), 3.0)
		lock.draw_style_box(body, Rect2(2.0, 9.0, 18.0, 14.0))
		lock.draw_circle(Vector2(11.0, 16.0), 2.5, Color("5a3a22")))
	b.add_child(lock)


## Row of the menu's extra places (Daily Haul and the Captain's Log), locked until reached, with a red dot when
## something waits.
func _menu_features() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var haul := _button("Daily Haul", func() -> void: daily.show_start(), Color("3a6ea5"))
	_add_icon(haul, "haul", 44.0)
	haul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haul.custom_minimum_size = Vector2(0, 52)
	row.add_child(haul)
	if not (SaveData.daily_haul_open() and MenuReveal.visible("daily")):
		_lock_entry(haul, "Clear stage 10")
	else:
		var entry := SaveData.daily_entry(SaveData.today())
		if entry.is_empty() or not bool(entry["paid"]):
			_add_red_dot(haul)
	var log_btn := _button("Captain's Log", func() -> void: album.show(), Color("8a5a30"))
	_add_icon(log_btn, "log", 44.0)
	log_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_btn.custom_minimum_size = Vector2(0, 52)
	row.add_child(log_btn)
	if not MenuReveal.visible("log"):
		_lock_entry(log_btn, "Clear stage 10")
	elif Album.waiting(SaveData.pack_state(), SaveData.best_stars()) or Achievements.waiting():
		_add_red_dot(log_btn)
	for b in row.get_children():
		b.add_theme_font_size_override("font_size", 18)
		_pad_for_icon(b)
	return row


## Introduces what is new on the menu: the Daily Haul and the Captain's Log as cards, one after the other;
## otherwise the first waiting bubble, above its button.
func _introduce_menu(targets: Dictionary) -> void:
	if _intro_open != null:
		return
	var cards: Array = MenuReveal.CARDS.filter(MenuReveal.untold)
	var menu_screen := screen
	for key in cards:
		if screen != menu_screen or _intro_open != null:
			return
		MenuReveal.mark_told(key)
		if key == "daily":
			await _open_intro("NEW", Color("3a6ea5"), Color("24476b"), "Daily Haul", _feature_picture("haul"),
				"One picture a day, the same for everyone. Beat it for Doubloons and share your score.", Color("3a6ea5"))
		else:
			await _open_intro("NEW", Color("8a5a30"), Color("5a3a22"), "Captain's Log", _feature_picture("log"),
				"Every ten stages fill a page. Full pages pay rewards.", Color("8a5a30"))
	if not cards.is_empty():
		return  # one kind of news at a time; bubbles wait for the next visit
	for key in MenuReveal.BUBBLES:
		if targets.has(key) and MenuReveal.untold(key):
			MenuReveal.mark_told(key)
			_bubble(targets[key], MenuReveal.BUBBLES[key], _menu_extras)
			return


func _feature_picture(kind: String) -> FeatureIcon:
	var icon := FeatureIcon.new(kind, 90.0)
	icon.custom_minimum_size = Vector2(90, 90)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return icon


## A one-line speech bubble pointing down at `target`; a tap closes it. It is freed with `owner_list`.
func _bubble(target: Control, text: String, owner_list: Array) -> void:
	var bubble := Button.new()
	bubble.name = "bubble"
	bubble.text = text
	bubble.focus_mode = Control.FOCUS_NONE
	bubble.add_theme_font_size_override("font_size", 18)
	bubble.add_theme_font_override("font", UiKit.bold_font())
	var style := UiKit.panel_style(Color("fff4dc"), Color("8a5a30"), 3, 16)
	style.content_margin_left = 16.0
	style.content_margin_right = 16.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	for s in ["normal", "hover", "pressed"]:
		bubble.add_theme_stylebox_override(s, style)
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		bubble.add_theme_color_override(c, UiKit.INK)
	bubble.z_index = 20
	bubble.modulate.a = 0.0
	bubble.pressed.connect(bubble.queue_free)
	add_child(bubble)
	owner_list.append(bubble)
	var tail := Polygon2D.new()
	tail.color = Color("fff4dc")
	bubble.add_child(tail)
	await get_tree().process_frame
	await get_tree().process_frame  # the screen's layout is known now
	if not is_instance_valid(bubble) or not is_instance_valid(target):
		return
	bubble.reset_size()
	var at := target.global_position - global_position
	var x := clampf(at.x + (target.size.x - bubble.size.x) / 2.0, 8.0, size.x - bubble.size.x - 8.0)
	bubble.position = Vector2(x, at.y - bubble.size.y - 10.0)
	var tip := clampf(at.x + target.size.x / 2.0 - x, 20.0, bubble.size.x - 20.0)
	tail.polygon = PackedVector2Array([Vector2(tip - 10, bubble.size.y - 3), Vector2(tip + 10, bubble.size.y - 3), Vector2(tip, bubble.size.y + 10)])
	bubble.modulate.a = 1.0


## Keeps a menu button's words between its picture on the left and the red dot in the right corner.
func _pad_for_icon(b: Button) -> void:
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style: StyleBox = b.get_theme_stylebox(state).duplicate()
		style.content_margin_left = 68.0
		style.content_margin_right = 30.0
		b.add_theme_stylebox_override(state, style)


## A FeatureArt picture on the left side of a button.
func _add_icon(b: Button, kind: String, side: float) -> void:
	var icon := FeatureIcon.new(kind, side)
	icon.anchor_top = 0.5
	icon.anchor_bottom = 0.5
	icon.offset_left = 20.0  # past the plank's curved end
	icon.offset_right = 20.0 + side
	icon.offset_top = -side / 2.0 - 2.0
	icon.offset_bottom = side / 2.0 - 2.0
	b.add_child(icon)


## A small red dot on the top right of a button: something is waiting there.
func _add_red_dot(b: Button) -> void:
	var dot := Panel.new()
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.add_theme_stylebox_override("panel", UiKit.panel_style(Color("e63946"), Color.WHITE, 3, 12))
	dot.custom_minimum_size = Vector2(24, 24)
	dot.size = Vector2(24, 24)
	dot.anchor_left = 1.0
	dot.anchor_right = 1.0
	dot.offset_left = -26.0
	dot.offset_right = -2.0
	dot.offset_top = -6.0
	dot.offset_bottom = 18.0
	b.add_child(dot)


## Claims today's crate and opens it at once (or tells the player where it is waiting if it cannot be opened yet).
func _claim_daily_crate() -> void:
	var st := SaveData.pack_state()
	var chest := Rewards.daily_claim(st, SaveData.today())
	if chest == "":
		return
	SaveData.save()
	sfx.play("sparkle")
	if Packs.is_unlocked(chest, SaveData.highest_unlocked()):
		packs.open_and_show(chest)
	else:
		_toast(Lang.t("%s saved in the Treasury. It opens after stage %d.") % [PackConfig.chest(chest)["name"], int(PackConfig.chest(chest)["unlock_cleared"])], 2.6)
		show_menu()


## Lines the menu's deck up with the pirate once the layout is known.
func _sync_menu_deck() -> void:
	await get_tree().process_frame
	if deck_view == null or not is_instance_valid(deck_view) or _menu_stage == null or not is_instance_valid(_menu_stage):
		return
	deck_view.top_y = _menu_stage.global_position.y + _menu_stage.size.y - 108.0
	deck_view.pivot = Vector2(size.x / 2.0, deck_view.top_y + 140.0)
	_menu_stage.ship_pivot = deck_view.pivot


func _on_play_pressed() -> void:
	if SaveData.tutorial_done:
		show_map()
	else:
		start_tutorial()


## The four how-to steps as rows (badge, title, text), used by the how-to screen and the options menu.
func _add_howto_rows(inner: VBoxContainer) -> void:
	var steps: Array = [
		["1", "Clear the picture", "Smash every colored barrel before you run out of cannonballs."],
		["2", "Mind the queue", "The NEXT cannonball goes into the cannon first. It smashes barrels of its own color; the number is how many."],
		["3", "Preview a card", "Tap a card to see what it does. Press Play to use it, or tap it again to cancel."],
		["4", "Press FIRE", "White outlines show what will smash. Finish within the turn limit to earn 3 stars."],
		["5", "Special barrels", "Bombs blow up neighbors and crates give a cannonball. Iron takes two hits and skulls weaken your next cannonball."],
		["6", "Chests and merging", "Win stages and claim the daily crate to get chests. Open them in the Treasury. Extra copies of a card level it up in the Cargo Hold."],
	]
	var step_index := 0
	for s in steps:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var badge := _label(s[0], 28, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
		badge.custom_minimum_size = Vector2(50, 50)
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.add_theme_stylebox_override("normal", UiKit.panel_style(Color("d62839"), Color("8f1d28"), 3, 25))
		row.add_child(badge)
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_child(_label(s[1], 20, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, true, false))
		col.add_child(_label(s[2], 15, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_LEFT, false, false))
		row.add_child(col)
		var art := HowtoArt.new(step_index)
		art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(art)
		step_index += 1
		inner.add_child(row)
	inner.add_child(_label("Colors hard to tell apart? Turn on Color symbols in Settings or the pause menu.", 15,
		Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, false, false))


func show_howto() -> void:
	tutorial = false
	var box := _new_screen()
	var how_ribbon := RibbonLabel.new("How to play", 40)
	how_ribbon.custom_minimum_size = Vector2(0, 110)
	box.add_child(how_ribbon)
	var how_scroll := DragScroll.new()  # six steps are more than fits above the buttons on a small screen
	how_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(how_scroll)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	how_scroll.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	panel.add_child(inner)
	_add_howto_rows(inner)
	how_scroll.wire(panel)
	box.add_child(_button("Play the guided practice", start_tutorial))
	box.add_child(_button("Back", show_menu, WOOD))


# ---------- battle screen ----------

func start_tutorial() -> void:
	_daily_date = ""
	_voyage_step = -1
	tutorial = true
	tut_step = 0
	battle = Battle.new(TUTORIAL_ROWS, GameData.starter_deck, 1.0, GameData.hand_size, 1,
		{"queue": TUTORIAL_QUEUE, "hands": TUTORIAL_HANDS})
	_build_battle_screen("Practice")
	_tut_show()


## Card levels for a battle: the player's merged levels, or every card at N with the debug flag --levels=N.
func _battle_levels() -> Dictionary:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="):
			var lv := clampi(int(a.get_slice("=", 1)), 1, PackConfig.max_level())
			var all := {}
			for id in GameData.card_order:
				all[id] = lv
			return all
	return Collection.levels_for_battle(SaveData.pack_state())


## Debug: fills the pack state so every screen has something to show (--packs=N).
func _debug_packs(n: int) -> void:
	var st := SaveData.pack_state()
	for c in PackConfig.chests:
		Packs.grant(st, str(c["id"]), n)
	st["doubloons"] = 4000
	st["pearls"] = 120
	for id in ["power_shot", "row_strike", "scatter", "cross_strike", "blast", "prism"]:
		st["spare"][id] = 2
	st["level"]["power_shot"] = 2
	st["level"]["blast"] = 3
	st["level"]["cross_strike"] = 4
	st["level"]["scatter"] = 5
	if OS.get_cmdline_user_args().has("--no-top"):  # debug: no Transcended card yet, and the next vault is sure to give one
		st["pity"]["vault_dry"] = 5
	else:
		for id in GameData.card_order:
			if GameData.cards[id]["rarity"] == "transcended":
				Collection.add_copy(st, id, GameData.cards)
	st["welcome_given"] = true
	SaveData.save()


## Starts a stage with the given deck (see Stages.deck_for).
## Today's challenge: its own deck and seed; nothing from the player's collection or gifts.
func _begin_daily(date: String) -> void:
	tutorial = false
	_voyage_step = -1
	_daily_date = date
	stage = DailyHaul.stage_index(date)
	_prev_best = 0
	battle = DailyHaul.new_battle(date)
	_cards_played = 0
	_previewed = false
	_build_battle_screen(Lang.t("Daily Haul  -  %s") % Lang.t(Stages.picture(stage)["name"]))
	_attempt = PlayLog.start("daily", battle, not SaveData.daily_entry(date).is_empty())


## Starts the next stage of this week's voyage, taking a heart; with none to take, shows the voyage instead.
func _begin_voyage() -> void:
	if not SaveData.voyage_start():
		_voyage_step = -1
		voyage.show_start()
		return
	var state := SaveData.voyage_now()
	var week := int(state["week"])
	tutorial = false
	_daily_date = ""
	_voyage_step = int(state["cleared"])
	stage = Voyage.stages(week)[_voyage_step]
	_prev_best = 0
	battle = Voyage.new_battle(week, _voyage_step)
	_cards_played = 0
	_previewed = false
	_build_battle_screen(Lang.t("Voyage %d/%d  -  %s") % [_voyage_step + 1, Voyage.STAGES, Lang.t(Stages.picture(stage)["name"])])
	_attempt = PlayLog.start("v%d" % (stage + 1), battle, false)


func _begin_stage(index: int, deck: Array) -> void:
	_voyage_step = -1
	_daily_date = ""
	tutorial = false
	stage = index
	deck = Collection.deck_with_equipped(deck, SaveData.pack_state(), SaveData.highest_unlocked(), GameData.cards)
	for a in OS.get_cmdline_user_args():
		if a == "--tcards":  # debug: all four Transcended cards in the deck
			for id in GameData.card_order:
				if GameData.cards[id]["rarity"] == "transcended":
					deck.append(id)
	var gift := SaveData.take_pending_gift()
	if gift != "":
		deck.append(gift)
	_stage_deck = deck.duplicate()
	_prev_best = SaveData.stars(index)
	battle = Stages.new_battle(index, deck, randi(), _battle_levels())
	_build_battle_screen(Stages.title(index))
	_attempt = PlayLog.start(str(index + 1), battle, _prev_best > 0)
	_previewed = false
	_cards_played = 0
	if SaveData.wants_preview_hint(index):
		_bubble(hand_box, "Tap a card to see what it will do", _hint_bubble)
	if gift != "":
		_toast(Lang.t("Gift card added to your deck: %s") % String(GameData.cards[gift]["name"]), 3.5)
	var rule := Stages.elite_modifier(index)
	if rule != "" and not SaveData.special_seen(RULE_SEEN_PREFIX + rule):
		_show_rule_intro(index)
	var boss := Stages.boss_rule(index)
	if boss != "" and not SaveData.special_seen(BOSS_SEEN_PREFIX + boss):
		_show_boss_intro(index)


func _build_battle_screen(title: String) -> void:
	busy = false
	_seen_drawn = 0
	_battle_title = title
	var box := _new_screen(8)
	deck_view = DeckView.new()
	add_child(deck_view)
	move_child(deck_view, 1)  # above the beach, below the screen's controls
	if tutorial:
		var panel := PanelContainer.new()
		var ps := UiKit.parchment_style()
		# Compact, but still clear of the paper's curled edges (44 units deep): the old margin of 8 let the
		# "Captain's tip" label and the Next button sit on top of them.
		ps.content_margin_top = 26
		ps.content_margin_bottom = 28
		panel.add_theme_stylebox_override("panel", ps)
		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 4)
		panel.add_child(pv)
		tut_label = _label("", 18, UiKit.INK, HORIZONTAL_ALIGNMENT_LEFT, false, false)
		tut_label.custom_minimum_size = Vector2(0, 66)
		pv.add_child(tut_label)
		tut_next = _button("Next", _tut_next_pressed, Color("ef476f"))
		tut_next.custom_minimum_size = Vector2(0, 44)
		pv.add_child(tut_next)
		box.add_child(panel)
	hud = HudView.new()
	hud.custom_minimum_size = Vector2(0, 64 if tutorial else 110)
	box.add_child(hud)
	boss_bar = null
	if not tutorial and battle.boss_rule != "":
		boss_bar = BossBar.new(battle.boss_rule, String(Stages.BOSS_TEXT[battle.boss_rule][0]))
		box.add_child(boss_bar)  # the board below gives up the room

	board_view = BoardView.new()
	board_view.custom_minimum_size = Vector2(0, 80 if tutorial else 150)  # the board takes whatever room is left; this is only the floor
	board_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_view.set_battle(battle)
	board_view.shot_launched.connect(_on_shot_launched)
	board_view.shot_landed.connect(_on_shot_landed)
	board_view.sequence_done.connect(_on_sequence_done)
	board_view.special_event.connect(_on_special_event)
	box.add_child(board_view)

	queue_view = QueueView.new()
	queue_view.custom_minimum_size = Vector2(0, 138 if tutorial else 150)
	queue_view.set_battle(battle)
	box.add_child(queue_view)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", 8)
	draw_icon = PileIcon.new()
	draw_icon.caption = "Draw"
	draw_icon.custom_minimum_size = Vector2(70, 58)
	info_row.add_child(draw_icon)
	var hint_panel := PanelContainer.new()
	hint_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hs := UiKit.panel_style(Color(0.18, 0.1, 0.06, 0.84), Color("a8743f"), 3, 14)
	hs.content_margin_top = 6
	hs.content_margin_bottom = 6
	hs.content_margin_left = 8
	hs.content_margin_right = 8
	hint_panel.add_theme_stylebox_override("panel", hs)
	hint_label = _label("", 16, GOLD, HORIZONTAL_ALIGNMENT_CENTER, false, false)
	hint_label.custom_minimum_size = Vector2(0, 46)
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var hint_row := HBoxContainer.new()
	hint_row.add_theme_constant_override("separation", 4)
	_hint_symbol = Control.new()
	_hint_symbol.custom_minimum_size = Vector2(20, 24)
	_hint_symbol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hint_symbol.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_symbol.visible = false
	var symbol_box := _hint_symbol
	_hint_symbol.draw.connect(func() -> void: ColorSymbols.draw(symbol_box, _hint_letter, symbol_box.size / 2.0, 8.0))
	hint_row.add_child(_hint_symbol)
	hint_row.add_child(hint_label)
	hint_panel.add_child(hint_row)
	info_row.add_child(hint_panel)
	discard_icon = PileIcon.new()
	discard_icon.caption = "Discard"
	discard_icon.back_color = Color("8d6e63")
	discard_icon.custom_minimum_size = Vector2(70, 58)
	info_row.add_child(discard_icon)
	box.add_child(info_row)

	hand_box = HBoxContainer.new()
	hand_box.add_theme_constant_override("separation", 10)
	box.add_child(hand_box)

	fire_button = _button("Skip card, just fire", _on_fire_pressed, WOOD)
	box.add_child(fire_button)
	gear_button.visible = true
	mute_button.visible = false  # the options menu has the sound switch
	var night_stage := not tutorial and Stages.is_night(stage)
	music.play_track("night" if night_stage else "battle")
	if night_stage:
		_apply_night_look()
	_refresh()
	await get_tree().process_frame
	_sync_deck()


func _refresh() -> void:
	_update_status()
	if boss_bar != null and is_instance_valid(boss_bar):
		boss_bar.set_state(battle.shots_fired, battle.last_fired and not battle.strike_last.is_empty() and busy)
	for c in hand_box.get_children():
		c.queue_free()
	# Cards drawn since the last refresh are always the last ones in the hand.
	var new_count: int = mini(battle.drawn_total - _seen_drawn, battle.hand.size())
	_seen_drawn = battle.drawn_total
	var fresh: Array = []
	var can_play := battle.plays_left > 0 and not battle.over
	for i in battle.hand.size():
		var cb := _card_button(battle.hand[i], _on_card_pressed.bind(i), battle.level_of(battle.hand[i]))
		cb.disabled = not can_play
		hand_box.add_child(cb)
		if i >= battle.hand.size() - new_count:
			cb.modulate.a = 0.0  # hidden until the draw animation starts
			fresh.append(cb)
	if not fresh.is_empty():
		_deal_cards(fresh, _deal_delay)
		_deal_delay = 0.0
	selected = -1
	_update_preview()
	_update_fire_button()
	_update_highlight()
	draw_icon.set_count(battle.draw_pile.size())
	discard_icon.set_count(battle.discard.size())
	queue_view.queue_redraw()
	board_view.queue_redraw()


## Night stages: dark blue sky with stars and a moon, a dimmer deck and pirate, and a lantern.
func _apply_night_look() -> void:
	beach.modulate = Color(0.32, 0.4, 0.72)
	PirateArt.night_tint = Color(0.82, 0.86, 1.0)
	var life := SkyLife.new()
	life.night = true
	life.birds = false
	add_child(life)
	move_child(life, 1)
	_menu_extras.append(life)
	if deck_view != null:
		deck_view.modulate = Color(0.66, 0.72, 0.95)
	queue_view.night = true
	queue_view.queue_redraw()


## Lines the deck up with the pirate's row once the layout is known.
func _sync_deck() -> void:
	if deck_view != null and is_instance_valid(deck_view) and queue_view != null and is_instance_valid(queue_view):
		deck_view.top_y = queue_view.global_position.y + 40.0
		deck_view.pivot = Vector2(size.x / 2.0, deck_view.top_y + 140.0)
		queue_view.ship_pivot = deck_view.pivot


## Goal counters: barrels left vs hits left, so winning and losing are visible at a glance.
func _update_status() -> void:
	var blocks := battle.board.count()
	var shots := battle.shots_left()
	hud.set_state("" if tutorial else _battle_title, blocks, shots, -1 if tutorial or _voyage_step >= 0 else battle.projected_stars(), shots < blocks, battle.turns, battle.star_limit())


## Two plain lines: what the next shot does, and what to do now.
## Shows the color symbol of the cannonball the hint talks about; none for a wild one, or with symbols off.
func _set_hint_symbol(shown: Battle) -> void:
	if _hint_symbol == null or not is_instance_valid(_hint_symbol):
		return
	_hint_letter = ""
	if Prefs.color_symbols() and not shown.over and not shown.queue.is_empty() and not shown.mods["wild"] \
			and not bool(shown.queue[0].get("wild", false)):
		_hint_letter = shown.queue[0]["color"]
	_hint_symbol.visible = _hint_letter != ""
	# The picture takes room from the words: a smaller print keeps the hint on two lines.
	hint_label.add_theme_font_size_override("font_size", 14 if _hint_symbol.visible else 16)
	_hint_symbol.queue_redraw()


func _update_hint(will_hit: int) -> void:
	_set_hint_symbol(battle)
	if battle.over or battle.queue.is_empty():
		hint_label.text = ""
		return
	var s: Dictionary = battle.queue[0]
	var color_name := Lang.t("Any color" if battle.mods["wild"] else String(COLOR_NAMES.get(s["color"], "Matching")))
	if will_hit == 0:
		hint_label.text = "This cannonball has nothing to hit.\nPlay a card to fix it."
		return
	var first := Lang.t("%s cannonball hits %d barrel%s.") % [color_name, will_hit, Lang.s(will_hit)]
	var second := "Tap a card to preview it, or skip."
	if battle.cards_played_turn > 0:
		second = "Play another card or press FIRE." if battle.plays_left > 0 else "Now press FIRE!"
	if _removed_note != "":
		first = _removed_note  # the removal note stays until the next action
	hint_label.text = first + "\n" + Lang.t(second)


func _update_fire_button() -> void:
	if selected >= 0 and selected < battle.hand.size():
		fire_button.text = Lang.t("Play %s") % GameData.cards[battle.hand[selected]]["name"]
		_set_button_color(fire_button, Color("2a9d8f"))
	elif battle.cards_played_turn > 0:
		fire_button.text = "FIRE!"
		_set_button_color(fire_button, Color("ef476f"))
	else:
		fire_button.text = "Skip card, just fire"
		_set_button_color(fire_button, WOOD)


## Outlines what the player should look at or tap next.
func _update_highlight() -> void:
	if battle.over or busy:
		highlight.clear()
		return
	if tutorial:
		return  # the tutorial step sets its own target
	if selected >= 0 or battle.cards_played_turn > 0:
		highlight.target_fn = func() -> Variant: return fire_button
	else:
		highlight.clear()


## Tapping a card selects it and shows exactly what it would do. Tap it again to cancel.
func _on_card_pressed(i: int) -> void:
	if busy or battle.over or battle.plays_left <= 0 or i >= battle.hand.size():
		return
	if tutorial:
		var allowed: String = TUTORIAL_STEPS[tut_step]["card"]
		if allowed == "" or (allowed != "*" and allowed != battle.hand[i]):
			return
	sfx.play("click", 1.2)
	_previewed = true
	_clear_hint_bubble()
	if _attempt != null and selected != i:
		_attempt.previews += 1
	_select(-1 if selected == i else i)


func _select(i: int) -> void:
	selected = i
	_apply_selection_visuals()
	_update_preview()
	_update_fire_button()
	if tutorial:
		_tut_selection_changed()
	else:
		_update_highlight()


## Raises the selected card, dims the others.
func _apply_selection_visuals() -> void:
	for k in hand_box.get_child_count():
		var b: Control = hand_box.get_child(k)
		var chosen := k == selected
		if b is CardView:
			(b as CardView).selected = chosen
		b.pivot_offset = b.size / 2.0
		b.scale = Vector2(1.05, 1.05) if chosen else Vector2.ONE
		b.z_index = 1 if chosen else 0
		b.modulate = Color.WHITE if (chosen or selected < 0) else Color(0.78, 0.78, 0.78)


## Barrels still standing whose special kind a card would change, as {cell: new kind}.
func _changed_kinds(now: Battle, after: Battle) -> Dictionary:
	var out := {}
	var w := now.board.w
	for k in now.board.cells.size():
		if now.board.cells[k] != "" and after.board.cells[k] != "" and now.board.special[k] != after.board.special[k]:
			out[Vector2i(k % w, k / w)] = after.board.special[k]
	return out


## Shows the result of the selected card (or of no card) on the board, queue and hint line.
func _update_preview() -> void:
	if selected < 0 or selected >= battle.hand.size():
		_preview = {}
		board_view.set_preview(battle.preview_targets())
		queue_view.set_battle(battle)
		_update_hint(battle.preview_targets().size())
		return
	_preview = battle.preview_card(selected)
	var after: Battle = _preview["battle"]
	var changed := _changed_kinds(battle, after)
	board_view.set_preview(_preview["targets"], _preview["card_removed"], changed)
	queue_view.set_battle(after)
	_set_hint_symbol(after)
	var parts: Array = []
	if not after.queue.is_empty():
		var color_name := Lang.t("Any color" if after.mods["wild"] else String(COLOR_NAMES.get(after.queue[0]["color"], "Matching")))
		parts.append(Lang.t("%s hits %d (was %d)") % [color_name, _preview["hits_after"], _preview["hits_before"]])
	if _preview["card_removed"].size() > 0:
		parts.append(Lang.t("card smashes %d") % _preview["card_removed"].size())
	var bombs := changed.values().count("bomb")
	if bombs > 0:
		parts.append(Lang.t("makes %d bomb%s") % [bombs, Lang.s(bombs)])
	if changed.values().count("") > 0:
		parts.append(Lang.t("turns %d plain") % changed.values().count(""))
	for eff in CardLevels.effects_for(GameData.cards[battle.hand[selected]], battle.level_of(battle.hand[selected])):
		if eff["kind"] == "boomerang" and after.queue.size() > battle.queue.size():
			parts.append(Lang.t("adds %d hits at the back") % int(eff["n"]))
	if _preview["drawn"] > 0:
		parts.append(Lang.t("draws %d") % _preview["drawn"])
	if after.plays_left > battle.plays_left - 1:
		parts.append(Lang.t("extra play"))
	var card_name: String = GameData.cards[battle.hand[selected]]["name"]
	hint_label.text = Lang.t("Preview: %s\n%s") % [card_name, ", ".join(parts) if not parts.is_empty() else Lang.t("no change to the next shot")]


func _confirm_card() -> void:
	var i := selected
	if i < 0 or i >= battle.hand.size():
		return
	var played: String = battle.hand[i]
	selected = -1
	_preview = {}
	queue_view.set_battle(battle)
	_play_ghost(i, played)
	battle.play_card(i)
	_cards_played += 1
	if _attempt != null:
		_attempt.cards_played += 1
	var rarity: String = GameData.cards[played]["rarity"]
	sfx.play("card", 1.0 + 0.08 * ["common", "rare", "epic", "legendary", "transcended"].find(rarity))
	if rarity == "epic" or rarity == "legendary" or rarity == "transcended":
		_flash(RARITY_COLORS[rarity])
		sfx.play("sparkle", 1.0, 0.05)
	_after_action("card")


func _on_fire_pressed() -> void:
	if busy or battle.over:
		return
	if selected >= 0:
		_confirm_card()
		return
	if tutorial and not TUTORIAL_STEPS[tut_step]["fire"]:
		return
	if _attempt != null and battle.cards_played_turn == 0:
		_attempt.cards_skipped += 1
	battle.fire()
	if not tutorial:
		Achievements.note_shot(battle)
	_after_action("fire")


func _after_action(kind: String) -> void:
	busy = true
	_removed_note = ""
	highlight.clear()
	var origin := _shooter_origin()
	var strikes: Array = battle.strike_last.duplicate() if kind == "fire" else []
	if not strikes.is_empty():
		if _attempt != null:
			_attempt.boss_strikes += 1
		board_view.hold_strike(strikes)  # the board shows them only when the strike plays
	var duration := board_view.play_shots(origin)
	_deal_delay = duration * 0.6
	_refresh()
	if duration > 0.0:
		await get_tree().create_timer(duration).timeout
	while not _intro_queue.is_empty():
		var kind_seen: String = _intro_queue.pop_front()
		await get_tree().create_timer(0.25).timeout
		await _show_special_intro(kind_seen)
	if not strikes.is_empty():
		sfx.play("strike_" + battle.boss_rule)
		board_view.play_strike(battle.boss_rule)
		await get_tree().create_timer(BoardView.STRIKE_TIME).timeout
		if boss_bar != null and is_instance_valid(boss_bar):
			boss_bar.set_state(battle.shots_fired, false)
	_announce_removed_balls()
	if battle.over:
		if battle.won:
			board_view.celebrate()
			sfx.play("win", 1.0, 0.1)
			for k in 6:  # doubloons clinking while they fall
				sfx.play("reward", 1.2 + 0.07 * (k % 3), 0.17 + 0.23 * k)
			sfx.play("boom", 0.8, 1.35)
			sfx.play("hit", 0.7, 1.35)  # the stamp lands
		await get_tree().create_timer(2.9 if battle.won else 0.8).timeout
		_on_battle_over()
		return
	busy = false
	if tutorial:
		_tut_event(kind)
	else:
		_update_highlight()


## Where bullets leave from: the front shooter, in board-local pixels.
func _shooter_origin() -> Vector2:
	return queue_view.global_position + queue_view.muzzle_local() - board_view.global_position


func _on_shot_launched(index: int, kind: String) -> void:
	if kind == "card":
		sfx.play("fire", 1.35)
		return
	var color_letter: String = battle.shots_last[index]["color"]
	queue_view.kick(color_letter, index == 0)
	if index == 0:
		sfx.play("cannon")
	else:
		sfx.play("fire", minf(1.4, 1.0 + 0.03 * index))


func _on_shot_landed(index: int, count: int) -> void:
	sfx.play("hit", minf(1.6, 0.85 + 0.04 * index + 0.03 * count))


## When a color is cleared, its leftover cannonballs are removed. Show them leaving and say why.
func _announce_removed_balls() -> void:
	if tutorial or battle.pruned_balls_last.is_empty():
		return
	var colors := {}
	var hits := 0
	for s in battle.pruned_balls_last:
		colors[s["color"]] = true
		hits += int(s["ammo"])
	queue_view.show_removed(battle.pruned_balls_last)
	var names: Array = []
	for k in colors:
		names.append(Lang.t(String(COLOR_NAMES.get(k, "That color"))).to_lower())
	var n := battle.pruned_balls_last.size()
	var either := Lang.t(" or ").join(names)
	var text := Lang.t("No %s barrels left, so %d unused cannonball%s (%d hit%s) %s removed.") % [either, n, Lang.s(n), hits, Lang.s(hits), Lang.t("was" if n == 1 else "were")]
	# Two places so it cannot be missed: a banner that stays for a few seconds, and a note in the hint
	# panel under the cannonballs that stays until the next action.
	_removed_note = Lang.t("%d unused cannonball%s removed: no %s barrels left.") % [n, Lang.s(n), either]
	_toast(text, 4.5)
	hint_label.text = _removed_note + "\n" + hint_label.text.get_slice("\n", 1)
	battle.pruned_balls_last = []


func _on_special_event(kind: String) -> void:
	if not SaveData.special_seen(kind) and not _intro_queue.has(kind):
		_intro_queue.append(kind)  # explained once the shots have finished landing
	var now := Time.get_ticks_msec()
	if now - int(_last_special_sfx.get(kind, 0)) < 140:
		return  # a chain of bombs should not stack into one deafening noise
	_last_special_sfx[kind] = now
	match kind:
		"bomb":
			sfx.play("boom", 1.1)
		"ammo":
			sfx.play("reward", 1.25)
		"curse":
			sfx.play("miss", 0.75)
		"iron":
			sfx.play("hit", 0.55)


func _on_sequence_done(total: int) -> void:
	if total >= 12:
		sfx.play("boom")
	elif total >= 6:
		sfx.play("big")
	# Big shots get a shout (design/gdd/combo-feedback.md). Only what FIRE removed counts, and the winning
	# shot has the win celebration instead.
	if battle.last_fired and not (battle.over and battle.won):
		_combo(battle.removed_last.size())


func _combo(barrels: int) -> void:
	var tier := ComboFx.tier_of(barrels)
	if tier == 0:
		return
	queue_view.cheer(barrels)
	board_view.add_child(ComboFx.new(barrels))
	board_view.shake(float(ComboFx.SHAKE[tier]))
	if tier == 2:
		sfx.play("reward", 1.1, 0.05)
	elif tier == 3:
		sfx.play("boom", 0.8)
		sfx.play("crew_cheer", 1.0, 0.15)


# ---------- tutorial ----------

func _tut_show() -> void:
	var step: Dictionary = TUTORIAL_STEPS[tut_step]
	tut_label.text = step["text"]
	tut_next.visible = step["advance"] == "next"
	match step["look"]:
		"board":
			highlight.target_fn = func() -> Variant: return board_view
		"queue":
			highlight.target_fn = func() -> Variant: return queue_view
		"fire":
			highlight.target_fn = func() -> Variant: return fire_button
		"card":
			var wanted: String = step["card"]
			highlight.target_fn = func() -> Variant:
				if selected >= 0 and selected < battle.hand.size() and battle.hand[selected] == wanted:
					return fire_button  # previewing the right card: now point at the Play button
				for i in battle.hand.size():
					if battle.hand[i] == wanted and i < hand_box.get_child_count():
						return hand_box.get_child(i)
				return null
		_:
			highlight.clear()


## While a card is previewed the tutorial explains the preview; deselecting restores the step text.
func _tut_selection_changed() -> void:
	if TUTORIAL_STEPS[tut_step]["card"] == "":
		return
	if selected >= 0:
		tut_label.text = "This is a preview. Outlines show what would be hit. Press Play to use the card, or tap the card again to cancel."
	else:
		_tut_show()


func _tut_next_pressed() -> void:
	tut_step += 1
	_tut_show()


func _tut_event(kind: String) -> void:
	if TUTORIAL_STEPS[tut_step]["advance"] == kind and tut_step < TUTORIAL_STEPS.size() - 1:
		tut_step += 1
		_tut_show()


func _on_tutorial_over() -> void:
	if battle.won:
		SaveData.mark_tutorial_done()
		var box := _new_screen()
		box.add_child(_spacer())
		_result_panel(box, "You cleared it!", "That is the whole game: pick a card, check the outlines, press FIRE.\n\nSail the map: 100 stages, day and night, with stars for finishing fast.")
		box.add_child(_button("To the treasure map", func() -> void: show_map(), Color("ef476f")))
		box.add_child(_button("Practice again", start_tutorial, WOOD))
		box.add_child(_spacer())
	else:
		start_tutorial()


## Parchment card with a big title and a short message, used by result screens.
func _result_panel(box: VBoxContainer, title: String, body: String) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 12)
	panel.add_child(inner)
	inner.add_child(_label(title, 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	inner.add_child(_label(body, 20, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	box.add_child(panel)


# ---------- animation helpers ----------

## Cards fly from the draw pile into their hand slots, one after another.
func _deal_cards(cards: Array, wait: float = 0.0) -> void:
	await get_tree().process_frame  # wait for the container to lay the cards out
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	if not is_instance_valid(draw_icon):
		return  # the player left the battle while waiting
	var origin := draw_icon.global_position + draw_icon.size / 2.0
	for k in cards.size():
		var raw: Variant = cards[k]
		if not is_instance_valid(raw):
			continue  # the screen was rebuilt while waiting
		var c: Control = raw
		var final_pos := c.global_position
		var delay := 0.09 * k
		c.pivot_offset = c.size / 2.0
		c.global_position = origin - c.size / 2.0
		c.rotation = deg_to_rad(-20.0 + 8.0 * k)
		c.scale = Vector2(0.3, 0.3)
		var tw := create_tween().set_parallel(true)
		tw.tween_property(c, "modulate:a", 1.0, 0.08).set_delay(delay)
		tw.tween_property(c, "global_position", final_pos, 0.38).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "rotation", 0.0, 0.38).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(c, "scale", Vector2.ONE, 0.38).set_delay(delay).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		sfx.play("deal", 1.0 + 0.07 * k, delay)


## A copy of the played card flies up to the board and fades out.
func _play_ghost(index: int, id: String) -> void:
	if index >= hand_box.get_child_count():
		return
	var src: Control = hand_box.get_child(index)
	var ghost := _card_button(id, func() -> void: pass)
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ghost)
	ghost.size = src.size
	ghost.global_position = src.global_position
	ghost.pivot_offset = src.size / 2.0
	var target := board_view.global_position + board_view.size / 2.0 - src.size / 2.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ghost, "global_position", target, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(ghost, "scale", Vector2(0.4, 0.4), 0.28).set_ease(Tween.EASE_IN)
	tw.tween_property(ghost, "modulate:a", 0.0, 0.28).set_delay(0.08)
	tw.chain().tween_callback(ghost.queue_free)


## Brief full-screen color flash for strong cards and picture clears.
func _flash(color: Color) -> void:
	var rect := ColorRect.new()
	rect.color = Color(color.r, color.g, color.b, 0.35)
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	var tw := create_tween()
	tw.tween_property(rect, "color:a", 0.0, 0.35)
	tw.tween_callback(rect.queue_free)


# ---------- results ----------

func _on_battle_over() -> void:
	if tutorial:
		_on_tutorial_over()
		return
	_last_rewards = {}
	if _voyage_step >= 0:  # no stars, stage rewards or Last Shot: the week's voyage keeps score
		var reward: Dictionary = SaveData.voyage_win() if battle.won else {}
		sfx.play("reward" if battle.won else "lose")
		_log_attempt("win" if battle.won else "loss")
		voyage.show_result(battle.won, reward)
		return
	if _daily_date != "":  # no stars, stage rewards or Last Shot: only the day's score
		var result := DailyHaul.result_of(battle)
		var paid := SaveData.daily_finish(_daily_date, result)
		if battle.won:
			SaveData.note_daily_win(_daily_date)
		_log_attempt("win" if battle.won else "loss")
		sfx.play("reward" if battle.won else "lose")
		daily.show_result(_daily_date, result, paid)
		return
	if not battle.won and battle.can_last_shot() and SaveData.last_shot_left() > 0:
		_offer_last_shot()
		return
	if battle.won:
		var stars_earned := battle.star_rating()
		var before_stars := SaveData.record(stage, stars_earned)
		Achievements.note_win(battle, stage, _cards_played)
		_last_rewards = Rewards.stage_clear(SaveData.pack_state(), stage, before_stars, stars_earned, SaveData.best_stars(), SaveData.today())
		SaveData.save()
	show_stage_result(battle.won)


func _clear_hint_bubble() -> void:
	for n in _hint_bubble:
		if is_instance_valid(n):
			n.queue_free()
	_hint_bubble.clear()


## Ends the followed attempt, if any, with one line in the play log.
func _log_attempt(result: String) -> void:
	if _attempt == null:
		return
	var attempt := _attempt
	_attempt = null
	attempt.finish(result, battle)


# ---------- Last Shot ----------

## Lost with few barrels left: offer one wild cannonball before the result screen.
func _offer_last_shot() -> void:
	highlight.clear()
	_offer = LastShotOffer.new(self, battle, SaveData.last_shot_left())
	_offer.taken.connect(_take_last_shot)
	_offer.declined.connect(func() -> void:
		_close_offer()
		show_stage_result(false))
	_overlay_layer.add_child(_offer)
	sfx.play("drumroll")


func _take_last_shot() -> void:
	if _offer == null or not battle.can_last_shot() or not SaveData.use_last_shot():
		return
	_close_offer()
	battle.take_last_shot()
	_removed_note = ""
	sfx.play("sparkle")
	_refresh()
	queue_view.queue_redraw()
	busy = false
	_update_highlight()


func _close_offer() -> void:
	if _offer != null and is_instance_valid(_offer):
		_offer.queue_free()
	_offer = null


# ---------- treasure map ----------

func show_map(focus: int = -1) -> void:
	tutorial = false
	var box := _new_screen(8)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	var back := _button("Menu", show_menu, WOOD)
	back.custom_minimum_size = Vector2(110, 52)
	back.add_theme_font_size_override("font_size", 20)
	header.add_child(back)
	var sign_board := PanelContainer.new()  # the same wooden sign as the other screens' titles
	sign_board.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.25, 0.15, 0.08, 0.94), Color("c99a2c"), 3, 18))
	sign_board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sign_board.add_child(_label(Lang.t("Treasure Map"), 28, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	header.add_child(sign_board)
	var chip := Control.new()
	chip.custom_minimum_size = Vector2(110, 52)
	chip.draw.connect(func() -> void:
		var sb := UiKit.panel_style(Color(0.2, 0.12, 0.07, 0.9), Color("a8743f"), 3, 16)
		chip.draw_style_box(sb, Rect2(Vector2.ZERO, chip.size))
		UiKit.draw_star(chip, Vector2(24, chip.size.y / 2.0), 13.0, UiKit.GOLD, Color("a8651a"))
		var txt := "%d" % SaveData.total_stars()
		var f := UiKit.bold_font()
		chip.draw_string_outline(f, Vector2(46, 34), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0, 0, 0, 0.7))
		chip.draw_string(f, Vector2(46, 34), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UiKit.CREAM))
	header.add_child(chip)
	box.add_child(header)

	var holder := Control.new()
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	holder.custom_minimum_size = Vector2(0, 300)
	box.add_child(holder)
	map_scroll = ScrollContainer.new()
	map_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	map_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	map_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	holder.add_child(map_scroll)
	map_view = MapView.new()
	map_view.reward_chests = _map_reward_chests()
	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.stage_tapped.connect(_on_stage_tapped)
	map_scroll.add_child(map_view)
	var frame := Control.new()  # wooden frame drawn over the scrolling map
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.draw.connect(func() -> void:
		var area := frame.size
		BakedArt.draw(frame, "mapframe:%dx%d" % [int(area.x), int(area.y)], Vector2.ZERO, Rect2(Vector2(-4, -4), area + Vector2(8, 8)),
			func(item: CanvasItem, at: Vector2) -> void: DecoArt.map_frame(item, Rect2(at, area).grow(-1.0))))
	holder.add_child(frame)
	# Button that jumps back to the current stage when it is scrolled out of view.
	var target_stage := focus if focus >= 0 else SaveData.highest_unlocked()
	var jump := _button("", func() -> void: _scroll_map_to(target_stage, true), Color("ef476f"))
	jump.custom_minimum_size = Vector2(230, 50)
	jump.add_theme_font_size_override("font_size", 19)
	jump.visible = false
	jump.anchor_left = 0.5
	jump.anchor_right = 0.5
	jump.anchor_top = 1.0
	jump.anchor_bottom = 1.0
	jump.offset_left = -115.0
	jump.offset_right = 115.0
	jump.offset_top = -70.0
	jump.offset_bottom = -20.0
	holder.add_child(jump)
	var update_jump := func(_v: float = 0.0) -> void:
		if not is_instance_valid(jump) or not is_instance_valid(map_view) or not is_instance_valid(map_scroll):
			return
		var y := map_view.node_pos(target_stage).y
		var top := float(map_scroll.scroll_vertical)
		var above := y < top + 40.0
		var below := y > top + map_scroll.size.y - 40.0
		jump.visible = above or below
		jump.text = Lang.t("Go to stage %d %s") % [target_stage + 1, Lang.t("(up)" if above else "(down)")]
	map_scroll.get_v_scroll_bar().value_changed.connect(update_jump)
	_scroll_map_to(target_stage)
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(jump):  # the player left the map already
		return
	update_jump.call()


## Elite and boss stages that have not been cleared yet, with the chest their first clear gives.
func _map_reward_chests() -> Dictionary:
	var out := {}
	for i in Stages.TOTAL:
		if SaveData.stars(i) == 0:
			var list: Array = Rewards.first_clear_chests(i)
			if not list.is_empty():
				out[i] = str(list[0][0])
	return out


## Scrolls so the given stage is a little below the middle of the map view.
func _scroll_map_to(index: int, animated: bool = false) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(map_scroll) or not is_instance_valid(map_view):
		return
	var target := int(map_view.node_pos(index).y - map_scroll.size.y * 0.58)
	if animated:
		create_tween().tween_property(map_scroll, "scroll_vertical", target, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		map_scroll.scroll_vertical = target


func _on_stage_tapped(index: int) -> void:
	if not SaveData.is_unlocked(index):
		sfx.play("click", 0.6)
		_toast(Lang.t("Clear stage %d first!") % (SaveData.highest_unlocked() + 1))
		return
	sfx.play("click", 1.1)
	_open_popup(index)


## Short message that fades away near the bottom of the screen.
func _toast(text: String, seconds: float = 1.1) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.18, 0.1, 0.06, 0.96), UiKit.GOLD, 3, 16))
	var lbl := _label(text, 19, UiKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, true, false)
	lbl.custom_minimum_size = Vector2(420, 0)  # a fixed width so the text wraps into sensible lines
	panel.add_child(lbl)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(panel)
	panel.z_index = 50
	# Sits over the top of the board, so the cannonballs and cards stay visible.
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.position.y = size.y * 0.17
	panel.position.x = (size.x - 440.0) / 2.0
	var tw := create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(panel, "modulate:a", 0.0, 0.5)
	tw.tween_callback(panel.queue_free)


## Pop-up for a stage: picture preview, difficulty, best stars and the Play button.
func _open_popup(index: int) -> void:
	_close_popup()
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	popup = layer
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_popup())
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	panel.custom_minimum_size = Vector2(380, 0)
	center.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	panel.add_child(inner)
	var pic := Stages.picture(index)
	inner.add_child(_label(Lang.t("Stage %d") % (index + 1), 38, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var tag := "BOSS" if Stages.is_boss(index) else ("ELITE" if Stages.is_elite(index) else "")
	if Stages.is_night(index):
		tag = (tag + "   NIGHT") if tag != "" else "NIGHT"
	var shown_tag := tag.replace("   NIGHT", Lang.t("   NIGHT")).replace("NIGHT", Lang.t("NIGHT")) if tag != "" else ""
	inner.add_child(_label(Lang.t(String(pic["name"])) + ("   -   " + shown_tag if shown_tag != "" else ""), 22, Color("d62839") if tag == "BOSS" else Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
	if Stages.elite_modifier(index) != "":
		inner.add_child(_rule_plate(index))
	elif Stages.boss_rule(index) != "":
		inner.add_child(_boss_plate(index))
	var preview := PicturePreview.new()
	preview.custom_minimum_size = Vector2(0, 170)
	preview.set_picture(pic["rows"])
	inner.add_child(preview)
	var cells := 0
	var colors := {}
	for r in pic["rows"]:
		for ch in String(r):
			if ch != ".":
				cells += 1
				colors[ch] = true
	inner.add_child(_label(Lang.t("%d barrels   -   %d colors") % [cells, colors.size()], 18, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	var sp := Stages.specials_for(index)
	if not sp.is_empty():
		var row := SpecialsRow.new()
		row.set_counts(sp)
		inner.add_child(row)
	var stars := StarsView.new()
	stars.set_value(SaveData.stars(index), 20.0)
	stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(stars)
	inner.add_child(_label(Lang.t("3 stars: %d turns or fewer   -   2 stars: %d") % [Stages.star3_turns(index), Stages.star2_turns(index)], 16, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var best_words := Lang.t("not cleared yet") if SaveData.stars(index) == 0 else Lang.t("%d star%s") % [SaveData.stars(index), Lang.s(SaveData.stars(index))]
	inner.add_child(_label(Lang.t("Best: %s") % best_words, 16, Color("8a5a30"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	if not Stages.unlocks_at(index).is_empty():
		inner.add_child(_label(Lang.t("%d new cards unlock here!") % Stages.unlocks_at(index).size(), 17, Color("d62839"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
	if SaveData.losses_in_row(index) >= 4:
		var advice := _stuck_advice(index)
		if advice != "":
			inner.add_child(_label(advice, 15, Color("2a6f66"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
	inner.add_child(_button("Play", func() -> void: _start_stage(index)))
	inner.add_child(_button("Close", _close_popup, WOOD))
	panel.pivot_offset = Vector2(190, 260)
	panel.scale = Vector2(0.85, 0.85)
	panel.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.15)


## What to suggest after four losses in a row. No rule or number changes.
func _stuck_advice(index: int) -> String:
	if Collection.ready_count(SaveData.pack_state(), GameData.cards) > 0:
		return "Stuck? Merge a card in the Cargo Hold first."
	if index > 0:
		return "Stuck? Replay an earlier stage to earn Doubloons for a crate."
	return ""


func _close_popup() -> void:
	if popup != null and is_instance_valid(popup):
		popup.queue_free()
	popup = null


# ---------- stage flow ----------

## The player's deck for a stage: the stage deck without the benched cards (Captain's Slots join later).
func stage_deck(index: int) -> Array:
	return Collection.without_benched(Stages.deck_for(index), SaveData.pack_state())


func _start_stage(index: int) -> void:
	_close_popup()
	# The first time you reach a stage that unlocks cards, introduce them before playing.
	if not Stages.unlocks_at(index).is_empty() and not SaveData.intro_seen(index):
		show_unlock(index)
	else:
		_begin_stage(index, stage_deck(index))


## Introduces the cards that join the deck at this stage (stages 11, 21, 31 and 41).
func show_unlock(index: int) -> void:
	stage = index
	var box := _new_screen(10)
	box.add_child(RibbonLabel.new("New cards!", 44))
	var note := _label(Lang.t("Stage %d: these %d cards join your deck from now on.") % [index + 1, Stages.unlocks_at(index).size()], 18, UiKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, true, false)
	var note_panel := PanelContainer.new()  # on a dark plate, so it reads against the busy beach
	note_panel.add_theme_stylebox_override("panel", UiKit.panel_style(Color(0.2, 0.12, 0.07, 0.88), Color("a8743f"), 3, 14))
	note_panel.add_child(note)
	box.add_child(note_panel)
	var ids: Array = Stages.unlocks_at(index)
	for r in 2:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		for c in 3:
			var cv := _card_button(ids[r * 3 + c], func() -> void: pass)
			cv.custom_minimum_size = Vector2(0, 180)
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(cv)
		box.add_child(row)
	box.add_child(ResultArt.new(true))  # a scene in the room below the cards; nothing on a short screen
	box.add_child(_button("Let's go!", func() -> void:
		SaveData.mark_intro_seen(index)
		sfx.play("reward")
		_begin_stage(index, stage_deck(index))))
	box.add_child(_button("Back to map", func() -> void: show_map(index), WOOD))


## Result after a stage: stars and stats on a win, retry options on a loss.
func show_stage_result(won: bool) -> void:
	_log_attempt("win" if won else "loss")
	SaveData.note_attempt(stage, won, _previewed)
	var box := _new_screen()
	box.add_child(ResultArt.new(won))
	if not won and beach != null:
		beach.modulate = Color(0.68, 0.72, 0.84)  # the sky clouds over; _new_screen() clears it again
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	box.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	panel.add_child(inner)
	var final_stage := stage >= Stages.TOTAL - 1
	var title_text := ("Treasure found!" if final_stage else "Stage cleared!") if won else "Out of cannonballs"
	inner.add_child(_label(title_text, 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	inner.add_child(_label(Stages.title(stage), 18, Color("8a5a30"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	if won:
		var earned := battle.star_rating()
		var stars := StarsView.new()
		stars.set_value(earned, 30.0)
		stars.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inner.add_child(stars)
		stars.reveal()
		inner.add_child(_label(Lang.t("Cleared in %d turn%s.") % [battle.turns, Lang.s(battle.turns)], 20, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
		var extra := Lang.t("New best!") if earned > _prev_best else Lang.t("Best so far: %d star%s") % [_prev_best, Lang.s(_prev_best)]
		inner.add_child(_label(extra, 18, Color("d62839") if earned > _prev_best else Color("8a5a30"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
		var limits := Lang.t("3 stars: %d turns or fewer.   2 stars: %d turns or fewer.") % [battle.star3_turns, battle.star2_turns]
		if battle.last_shot_used:
			limits = "Won with the Last Shot: 1 star."
		inner.add_child(_label(limits, 15, Color("8a5a30"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
		_add_reward_rows(inner)
	else:
		sfx.play("lose")
		inner.add_child(_label("The barrels survived this time. Use the card preview and try a different plan.", 19, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	if won and not _last_rewards.is_empty() and not (_last_rewards["chests"] as Dictionary).is_empty():
		box.add_child(_button("Open your chests", func() -> void: packs.show_treasury(func() -> void: show_map(stage)), Color("2a9d8f")))
	if won and not final_stage:
		box.add_child(_button("Next stage", func() -> void: _start_stage(stage + 1)))
		box.add_child(_button("Replay", func() -> void: _start_stage(stage), WOOD))
	elif won:
		box.add_child(_button("Back to the map", func() -> void: show_map(stage)))
	else:
		box.add_child(_button("Try again", func() -> void: _begin_stage(stage, _stage_deck)))
	box.add_child(_button("Map", func() -> void: show_map(stage), WOOD))
	box.add_child(_spacer())


# ---------- options menu (gameplay) ----------

## Opens the options menu over the battle screen. Ignored while shots are still playing out.
func _open_options() -> void:
	if options_layer != null:
		return
	if not _on_menu and (busy or battle == null):
		return
	sfx.play("click")
	_quit_armed = false
	options_layer = Control.new()
	options_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(options_layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close_options())
	options_layer.add_child(dim)
	_options_holder = CenterContainer.new()
	_options_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_options_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	options_layer.add_child(_options_holder)
	_options_show("settings" if _on_menu else "main")


func _close_options() -> void:
	if options_layer != null and is_instance_valid(options_layer):
		options_layer.queue_free()
	options_layer = null
	_options_holder = null
	_quit_armed = false


## Rebuilds the panel for the given view: "main" or "howto".
func _options_show(view: String) -> void:
	if _options_holder == null:
		return
	for c in _options_holder.get_children():
		c.queue_free()
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	panel.custom_minimum_size = Vector2(400, 0)
	_options_holder.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	panel.add_child(inner)
	if view == "howto":
		inner.add_child(_label("How to play", 36, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
		var scroll := DragScroll.new()  # drag to scroll; no bar eating width
		scroll.custom_minimum_size = Vector2(0, 470)
		inner.add_child(scroll)
		var rows := VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rows.add_theme_constant_override("separation", 12)
		scroll.add_child(rows)
		_add_howto_rows(rows)
		scroll.wire(rows)
		inner.add_child(_button("Back", func() -> void: _options_show("main"), WOOD))
		return
	if view == "settings":
		_build_settings(inner)
		return
	inner.add_child(_label("Paused", 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var where := "Practice" if tutorial else ("Daily Haul" if _daily_date != "" else ("Weekly Voyage" if _voyage_step >= 0 else Stages.title(stage)))
	inner.add_child(_label(where, 17, Color("8a5a30"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	inner.add_child(_button("Resume", _close_options))
	var sound := _button("Sound: Off" if Sfx.muted else "Sound: On", func() -> void: pass, Color("2a9d8f"))
	sound.pressed.connect(func() -> void:
		_toggle_mute()
		sound.text = "Sound: Off" if Sfx.muted else "Sound: On")
	inner.add_child(sound)
	var music_btn := _button("Music: Off" if not Music.enabled else "Music: On", func() -> void: pass, Color("2a9d8f"))
	music_btn.pressed.connect(func() -> void:
		Music.enabled = not Music.enabled
		music.refresh()
		music_btn.text = "Music: On" if Music.enabled else "Music: Off")
	inner.add_child(music_btn)
	inner.add_child(_symbols_button())
	inner.add_child(_button("How to play", func() -> void: _options_show("howto"), Color("3a6ea5")))
	if _voyage_step >= 0:
		inner.add_child(_voyage_restart_button())
	else:
		inner.add_child(_button("Restart practice" if tutorial else "Restart stage", _options_restart, WOOD))
	var quit := _button("Quit to menu" if tutorial or _daily_date != "" else ("Quit to the voyage" if _voyage_step >= 0 else "Quit to map"), func() -> void: pass, WOOD)
	quit.pressed.connect(func() -> void:
		if not _quit_armed:
			_quit_armed = true
			quit.text = "Tap again to quit (progress is lost)"
			quit.add_theme_font_size_override("font_size", 19)
			_set_button_color(quit, Color("d62839"))
		else:
			_options_quit())
	inner.add_child(quit)


## Restarting a voyage stage spends a heart, so it takes two taps. With no heart left there is nothing to
## restart with, and the button must not throw away the battle on the screen.
func _voyage_restart_button() -> Button:
	var again := _button("Restart (costs a heart)", func() -> void: pass, WOOD)
	again.name = "voyage_restart"
	if int(SaveData.voyage_now()["hearts"]) <= 0:
		again.text = "No heart to restart"
		again.disabled = true
		return again
	var armed := [false]
	again.pressed.connect(func() -> void:
		if not armed[0]:
			armed[0] = true
			again.text = "Tap again: spends a heart"
			_set_button_color(again, Color("d62839"))
		else:
			_options_restart())
	return again


func _options_restart() -> void:
	_close_options()
	if tutorial:
		start_tutorial()
	elif _voyage_step >= 0:
		_begin_voyage()
	elif _daily_date != "":
		_begin_daily(_daily_date)
	else:
		_begin_stage(stage, _stage_deck)


func _options_quit() -> void:
	if _voyage_step >= 0:
		_close_options()
		voyage.show_start()
		return
	var to_menu := tutorial or _daily_date != ""
	_close_options()
	if to_menu:
		show_menu()
	else:
		show_map(stage)


# ---------- first-time explanation of special barrels ----------

## What each special barrel did, in the words shown in the pop-up. {amount} is filled in at runtime.
const SPECIAL_INTRO: Dictionary = {
	"bomb": ["Bomb Barrel!", "It exploded and smashed the barrels around it. Smash bombs next to other barrels to clear lots at once. Bombs can set off other bombs!"],
	"ammo": ["Supply Crate!", "It gave you a free cannonball with %d hits, ready to fire next turn. Crates are the best way to save cannonballs."],
	"iron": ["Iron Barrel!", "It only cracked. Iron barrels take two hits to break, so plan an extra hit for each one."],
	"curse": ["Cursed Skull!", "It cursed your next cannonball: it lost %d hits. Try to smash skulls with a cannonball you can spare."],
}


## Pop-up shown the first time a special barrel effect happens. Pauses the game until the player
## taps the button. Await it: it returns when the pop-up closes.
func _show_special_intro(kind: String) -> void:
	SaveData.mark_special_seen(kind)
	sfx.play("sparkle")
	var good := SpecialArt.is_good(kind)
	var amount := Battle.AMMO_CRATE_HITS if kind == "ammo" else Battle.CURSE_HITS
	var info: Array = SPECIAL_INTRO[kind]
	var body: String = Lang.t(info[1]) % amount if String(info[1]).contains("%d") else Lang.t(info[1])
	await _open_intro("BUFF  -  helps you" if good else "DEBUFF  -  hurts you",
		Color("2fa84f") if good else Color("c4284d"), Color("1d6b34") if good else Color("7a1230"),
		String(info[0]), SpecialIntroIcon.new(kind), body, Color("2a9d8f") if good else Color("ef476f"))


## Saved with the "seen" special barrels, so each elite rule is explained once.
const RULE_SEEN_PREFIX: String = "rule_"


## Name and one line of the stage's elite rule, on a dark plate in the stage pop-up.
func _rule_plate(index: int) -> PanelContainer:
	var plate := PanelContainer.new()
	var sb := UiKit.panel_style(Color(0.24, 0.12, 0.09, 0.95), Color("d62839"), 3, 12)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	plate.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	plate.add_child(row)
	var badge := _rule_badge(Stages.elite_modifier(index), 66.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rows)
	rows.add_child(_label(Stages.elite_name(index).to_upper(), 19, UiKit.GOLD, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var line := _label(Stages.elite_line(index), 15, UiKit.CREAM, HORIZONTAL_ALIGNMENT_CENTER, false, false)
	line.custom_minimum_size = Vector2(214, 0)
	rows.add_child(line)
	return plate


const BOSS_SEEN_PREFIX: String = "boss_"


## The boss rule's card in the stage pop-up: name, one line and its emblem.
func _boss_plate(index: int) -> PanelContainer:
	var rule := Stages.boss_rule(index)
	var ink: Color = FeatureArt.BOSS_COLORS[rule]["light"]
	var plate := PanelContainer.new()
	var sb := UiKit.panel_style(FeatureArt.BOSS_COLORS[rule]["dark"], ink.darkened(0.2), 3, 12)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	plate.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	plate.add_child(row)
	var badge := _rule_badge(rule, 52.0)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(badge)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 2)
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(rows)
	rows.add_child(_label(Stages.boss_rule_name(index).to_upper(), 20, ink, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var line := _label(Stages.boss_rule_line(index), 14, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, false, false)
	line.custom_minimum_size = Vector2(230, 0)
	rows.add_child(line)
	return plate


## A boss rule's emblem or an elite rule's icon, centered in its row.
func _rule_badge(kind: String, side: float) -> FeatureIcon:
	var badge := FeatureIcon.new(kind, side)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return badge


## Pop-up shown the first time a boss with a new rule starts.
func _show_boss_intro(index: int) -> void:
	var rule := Stages.boss_rule(index)
	SaveData.mark_special_seen(BOSS_SEEN_PREFIX + rule)
	sfx.play("strike_" + rule)
	await _open_intro("BOSS RULE", FeatureArt.BOSS_COLORS[rule]["dark"], FeatureArt.BOSS_COLORS[rule]["light"], Stages.boss_rule_name(index),
		_rule_badge(rule, 110.0), Lang.t(Stages.boss_rule_line(index)) + "\n" + Lang.t("The bar above the board counts the shots until then."), Color("ef476f"))


## Pop-up shown the first time a stage with a new elite rule starts. Waits for the player's tap.
func _show_rule_intro(index: int) -> void:
	var rule := Stages.elite_modifier(index)
	SaveData.mark_special_seen(RULE_SEEN_PREFIX + rule)
	sfx.play("sparkle")
	await _open_intro("ELITE RULE", Color("c4284d"), Color("7a1230"), Stages.elite_name(index), _rule_badge(rule, 118.0),
		Stages.elite_line(index), Color("ef476f"))


## A first-time explanation: colored tag, title, picture, text and a "Got it!" button. Await it: it returns
## when the player closes it.
func _open_intro(tag_text: String, tag_color: Color, tag_border: Color, title: String, icon: Control, body: String, button_color: Color) -> void:
	_intro_open = Control.new()
	_intro_open.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(_intro_open)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_intro_open.add_child(dim)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_open.add_child(holder)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	panel.custom_minimum_size = Vector2(390, 0)
	holder.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	panel.add_child(inner)
	var tag := _label(tag_text, 18, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true, false)
	tag.add_theme_stylebox_override("normal", UiKit.panel_style(tag_color, tag_border, 3, 14))
	tag.custom_minimum_size = Vector2(300, 0)
	tag.autowrap_mode = TextServer.AUTOWRAP_OFF
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(tag)
	inner.add_child(_label(title, 36, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	inner.add_child(icon)
	inner.add_child(_label(body, 18, Color("5a3a22"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	var ok := _button("Got it!", func() -> void: _intro_closed.emit(), button_color)
	inner.add_child(ok)
	panel.pivot_offset = Vector2(195, 230)
	panel.scale = Vector2(0.8, 0.8)
	panel.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.15)
	await _intro_closed
	_intro_open.queue_free()
	_intro_open = null


## Settings panel for the main menu: sound, music, how to play and (after a second tap) reset progress.
func _build_settings(inner: VBoxContainer) -> void:
	inner.add_child(_label("Settings", 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var sound := _button("Sound: Off" if Sfx.muted else "Sound: On", func() -> void: pass, Color("2a9d8f"))
	sound.pressed.connect(func() -> void:
		_toggle_mute()
		sound.text = "Sound: Off" if Sfx.muted else "Sound: On")
	inner.add_child(sound)
	var music_btn := _button("Music: On" if Music.enabled else "Music: Off", func() -> void: pass, Color("2a9d8f"))
	music_btn.pressed.connect(func() -> void:
		Music.enabled = not Music.enabled
		music.refresh()
		music_btn.text = "Music: On" if Music.enabled else "Music: Off")
	inner.add_child(music_btn)
	inner.add_child(_symbols_button())
	inner.add_child(_language_button())
	inner.add_child(_button("How to play", func() -> void:
		_close_options()
		show_howto(), Color("3a6ea5")))
	if PlayLog.offered():
		inner.add_child(_play_log_row())
	var reset := _button("Reset progress", func() -> void: pass, WOOD)
	var armed := [false]
	reset.pressed.connect(func() -> void:
		if not armed[0]:
			armed[0] = true
			reset.text = "Tap again: erase all stars"
			reset.add_theme_font_size_override("font_size", 20)
			_set_button_color(reset, Color("d62839"))
		else:
			SaveData.reset()
			_close_options()
			show_menu())
	inner.add_child(reset)
	inner.add_child(_button("Close", _close_options))


## Switches between English and Bahasa Indonesia and rebuilds the menu in the new language.
func _language_button() -> Button:
	var b := _button("Language: English", func() -> void:
		Lang.set_language("en" if Lang.current() == "id" else "id")
		_close_options()
		show_menu()
		_open_options(), Color("3a6ea5"))
	return b


## The "Color symbols" switch; the board and queue change at once.
func _symbols_button() -> Button:
	var b := _button("Color symbols: On" if Prefs.color_symbols() else "Color symbols: Off", func() -> void: pass, Color("2a9d8f"))
	b.pressed.connect(func() -> void:
		Prefs.set_value("color_symbols", not Prefs.color_symbols())
		b.text = "Color symbols: On" if Prefs.color_symbols() else "Color symbols: Off"
		if not _on_menu and battle != null and board_view != null and is_instance_valid(board_view):
			board_view.redraw_all()
			queue_view.queue_redraw()
			if selected >= 0:
				_update_preview()
			else:
				_set_hint_symbol(battle))
	return b


## Playtests only (the address ends with ?playtest): the switch for the local play log and the button that
## copies it.
func _play_log_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var toggle := _button("Play log: On" if PlayLog.is_on() else "Play log: Off", func() -> void: pass, Color("2a9d8f"))
	toggle.pressed.connect(func() -> void:
		PlayLog.set_on(not PlayLog.is_on())
		toggle.text = "Play log: On" if PlayLog.is_on() else "Play log: Off")
	var copy := _button("Copy log", func() -> void: pass, Color("3a6ea5"))
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(PlayLog.export_text())
		copy.text = Lang.t("Copied: %d") % PlayLog.lines().size())
	for b in [toggle, copy]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		row.add_child(b)
	return row


## Doubloons and chests the stage just paid, as rows on the results panel.
func _add_reward_rows(inner: VBoxContainer) -> void:
	if _last_rewards.is_empty():
		return
	var gold := int(_last_rewards["doubloons"])
	if gold > 0:
		inner.add_child(_label(Lang.t("+%d Doubloons") % gold, 22, Color("a8651a"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var chests: Dictionary = _last_rewards["chests"]
	if chests.is_empty():
		return
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	for id in chests:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		cell.custom_minimum_size = Vector2(150, 0)
		var icon := ChestView.new(str(id), false)
		icon.custom_minimum_size = Vector2(80, 64)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cell.add_child(icon)
		cell.add_child(_label("%s x%d" % [PackConfig.chest(str(id))["name"], int(chests[id])], 14, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, true, false))
		row.add_child(cell)
	inner.add_child(row)


# ---------- daily gift ----------

## Claims today's gift: a random rare, epic or (rarely) legendary card that joins the next stage's deck.
func _claim_daily_gift() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var id := Stages.roll_gift(rng)
	SaveData.claim_daily(id)
	sfx.play("sparkle")
	await _show_gift_popup(id)
	show_menu()


func _show_gift_popup(id: String) -> void:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay_layer.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.62)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(holder)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiKit.parchment_style())
	panel.custom_minimum_size = Vector2(380, 0)
	holder.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 10)
	panel.add_child(inner)
	inner.add_child(_label("Daily gift!", 40, UiKit.INK, HORIZONTAL_ALIGNMENT_CENTER, true, false))
	var card := _card_button(id, func() -> void: pass)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = Vector2(170, 200)
	card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	inner.add_child(card)
	inner.add_child(_label("This card joins your deck for the next stage you play. Come back tomorrow for another gift.", 17, Color("6b4a2f"), HORIZONTAL_ALIGNMENT_CENTER, false, false))
	var ok := _button("Thanks!", func() -> void: _intro_closed.emit(), Color("2a9d8f"))
	inner.add_child(ok)
	panel.pivot_offset = Vector2(190, 260)
	panel.scale = Vector2(0.8, 0.8)
	panel.modulate.a = 0.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, 0.15)
	await _intro_closed
	layer.queue_free()
