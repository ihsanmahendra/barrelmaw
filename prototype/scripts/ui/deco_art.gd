class_name DecoArt
extends RefCounted
## Small pieces of dressing drawn in code in the painted style: the wooden crate frame behind the board,
## the rack the cannonballs sit in, the rope coil and life ring on the ship's side, pearls and doubloons.
## Nothing here sets a draw transform.

const OUT := Color("3a1f12")
const WOOD_LIGHT := Color("b57a43")
const WOOD_MID := Color("8a5a30")
const WOOD_DARK := Color("5a3720")
const BRASS_LIGHT := Color("ffe08a")
const BRASS := Color("c99a2c")


static var _glow: GradientTexture2D = null


## A round white glow that fades to nothing at the edge, to tint and stretch.
static func glow() -> Texture2D:
	if _glow == null:
		var fade := Gradient.new()
		fade.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
		fade.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.6), Color(1, 1, 1, 0.0)])
		_glow = GradientTexture2D.new()
		_glow.gradient = fade
		_glow.width = 64
		_glow.height = 64
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.5)
		_glow.fill_to = Vector2(1.0, 0.5)
	return _glow


static func _box(c: CanvasItem, rect: Rect2, fill: Color, radius: float, border: Color = OUT, width: float = 0.0) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.set_corner_radius_all(int(radius))
	sb.set_border_width_all(int(width))
	sb.border_color = border
	sb.anti_aliasing = true
	c.draw_style_box(sb, rect)


## The tray the picture sits in: dark boards inside a thick beveled frame with brass corners. rect is the
## outside edge of the frame's inner area; the frame is drawn on it and a little around.
static func board_frame(c: CanvasItem, rect: Rect2) -> void:
	_box(c, rect.grow(6.0), Color(0, 0, 0, 0.28), 26.0)
	_box(c, rect.grow(3.0), WOOD_MID, 24.0, OUT, 3.0)
	_box(c, rect, Color(0.2, 0.125, 0.075, 0.93), 20.0, OUT, 2.0)
	var inner := rect.grow(-5.0)
	var plank := 38.0
	var n := int(inner.size.y / plank)
	for i in range(1, n + 1):  # seams of the boards underneath
		var y := inner.position.y + inner.size.y * float(i) / float(n + 1)
		c.draw_line(Vector2(inner.position.x + 3.0, y), Vector2(inner.end.x - 3.0, y), Color(0, 0, 0, 0.24), 2.0)
		c.draw_line(Vector2(inner.position.x + 3.0, y + 2.0), Vector2(inner.end.x - 3.0, y + 2.0), Color(1, 0.85, 0.6, 0.06), 1.5)
		var jx := inner.position.x + inner.size.x * fposmod(0.23 + float(i) * 0.41, 0.8) + 12.0
		c.draw_line(Vector2(jx, y - plank * 0.8), Vector2(jx, y), Color(0, 0, 0, 0.2), 2.0)
	# Light on the top edge of the frame, shade on the bottom.
	c.draw_line(Vector2(rect.position.x + 22.0, rect.position.y - 1.0), Vector2(rect.end.x - 22.0, rect.position.y - 1.0), Color(1, 0.86, 0.6, 0.55), 2.0)
	c.draw_line(Vector2(rect.position.x + 22.0, rect.end.y + 1.5), Vector2(rect.end.x - 22.0, rect.end.y + 1.5), Color(0, 0, 0, 0.35), 2.0)
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		_corner(c, rect.position + rect.size * (corner as Vector2), Vector2(1, 1) - (corner as Vector2) * 2.0)


## A brass corner bracket with two rivets; dir points into the frame.
static func _corner(c: CanvasItem, at: Vector2, dir: Vector2) -> void:
	var p := at - dir * 3.0
	var pts := PackedVector2Array([p + Vector2(18, 0) * dir, p + Vector2(34, 0) * dir, p + Vector2(31, 8) * dir, p + Vector2(14, 8) * dir,
		p + Vector2(8, 14) * dir, p + Vector2(8, 31) * dir, p + Vector2(0, 34) * dir, p + Vector2(0, 18) * dir, p + Vector2(5, 5) * dir])
	c.draw_colored_polygon(pts, BRASS)
	var closed := pts.duplicate()
	closed.append(pts[0])
	c.draw_polyline(closed, OUT, 2.0, true)
	c.draw_line(p + Vector2(6, 4) * dir, p + Vector2(29, 3) * dir, BRASS_LIGHT, 2.0, true)
	for r in [Vector2(24, 4), Vector2(4, 24), Vector2(7, 7)]:
		var q: Vector2 = p + (r as Vector2) * dir
		c.draw_circle(q, 2.6, OUT, true, -1.0, true)
		c.draw_circle(q + Vector2(-0.5, -0.5), 1.5, BRASS_LIGHT, true, -1.0, true)


## The frame around the treasure map: a wooden border with a rope laid along it and brass corners.
static func map_frame(c: CanvasItem, rect: Rect2) -> void:
	var sb := StyleBoxFlat.new()
	sb.draw_center = false
	sb.set_corner_radius_all(20)
	sb.set_border_width_all(9)
	sb.border_color = OUT
	sb.anti_aliasing = true
	c.draw_style_box(sb, rect)
	sb.set_border_width_all(5)
	sb.border_color = WOOD_MID
	sb.set_corner_radius_all(18)
	c.draw_style_box(sb, rect.grow(-2.0))
	var inner := rect.grow(-4.5)
	for side in 4:
		var a := inner.position + inner.size * (Vector2(0, 0) if side == 0 else (Vector2(1, 0) if side == 1 else (Vector2(1, 1) if side == 2 else Vector2(0, 1))))
		var b := inner.position + inner.size * (Vector2(1, 0) if side == 0 else (Vector2(1, 1) if side == 1 else (Vector2(0, 1) if side == 2 else Vector2(0, 0))))
		var length := a.distance_to(b) - 56.0
		var dir := a.direction_to(b)
		var n := int(length / 9.0)
		for i in n:  # the twist of the rope
			var at := a + dir * (28.0 + 9.0 * float(i))
			c.draw_line(at + Vector2(-2.4, -2.4), at + Vector2(2.4, 2.4), Color("e3c487"), 2.0, true)
	for corner in [Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		_corner(c, rect.position + rect.size * (corner as Vector2), Vector2(1, 1) - (corner as Vector2) * 2.0)


## The rack the waiting cannonballs rest in, from x0 to x1 with its top at y.
static func ball_rack(c: CanvasItem, x0: float, x1: float, y: float) -> void:
	_box(c, Rect2(x0, y + 3.0, x1 - x0, 13.0), Color(0, 0, 0, 0.25), 6.0)
	_box(c, Rect2(x0, y - 2.0, x1 - x0, 13.0), WOOD_MID, 6.0, OUT, 2.0)
	c.draw_line(Vector2(x0 + 6.0, y + 1.0), Vector2(x1 - 6.0, y + 1.0), Color(1, 0.86, 0.6, 0.45), 2.0)
	for x in [x0 + 9.0, x1 - 9.0]:
		c.draw_circle(Vector2(x, y + 5.0), 3.4, OUT, true, -1.0, true)
		c.draw_circle(Vector2(x - 0.6, y + 4.4), 2.0, BRASS_LIGHT, true, -1.0, true)


## A coil of rope hanging on a peg.
static func rope_coil(c: CanvasItem, center: Vector2, r: float) -> void:
	c.draw_circle(center + Vector2(2, 3), r * 1.05, Color(0, 0, 0, 0.22), true, -1.0, true)
	for i in 3:
		var rr := r * (1.0 - 0.22 * float(i))
		c.draw_arc(center + Vector2(0, float(i) * 1.5), rr, 0.0, TAU, 30, OUT, r * 0.2, true)
		c.draw_arc(center + Vector2(0, float(i) * 1.5), rr, 0.0, TAU, 30, Color("d9b878"), r * 0.13, true)
	c.draw_line(center + Vector2(r * 0.55, r * 0.7), center + Vector2(r * 0.75, r * 1.55), OUT, r * 0.2, true)
	c.draw_line(center + Vector2(r * 0.55, r * 0.7), center + Vector2(r * 0.75, r * 1.55), Color("d9b878"), r * 0.13, true)
	c.draw_circle(center + Vector2(0, -r), r * 0.18, OUT, true, -1.0, true)
	c.draw_circle(center + Vector2(0, -r), r * 0.1, BRASS, true, -1.0, true)


## A red and white life ring.
static func life_ring(c: CanvasItem, center: Vector2, r: float) -> void:
	c.draw_circle(center + Vector2(2, 3), r * 1.1, Color(0, 0, 0, 0.22), true, -1.0, true)
	var w := r * 0.42
	c.draw_arc(center, r * 0.78, 0.0, TAU, 40, OUT, w + 4.0, true)
	for i in 8:
		var a := TAU * float(i) / 8.0
		c.draw_arc(center, r * 0.78, a, a + TAU / 8.0 + 0.02, 8, Color("e84855") if i % 2 == 0 else Color("fff4dc"), w, true)
	c.draw_arc(center, r * 0.86, PI * 1.05, PI * 1.6, 12, Color(1, 1, 1, 0.5), r * 0.08, true)


static func pearl(c: CanvasItem, center: Vector2, r: float) -> void:
	c.draw_circle(center, r + 2.0, OUT, true, -1.0, true)
	c.draw_circle(center, r, Color("c9b8de"), true, -1.0, true)
	c.draw_circle(center + Vector2(-r, -r) * 0.12, r * 0.82, Color("f4eef8"), true, -1.0, true)
	c.draw_circle(center + Vector2(r, r) * 0.3, r * 0.28, Color(0.72, 0.9, 1.0, 0.7), true, -1.0, true)
	c.draw_circle(center + Vector2(-r, -r) * 0.34, r * 0.24, Color.WHITE, true, -1.0, true)


static func doubloon(c: CanvasItem, center: Vector2, r: float) -> void:
	c.draw_circle(center, r + 2.0, OUT, true, -1.0, true)
	c.draw_circle(center, r, BRASS, true, -1.0, true)
	c.draw_circle(center + Vector2(-r, -r) * 0.07, r * 0.84, Color("ffc93c"), true, -1.0, true)
	c.draw_arc(center, r * 0.62, 0.0, TAU, 22, BRASS, r * 0.12, true)
	var s := r * 0.34
	c.draw_line(center + Vector2(-s, -s), center + Vector2(s, s), Color("a8701c"), r * 0.18, true)
	c.draw_line(center + Vector2(s, -s), center + Vector2(-s, s), Color("a8701c"), r * 0.18, true)
	c.draw_arc(center, r * 0.82, PI * 1.05, PI * 1.55, 10, Color(1, 1, 1, 0.7), r * 0.12, true)


## The back of a card waiting to be revealed, in its rarity color: framed leather, a gold diamond and a skull.
static func card_back(c: CanvasItem, rect: Rect2, rarity_color: Color) -> void:
	_box(c, rect, rarity_color, 14.0, OUT, 3.0)
	_box(c, rect.grow(-7.0), rarity_color.darkened(0.62), 10.0, BRASS, 2.0)
	var mid := rect.get_center()
	var half := minf(rect.size.x, rect.size.y) * 0.34
	for i in 12:  # faint rays behind the emblem
		var dir := Vector2.from_angle(TAU * float(i) / 12.0)
		c.draw_colored_polygon(PackedVector2Array([mid, mid + dir.rotated(-0.12) * half * 1.45, mid + dir.rotated(0.12) * half * 1.45]),
			Color(rarity_color.lightened(0.4), 0.16))
	var gem := PackedVector2Array([mid + Vector2(0, -half * 1.25), mid + Vector2(half, 0), mid + Vector2(0, half * 1.25), mid + Vector2(-half, 0)])
	c.draw_colored_polygon(gem, Color("ffc93c"))
	c.draw_colored_polygon(PackedVector2Array([gem[0], mid, gem[3]]), BRASS_LIGHT)
	var rim := gem.duplicate()
	rim.append(gem[0])
	c.draw_polyline(rim, OUT, 2.5, true)
	var r := half * 0.42
	c.draw_circle(mid + Vector2(0, -r * 0.2), r + 2.0, OUT, true, -1.0, true)
	c.draw_rect(Rect2(mid + Vector2(-r * 0.55 - 2.0, r * 0.4), Vector2(r * 1.1 + 4.0, r * 0.65 + 2.0)), OUT)
	c.draw_circle(mid + Vector2(0, -r * 0.2), r, Color("fffaf0"), true, -1.0, true)
	c.draw_rect(Rect2(mid + Vector2(-r * 0.55, r * 0.4), Vector2(r * 1.1, r * 0.65)), Color("fffaf0"))
	for x in [-0.4, 0.4]:
		c.draw_circle(mid + Vector2(x * r, -r * 0.15), r * 0.28, OUT, true, -1.0, true)
	for x in [-0.2, 0.2]:
		c.draw_line(mid + Vector2(x * r, r * 0.55), mid + Vector2(x * r, r * 1.05), OUT, 1.5)
	for corner in [Vector2(0.2, 0.12), Vector2(0.8, 0.12), Vector2(0.2, 0.88), Vector2(0.8, 0.88)]:
		var at: Vector2 = rect.position + rect.size * (corner as Vector2)
		c.draw_circle(at, 3.5, OUT, true, -1.0, true)
		c.draw_circle(at, 2.2, BRASS_LIGHT, true, -1.0, true)


## A tiny picture of a stage: its rows as colored dots on a dark square, fitted into rect.
static func mini_picture(c: CanvasItem, rect: Rect2, rows: Array) -> void:
	if rows.is_empty():
		return
	var h := rows.size()
	var w := 0
	for row in rows:
		w = maxi(w, String(row).length())
	_box(c, rect, Color(0.14, 0.085, 0.05, 0.95), 10.0, Color("a8743f"), 2.0)
	var inner := rect.grow(-6.0)
	var cs := minf(inner.size.x / w, inner.size.y / h)
	var origin := inner.position + (inner.size - Vector2(w, h) * cs) / 2.0
	for y in h:
		for x in String(rows[y]).length():
			var ch := String(rows[y])[x]
			if ch != ".":
				c.draw_rect(Rect2(origin + Vector2(x, y) * cs, Vector2(cs, cs)).grow(-0.4), GameData.color_of(ch))
