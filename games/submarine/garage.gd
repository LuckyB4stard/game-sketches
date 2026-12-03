extends Control

## First screen: build a sub by dragging parts from the tray onto it, or
## pick a preset, then Dive.
##
## Layout (landscape): build pad + stats on the left, parts tray on the
## right, preset cards along the bottom, DIVE bottom-right.
## Dropping a part on a preset turns it into a Custom build based on it.
## A quick tap on a part (no drag) installs it too.

signal dive(sub: Dictionary)

const Share = preload("res://share/share.gd")
const Subs = preload("res://subs.gd")
const SAVE_PATH := "user://garage.cfg"
const KIND_LABELS := ["Body", "Thruster", "Guns", "Sensor"]
const TILE := Vector2(108, 78)
const DRAG_START := 12.0   # px the finger must move before a press becomes a drag

var selected := 0                 # 0..3 = preset, 4 = custom
var custom: Array = [0, 0, 0, 0]  # part indices: body, thruster, guns, sensor
var _time := 0.0
var _buttons: Array[Button] = []

# Drag state: kind = -1 when nothing is held.
var _drag_kind := -1
var _drag_index := 0
var _drag_pos := Vector2.ZERO
var _drag_from := Vector2.ZERO
var _dragging := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	_load()

	var share := _button("Share", 30)
	share.anchor_left = 1.0
	share.anchor_right = 1.0
	share.offset_left = -190
	share.offset_right = -30
	share.offset_top = 24
	share.offset_bottom = 90
	Share.attach(share, "Submarine")

	var go := _button("DIVE", 48)
	go.anchor_left = 1.0
	go.anchor_right = 1.0
	go.anchor_top = 1.0
	go.anchor_bottom = 1.0
	go.offset_left = -330
	go.offset_right = -40
	go.offset_top = -165
	go.offset_bottom = -50
	go.pressed.connect(func() -> void: dive.emit(Subs.build(_current_parts())))


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(b)
	_buttons.append(b)
	return b


# --- Build state ------------------------------------------------------------

func _is_custom() -> bool:
	return selected == Subs.PRESETS.size()


func _parts_of(i: int) -> Array:
	return custom if i == Subs.PRESETS.size() else Subs.PRESETS[i].parts


func _current_parts() -> Array:
	return _parts_of(selected)


## Parts as they'd be with the held part installed (while hovering the pad).
func _preview_parts() -> Array:
	var p := _current_parts().duplicate()
	if _dragging and _over_pad(_drag_pos):
		p[_drag_kind] = _drag_index
	return p


func _install(kind: int, index: int) -> void:
	if not _is_custom():
		custom = Subs.PRESETS[selected].parts.duplicate()
		selected = Subs.PRESETS.size()
	custom[kind] = index
	_save()


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	selected = clampi(int(cfg.get_value("garage", "sub", 0)), 0, Subs.PRESETS.size())
	var c = cfg.get_value("garage", "custom", [0, 0, 0, 0])
	if c is Array and c.size() >= 3:
		if c.size() == 3:   # saved before sensors existed: use the body's own sensor
			c = c + [c[0]]
		for i in 4:
			custom[i] = clampi(int(c[i]), 0, Subs.parts(Subs.PART_KINDS[i]).size() - 1)


func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "sub", selected)
	cfg.set_value("garage", "custom", custom)
	cfg.save(SAVE_PATH)


# --- Layout -----------------------------------------------------------------

func _left_w() -> float:
	return size.x * 0.45


func _pad_center() -> Vector2:
	return Vector2(_left_w() * 0.5 + 20, 238)


const PAD_R := 140.0


func _over_pad(p: Vector2) -> bool:
	return p.distance_to(_pad_center()) < PAD_R + 40


func _tray_x() -> float:
	return size.x * 0.47


func _tile_rect(kind: int, index: int) -> Rect2:
	return Rect2(_tray_x() + 120 + index * (TILE.x + 10), 128 + kind * 88, TILE.x, TILE.y)


func _card_rects() -> Array[Rect2]:
	var rects: Array[Rect2] = []
	var w := 160.0
	var h := 135.0
	for i in Subs.PRESETS.size() + 1:
		rects.append(Rect2(40 + i * (w + 16), size.y - h - 40, w, h))
	return rects


func _portrait() -> bool:
	return size.x < size.y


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
	elif event is InputEventMouseMotion and _drag_kind >= 0:
		_drag_pos = event.position
		if _drag_pos.distance_to(_drag_from) > DRAG_START:
			_dragging = true
		accept_event()


func _press(p: Vector2) -> void:
	for kind in 4:
		for i in Subs.parts(Subs.PART_KINDS[kind]).size():
			if _tile_rect(kind, i).has_point(p):
				_drag_kind = kind
				_drag_index = i
				_drag_pos = p
				_drag_from = p
				_dragging = false
				return
	var rects := _card_rects()
	for i in rects.size():
		if rects[i].has_point(p):
			if i == Subs.PRESETS.size() and not _is_custom() and custom == [0, 0, 0, 0]:
				custom = Subs.PRESETS[selected].parts.duplicate()
			selected = i
			_save()
			return


func _release(p: Vector2) -> void:
	if _drag_kind < 0:
		return
	# Drop on the sub, or a plain tap on the part: install it.
	if _over_pad(p) or not _dragging:
		_install(_drag_kind, _drag_index)
	_drag_kind = -1
	_dragging = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_drag_kind = -1
		_dragging = false


func _process(delta: float) -> void:
	_time += delta
	# Always cover the whole screen (anchors alone don't size us under a CanvasLayer).
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	for b in _buttons:
		b.visible = not _portrait()
	queue_redraw()


# --- Drawing ----------------------------------------------------------------

func _draw() -> void:
	var s := size
	var font := get_theme_default_font()
	draw_rect(Rect2(Vector2.ZERO, s), Color(0.03, 0.1, 0.16))

	if _portrait():
		draw_string(font, Vector2(0, s.y * 0.45), "Turn your phone sideways",
			HORIZONTAL_ALIGNMENT_CENTER, s.x, 52)
		draw_string(font, Vector2(0, s.y * 0.45 + 70), "(and turn off rotation lock)",
			HORIZONTAL_ALIGNMENT_CENTER, s.x, 32, Color(0.7, 0.7, 0.7))
		return

	var now := Subs.build(_current_parts())
	var preview := Subs.build(_preview_parts())
	var hovering := _dragging and _over_pad(_drag_pos)

	draw_string(font, Vector2(40, 62), "GARAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 40,
		Color(0.8, 0.9, 1.0))
	_draw_pad(preview, hovering)
	_draw_stats(now, preview, font)
	_draw_tray(font)
	_draw_cards(font)
	if _dragging:
		_draw_held()


func _draw_pad(sub: Dictionary, hovering: bool) -> void:
	var pc := _pad_center()
	var col: Color = sub.color
	draw_circle(pc, PAD_R, Color(0.06, 0.18, 0.27))
	var ring := Color(col, 0.5)
	var width := 3.0
	if hovering:
		ring = Color(1, 1, 1, 0.6 + 0.3 * sin(_time * 10.0))
		width = 5.0
	elif _dragging:
		ring = Color(1, 1, 1, 0.35)
	draw_arc(pc, PAD_R, 0.0, TAU, 64, ring, width)
	var bob := Vector2(0, sin(_time * 1.6) * 5.0)
	Subs.draw_sub(self, sub, pc + bob, -0.3 + sin(_time * 0.8) * 0.1, 2.3, _time * 8.0, 0.2)


## Bars for the current build; while hovering a part, the change is shown
## in green (better) or red (worse).
func _draw_stats(now: Dictionary, preview: Dictionary, font: Font) -> void:
	var a := Subs.stats(now)
	var b := Subs.stats(preview)
	var x := 40.0
	var bar_x := 200.0
	var bar_w := _left_w() - bar_x - 10
	var y := 398.0
	var col: Color = now.color
	for i in a.size():
		var v0: float = a[i][1]
		var v1: float = b[i][1]
		draw_string(font, Vector2(x, y + 18), a[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 22,
			Color(0.75, 0.8, 0.85))
		draw_rect(Rect2(bar_x, y + 3, bar_w, 18), Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar_x, y + 3, bar_w * minf(v0, v1), 18), col)
		if v1 > v0:
			draw_rect(Rect2(bar_x + bar_w * v0, y + 3, bar_w * (v1 - v0), 18), Color(0.4, 1.0, 0.5))
		elif v1 < v0:
			draw_rect(Rect2(bar_x + bar_w * v1, y + 3, bar_w * (v0 - v1), 18), Color(1.0, 0.35, 0.3, 0.8))
		y += 25


func _draw_tray(font: Font) -> void:
	var x := _tray_x()
	var title: String = "Custom" if _is_custom() else Subs.PRESETS[selected].name
	var now := Subs.build(_current_parts())
	draw_string(font, Vector2(x, 62), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, now.color)
	draw_string(font, Vector2(x, 100), "Drag parts onto your sub", HORIZONTAL_ALIGNMENT_LEFT,
		-1, 22, Color(0.6, 0.7, 0.8))

	var installed := _current_parts()
	for kind in 4:
		var r0 := _tile_rect(kind, 0)
		draw_string(font, Vector2(x, r0.position.y + 48), KIND_LABELS[kind],
			HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.75, 0.8, 0.85))
		for i in Subs.parts(Subs.PART_KINDS[kind]).size():
			var r := _tile_rect(kind, i)
			var part: Dictionary = Subs.parts(Subs.PART_KINDS[kind])[i]
			var on := int(installed[kind]) == i
			var held := _dragging and _drag_kind == kind and _drag_index == i
			draw_rect(r, Color(part.color, 0.2) if on else Color(1, 1, 1, 0.05))
			draw_rect(r, part.color if on else Color(1, 1, 1, 0.2), false, 3.0 if on else 1.5)
			if not held:
				_draw_part(kind, i, r.get_center(), 1.0, r.size.x - 24)
			draw_string(font, Vector2(r.position.x, r.end.y - 6), part.name,
				HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 16, Color(1, 1, 1, 0.75))


## One part on its own, centred on `c`.
func _draw_part(kind: int, i: int, c: Vector2, scale: float, sensor_len: float) -> void:
	var kind_name: String = Subs.PART_KINDS[kind]
	var sub := Subs.build([i, i, i, i])   # each part on its own matching body
	var nose: float = sub.nose
	match kind_name:
		"body":
			var rear: float = Subs.parts("body")[i].rear
			Subs.draw_sub(self, sub, c - Vector2((nose + rear) * 0.5 * scale, 6), 0.0, scale, 0.6, 0.0, "body")
		"thruster":   # fins are wide: draw a bit smaller
			var rear: float = Subs.parts("body")[i].rear
			var sc := scale * 0.68
			Subs.draw_sub(self, sub, c - Vector2((rear + 15) * sc, 8), 0.0, sc, 0.6, 0.0, "thruster")
		"guns":
			Subs.draw_sub(self, sub, c - Vector2((nose - 12) * scale, 6), 0.0, scale, 0.6, 0.0, "guns")
		"sensor":
			Subs.draw_sensor_icon(self, Subs.parts("sensor")[i], c - Vector2(sensor_len * 0.5, 6), sensor_len)


## The part under the finger while dragging.
func _draw_held() -> void:
	var part: Dictionary = Subs.parts(Subs.PART_KINDS[_drag_kind])[_drag_index]
	var c := _drag_pos + Vector2(0, -50)   # a bit above the finger so it stays visible
	draw_circle(c, 62.0, Color(part.color, 0.18))
	draw_arc(c, 62.0, 0.0, TAU, 40, Color(part.color, 0.7), 2.0)
	_draw_part(_drag_kind, _drag_index, c, 1.4, 110.0)


func _draw_cards(font: Font) -> void:
	var rects := _card_rects()
	for i in rects.size():
		var r := rects[i]
		var csub := Subs.build(_parts_of(i))
		var c: Color = csub.color
		var on := i == selected
		draw_rect(r, Color(c, 0.22) if on else Color(1, 1, 1, 0.05))
		draw_rect(r, c if on else Color(1, 1, 1, 0.25), false, 4.0 if on else 2.0)
		Subs.draw_sub(self, csub, r.position + Vector2(r.size.x * 0.5, 55), 0.0, 1.1,
			_time * 6.0 if on else 0.6)
		var label: String = "Custom" if i == Subs.PRESETS.size() else Subs.PRESETS[i].name
		draw_string(font, Vector2(r.position.x, r.end.y - 16), label,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 26, Color.WHITE if on else Color(0.75, 0.75, 0.75))
