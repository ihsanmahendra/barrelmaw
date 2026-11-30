class_name FlatLogo
extends Control
## Hand-cut style title burned into a wooden plank: each letter is slightly rotated and shifted, dark
## brown with a pale lip below, over a wavy carved underline.
## Animated: the letters drop in one after another, then every few seconds they hop in a wave while a warm
## glint runs across them.

const TITLE: String = "BARRELMAW"
const NAVY := Color("1f2a3a")
const CORAL := Color("e8694f")
const CREAM := Color("f4e6c8")
const DROP_TIME: float = 0.42  # one letter's fall
const DROP_STEP: float = 0.07  # delay between letters
const WAVE_EVERY: float = 4.0

var _time: float = 0.0
var _since: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	_since += delta
	if _since >= 1.0 / 30.0:  # smooth enough, and easier on a phone
		_since = 0.0
		queue_redraw()


## Overshoots a little before settling: the thud of a letter landing.
func _back_out(k: float) -> float:
	var u := k - 1.0
	return 1.0 + u * u * (2.7 * u + 1.7)


func _draw() -> void:
	# Wooden plank behind the lettering, hung from two short ropes.
	var plank := Rect2(Vector2(6.0, size.y * 0.06), Vector2(size.x - 12.0, size.y * 0.88))
	for fx in [0.14, 0.86]:
		draw_line(Vector2(size.x * fx, 0.0), Vector2(size.x * fx, plank.position.y + 10.0), Color("8a6a3a"), 5.0)
		draw_line(Vector2(size.x * fx - 1.0, 0.0), Vector2(size.x * fx - 1.0, plank.position.y + 10.0), Color("c9a468"), 2.0)
	draw_style_box(UiKit.plank_style(Color("c9955a")), plank)
	var font := UiKit.bold_font()
	var fs := 82
	var total := 0.0
	var widths: Array = []
	for ch in TITLE:
		var wch := font.get_string_size(String(ch), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0
		widths.append(wch)
		total += wch
	while total > size.x - 70.0 and fs > 40:
		fs -= 2
		total = 0.0
		widths.clear()
		for ch in TITLE:
			var wch2 := font.get_string_size(String(ch), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0
			widths.append(wch2)
			total += wch2
	var x := (size.x - total) / 2.0
	var base := size.y * 0.62
	for i in TITLE.length():
		var jitter_rot := deg_to_rad(sin(float(i) * 2.3) * 3.2)
		var jitter_y := cos(float(i) * 1.7) * 4.0
		var center := Vector2(x + widths[i] / 2.0, base + jitter_y)
		var glyph := String(TITLE[i])
		var gw: float = font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var drop := clampf((_time - DROP_STEP * float(i)) / DROP_TIME, 0.0, 1.0)
		if drop <= 0.0:
			x += widths[i]
			continue
		var intro_end := DROP_STEP * TITLE.length() + DROP_TIME
		var cycle := fposmod(_time - intro_end, WAVE_EVERY) if _time > intro_end + WAVE_EVERY * 0.5 else -1.0
		var hop := 0.0
		var glint := 0.0
		if cycle >= 0.0:
			var local := (cycle - 0.06 * float(i)) / 0.38
			if local > 0.0 and local < 1.0:
				hop = sin(local * PI)
			glint = clampf(1.0 - absf(cycle - 0.7 - 0.07 * float(i)) / 0.18, 0.0, 1.0)
		center.y += (_back_out(drop) - 1.0) * size.y * 0.55 - hop * 9.0
		var stretch := 1.0 + hop * 0.08
		draw_set_transform(center, jitter_rot * (1.0 + hop), Vector2(stretch, stretch))
		# Burned into the wood: a pale lip below catches the light, the letter is dark brown and slightly
		# see-through so the grain shows, and a deeper core makes it look cut in.
		draw_string(font, Vector2(-gw / 2.0, 4.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.9, 0.68, 0.55))
		draw_string(font, Vector2(-gw / 2.0, 0.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.24, 0.13, 0.07, 0.88))
		draw_string(font, Vector2(-gw / 2.0 + 1.5, 1.5), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.12, 0.06, 0.03, 0.35))
		if glint > 0.0:
			draw_string(font, Vector2(-gw / 2.0, 0.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.86, 0.45, 0.75 * glint))
		x += widths[i]
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# Wavy hand-drawn underline.
	var pts := PackedVector2Array()
	var ux := (size.x - total) / 2.0
	var steps := 36
	var carved := clampf((_time - 0.35) / 0.7, 0.0, 1.0)  # the underline is carved from left to right
	if carved <= 0.0:
		return
	for i in int(steps * carved) + 1:
		var k := float(i) / float(steps)
		pts.append(Vector2(ux + k * total, size.y * 0.62 + 14.0 + sin(k * TAU * 3.0) * 4.0))
	if pts.size() < 2:
		return
	draw_polyline(PackedVector2Array(Array(pts).map(func(p: Vector2) -> Vector2: return p + Vector2(0, 3.0))), Color(1.0, 0.9, 0.68, 0.5), 4.0)
	draw_polyline(pts, Color(0.24, 0.13, 0.07, 0.88), 4.0)
