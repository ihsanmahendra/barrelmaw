class_name ColorSymbols
extends RefCounted
## The symbol of each barrel color, for players who cannot tell the colors apart. Pictures come from one atlas
## (tools/make_color_symbols.py), so all symbols on a board are drawn in one batch.

const ORDER: String = "ROYGBPKWNS"  # the atlas cells, left to right
const CELL: float = 128.0
const INK_IN_CELL: float = 44.0  # symbol radius inside an atlas cell
## Below this width (in canvas units, 540 across the screen: about 24 px on a phone) the symbol is drawn larger.
const SMALL_BARREL: float = 36.0

static var _atlas: Texture2D


## Draws the symbol of color `letter` with the given radius around center. Unknown letters draw nothing.
static func draw(c: CanvasItem, letter: String, center: Vector2, radius: float) -> void:
	var i := ORDER.find(letter) if letter != "" else -1
	if i < 0:
		return
	if _atlas == null:
		_atlas = load("res://assets/art/color_symbols.png")
	var side := radius * CELL / INK_IN_CELL
	c.draw_texture_rect_region(_atlas, Rect2(center - Vector2(side, side) / 2.0, Vector2(side, side)),
		Rect2(i * CELL, 0.0, CELL, CELL))


## The symbol radius for a barrel `width` wide: 19% of it, 30% when the barrel is tiny.
static func radius_for(width: float) -> float:
	return width * (0.30 if width < SMALL_BARREL else 0.19)


## A barrel's symbol: in the middle, or small at the lower right when a special icon holds the middle.
static func draw_on_barrel(c: CanvasItem, letter: String, rect: Rect2, special: bool = false) -> void:
	var r := radius_for(rect.size.x)
	if special:
		draw(c, letter, rect.get_center() + rect.size * 0.27, r * 0.6)
	else:
		draw(c, letter, rect.get_center(), r)


## The palette letter of a barrel color, or "" for any other color.
static func letter_of(col: Color) -> String:
	for letter in ORDER:
		if GameData.color_of(letter).is_equal_approx(col):
			return letter
	return ""
