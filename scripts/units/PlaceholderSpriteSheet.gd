class_name PlaceholderSpriteSheet
extends RefCounted
## Generates a temporary 8-way test sprite sheet at runtime so units are visible before real art exists.
## Layout matches BaseUnit's convention: FRAMES columns (walk cycle) x 5 rows of unique directions,
## drawn facing screen-right: row 0 = S (front), 1 = SE, 2 = E, 3 = NE, 4 = N (back).
## SW / W / NW reuse rows 1-3 with flip_h.

const CELL := Vector2i(32, 48)
const FRAMES := 4
const ROWS := 5

const SKIN := Color(1.0, 0.84, 0.7)
const HAIR := Color(0.12, 0.1, 0.1)
const EYE := Color(0.05, 0.05, 0.08)
const LEG := Color(0.2, 0.18, 0.16)


static func build(body_color: Color) -> ImageTexture:
	var img := Image.create_empty(CELL.x * FRAMES, CELL.y * ROWS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for row in ROWS:
		for f in FRAMES:
			_draw_cell(img, Vector2i(f * CELL.x, row * CELL.y), row, f, body_color)
	return ImageTexture.create_from_image(img)


static func _draw_cell(img: Image, o: Vector2i, row: int, frame: int, body: Color) -> void:
	var bob := -1 if frame % 2 == 1 else 0
	var left_lift := 2 if frame == 1 else 0
	var right_lift := 2 if frame == 3 else 0
	var outline := body.darkened(0.5)

	# Legs (alternate lift for walk cycle)
	_rect(img, o, Rect2i(11, 36 - left_lift, 4, 10), LEG)
	_rect(img, o, Rect2i(17, 36 - right_lift, 4, 10), LEG)
	# Body with outline + belt
	_rect(img, o, Rect2i(8, 19 + bob, 16, 18), outline)
	_rect(img, o, Rect2i(9, 20 + bob, 14, 16), body)
	_rect(img, o, Rect2i(9, 30 + bob, 14, 2), body.darkened(0.35))
	# Head
	_rect(img, o, Rect2i(9, 5 + bob, 14, 15), outline)
	_rect(img, o, Rect2i(10, 6 + bob, 12, 13), SKIN)
	_rect(img, o, Rect2i(10, 6 + bob, 12, 3), HAIR)

	match row:
		0:  # S — facing viewer: two eyes centered
			_rect(img, o, Rect2i(13, 12 + bob, 2, 2), EYE)
			_rect(img, o, Rect2i(18, 12 + bob, 2, 2), EYE)
		1:  # SE — eyes shifted right, hair on left side
			_rect(img, o, Rect2i(10, 6 + bob, 3, 8), HAIR)
			_rect(img, o, Rect2i(16, 12 + bob, 2, 2), EYE)
			_rect(img, o, Rect2i(20, 12 + bob, 2, 2), EYE)
		2:  # E — profile: one eye + nose at right edge, hair at back
			_rect(img, o, Rect2i(10, 6 + bob, 6, 10), HAIR)
			_rect(img, o, Rect2i(19, 12 + bob, 2, 2), EYE)
			_rect(img, o, Rect2i(22, 13 + bob, 2, 2), SKIN)
			_rect(img, o, Rect2i(22, 22 + bob, 4, 3), body)  # arm forward
		3:  # NE — mostly back of head, cheek visible on right
			_rect(img, o, Rect2i(10, 6 + bob, 9, 13), HAIR)
		4:  # N — back of head
			_rect(img, o, Rect2i(10, 6 + bob, 12, 13), HAIR)
			_rect(img, o, Rect2i(14, 3 + bob, 4, 3), HAIR)  # topknot


static func _rect(img: Image, origin: Vector2i, r: Rect2i, c: Color) -> void:
	img.fill_rect(Rect2i(origin + r.position, r.size), c)
