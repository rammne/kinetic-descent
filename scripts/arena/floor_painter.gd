class_name FloorPainter
extends RefCounted
## Paints the arena floor: worn deck plates, a stenciled floor number and hazard striping.
## Purely cosmetic. It owns its RNG, so it can never shift a seeded layout.

const STENCIL_FONT: FontFile = preload("res://assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf")
const PLATE: Vector2 = Vector2(256.0, 192.0)
const WALL: float = 64.0
const STRIPE_BAND: float = 16.0
const PAINT_RNG_SALT: int = 0x0F100D

## Deck, seam, stencil paint, hazard stripe, wall. Kept dark so combatants always stand out.
const PALETTES: Array[Array] = [
	[Color("171b23"), Color("0c0f15"), Color("252c38"), Color("6b5a26"), Color("2b3342")],
	[Color("211916"), Color("120d0b"), Color("36271f"), Color("7a3b22"), Color("44302a")],
	[Color("141f1d"), Color("0a1211"), Color("203330"), Color("58682c"), Color("27403b")],
	[Color("1e1824"), Color("100c14"), Color("30263a"), Color("6e3350"), Color("3c2f4a")],
	[Color("1f1f1d"), Color("111110"), Color("33322d"), Color("7d6a2a"), Color("44423a")],
]


static func palette_for(floor_index: int) -> Array:
	return PALETTES[(maxi(floor_index, 1) - 1) % PALETTES.size()]


static func paint(canvas: CanvasItem, size: Vector2, floor_index: int, arena_seed: int, show_pad: bool = true) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = arena_seed ^ (floor_index * PAINT_RNG_SALT)
	var palette: Array = palette_for(floor_index)
	var deck: Color = palette[0]
	var seam: Color = palette[1]
	var paint_color: Color = palette[2]
	if show_pad:
		_paint_shaft(canvas, size, deck)
	canvas.draw_rect(Rect2(Vector2.ZERO, size), deck)

	_paint_plates(canvas, size, deck, seam, rng)
	_paint_number(canvas, size, floor_index, paint_color, deck, rng)
	if show_pad:
		_paint_pad(canvas, size * 0.5, paint_color)
	_paint_scratches(canvas, size, paint_color, seam, rng)
	_paint_stripes(canvas, size, palette[3], seam)


## The descent shaft around the arena, in steps that get darker outward. Touch play sees it
## because its camera follows the ship past the walls.
static func _paint_shaft(canvas: CanvasItem, size: Vector2, deck: Color) -> void:
	var arena := Rect2(Vector2.ZERO, size)
	canvas.draw_rect(arena.grow(1600.0), deck.darkened(0.72))
	for step: int in [3, 2, 1]:
		var ledge: Rect2 = arena.grow(float(step) * float(step) * 52.0)
		canvas.draw_rect(ledge, deck.darkened(0.2 + 0.14 * float(step)))
		canvas.draw_rect(ledge, deck.lightened(0.1 - 0.025 * float(step)), false, 5.0)


static func _paint_plates(canvas: CanvasItem, size: Vector2, deck: Color, seam: Color, rng: RandomNumberGenerator) -> void:
	var seams := PackedVector2Array()
	var edges := PackedVector2Array()
	var y: float = WALL
	while y < size.y - WALL:
		# Rows are offset like brickwork, so the seams never read as a plain grid.
		var x: float = WALL - rng.randi_range(0, 3) * 64.0
		while x < size.x - WALL:
			var width: float = PLATE.x + rng.randi_range(-1, 2) * 64.0
			var plate := Rect2(x, y, width, PLATE.y).intersection(Rect2(Vector2(WALL, WALL), size - Vector2(WALL, WALL) * 2.0))
			var roll: float = rng.randf()
			if roll < 0.3:
				canvas.draw_rect(plate, deck.lightened(0.022))
			elif roll < 0.55:
				canvas.draw_rect(plate, deck.darkened(0.13))
			seams.append_array([plate.position, Vector2(plate.position.x, plate.end.y), plate.position, Vector2(plate.end.x, plate.position.y)])
			edges.append_array([plate.position + Vector2(3, 3), Vector2(plate.end.x, plate.position.y + 3)])
			for corner: Vector2 in [Vector2(14, 14), Vector2(plate.size.x - 14, 14), Vector2(14, plate.size.y - 14), plate.size - Vector2(14, 14)]:
				canvas.draw_rect(Rect2(plate.position + corner - Vector2(2, 2), Vector2(4, 4)), seam)
			x += width
		y += PLATE.y
	canvas.draw_multiline(seams, seam, 4.0)
	canvas.draw_multiline(edges, deck.lightened(0.06), 1.0)


static func _paint_number(canvas: CanvasItem, size: Vector2, floor_index: int, paint_color: Color, deck: Color, rng: RandomNumberGenerator) -> void:
	var text: String = "%02d" % floor_index
	var font_size: int = 560
	var text_width: float = STENCIL_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var on_left: bool = rng.randf() < 0.5
	var left: float = WALL + 70.0 if on_left else size.x - WALL - 70.0 - text_width
	var baseline: float = size.y * 0.5 + 200.0
	canvas.draw_string(STENCIL_FONT, Vector2(left, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, paint_color)
	# Stencil bridges: the gaps a real cut-out stencil leaves in the paint.
	for row: float in [0.3, 0.52]:
		canvas.draw_rect(Rect2(left - 20.0, baseline - float(font_size) * row, text_width + 60.0, 13.0), deck)


## The spawn and portal pad, marked with painted corner ticks.
static func _paint_pad(canvas: CanvasItem, center: Vector2, paint_color: Color) -> void:
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var at: Vector2 = center + corner * 92.0
		canvas.draw_rect(Rect2(at, Vector2(-corner.x * 52.0, -corner.y * 12.0)).abs(), paint_color.lightened(0.12))
		canvas.draw_rect(Rect2(at, Vector2(-corner.x * 12.0, -corner.y * 52.0)).abs(), paint_color.lightened(0.12))


static func _paint_scratches(canvas: CanvasItem, size: Vector2, light: Color, dark: Color, rng: RandomNumberGenerator) -> void:
	for tone: Color in [light, dark]:
		var lines := PackedVector2Array()
		for _group: int in 7:
			var at := Vector2(rng.randf_range(WALL, size.x - WALL), rng.randf_range(WALL, size.y - WALL))
			var heading := Vector2.from_angle(rng.randf_range(0.0, TAU))
			for i: int in rng.randi_range(2, 4):
				var start: Vector2 = at + heading.orthogonal() * float(i) * 6.0 + heading * rng.randf_range(-12.0, 12.0)
				lines.append_array([start, start + heading * rng.randf_range(14.0, 58.0)])
		canvas.draw_multiline(lines, tone, 1.5)


static func _paint_stripes(canvas: CanvasItem, size: Vector2, stripe: Color, gap: Color) -> void:
	var inner := Rect2(Vector2(WALL, WALL), size - Vector2(WALL, WALL) * 2.0)
	_stripe_band(canvas, inner.position, Vector2.RIGHT, Vector2.DOWN, inner.size.x, stripe, gap)
	_stripe_band(canvas, Vector2(inner.position.x, inner.end.y), Vector2.RIGHT, Vector2.UP, inner.size.x, stripe, gap)
	_stripe_band(canvas, inner.position, Vector2.DOWN, Vector2.RIGHT, inner.size.y, stripe, gap)
	_stripe_band(canvas, Vector2(inner.end.x, inner.position.y), Vector2.DOWN, Vector2.LEFT, inner.size.y, stripe, gap)


static func _stripe_band(canvas: CanvasItem, from: Vector2, along: Vector2, inward: Vector2, length: float, stripe: Color, gap: Color) -> void:
	canvas.draw_colored_polygon(PackedVector2Array([from, from + along * length, from + along * length + inward * STRIPE_BAND, from + inward * STRIPE_BAND]), gap)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var at: float = 0.0
	while at + 32.0 <= length:
		var a: Vector2 = from + along * at
		var b: Vector2 = a + along * 16.0
		var c: Vector2 = b + along * 16.0 + inward * STRIPE_BAND
		var d: Vector2 = a + along * 16.0 + inward * STRIPE_BAND
		points.append_array([a, b, c, a, c, d])
		at += 32.0
	colors.resize(points.size())
	colors.fill(stripe)
	RenderingServer.canvas_item_add_triangle_array(canvas.get_canvas_item(), PackedInt32Array(range(points.size())), points, colors)
