class_name BoardView
extends Control
## Draws the picture as smooth rounded cells and all board effects: bullets fired from the
## shooter, cell pops, particle bursts, screen shake, floating "+N" text, miss feedback and
## win confetti.
##
## Game logic resolves an action instantly. play_shots() replays it visually: cells that were
## removed stay on screen until their bullet lands.

signal shot_launched(index: int, kind: String)
signal shot_landed(index: int, count: int)
signal sequence_done(total: int)
## A special barrel triggered while shots land: "bomb", "ammo", "curse" or "iron".
signal special_event(kind: String)

const FLASH_TIME: float = 0.3
const POPUP_TIME: float = 0.9
const TRAVEL_TIME: float = 0.17
const RING_TIME: float = 0.18
const GAP: float = 3.0
## Debris on screen at once. A big volley asks for a thousand pieces, which a phone cannot move and draw.
const MAX_PARTS: int = 160

var battle: Battle
var _ghost: Array = []
var _snapshot: Array = []
var _flashes: Dictionary = {}  # Vector2i -> [elapsed, Color]
var _parts: Array = []  # particles: pos, vel, t, life, color, size, grav
var _popups: Array = []  # floating text: pos, text, t, size, color
var _rings: Array = []  # muzzle flashes: pos, t, color
var _shake: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO
var _style := StyleBoxFlat.new()
var _outline := StyleBoxFlat.new()
var _overlay: Control
var _fx: Control  # everything that flies, flashes and floats; redrawn every frame while the barrels are not
var _drawn_cells: Vector2i = Vector2i.ZERO  # what the barrel layer showed: cells still waiting for a shot, held cells
var _was_animating: bool = false
var _snap_special: Array = []  # special kinds before the latest action, for barrels still shown while their shot flies
var _blasts: Array = []  # bomb shock rings: pos, t
var _ov_accum: float = 0.0
var _cel: float = -1.0  # win celebration clock in seconds; -1 when it is not running
var _coins: Array = []  # falling doubloons: pos, vel, spin, spin_speed, size, delay

const STRIKE_TIME: float = 0.9
var _held: Dictionary = {}  # Vector2i -> strike kind: cells still drawn as they were before the strike
var _strike_rule: String = ""
var _strike_cells: Array = []
var _strike_t: float = -1.0  # seconds into the strike animation; -1 when none
var strike_hold_at: float = -1.0  # debug screenshots: the strike animation stops here

const REVEAL_TIME: float = 1.2  # the finished picture lights up over this long
const STAMP_AT: float = 1.05  # when the stamp slams down
const STAMP_SLAM: float = 0.3
## Cells the next shot will hit; shown as pulsing outlines. Set by the screen after each action.
var preview: Array = []
## Cells a card being previewed would remove itself (shown crossed out in orange).
var card_preview: Array = []
var kind_preview: Dictionary = {}  # Vector2i -> special kind a previewed card gives that barrel ("" is plain)

# Shot sequence state.
var _shots: Array = []  # launch, land, from, to, color, cells, anchor, index, kind, launched, landed
var _pending: Dictionary = {}  # Vector2i -> [pop_time, Color]: removed cells still shown
var _clock: float = 0.0
var _seq_active: bool = false
var _seq_end: float = 0.0
var _seq_total: int = 0


func _ready() -> void:
	set_process(false)
	resized.connect(queue_redraw)
	# Effects and the pulsing preview outlines live on child layers, so the barrels themselves are only
	# redrawn when something changes (not every frame).
	_fx = Control.new()
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.draw.connect(_draw_effects)
	add_child(_fx)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_overlay)
	add_child(_overlay)



func set_battle(b: Battle) -> void:
	battle = b
	_ghost = b.board.cells.duplicate()
	_snapshot = b.board.cells.duplicate()
	_snap_special = b.board.special.duplicate()
	_blasts.clear()
	_coins.clear()
	_cel = -1.0
	set_process(true)
	_flashes.clear()
	_parts.clear()
	_popups.clear()
	_rings.clear()
	_shots.clear()
	_pending.clear()
	_seq_active = false
	_shake = 0.0
	_apply_shake()
	_held.clear()
	_strike_t = -1.0
	queue_redraw()


## Draws everything again, for a setting that changes how barrels look.
func redraw_all() -> void:
	queue_redraw()
	_overlay.queue_redraw()


## A boss strike has happened in the rules: keep those cells looking as before until play_strike().
func hold_strike(strikes: Array) -> void:
	_held.clear()
	for s in strikes:
		_held[s["pos"]] = s["kind"]
	queue_redraw()


## Plays the strike over the board (the caller blocks input for STRIKE_TIME).
func play_strike(rule: String) -> void:
	_strike_rule = rule
	_strike_cells = _held.keys()
	_strike_t = 0.0
	_shake = maxf(_shake, 5.0)
	set_process(true)


func set_preview(cells: Array, from_card: Array = [], changed: Dictionary = {}) -> void:
	preview = cells
	card_preview = from_card
	kind_preview = changed
	set_process(true)
	_overlay.queue_redraw()
	queue_redraw()


func _has_specials() -> bool:
	if battle == null:
		return false
	for k in battle.board.special:
		if k != "":
			return true
	return false


func _cell_size() -> float:
	return minf(size.x / battle.board.w, size.y / battle.board.h)


func _origin(cs: float) -> Vector2:
	return (size - Vector2(battle.board.w, battle.board.h) * cs) / 2.0


func _cell_center(p: Vector2i, cs: float, origin: Vector2) -> Vector2:
	return origin + (Vector2(p) + Vector2(0.5, 0.5)) * cs


## Shakes the board; a weaker shake never cuts a stronger one short.
func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)
	set_process(true)


## Replays the latest action: bullets leave shooter_origin (board-local pixels) one after
## another and each removed cell pops when its bullet lands. Returns the total duration in
## seconds, or 0.0 when nothing was removed.
func play_shots(shooter_origin: Vector2) -> float:
	var cs := _cell_size()
	var origin := _origin(cs)
	var list: Array = battle.shots_last
	_shots.clear()
	_pending.clear()
	_seq_total = 0
	var gap := clampf(0.9 / maxf(1.0, float(list.size())), 0.04, 0.12)
	var end := 0.0
	for i in list.size():
		var s: Dictionary = list[i]
		var launch := gap * i
		var land := launch + TRAVEL_TIME
		var anchor: Vector2i = s["anchor"]
		var from_card: bool = s["kind"] == "card"
		var from_pos := Vector2(size.x / 2.0, size.y + 20.0) if from_card else shooter_origin
		var col := GameData.color_of(s["color"])
		for c in s["cells"]:
			var dist: int = absi(c.x - anchor.x) + absi(c.y - anchor.y)
			var pop := land + minf(0.3, 0.03 * dist)
			var letter: String = _snapshot[c.y * battle.board.w + c.x]
			_pending[c] = [pop, GameData.color_of(letter), _snap_special[c.y * battle.board.w + c.x]]
			end = maxf(end, pop)
			_seq_total += 1
		end = maxf(end, land)  # a shot with no broken barrels (iron only) still needs time to land
		_shots.append({
			"events": s.get("events", []),
			"launch": launch, "land": land, "from": from_pos,
			"to": _cell_center(anchor, cs, origin), "color": Color.WHITE if from_card else col,
			"cells": s["cells"], "anchor": anchor, "index": i, "kind": s["kind"],
			"launched": false, "landed": false,
		})
	_snapshot = battle.board.cells.duplicate()
	_snap_special = battle.board.special.duplicate()
	if _shots.is_empty():
		return 0.0
	_clock = 0.0
	_seq_end = end + 0.05
	_seq_active = true
	set_process(true)
	queue_redraw()
	return _seq_end


## Muzzle flash with no bullet, for a shot that found no target.
func show_dud(shooter_origin: Vector2) -> void:
	_rings.append({"pos": shooter_origin, "t": 0.0, "color": Color("a9adc8")})
	set_process(true)


## Grey "Miss" feedback with a small wobble.
func show_miss() -> void:
	_add_popup(size / 2.0, "MISS", 44, Color("a9adc8"))
	_shake = maxf(_shake, 5.0)
	set_process(true)


## Confetti shower for a cleared picture.
## Win celebration, pirate style: the finished picture lights up barrel by barrel, a shower of spinning
## gold doubloons falls, and a "PLUNDERED!" stamp slams onto the board.
func celebrate() -> void:
	_cel = 0.0
	_coins.clear()
	for i in 70:
		_coins.append({
			"pos": Vector2(randf() * size.x, -20.0 - randf() * 120.0),
			"vel": Vector2(randf_range(-40.0, 40.0), randf_range(170.0, 330.0)),
			"spin": randf() * TAU, "spin_speed": randf_range(5.0, 11.0),
			"size": randf_range(11.0, 19.0), "delay": randf_range(0.0, 1.4),
		})
	_shake = maxf(_shake, 5.0)
	set_process(true)


func _burst(center: Vector2, color: Color, cs: float, count: int) -> void:
	for i in mini(count, MAX_PARTS - _parts.size()):
		var ang := randf() * TAU
		var spd := randf_range(90.0, 260.0)
		_parts.append({
			"pos": center,
			"vel": Vector2(cos(ang), sin(ang)) * spd + Vector2(0.0, -60.0),
			"t": 0.0, "life": randf_range(0.45, 0.8), "color": color if randf() < 0.55 else Color("a8743f"),
			"size": cs * randf_range(0.14, 0.28), "grav": 520.0,
		})


func _process(delta: float) -> void:
	if _strike_t >= 0.0:
		_strike_t += delta
		if strike_hold_at >= 0.0:
			_strike_t = minf(_strike_t, strike_hold_at)
		if _strike_t >= STRIKE_TIME * 0.65:
			_held.clear()  # the barrels have changed
		if _strike_t >= STRIKE_TIME:
			_strike_t = -1.0
		_overlay.queue_redraw()
	if _seq_active:
		_clock += delta
		_step_sequence()
	for p in _flashes.keys():
		_flashes[p][0] += delta
		if _flashes[p][0] >= FLASH_TIME:
			_flashes.erase(p)
	var alive: Array = []
	for pt in _parts:
		pt["t"] += delta
		if pt["t"] < pt["life"]:
			pt["vel"].y += pt["grav"] * delta
			pt["pos"] += pt["vel"] * delta
			alive.append(pt)
	_parts = alive
	var alive_popups: Array = []
	for pu in _popups:
		pu["t"] += delta
		if pu["t"] < POPUP_TIME:
			alive_popups.append(pu)
	_popups = alive_popups
	var alive_rings: Array = []
	for r in _rings:
		r["t"] += delta
		if r["t"] < RING_TIME:
			alive_rings.append(r)
	_rings = alive_rings
	_shake = _shake * exp(-10.0 * delta)
	if _shake < 0.3:
		_shake = 0.0
	if _cel >= 0.0:
		_cel += delta
		for c in _coins:
			if _cel >= float(c["delay"]):
				c["vel"].y += 260.0 * delta
				c["pos"] += c["vel"] * delta
				c["spin"] += float(c["spin_speed"]) * delta
		if _cel >= STAMP_AT + STAMP_SLAM and _cel - delta < STAMP_AT + STAMP_SLAM:  # the moment the stamp hits
			_shake = maxf(_shake, 26.0)
			for k in 34:
				var ang := TAU * float(k) / 34.0 + randf_range(-0.1, 0.1)
				_parts.append({"pos": size / 2.0, "vel": Vector2(cos(ang), sin(ang)) * randf_range(200.0, 460.0), "t": 0.0, "life": randf_range(0.5, 1.0),
					"color": Color("c4284d") if k % 2 == 0 else Color("ffd166"), "size": randf_range(5.0, 10.0), "grav": 120.0})
	var alive_blasts: Array = []
	for bl in _blasts:
		bl["t"] += delta
		if bl["t"] < 0.45:
			alive_blasts.append(bl)
	_blasts = alive_blasts
	var animating := _seq_active or _strike_t >= 0.0 or _cel >= 0.0 or not (_flashes.is_empty() and _parts.is_empty() and _popups.is_empty() and _rings.is_empty() and _blasts.is_empty()) or _shake > 0.0
	var pulsing := not (preview.is_empty() and card_preview.is_empty() and kind_preview.is_empty()) or _has_specials()
	_apply_shake()
	if animating or _was_animating:  # once more after the last effect, to clear it
		_fx.queue_redraw()
		_overlay.queue_redraw()
	_was_animating = animating
	if Vector2i(_pending.size(), _held.size()) != _drawn_cells:
		queue_redraw()
	_ov_accum += delta
	if pulsing and _ov_accum >= 1.0 / 24.0:  # the pulsing and flickering is smooth enough at 24 fps
		_ov_accum = 0.0
		_overlay.queue_redraw()
	if not animating and not pulsing:
		set_process(false)


## Moves the whole board (barrels, effects and outlines together) without redrawing any of it.
func _apply_shake() -> void:
	var offset := Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake)) if _shake > 0.0 else Vector2.ZERO
	if offset == Vector2.ZERO and _shake_offset == Vector2.ZERO:
		return
	_shake_offset = offset
	RenderingServer.canvas_item_set_transform(get_canvas_item(), get_transform().translated(offset))


func _step_sequence() -> void:
	var cs := _cell_size()
	var origin := _origin(cs)
	for s in _shots:
		if not s["launched"] and _clock >= s["launch"]:
			s["launched"] = true
			_rings.append({"pos": s["from"], "t": 0.0, "color": Color(1.0, 0.8, 0.3) if s["kind"] != "card" else Color(1, 1, 1)})
			shot_launched.emit(s["index"], s["kind"])
		if not s["landed"] and _clock >= s["land"]:
			s["landed"] = true
			_shake = maxf(_shake, 2.0 + minf(4.0, float(s["cells"].size())))
			shot_landed.emit(s["index"], s["cells"].size())
			for ev in s["events"]:
				_special_effect(ev, cs, origin)
	for p in _pending.keys():
		if _clock >= _pending[p][0]:
			var col: Color = _pending[p][1]
			_flashes[p] = [0.0, col]
			_burst(_cell_center(p, cs, origin), col, cs, 5 if _seq_total < 12 else 3)
			_pending.erase(p)
	if _clock >= _seq_end:
		_seq_active = false
		_finish_sequence(cs, origin)


## Floating text. A new one that would print over an older one starts above it instead.
func _add_popup(pos: Vector2, source: String, fs: int, color: Color) -> void:
	var text := Lang.t(source)
	var at := pos
	var moved := true
	while moved:
		moved = false
		for pu in _popups:
			var other := _popup_pos(pu)
			var gap := float(maxi(fs, int(pu["size"]))) * 1.1
			# The half unit of slack matters: positions are 32 bit, so "exactly one gap apart" can read as a hair
			# less than a gap, and without it the same text would be moved to the same spot forever (a freeze).
			if absf(other.x - at.x) < 110.0 and absf(other.y - at.y) < gap - 0.5:
				at.y = other.y - gap
				moved = true
	_popups.append({"pos": at, "text": text, "t": 0.0, "size": fs, "color": color})


## Where a floating text is now: it rises, quickly at first.
func _popup_pos(pu: Dictionary) -> Vector2:
	var k: float = float(pu["t"]) / POPUP_TIME
	return pu["pos"] + Vector2(0, -50.0 * (1.0 - pow(1.0 - k, 2.0)))


## Visual and sound cue for a special barrel that just triggered.
func _special_effect(ev: Dictionary, cs: float, origin: Vector2) -> void:
	var pos := _cell_center(ev["pos"], cs, origin)
	match ev["kind"]:
		"bomb":
			_blasts.append({"pos": pos, "t": 0.0})
			_burst(pos, Color("ffb347"), cs * 1.6, 14)
			_burst(pos, Color("ff6a3d"), cs * 1.3, 10)
			_shake = maxf(_shake, 12.0)
			_add_popup(pos + Vector2(0, -cs * 0.4), "BOOM!", 30, Color("ff9a3c"))
		"ammo":
			_burst(pos, Color("ffd166"), cs * 1.2, 10)
			_add_popup(pos + Vector2(0, -cs * 0.4), Lang.t("+%d hits") % int(ev["amount"]), 30, Color("ffd166"))
		"curse":
			_burst(pos, Color("8e3fd6"), cs * 1.2, 10)
			_shake = maxf(_shake, 5.0)
			_add_popup(pos + Vector2(0, -cs * 0.4), Lang.t("-%d hits") % int(ev["amount"]), 30, Color("c77dff"))
		"iron":
			_burst(pos, Color("b9c0d4"), cs, 6)
			_add_popup(pos + Vector2(0, -cs * 0.3), "CLANG!", 22, Color("d6dbe8"))
	special_event.emit(ev["kind"])


func _finish_sequence(cs: float, origin: Vector2) -> void:
	var n := _seq_total
	if n > 0:
		var sum := Vector2.ZERO
		for s in _shots:
			sum += s["to"]
		var mid: Vector2 = sum / float(_shots.size())
		var big := n >= 6
		_add_popup(mid, "+%d" % n, 30 if n < 6 else (40 if n < 12 else 52), Color("ffd166") if big else Color.WHITE)
		if big:
			_shake = maxf(_shake, minf(16.0, 4.0 + float(n)))
		if n >= 12:
			_add_popup(mid + Vector2(0, -46), "BIG HIT!", 30, Color("ef476f"))
	_shots.clear()
	sequence_done.emit(n)


## The tile color behind a barrel: a deep shade of its color, so the bright barrel stands off it. A dark
## barrel gets a paler tile instead, or it would look like a hole in the picture.
func _tile_color(col: Color) -> Color:
	var base := col.lightened(0.5) if col.get_luminance() < 0.35 else col.darkened(0.48)
	base.a = 0.78
	return base


## Tile under a barrel. Only the corners on the outside edge of the picture are rounded, so
## neighbouring tiles melt into one smooth shape.
func _draw_silhouette_tile(bd: Board, x: int, y: int, rect: Rect2, col: Color, cs: float) -> void:
	var up := bd.get_c(x, y - 1) != ""
	var down := bd.get_c(x, y + 1) != ""
	var lf := bd.get_c(x - 1, y) != ""
	var rt := bd.get_c(x + 1, y) != ""
	var rad := int(cs * 0.42)
	_style.bg_color = col
	_style.set_border_width_all(0)
	_style.corner_radius_top_left = 0 if (up or lf) else rad
	_style.corner_radius_top_right = 0 if (up or rt) else rad
	_style.corner_radius_bottom_left = 0 if (down or lf) else rad
	_style.corner_radius_bottom_right = 0 if (down or rt) else rad
	_style.draw(get_canvas_item(), rect)


func _draw_barrel_cell(r: Rect2, col: Color) -> void:
	PirateArt.draw_barrel(self, r.get_center(), r.size.x * 0.94, r.size.y, col)


## Special icons are drawn a little larger than their cell so they read on a crowded board (the iron
## plate already covers its whole cell).
func _icon_size(cs: float, kind: String) -> float:
	return cs if kind == "iron" else cs * 1.18


func _cell_rect(x: int, y: int, cs: float, origin: Vector2) -> Rect2:
	return Rect2(origin + Vector2(x, y) * cs, Vector2(cs, cs)).grow(-GAP / 2.0)


func _fill(rect: Rect2, color: Color, radius: float) -> void:
	_style.bg_color = color
	_style.set_corner_radius_all(int(radius))
	_style.draw(get_canvas_item(), rect)


## A tinted rounded square or disc that batches with its neighbours (see BakedArt.soft_shape).
func _chip(c: CanvasItem, rect: Rect2, color: Color) -> void:
	c.draw_texture_rect(BakedArt.soft_shape(0.5), rect, false, color)


func _dot(center: Vector2, radius: float, color: Color) -> void:
	_oval(center, Vector2(radius, radius), color)


func _oval(center: Vector2, radius: Vector2, color: Color) -> void:
	_fx.draw_texture_rect(BakedArt.soft_shape(1.0), Rect2(center - radius, radius * 2.0), false, color)


func _draw() -> void:
	if battle == null:
		return
	_drawn_cells = Vector2i(_pending.size(), _held.size())
	_fx.queue_redraw()
	var bd := battle.board
	var cs := _cell_size()
	var origin := _origin(cs)
	# Wooden tray behind the picture so bright blocks read against the beach.
	var tray := Rect2(origin, Vector2(bd.w, bd.h) * cs).grow(10.0)
	var frame_size := tray.size
	BakedArt.draw(self, "frame:%d:%d" % [int(frame_size.x), int(frame_size.y)], tray.position, Rect2(Vector2(-10, -10), frame_size + Vector2(20, 20)),
		func(item: CanvasItem, at: Vector2) -> void: DecoArt.board_frame(item, Rect2(at, frame_size)))
	_style.set_border_width_all(0)
	# All tiles first, then all barrels: barrels come from one atlas, so drawn together they are one draw call.
	var barrels: Array = []  # rect, color
	var round_tiles: Array = []  # x, y, rect, color
	for y in bd.h:
		for x in bd.w:
			var r := _cell_rect(x, y, cs, origin)
			var ghost: String = _ghost[y * bd.w + x]
			var letter := bd.get_c(x, y)
			if _held.get(Vector2i(x, y), "") == "ghost":
				letter = ""  # it has not risen on screen yet
			if letter == "":
				var key := Vector2i(x, y)
				if _pending.has(key):
					barrels.append([r, _pending[key][1], _pending[key][2] != ""])  # removed, but its cannonball has not landed yet
				elif ghost != "":
					var g := GameData.color_of(ghost)
					g.a = 0.14
					_chip(self, r, g)
				continue
			# A color tile under each barrel so the whole picture reads as one shape.
			var tile := _tile_color(GameData.color_of(letter))
			var inside := bd.get_c(x, y - 1) != "" and bd.get_c(x, y + 1) != "" and bd.get_c(x - 1, y) != "" and bd.get_c(x + 1, y) != ""
			if inside:
				draw_rect(r.grow(GAP / 2.0), tile)  # no rounded corner: a plain rectangle batches
			else:
				round_tiles.append([x, y, r.grow(GAP / 2.0), tile])
			barrels.append([r, GameData.color_of(letter), bd.get_special(x, y) != "" and not _held.has(Vector2i(x, y))])
	for tile in round_tiles:
		_draw_silhouette_tile(bd, tile[0], tile[1], tile[2], tile[3], cs)
	for barrel in barrels:
		_draw_barrel_cell(barrel[0], barrel[1])
	if Prefs.color_symbols():  # after all barrels, so each atlas stays one batch
		for barrel in barrels:
			if not barrel[2]:  # a special barrel's symbol goes on the overlay, over its icon
				ColorSymbols.draw_on_barrel(self, ColorSymbols.letter_of(barrel[1]), barrel[0])
## Blasts, cannonballs in flight, flashes, debris, the win celebration and floating texts.
func _draw_effects() -> void:
	if battle == null:
		return
	var cs := _cell_size()
	var origin := _origin(cs)
	for bl in _blasts:
		var k: float = float(bl["t"]) / 0.45
		_fx.draw_circle(bl["pos"], cs * (0.5 + 2.2 * k), Color(1.0, 0.65, 0.2, 0.45 * (1.0 - k)))
		_fx.draw_arc(bl["pos"], cs * (0.6 + 2.6 * k), 0.0, TAU, 28, Color(1.0, 0.9, 0.5, 0.9 * (1.0 - k)), maxf(1.0, 7.0 * (1.0 - k)))
	_draw_bullets(cs)
	for p in _flashes.keys():
		var t: float = _flashes[p][0] / FLASH_TIME
		var col: Color = _flashes[p][1]
		col.a = 1.0 - t
		var r := _cell_rect(p.x, p.y, cs, origin).grow(cs * 0.25 * t)
		_chip(_fx, r, col)
		var core := Color(1, 1, 1, maxf(0.0, 0.8 - t * 2.0))
		_chip(_fx, _cell_rect(p.x, p.y, cs, origin).grow(-cs * 0.15), core)
	for pt in _parts:
		var k: float = 1.0 - float(pt["t"]) / float(pt["life"])
		var c: Color = pt["color"]
		c.a = clampf(k * 1.5, 0.0, 1.0)
		var s: float = float(pt["size"]) * (0.4 + 0.6 * k)
		_chip(_fx, Rect2(pt["pos"] - Vector2(s, s) / 2.0, Vector2(s, s)), c)
	_draw_celebration(cs)
	var font := ThemeDB.fallback_font
	for pu in _popups:
		var k2: float = float(pu["t"]) / POPUP_TIME
		var alpha: float = 1.0 if k2 < 0.6 else (1.0 - (k2 - 0.6) / 0.4)
		# One font size per text, grown by scaling: a new size every frame would make new glyphs every frame.
		var grow: float = 1.0 + 0.35 * maxf(0.0, 1.0 - k2 * 6.0)
		var fs: int = pu["size"]
		var tc: Color = pu["color"]
		tc.a = alpha
		_fx.draw_set_transform(_popup_pos(pu), 0.0, Vector2(grow, grow))
		_fx.draw_string_outline(font, Vector2(-150.0, 0.0), pu["text"], HORIZONTAL_ALIGNMENT_CENTER, 300.0, fs, 8, Color(0.08, 0.09, 0.15, alpha))
		_fx.draw_string(font, Vector2(-150.0, 0.0), pu["text"], HORIZONTAL_ALIGNMENT_CENTER, 300.0, fs, tc)
	_fx.draw_set_transform(Vector2.ZERO)


func _draw_bullets(cs: float) -> void:
	for r in _rings:
		var k: float = float(r["t"]) / RING_TIME
		var c: Color = r["color"]
		c.a = 0.8 * (1.0 - k)
		_dot(r["pos"], cs * (0.3 + 0.8 * k), c)
	for s in _shots:
		if not s["launched"] or s["landed"]:
			continue
		var k: float = clampf((_clock - float(s["launch"])) / TRAVEL_TIME, 0.0, 1.0)
		var from: Vector2 = s["from"]
		var to: Vector2 = s["to"]
		var col: Color = s["color"]
		# Smoke trail behind the barrel.
		for j in range(5, 0, -1):
			var kt: float = maxf(0.0, k - 0.06 * j)
			var tp := from.lerp(to, kt * kt)
			_dot(tp, cs * (0.2 + 0.03 * j), Color(0.85, 0.85, 0.9, 0.38 - 0.06 * j))
		var pos := from.lerp(to, k * k)
		if s["kind"] == "card":
			_fx.draw_circle(pos, cs * 0.3, Color(1, 1, 1, 0.95))
			_fx.draw_circle(pos, cs * 0.18, col)
		else:
			PirateArt.draw_cannonball(_fx, pos, cs * 0.3, col)


## Pulsing outlines for the next shot (white) and for barrels a previewed card removes (orange).
## Drawn on the overlay control, so every call goes through _overlay.
func _draw_overlay() -> void:
	if battle == null:
		return
	_overlay.draw_set_transform(Vector2.ZERO)
	var bd := battle.board
	var cs := _cell_size()
	var origin := _origin(cs)
	var canvas := _overlay.get_canvas_item()
	# Special barrel icons (live ones from the board, plus barrels still shown until their shot lands).
	var now := float(Time.get_ticks_msec()) / 1000.0
	for y in bd.h:
		for x in bd.w:
			var kind := bd.get_special(x, y)
			if kind_preview.has(Vector2i(x, y)):
				kind = kind_preview[Vector2i(x, y)]  # what the previewed card turns this barrel into
			if kind != "" and not _held.has(Vector2i(x, y)):
				SpecialArt.draw_cached(_overlay, origin + (Vector2(x, y) + Vector2(0.5, 0.5)) * cs, _icon_size(cs, kind), kind, bd.get_hp(x, y), now)
				if Prefs.color_symbols():
					ColorSymbols.draw_on_barrel(_overlay, bd.get_c(x, y), _cell_rect(x, y, cs, origin), true)
	for pc in _pending.keys():
		var pk: String = _pending[pc][2]
		if pk != "":
			SpecialArt.draw_cached(_overlay, origin + (Vector2(pc) + Vector2(0.5, 0.5)) * cs, _icon_size(cs, pk), pk, 1, now)
			if Prefs.color_symbols():
				ColorSymbols.draw_on_barrel(_overlay, ColorSymbols.letter_of(_pending[pc][1]), _cell_rect(pc.x, pc.y, cs, origin), true)
	if _strike_t >= 0.0:
		_draw_strike(cs, origin)
	if _seq_active or _strike_t >= 0.0 or not _held.is_empty() or (preview.is_empty() and card_preview.is_empty() and kind_preview.is_empty()):
		_overlay.draw_set_transform(Vector2.ZERO)
		return
	if not preview.is_empty():
		var pulse := 0.65 + 0.35 * sin(float(Time.get_ticks_msec()) / 160.0)
		_outline.bg_color = Color(1, 1, 1, 0.12 * pulse)
		_outline.set_border_width_all(4)
		_outline.border_color = Color(1, 1, 1, pulse)
		_outline.set_corner_radius_all(int(cs * 0.3))
		for c in preview:
			_outline.draw(canvas, _cell_rect(c.x, c.y, cs, origin).grow(1.0))
	if not kind_preview.is_empty():  # barrels that change kind: a green ring
		var pulse3 := 0.65 + 0.35 * sin(float(Time.get_ticks_msec()) / 150.0)
		_outline.bg_color = Color(0.3, 1.0, 0.55, 0.12 * pulse3)
		_outline.set_border_width_all(4)
		_outline.border_color = Color(0.35, 1.0, 0.55, pulse3)
		_outline.set_corner_radius_all(int(cs * 0.3))
		for c in kind_preview:
			_outline.draw(canvas, _cell_rect(c.x, c.y, cs, origin).grow(-1.0))
	if not card_preview.is_empty():
		var pulse2 := 0.65 + 0.35 * sin(float(Time.get_ticks_msec()) / 140.0)
		for c in card_preview:
			var cr := _cell_rect(c.x, c.y, cs, origin).grow(1.0)
			_outline.bg_color = Color(1.0, 0.5, 0.1, 0.3 * pulse2)
			_outline.set_border_width_all(4)
			_outline.border_color = Color(1.0, 0.6, 0.15, pulse2)
			_outline.set_corner_radius_all(int(cs * 0.3))
			_outline.draw(canvas, cr)
			_overlay.draw_line(cr.position + cr.size * 0.28, cr.position + cr.size * 0.72, Color(1, 0.95, 0.8, pulse2), 4.0)
			_overlay.draw_line(cr.position + Vector2(cr.size.x * 0.72, cr.size.y * 0.28), cr.position + Vector2(cr.size.x * 0.28, cr.size.y * 0.72), Color(1, 0.95, 0.8, pulse2), 4.0)
	_overlay.draw_set_transform(Vector2.ZERO)


## The boss strike: a colored wash over the board, the shout, and the struck barrels changing.
func _draw_strike(cs: float, origin: Vector2) -> void:
	var k := clampf(_strike_t / STRIKE_TIME, 0.0, 1.0)
	var fade := clampf((1.0 - k) * 4.0, 0.0, 1.0) * clampf(k * 6.0, 0.0, 1.0)
	var ink: Color = FeatureArt.BOSS_COLORS[_strike_rule]["light"]
	var plate: Color = FeatureArt.BOSS_COLORS[_strike_rule]["dark"]
	var tray := Rect2(origin, Vector2(battle.board.w, battle.board.h) * cs).grow(10.0)
	# The wash rises over the board from below.
	var rise := clampf(k * 2.5, 0.0, 1.0)
	_overlay.draw_rect(Rect2(Vector2(tray.position.x, tray.end.y - tray.size.y * rise), Vector2(tray.size.x, tray.size.y * rise)),
		Color(ink.lerp(plate, 0.45), 0.34 * fade))
	for i in _strike_cells.size():
		var p: Vector2i = _strike_cells[i]
		var center := _cell_center(p, cs, origin)
		var local := clampf(k * 1.5 - 0.04 * i, 0.0, 1.0)
		match _strike_rule:
			"ghost":
				if k < 0.65:  # after that the real barrel is on the board
					FeatureArt.draw_rising_barrel(_overlay, center, cs, GameData.color_of(battle.board.get_c(p.x, p.y)), local)
			"armor":
				if k < 0.8:
					FeatureArt.draw_iron_clamp(_overlay, center, cs, local)
			_:
				FeatureArt.draw_falling_skull(_overlay, center, cs, clampf(k * 1.3 - 0.03 * i, 0.0, 1.0))
	if _strike_rule == "armor":
		var from := Vector2(tray.position.x - 10.0, tray.end.y)
		var to := Vector2(tray.end.x, tray.position.y + tray.size.y * 0.35)
		FeatureArt.draw_tentacle(_overlay, from, to, k)
	var font := UiKit.bold_font()
	var text := String(Stages.BOSS_TEXT[_strike_rule][0]).to_upper() + "!"
	var fs := 46
	while font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 24.0 and fs > 22:
		fs -= 2
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var grow := 0.6 + 0.4 * clampf(k * 5.0, 0.0, 1.0)
	_overlay.draw_set_transform(Vector2(size.x / 2.0, size.y * 0.3), -0.07, Vector2(grow, grow))
	_overlay.draw_string_outline(font, Vector2(-tw / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, Color(plate, fade))
	_overlay.draw_string(font, Vector2(-tw / 2.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ink, fade))
	_overlay.draw_set_transform(Vector2.ZERO)


## Gold doubloons that spin as they fall, and the "PLUNDERED!" stamp.
func _draw_celebration(cs: float) -> void:
	if _cel < 0.0:
		return
	for c in _coins:
		if _cel < float(c["delay"]):
			continue
		var p: Vector2 = c["pos"]
		if p.y > size.y + 30.0:
			continue
		var r: float = float(c["size"])
		var w := absf(cos(float(c["spin"]))) * r + 1.5  # a spinning coin is seen edge-on every half turn
		var shade := 0.75 + 0.25 * absf(cos(float(c["spin"])))
		_oval(p, Vector2(w + 2.0, r + 2.0), Color("a8651a"))
		_oval(p, Vector2(w, r), Color(1.0 * shade, 0.82 * shade, 0.25 * shade))
		if w > r * 0.5:
			_dot(p, r * 0.42, Color(0.72 * shade, 0.5 * shade, 0.1))
	var st := _cel - STAMP_AT
	if st < 0.0:
		return
	var k := clampf(st / STAMP_SLAM, 0.0, 1.0)
	var fall := k * k * k  # accelerates all the way down
	var slam := 1.0 + 2.4 * (1.0 - fall)
	var tilt := -0.13 - 0.3 * (1.0 - fall)
	if st > STAMP_SLAM:  # squash and bounce after the hit
		var bt := st - STAMP_SLAM
		slam = 1.0 - 0.14 * exp(-bt * 9.0) * cos(bt * 26.0)
		tilt = -0.13 + 0.05 * exp(-bt * 8.0) * sin(bt * 30.0)
	var alpha := clampf(st / 0.1, 0.0, 1.0)
	var center := size / 2.0 + Vector2(0.0, size.y * 0.02)
	var m := Transform2D(Vector2(1, 0), Vector2(0, 1), Vector2.ZERO)
	m = Transform2D(tilt, center) * Transform2D(Vector2(slam, 0.0), Vector2(0.0, slam), Vector2.ZERO)
	_fx.draw_set_transform_matrix(m)
	var font := UiKit.bold_font()
	var fs := int(clampf(size.x * 0.088, 26.0, 46.0))
	var text := "PLUNDERED!"
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var box := Rect2(Vector2(-tw / 2.0 - 22.0, -fs * 0.82), Vector2(tw + 44.0, fs * 1.4))
	var red := Color(0.78, 0.16, 0.3, alpha)
	_style.bg_color = Color(0.99, 0.94, 0.82, 0.92 * alpha)
	_style.set_corner_radius_all(10)
	_fx.draw_style_box(_style, box)
	# Ink rim like a rubber stamp: a thick border and a thin inner one.
	var rim := StyleBoxFlat.new()
	rim.bg_color = Color(0, 0, 0, 0)
	rim.set_corner_radius_all(10)
	rim.set_border_width_all(6)
	rim.border_color = red
	_fx.draw_style_box(rim, box)
	rim.set_border_width_all(2)
	_fx.draw_style_box(rim, box.grow(-12.0))
	_fx.draw_string(font, Vector2(-tw / 2.0, fs * 0.28), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, red)
	# Ring of ink that flies outward when it lands.
	var hit := st - STAMP_SLAM
	if hit > 0.0 and hit < 0.6:
		var rk := hit / 0.6
		_fx.draw_arc(Vector2.ZERO, tw * 0.5 + 30.0 + rk * 200.0, 0.0, TAU, 40, Color(0.78, 0.16, 0.3, 0.6 * (1.0 - rk)), maxf(1.0, 14.0 * (1.0 - rk)))
		var rk2 := clampf(hit / 0.6 - 0.15, 0.0, 1.0)
		_fx.draw_arc(Vector2.ZERO, tw * 0.5 + 20.0 + rk2 * 120.0, 0.0, TAU, 40, Color(1.0, 0.85, 0.4, 0.5 * (1.0 - rk2)), maxf(1.0, 8.0 * (1.0 - rk2)))
	_fx.draw_set_transform_matrix(Transform2D.IDENTITY)
