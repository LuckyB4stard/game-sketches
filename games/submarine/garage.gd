extends Control

## First screen: pick a submarine, see its stats, then Dive.

signal dive(index: int)

const Share = preload("res://share/share.gd")
const Subs = preload("res://subs.gd")
const SAVE_PATH := "user://garage.cfg"

var selected := 0
var _time := 0.0
var _buttons: Array[Button] = []


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP

	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		selected = clampi(int(cfg.get_value("garage", "sub", 0)), 0, Subs.list().size() - 1)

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
	go.offset_top = -190
	go.offset_bottom = -50
	go.pressed.connect(func() -> void: dive.emit(selected))


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	b.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(b)
	_buttons.append(b)
	return b


func _card_rects() -> Array[Rect2]:
	var s := size
	var rects: Array[Rect2] = []
	var w := 190.0
	var h := 150.0
	for i in Subs.list().size():
		rects.append(Rect2(40 + i * (w + 20), s.y - h - 40, w, h))
	return rects


func _portrait() -> bool:
	return size.x < size.y


func _gui_input(event: InputEvent) -> void:
	if _portrait():
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var rects := _card_rects()
		for i in rects.size():
			if rects[i].has_point(event.position):
				_select(i)
				accept_event()


func _select(i: int) -> void:
	selected = i
	var cfg := ConfigFile.new()
	cfg.set_value("garage", "sub", i)
	cfg.save(SAVE_PATH)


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

	var subs := Subs.list()
	var sub: Dictionary = subs[selected]

	draw_string(font, Vector2(40, 80), "GARAGE", HORIZONTAL_ALIGNMENT_LEFT, -1, 52,
		Color(0.8, 0.9, 1.0))

	# Big preview, gently bobbing, on a lit floor pad.
	var pc := Vector2(s.x * 0.25, s.y * 0.42)
	draw_circle(pc, 175.0, Color(0.06, 0.18, 0.27))
	draw_arc(pc, 175.0, 0.0, TAU, 64, Color(sub.color, 0.5), 3.0)
	var bob := Vector2(0, sin(_time * 1.6) * 6.0)
	Subs.draw_sub(self, sub, pc + bob, -0.35 + sin(_time * 0.8) * 0.12, 2.8, _time * 8.0)

	# Name, description and stats.
	var x := s.x * 0.48
	var col_w := s.x - x - 40
	draw_string(font, Vector2(x, 170), sub.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 56, sub.color)
	draw_multiline_string(font, Vector2(x, 215), sub.desc, HORIZONTAL_ALIGNMENT_LEFT,
		col_w, 26, -1, Color(0.8, 0.85, 0.9))
	var y := 300.0
	var bar_x := x + 190
	var bar_w := minf(col_w - 190, 360.0)
	for st in Subs.stats(sub):
		draw_string(font, Vector2(x, y + 24), st[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 26,
			Color(0.75, 0.8, 0.85))
		draw_rect(Rect2(bar_x, y + 4, bar_w, 24), Color(1, 1, 1, 0.1))
		draw_rect(Rect2(bar_x, y + 4, bar_w * float(st[1]), 24), sub.color)
		y += 46

	# Cards to pick from.
	var rects := _card_rects()
	for i in rects.size():
		var r := rects[i]
		var c: Color = subs[i].color
		var on := i == selected
		draw_rect(r, Color(c, 0.22) if on else Color(1, 1, 1, 0.05))
		draw_rect(r, c if on else Color(1, 1, 1, 0.25), false, 4.0 if on else 2.0)
		Subs.draw_sub(self, subs[i], r.position + Vector2(r.size.x * 0.5, 60), 0.0, 1.3,
			_time * 6.0 if on else 0.6)
		draw_string(font, Vector2(r.position.x, r.end.y - 18), subs[i].name,
			HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 28, Color.WHITE if on else Color(0.75, 0.75, 0.75))
