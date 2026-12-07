extends Control

## The in-dive garage (the dive is paused while it's open). Left half: your
## sub, its parts and stats. Right half: the inventory, grouped by part kind
## and scrolled with a vertical swipe (or the mouse wheel). Drag a part
## sideways onto your sub, or just tap it, to swap it in. The part it
## replaces goes into the inventory, keeping its health. "Back to dive"
## returns to the same spot.

signal closed

const Subs = preload("res://subs.gd")
const UI = preload("res://ui.gd")
const PAD_R := 115.0
const TILE := Vector2(172, 150)
const GAP := 12.0
const TOP := 124.0         # inventory list starts below its header
const SECTION_H := 48.0    # height of a "Guns (3)" heading
const DRAG_START := 12.0   # px the finger must move before a press becomes a drag or a scroll
const FLING_DRAG := 4.0    # how fast a flung list slows down

var game: Node             # game.gd: ship and inventory
var _time := 0.0
var _buttons: Array[Button] = []

# The inventory list, rebuilt every frame (content coordinates: y from 0 at TOP).
var _sections: Array[Dictionary] = []   # kind, count, y
var _tiles: Array[Dictionary] = []      # item (index into game.inventory), rect
var _content_h := 0.0
var _scroll := 0.0
var _fling := 0.0          # scroll speed after a swipe, px/s

# Touch state. _mode: "" = nothing, "press" = finger down, not moved yet,
# "drag" = holding a part, "scroll" = swiping the list.
var _mode := ""
var _drag_item := -1       # tile under the finger (index into game.inventory), or -1
var _drag_pos := Vector2.ZERO
var _drag_from := Vector2.ZERO
var _scroll_from := 0.0
var _last_y := 0.0
var _last_t := 0.0
var _dragging: bool:
	get:
		return _mode == "drag"


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	var back := UI.corner_button(self, "Back to dive", 30, Vector2(1, 0), Rect2(-250, 14, 230, 70))
	back.pressed.connect(func() -> void: closed.emit())
	_buttons.append(back)


# --- Layout -----------------------------------------------------------------

func _left_w() -> float:
	return size.x * 0.5


func _pad_center() -> Vector2:
	return Vector2(_left_w() * 0.5, 205)


func _over_pad(p: Vector2) -> bool:
	return p.x < _left_w()


func _grid_x() -> float:
	return size.x * 0.5 + 16


func _cols() -> int:
	return maxi(1, int((size.x - 24 - _grid_x() + GAP) / (TILE.x + GAP)))


func _view_h() -> float:
	return size.y - TOP


func _max_scroll() -> float:
	return maxf(0.0, _content_h - _view_h() + 20.0)


## Groups the inventory by kind (Body, Thruster, Guns, Sensor); inside a
## group, the same parts sit together, healthiest first.
func _layout() -> void:
	_sections.clear()
	_tiles.clear()
	var inv: Array = game.inventory
	var cols := _cols()
	var y := 0.0
	for k in 4:
		var items: Array[int] = []
		for i in inv.size():
			if int(inv[i].kind) == k:
				items.append(i)
		if items.is_empty():
			continue
		items.sort_custom(func(a: int, b: int) -> bool:
			if int(inv[a].index) != int(inv[b].index):
				return int(inv[a].index) < int(inv[b].index)
			return float(inv[a].hp) > float(inv[b].hp))
		_sections.append({"kind": k, "count": items.size(), "y": y})
		y += SECTION_H
		for n in items.size():
			_tiles.append({"item": items[n], "rect": Rect2(_grid_x() + (n % cols) * (TILE.x + GAP),
				y + (n / cols) * (TILE.y + GAP), TILE.x, TILE.y)})
		y += ceili(items.size() / float(cols)) * (TILE.y + GAP) + 6.0
	_content_h = y


## A tile's rect on screen (scroll applied).
func _screen_rect(t: Dictionary) -> Rect2:
	var r: Rect2 = t.rect
	return Rect2(r.position + Vector2(0, TOP - _scroll), r.size)


func _tile_at(p: Vector2) -> int:
	if p.y < TOP:
		return -1
	for t in _tiles:
		if _screen_rect(t).has_point(p):
			return t.item
	return -1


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
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_press(event.position)
			else:
				_release(event.position)
			accept_event()
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			_scroll += 70.0 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -70.0
			_fling = 0.0
			accept_event()
	elif event is InputEventMouseMotion and _mode != "":
		_move(event.position)
		accept_event()


func _press(p: Vector2) -> void:
	if p.x < _grid_x() - 10 or p.y < TOP:
		return
	_mode = "press"
	_drag_item = _tile_at(p)
	_drag_pos = p
	_drag_from = p
	_scroll_from = _scroll
	_fling = 0.0
	_last_y = p.y
	_last_t = _time


## Once the finger has moved: sideways on a part picks it up, anything
## else scrolls the list.
func _move(p: Vector2) -> void:
	_drag_pos = p
	if _mode == "press" and p.distance_to(_drag_from) > DRAG_START:
		var d := p - _drag_from
		_mode = "drag" if _drag_item >= 0 and absf(d.x) > absf(d.y) else "scroll"
	if _mode == "scroll":
		_scroll = _scroll_from - (p.y - _drag_from.y)
		var dt := _time - _last_t
		if dt > 0.0:
			_fling = lerpf(_fling, -(p.y - _last_y) / dt, 0.5)
		_last_y = p.y
		_last_t = _time


func _release(p: Vector2) -> void:
	match _mode:
		"press":
			# A plain tap on a part swaps it in.
			if _drag_item >= 0:
				_install(_drag_item)
		"drag":
			if _over_pad(p):
				_install(_drag_item)
		"scroll":
			if _time - _last_t > 0.1:
				_fling = 0.0   # finger rested before letting go
	_mode = ""
	_drag_item = -1


func _process(delta: float) -> void:
	_time += delta
	# Always cover the whole screen (anchors alone don't size us under a CanvasLayer).
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	_layout()
	if _mode != "scroll" and _fling != 0.0:
		_scroll += _fling * delta
		_fling *= exp(-FLING_DRAG * delta)
		if absf(_fling) < 5.0:
			_fling = 0.0
	if _mode != "scroll":
		_scroll = clampf(_scroll, 0.0, _max_scroll())
		if _scroll <= 0.0 or _scroll >= _max_scroll():
			_fling = 0.0
	if _drag_item >= game.inventory.size():
		_mode = ""
		_drag_item = -1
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
	var y := UI.draw_part_hp(self, font, r[0], r[1], 40, 340, lw, 30, 22, true)
	UI.draw_stats(self, font, now, preview, 40, y + 12, lw)

	_draw_inventory(font, s)

	# The held part follows the finger (a bit above it so it stays visible).
	if _dragging:
		var it: Dictionary = game.inventory[_drag_item]
		var part := Subs.part(it.kind, it.index)
		var c := _drag_pos + Vector2(0, -50)
		draw_circle(c, 62.0, Color(part.color, 0.18))
		draw_arc(c, 62.0, 0.0, TAU, 40, Color(part.color, 0.7), 2.0)
		Subs.draw_part_icon(self, it.kind, it.index, c, 1.4, 110.0)


func _draw_inventory(font: Font, s: Vector2) -> void:
	var gx := _grid_x()
	var inv: Array = game.inventory
	if inv.is_empty():
		draw_multiline_string(font, Vector2(gx, TOP + 50),
			"Empty. Sink enemies to collect their parts: hit them with ARMED movement.",
			HORIZONTAL_ALIGNMENT_LEFT, s.x - gx - 40, 28, -1, Color(0.7, 0.75, 0.8))
	var off := TOP - _scroll
	for sec in _sections:
		var y: float = sec.y + off
		if y > s.y or y + SECTION_H < TOP - SECTION_H:
			continue
		draw_string(font, Vector2(gx, y + 34), "%s  (%d)" % [UI.KIND_LABELS[sec.kind], sec.count],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.75, 0.88, 1.0))
		draw_line(Vector2(gx, y + 42), Vector2(s.x - 24, y + 42), Color(1, 1, 1, 0.12), 2.0)
	for t in _tiles:
		var tr := _screen_rect(t)
		if tr.position.y > s.y or tr.end.y < TOP - 10:
			continue
		var item: int = t.item
		var it: Dictionary = inv[item]
		var part := Subs.part(it.kind, it.index)
		var held := _dragging and _drag_item == item
		draw_rect(tr, Color(part.color, 0.12))
		draw_rect(tr, Color(part.color, 0.55), false, 2.0)
		draw_string(font, Vector2(tr.position.x, tr.position.y + 28), part.name, HORIZONTAL_ALIGNMENT_CENTER,
			tr.size.x, 24, Color(1, 1, 1, 0.9))
		if not held:
			Subs.draw_part_icon(self, it.kind, it.index, tr.get_center() + Vector2(0, 8), 1.65, tr.size.x - 34)
		# HP level (5 pips) and current health.
		UI.draw_pips(self, Rect2(tr.position.x + 10, tr.end.y - 20, 92, 11), int(part.lv.hp), part.color)
		UI.draw_percent(self, font, Vector2(tr.position.x + 110, tr.end.y - 9), it.hp, part.hp, 20)

	# Header band over the list (hides tiles scrolled up under it).
	draw_rect(Rect2(gx - 16, 0, s.x - gx + 16, TOP), Color(0.03, 0.1, 0.16))
	draw_line(Vector2(gx - 16, TOP), Vector2(s.x, TOP), Color(1, 1, 1, 0.08), 2.0)
	draw_string(font, Vector2(gx, 62), "Inventory (%d)" % inv.size(), HORIZONTAL_ALIGNMENT_LEFT, -1, 36,
		Color(0.8, 0.9, 1.0))
	draw_string(font, Vector2(gx, 106), "Tap a part, or drag it onto your sub", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 22, Color(0.6, 0.7, 0.8))

	# Scroll bar.
	if _max_scroll() > 0.0:
		var vh := _view_h()
		var bar_h := maxf(40.0, vh * vh / (_content_h + 20.0))
		var by := TOP + (vh - bar_h) * _scroll / _max_scroll()
		draw_rect(Rect2(s.x - 12, by, 6, bar_h), Color(1, 1, 1, 0.3))
