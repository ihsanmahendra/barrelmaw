class_name DeckArt
extends RefCounted
## Procedural ship-deck drawing: a plank wall with a rail and portholes, a plank floor with
## nails, and optional masts with rope rungs at the screen edges.

const WALL_H: float = 46.0


## Draws the deck inside rect: the wall and rail along the top edge, the floor below it.
static func draw_deck(c: CanvasItem, rect: Rect2, t: float = 0.0) -> void:
	var x0 := rect.position.x
	var w := rect.size.x
	var top := rect.position.y
	# Wall (the ship's side) with vertical plank seams.
	c.draw_rect(Rect2(x0, top, w, WALL_H), Color("5a3a22"))
	var tone := 0
	var px0 := 0.0
	while px0 < w:  # every other plank of the wall is a touch lighter, with a little grain
		if tone % 2 == 0:
			c.draw_rect(Rect2(x0 + px0, top, 38.0, WALL_H), Color(1, 0.85, 0.6, 0.07))
		var gx := x0 + px0 + 12.0 + fposmod(float(tone) * 7.0, 14.0)
		c.draw_line(Vector2(gx, top + 9.0), Vector2(gx + 2.0, top + WALL_H - 12.0), Color(0.16, 0.09, 0.05, 0.22), 1.2)
		tone += 1
		px0 += 38.0
	var seam := 0.0
	while seam < w:
		c.draw_line(Vector2(x0 + seam, top), Vector2(x0 + seam, top + WALL_H), Color(0.16, 0.09, 0.05, 0.6), 2.0)
		seam += 38.0
	for px in [0.24, 0.62, 0.9]:
		var p := Vector2(x0 + w * px, top + WALL_H * 0.56)
		c.draw_circle(p, 14.5, Color("2a1a10"), true, -1.0, true)
		c.draw_circle(p, 12.5, Color("c99a2c"), true, -1.0, true)
		c.draw_circle(p, 8.5, Color("173a52"), true, -1.0, true)
		c.draw_arc(p, 5.5, PI * 1.05, PI * 1.55, 8, Color(0.75, 0.92, 1.0, 0.75), 2.2, true)
		c.draw_arc(p, 11.0, PI * 1.1, PI * 1.7, 10, Color("ffe9a8"), 2.0, true)
		for k in 6:
			c.draw_circle(p + Vector2.from_angle(TAU * float(k) / 6.0) * 10.6, 1.3, Color("5a3a1a"))
	# Rail along the top of the wall.
	c.draw_rect(Rect2(x0, top - 10.0, w, 16.0), Color("8a5a30"))
	c.draw_rect(Rect2(x0, top - 10.0, w, 4.0), Color("c9a468"))
	c.draw_rect(Rect2(x0, top + 4.0, w, 3.0), Color(0.1, 0.06, 0.03, 0.55))
	var post := 30.0
	while post < w:  # rounded posts standing proud of the rail
		var at := Vector2(x0 + post, top - 10.0)
		c.draw_rect(Rect2(at + Vector2(-7.0, -5.0), Vector2(14.0, 20.0)), Color("3a1f12"))
		c.draw_rect(Rect2(at + Vector2(-5.5, -4.0), Vector2(11.0, 18.0)), Color("9a6838"))
		c.draw_rect(Rect2(at + Vector2(-5.5, -4.0), Vector2(3.5, 18.0)), Color("c9a468"))
		c.draw_circle(at + Vector2(0, -6.0), 6.5, Color("3a1f12"), true, -1.0, true)
		c.draw_circle(at + Vector2(0, -6.0), 5.0, Color("b57a43"), true, -1.0, true)
		c.draw_circle(at + Vector2(-1.5, -7.5), 1.8, Color("ffe0ae"), true, -1.0, true)
		post += 108.0
	# Floor: gradient with perspective plank seams that spread toward the viewer.
	var floor_top := top + WALL_H
	var floor_rect := Rect2(x0, floor_top, w, rect.end.y - floor_top)
	c.draw_polygon(
		PackedVector2Array([floor_rect.position, Vector2(floor_rect.end.x, floor_rect.position.y), floor_rect.end, Vector2(x0, floor_rect.end.y)]),
		PackedColorArray([Color("b07a42"), Color("b07a42"), Color("7a5230"), Color("7a5230")]))
	var y := floor_top
	var row := 0
	var gap := 30.0
	while y < floor_rect.end.y:
		c.draw_line(Vector2(x0, y), Vector2(x0 + w, y), Color(0.16, 0.09, 0.05, 0.55), 2.0)
		c.draw_line(Vector2(x0, y + 2.0), Vector2(x0 + w, y + 2.0), Color(1, 0.9, 0.7, 0.12), 1.5)
		# Staggered butt joints with nails.
		var board_x := x0 + fposmod(float(row) * 91.0, 150.0) - 150.0
		var k := 0
		while board_x < x0 + w:  # each board its own shade, with grain and an odd knot
			var shade := fposmod(float(row * 5 + k * 3), 4.0)
			c.draw_rect(Rect2(board_x, y + 2.0, 150.0, gap - 2.0), Color(1, 0.86, 0.6, 0.05) if shade < 1.0 else (Color(0.2, 0.08, 0.0, 0.07) if shade > 2.0 else Color(0, 0, 0, 0)))
			for g in 2:
				var gy := y + gap * (0.38 + 0.3 * float(g))
				var gx := board_x + 22.0 + fposmod(float(row * 31 + k * 47 + g * 53), 70.0)
				c.draw_polyline(PackedVector2Array([Vector2(gx, gy), Vector2(gx + 16.0, gy + 1.6), Vector2(gx + 34.0, gy - 0.6), Vector2(gx + 50.0, gy + 0.8)]), Color(0.2, 0.1, 0.04, 0.22), 1.2, true)
			if (row * 7 + k) % 5 == 0:
				var knot := Vector2(board_x + 96.0, y + gap * 0.55)
				c.draw_circle(knot, 2.6, Color(0.2, 0.1, 0.04, 0.5), true, -1.0, true)
				c.draw_arc(knot, 5.0, 0.0, TAU, 14, Color(0.2, 0.1, 0.04, 0.22), 1.0, true)
			board_x += 150.0
			k += 1
		var joint_x := fposmod(float(row) * 137.0, 150.0)
		var jx := x0 + joint_x
		while jx < x0 + w:
			c.draw_line(Vector2(jx, y), Vector2(jx, y + gap), Color(0.16, 0.09, 0.05, 0.5), 2.0)
			c.draw_circle(Vector2(jx + 7.0, y + 8.0), 1.8, Color(0.15, 0.1, 0.07, 0.7))
			c.draw_circle(Vector2(jx - 7.0, y + gap - 8.0), 1.8, Color(0.15, 0.1, 0.07, 0.7))
			jx += 150.0
		y += gap
		gap += 3.0
		row += 1
	# Shadow the wall casts on the floor.
	c.draw_polygon(
		PackedVector2Array([Vector2(x0, floor_top), Vector2(x0 + w, floor_top), Vector2(x0 + w, floor_top + 22.0), Vector2(x0, floor_top + 22.0)]),
		PackedColorArray([Color(0, 0, 0, 0.35), Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), Color(0, 0, 0, 0)]))


## Two masts at the left and right edges rising from the rail, with rope rungs and shrouds.
static func draw_masts(c: CanvasItem, width: float, rail_y: float, height: float) -> void:
	var pole := Color("6b4423")
	for side in [0, 1]:
		var x := 6.0 if side == 0 else width - 6.0
		var dir := 1.0 if side == 0 else -1.0
		c.draw_line(Vector2(x, rail_y), Vector2(x, rail_y - height), pole, 15.0)
		c.draw_line(Vector2(x - dir * 4.0, rail_y), Vector2(x - dir * 4.0, rail_y - height), Color("8a5a30"), 4.0)
		# Shrouds from the mast top down to the rail, with rope rungs between them.
		var top := Vector2(x, rail_y - height * 0.72)
		var a := Vector2(x + dir * 46.0, rail_y - 6.0)
		var b := Vector2(x + dir * 18.0, rail_y - 6.0)
		c.draw_line(top, a, Color("d6b98a"), 2.5)
		c.draw_line(top, b, Color("d6b98a"), 2.5)
		for k in 1:
			pass
		var steps := 7
		for i in range(1, steps):
			var f := float(i) / float(steps)
			var p1 := top.lerp(b, f)
			var p2 := top.lerp(a, f)
			c.draw_line(p1, p2, Color("d6b98a"), 2.0)
		c.draw_circle(Vector2(x, rail_y - height), 8.0, Color("4a2f18"))
		var peak := Vector2(x, rail_y - height + 10.0)
		var pennant := PackedVector2Array([peak, peak + Vector2(dir * 46.0, 6.0), peak + Vector2(dir * 30.0, 13.0),
			peak + Vector2(dir * 50.0, 22.0), peak + Vector2(0, 26.0)])
		c.draw_colored_polygon(pennant, Color("c8313f"))
		var edge := pennant.duplicate()
		edge.append(pennant[0])
		c.draw_polyline(edge, Color("3a1f12"), 2.0, true)
		var mark := peak + Vector2(dir * 17.0, 13.0)
		c.draw_circle(mark, 5.0, Color("fff4dc"), true, -1.0, true)
		c.draw_circle(mark + Vector2(-1.8, -0.5), 1.3, Color("3a1f12"))
		c.draw_circle(mark + Vector2(1.8, -0.5), 1.3, Color("3a1f12"))
