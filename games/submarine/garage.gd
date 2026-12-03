extends Control

## The in-dive garage (the dive is paused while it's open): drag a part
## from your inventory onto your sub to swap it in. The part it replaces
## goes into the inventory, keeping its health. A quick tap on a part
## swaps it too. "Back to dive" returns to the same spot.

signal closed

const Subs = preload("res://subs.gd")
const UI = preload("res://ui.gd")
const PAD_R := 115.0
const TILE := Vector2(104, 88)
const COLS := 5
const ROWS := 4
const PER_PAGE := COLS * ROWS
const DRAG_START := 12.0   # px the finger must move before a press becomes a drag

var game: Node             # game.gd: ship and inventory
var _time := 0.0
var _page := 0
var _buttons: Array[Button] = []

# Drag state: item = -1 when nothing is held (index into game.inventory).
var _drag_item := -1
var _drag_pos := Vector2.ZERO
var _drag_from := Vector2.ZERO
var _dragging := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var back := UI.corner_button(self, "Back to dive", 36, Vector2(1, 1), Rect2(-330, -130, 290, 95))
	back.pressed.connect(func() -> void: closed.emit())
	_buttons.append(back)


# --- Layout -----------------------------------------------------------------

func _left_w() -> float:
	return size.x * 0.45


func _pad_center() -> Vector2:
	return Vector2(_left_w() * 0.5 + 20, 205)


func _over_pad(p: Vector2) -> bool:
	return p.distance_to(_pad_center()) < PAD_R + 40


func _grid_x() -> float:
	return size.x * 0.47


func _tile_rect(slot: int) -> Rect2:
	return Rect2(_grid_x() + (slot % COLS) * (TILE.x + 10), 120 + (slot / COLS) * (TILE.y + 10),
		TILE.x, TILE.y)


func _pages() -> int:
	return maxi(1, ceili(float(game.inventory.size()) / PER_PAGE))


func _page_rects() -> Array[Rect2]:
	var y := 120 + ROWS * (TILE.y + 10) + 4
	return [Rect2(_grid_x(), y, 70, 50), Rect2(_grid_x() + 250, y, 70, 50)]


func _portrait() -> bool:
	return size.x < size.y


# --- Swapping ---------------------------------------------------------------

## Parts/health the ship would have with inventory item `item` installed.
func _with_item(item: int) -> Array:
	var parts: Array = game.ship.parts.duplicate()
	var hp: Array = game.ship.hp.duplicate()
	if item >= 0:
		var it: Dictionary = game.inventory[item]
		parts[it.kind] = it.index
		hp[it.kind] = it.hp
	return [parts, hp]


func _install(item: int) -> void:
	var it: Dictionary = game.inventory[item]
	var ship = game.ship
	var old := {"kind": it.kind, "index": ship.parts[it.kind], "hp": ship.hp[it.kind]}
	var r := _with_item(item)
	ship.set_parts(r[0], r[1])
	game.inventory[item] = old


static func _built(parts: Array, hp: Array) -> Dictionary:
	var s := Subs.build(parts)
	for k in 4:
		s.broken[k] = float(hp[k]) <= 0.0
	return s


# --- Input ------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if _portrait():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position)
		else:
			_release(event.position)
		accept_event()
	elif event is InputEventMouseMotion and _drag_item >= 0:
		_drag_pos = event.position
		if _drag_pos.distance_to(_drag_from) > DRAG_START:
			_dragging = true
		accept_event()


func _press(p: Vector2) -> void:
	for slot in PER_PAGE:
		var item := _page * PER_PAGE + slot
		if item < game.inventory.size() and _tile_rect(slot).has_point(p):
			_drag_item = item
			_drag_pos = p
			_drag_from = p
			_dragging = false
			return
	var pr := _page_rects()
	if pr[0].has_point(p):
		_page = posmod(_page - 1, _pages())
	elif pr[1].has_point(p):
		_page = posmod(_page + 1, _pages())


func _release(p: Vector2) -> void:
	if _drag_item < 0:
		return
	# Drop on the sub, or a plain tap on the part: swap it in.
	if _over_pad(p) or not _dragging:
		_install(_drag_item)
	_drag_item = -1
	_dragging = false


func _process(delta: float) -> void:
	_time += delta
	# Always cover the whole screen (anchors alone don't size us under a CanvasLayer).
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	_page = mini(_page, _pages() - 1)
	for b in _buttons:
		b.visible = not _portrait()
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	var s := size
	var font := get_theme_default_font()
	if _portrait():
		UI.draw_portrait_screen(self, font, s)
		return
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.1, 0.16))

	var ship = game.ship
	var now := _built(ship.parts, ship.hp)
	var hovering := _dragging and _over_pad(_drag_pos)
	var r := _with_item(_drag_item if hovering else -1)
	var preview := _built(r[0], r[1])

	draw_string(font, Vector2(40, 62), "GARAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0.8, 0.9, 1.0))

	# Your sub on its pad (showing the held part while hovering).
	var pc := _pad_center()
	draw_circle(pc, PAD_R, Color(0.06, 0.18, 0.27))
	var ring := Color(now.color, 0.5)
	if hovering:
		ring = Color(1, 1, 1, 0.6 + 0.3 * sin(_time * 10.0))
	elif _dragging:
		ring = Color(1, 1, 1, 0.35)
	draw_arc(pc, PAD_R, 0.0, TAU, 64, ring, 5.0 if hovering else 3.0)
	var bob := Vector2(0, sin(_time * 1.6) * 5.0)
	Subs.draw_sub(self, preview, pc + bob, -0.3 + sin(_time * 0.8) * 0.1, 2.0, _time * 8.0, 0.17)

	# Part health, then stats (with the change while hovering).
	var lw := _left_w() - 50
	var y := UI.draw_part_hp(self, font, r[0], r[1], 40, 340, lw, 28, 22)
	UI.draw_stats(self, font, now, preview, 40, y + 12, lw)

	# Inventory.
	var gx := _grid_x()
	var inv: Array = game.inventory
	draw_string(font, Vector2(gx, 62), "Inventory (%d)" % inv.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 36,
		Color(0.8, 0.9, 1.0))
	draw_string(font, Vector2(gx, 98), "Drag a part onto your sub to swap it in", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 20, Color(0.6, 0.7, 0.8))
	if inv.is_empty():
		draw_multiline_string(font, Vector2(gx, 170),
			"Empty. Sink enemies to collect their parts: hit them with ARMED movement.",
			HORIZONTAL_ALIGNMENT_LEFT, s.x - gx - 40, 26, -1, Color(0.7, 0.75, 0.8))
	for slot in PER_PAGE:
		var item := _page * PER_PAGE + slot
		if item >= inv.size():
			break
		var it: Dictionary = inv[item]
		var part := Subs.part(it.kind, it.index)
		var tr := _tile_rect(slot)
		var held := _dragging and _drag_item == item
		draw_rect(tr, Color(part.color, 0.12))
		draw_rect(tr, Color(part.color, 0.5), false, 1.5)
		draw_string(font, tr.position + Vector2(5, 16), UI.KIND_LABELS[it.kind], HORIZONTAL_ALIGNMENT_LEFT,
			-1, 14, Color(1, 1, 1, 0.55))
		if not held:
			Subs.draw_part_icon(self, it.kind, it.index, tr.get_center() + Vector2(0, -2), 0.9, tr.size.x - 26)
		draw_string(font, Vector2(tr.position.x, tr.end.y - 13), part.name, HORIZONTAL_ALIGNMENT_CENTER,
			tr.size.x, 16, Color(1, 1, 1, 0.8))
		UI.draw_hp_bar(self, Rect2(tr.position.x + 6, tr.end.y - 9, tr.size.x - 12, 5), it.hp, part.hp)

	if _pages() > 1:
		var pr := _page_rects()
		for i in 2:
			draw_rect(pr[i], Color(1, 1, 1, 0.1))
			draw_rect(pr[i], Color(1, 1, 1, 0.3), false, 2.0)
			var c := pr[i].get_center()
			var d := -1.0 if i == 0 else 1.0
			draw_colored_polygon(PackedVector2Array([c + Vector2(14 * d, 0), c + Vector2(-10 * d, -15),
				c + Vector2(-10 * d, 15)]), Color(0.85, 0.9, 1.0))
		draw_string(font, Vector2(pr[0].end.x, pr[0].position.y + 34), "%d / %d" % [_page + 1, _pages()],
			HORIZONTAL_ALIGNMENT_CENTER, pr[1].position.x - pr[0].end.x, 24, Color(0.8, 0.85, 0.9))

	# The held part follows the finger (a bit above it so it stays visible).
	if _dragging:
		var it: Dictionary = inv[_drag_item]
		var part := Subs.part(it.kind, it.index)
		var c := _drag_pos + Vector2(0, -50)
		draw_circle(c, 62.0, Color(part.color, 0.18))
		draw_arc(c, 62.0, 0.0, TAU, 40, Color(part.color, 0.7), 2.0)
		Subs.draw_part_icon(self, it.kind, it.index, c, 1.4, 110.0)
