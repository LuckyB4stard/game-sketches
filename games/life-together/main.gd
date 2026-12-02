extends Control

## Life Together - a co-op life game for two phones.
## Rules run on the server (server/src/games/life-together.ts); this file only
## draws the latest view and sends taps as actions. All UI is built in code.

const Share = preload("res://share/share.gd")

var client: RoomClient
var view: Dictionary = {}
var players: Array = []

var _menu: Control
var _menu_note: Label
var _rejoin_btn: Button
var _screen: MarginContainer   # lobby / jobs / board / final, rebuilt from the view
var _overlay: Control          # sheet, report or story, rebuilt from the view
var _toast: PanelContainer
var _toast_label: Label
var _toast_left := 0.0
var _warning: Label

var _sel := ""                 # selected card id in the open sheet
var _sel_key := ""             # which offer the selection belongs to
var _report_seen := ""        # key of the last period report closed (saved, so a refresh doesn't repeat it)
var _story_open := false
var _help_open := false
var _shared_hidden := ""       # key of a shared offer the player tucked away
var _confirm_end := false
var _status_text := ""
var _scroll_phase := ""         # phase the remembered scroll position belongs to

var _last_stats := {}         # stat -> value at the previous render, for "+3" pops
var _overlay_kind := ""       # which sheet is open (for the open animation)
var _overlay_anim_key := ""
# Drag-to-scroll (Godot's ScrollContainer doesn't scroll when a touch starts on a
# button or panel, which is almost everywhere here). See _input().
const _DRAG_START := 14.0       # px of movement before a touch counts as a scroll
var _drag_scroll: ScrollContainer = null
var _drag_from := Vector2.ZERO
var _drag_start_scroll := 0
var _drag_moved := false
var _drag_last_y := 0.0
var _drag_last_t := 0
var _fling_speed := 0.0         # px/s, decays after letting go
var _fling_scroll: ScrollContainer = null
var _shot_path := ""
var _offline := false


func _ready() -> void:
	LT.bold = FontVariation.new()
	LT.bold.base_font = ThemeDB.fallback_font
	LT.bold.variation_embolden = 0.7

	client = RoomClient.new()
	client.game_id = "life-together"
	add_child(client)
	client.joined.connect(func(_r: String) -> void: _render())
	client.state_changed.connect(_on_state)
	client.error_received.connect(_on_error)
	client.online_changed.connect(func(_o: bool) -> void: _render())

	var cfg := ConfigFile.new()
	if cfg.load(_SEEN_PATH) == OK:
		_report_seen = str(cfg.get_value("seen", "report", ""))
	theme = _make_theme()
	_build_shell()

	# Debug: --view=file.json renders a saved view offline, --shot=file.png saves a screenshot.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot_path = arg.trim_prefix("--shot=")
		elif arg == "--story":
			_story_open = true
		elif arg == "--help":
			_help_open = true
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--view="):
			_load_debug_view(arg.trim_prefix("--view="))
			return
	var code := client.room_from_link()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--join="):  # debug: join a room off the web
			code = arg.trim_prefix("--join=")
	if _shot_path != "" and code == "":
		_show_menu("")
		_take_shot()
		return
	if _shot_path != "":
		_take_shot(4.0)

	if code != "":
		_status_text = "Joining room %s..." % code
		_show_screen()
		await client.ensure_name()
		client.join_room(code)
	else:
		_show_menu("")


func _process(delta: float) -> void:
	if _fling_scroll != null:
		if not is_instance_valid(_fling_scroll) or absf(_fling_speed) < 30.0:
			_fling_scroll = null
		else:
			_fling_scroll.scroll_vertical -= int(_fling_speed * delta)
			_fling_speed *= pow(0.04, delta)
	_warning.visible = _screen.visible and not _offline and not client.online and client.trying_for > 4.0
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left * 2.0, 0.0, 1.0)
		_toast.visible = _toast_left > 0.0


# --- Touch scrolling ------------------------------------------------------------

func _input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.position.x < -1000.0:
			return  # our own synthetic release, see below
		if mb.pressed:
			_fling_scroll = null
			_drag_scroll = _scroll_at(mb.position)
			_drag_from = mb.position
			_drag_moved = false
			_drag_last_y = mb.position.y
			_drag_last_t = Time.get_ticks_msec()
			if _drag_scroll != null:
				_drag_start_scroll = _drag_scroll.scroll_vertical
		elif _drag_scroll != null:
			var was_drag := _drag_moved
			if was_drag and is_instance_valid(_drag_scroll):
				_fling_scroll = _drag_scroll
			_drag_scroll = null
			if was_drag:
				# It was a scroll, not a tap: swallow the release and release
				# off-screen instead, so the button under the finger doesn't fire.
				get_viewport().set_input_as_handled()
				var up := InputEventMouseButton.new()
				up.button_index = MOUSE_BUTTON_LEFT
				up.pressed = false
				up.position = Vector2(-5000, -5000)
				up.global_position = up.position
				Input.parse_input_event(up)
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _drag_scroll != null and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		if not is_instance_valid(_drag_scroll):
			_drag_scroll = null
			return
		var dy := mm.position.y - _drag_from.y
		if not _drag_moved and absf(dy) > _DRAG_START:
			_drag_moved = true
			_drag_from.y += signf(dy) * _DRAG_START  # no jump when the scroll starts
			dy = mm.position.y - _drag_from.y
		if _drag_moved:
			_drag_scroll.scroll_vertical = _drag_start_scroll - int(dy)
			var now := Time.get_ticks_msec()
			var dt := maxf(float(now - _drag_last_t) / 1000.0, 0.001)
			_fling_speed = lerpf(_fling_speed, (mm.position.y - _drag_last_y) / dt, 0.5)
			_drag_last_y = mm.position.y
			_drag_last_t = now
			get_viewport().set_input_as_handled()


## The innermost scrollable ScrollContainer under a screen point (overlay first).
func _scroll_at(pos: Vector2) -> ScrollContainer:
	var root: Control = _overlay if _overlay.visible else _screen
	if not root.visible:
		return null
	return _find_scroll(root, pos)


func _find_scroll(node: Node, pos: Vector2) -> ScrollContainer:
	for i in range(node.get_child_count() - 1, -1, -1):
		var c := node.get_child(i) as Control
		if c == null or not c.is_visible_in_tree() or c.is_queued_for_deletion():
			continue
		if not c.get_global_rect().has_point(pos):
			continue
		var inner := _find_scroll(c, pos)
		if inner != null:
			return inner
		var sc := c as ScrollContainer
		if sc != null and sc.get_v_scroll_bar().max_value > sc.size.y + 1.0:
			return sc
	return null


# --- Debug helpers --------------------------------------------------------------

func _load_debug_view(path: String) -> void:
	_offline = true
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data == null:
		push_error("Bad view file " + path)
		get_tree().quit()
		return
	client.player_id = str(data.get("me", ""))
	client.players = data.get("players", [])
	client.room = "ABCD"
	_report_seen = "debug" if not OS.get_cmdline_user_args().has("--report") else ""
	_on_state(data.get("view", {}), data.get("players", []))
	if _shot_path != "":
		_take_shot()


func _take_shot(wait := 0.0) -> void:
	if wait > 0.0:
		await get_tree().create_timer(wait).timeout
	for i in 12:
		await get_tree().process_frame
	get_viewport().get_texture().get_image().save_png(_shot_path)
	get_tree().quit()


# --- Menu actions ---------------------------------------------------------------

func _on_new_game() -> void:
	await client.ensure_name()
	client.create_room()
	_status_text = "Creating room..."
	_show_screen()


func _on_join() -> void:
	var code := ""
	if OS.has_feature("web"):
		code = await client.ask_text("Room code")
	code = code.strip_edges().to_upper()
	if code == "":
		return
	if code.length() != 4:
		_show_toast("Room codes are 4 letters")
		return
	await client.ensure_name()
	client.join_room(code)
	_status_text = "Joining room %s..." % code
	_show_screen()


func _on_rejoin() -> void:
	client.join_room(client.room)
	_status_text = "Joining room %s..." % client.room
	_show_screen()


func _on_invite() -> void:
	match client.share_invite():
		"copied":
			_show_toast("Invite link copied")
		"":
			_show_toast("Room code: %s" % client.room)


func _send(action: Dictionary) -> void:
	if _offline:
		_show_toast("(offline preview) " + str(action))
		return
	client.send_action(action)


# --- Server events --------------------------------------------------------------

func _on_error(message: String, fatal: bool) -> void:
	if fatal:
		_show_menu(message)
	else:
		_show_toast(message)


func _on_state(v: Dictionary, p: Array) -> void:
	view = v
	players = p
	_status_text = ""
	_confirm_end = false
	_show_screen()


# --- Small view helpers ---------------------------------------------------------

func _me() -> Dictionary:
	return view.get("players", {}).get(client.player_id, {})


func _partner_id() -> String:
	return str(view.get("partner", ""))


func _partner() -> Dictionary:
	return view.get("players", {}).get(_partner_id(), {})


func _name(id: String) -> String:
	if id == "":
		return "Your partner"
	return client.name_of(id)


func _partner_name() -> String:
	for p in players:
		if str(p.get("id")) != client.player_id:
			return str(p.get("name", "Partner"))
	return "Your partner"


# --- Rendering ------------------------------------------------------------------

func _show_menu(note: String) -> void:
	_menu.visible = true
	_screen.visible = false
	_overlay.visible = false
	_menu_note.text = note
	_menu_note.visible = note != ""
	_rejoin_btn.visible = client.room != ""
	_rejoin_btn.text = "Rejoin room %s" % client.room


func _show_screen() -> void:
	_menu.visible = false
	_screen.visible = true
	_render()


func _render() -> void:
	if not _screen.visible:
		return
	# The screen is rebuilt on every update: remember how far it was scrolled.
	var phase := str(view.get("phase", ""))
	var keep := -1
	var old_scroll := _first_scroll(_screen)
	if old_scroll != null and phase == _scroll_phase:
		keep = old_scroll.scroll_vertical
	_scroll_phase = phase
	for c in _screen.get_children():
		c.queue_free()
	if keep > 0:
		_restore_scroll.call_deferred(keep)
	if view.is_empty():
		_screen.add_child(_center_message(_status_text if _status_text != "" else "Connecting..."))
		_render_overlay()
		return
	match str(view.get("phase", "lobby")):
		"lobby":
			_screen.add_child(_build_lobby())
		"setup":
			_screen.add_child(_build_setup())
		"play":
			_screen.add_child(_build_board())
		"over":
			_screen.add_child(_build_final())
	_render_overlay()


## The main scroll list of the current screen (not inside overlays).
func _first_scroll(node: Node) -> ScrollContainer:
	for c in node.get_children():
		if c.is_queued_for_deletion():
			continue
		if c is ScrollContainer:
			return c
		var inner := _first_scroll(c)
		if inner != null:
			return inner
	return null


## Puts the new scroll list back where the old one was. The list only knows its
## height after layout, so this re-applies it whenever the scrollbar's range
## changes during the next couple of frames (before anything is drawn wrong).
func _restore_scroll(value: int) -> void:
	var sc := _first_scroll(_screen)
	if sc == null:
		return
	var bar := sc.get_v_scroll_bar()
	var apply := func() -> void:
		if is_instance_valid(sc):
			sc.scroll_vertical = value
	bar.changed.connect(apply)
	apply.call()
	for i in 3:
		await get_tree().process_frame
	if is_instance_valid(bar) and bar.changed.is_connected(apply):
		bar.changed.disconnect(apply)
	apply.call()


func _center_message(text: String) -> Control:
	var v := LT.vbox(30)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(_hearts_art(180))
	var l := LT.wrap(LT.label(text, 36, LT.MUTED))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	return v


# --- Lobby ----------------------------------------------------------------------

func _build_lobby() -> Control:
	var v := LT.vbox(28)
	v.add_child(LT.spacer(20))
	v.add_child(_hearts_art(220))
	var t := LT.label("Life Together", 64, LT.INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	var card := LT.panel()
	v.add_child(card)
	var cv := LT.vbox(18)
	card.add_child(cv)
	var code_row := LT.hbox(12)
	code_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cv.add_child(code_row)
	code_row.add_child(LT.label("Room", 30, LT.MUTED))
	code_row.add_child(LT.label(client.room, 48, LT.INK, true))
	for p in players:
		var row := LT.hbox(16)
		var me := client.is_me(str(p.get("id")))
		row.add_child(LifeCard.badge("person", LT.ME if me else LT.PARTNER, 56))
		var n := LT.label(str(p.get("name", "?")) + ("  (you)" if me else ""), 34, LT.INK, true)
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		if not p.get("online", false):
			row.add_child(LT.label("offline", 26, LT.MUTED))
		cv.add_child(row)
	if players.size() < 2:
		var row := LT.hbox(16)
		row.modulate.a = 0.45
		row.add_child(LifeCard.badge("person", LT.MUTED, 56))
		row.add_child(LT.label("Waiting for your partner...", 32, LT.MUTED))
		cv.add_child(row)

	var info := LT.wrap(LT.label("A game for two, from your own age to retirement at 65. Make choices for yourself, agree on choices together, and follow the life you secretly dream of.", 28, LT.MUTED))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	var how := LT.ghost_button("How to play", LT.INK, 80, 28)
	how.pressed.connect(func() -> void:
		_help_open = true
		_render_overlay())
	v.add_child(how)
	v.add_child(LT.spacer(0, true))
	if players.size() < 2:
		var inv := LT.button("Invite your partner")
		inv.pressed.connect(_on_invite)
		v.add_child(inv)
	else:
		var go := LT.button("Start our life")
		go.pressed.connect(func() -> void: _send({"type": "start"}))
		v.add_child(go)
		var inv := LT.ghost_button("Share the link again")
		inv.pressed.connect(_on_invite)
		v.add_child(inv)
	return v


# --- Setup: who you are and your secret life vision -------------------------------

func _setup_me() -> Dictionary:
	return view.get("setups", {}).get(client.player_id, {})


func _build_setup() -> Control:
	var root := LT.vbox(12)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var v := LT.vbox(16)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var st := _setup_me()
	var ready: bool = st.get("ready", false)
	v.add_child(LT.label("Before you start", 30, LT.ACCENT, true))
	v.add_child(LT.wrap(LT.label("Who are you?", 52, LT.INK, true)))

	# Shared start year
	var yp := LT.panel(LT.SURFACE, 28, 20)
	var yh := LT.hbox(12)
	yp.add_child(yh)
	var yt := LT.vbox(0)
	yt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yt.add_child(LT.label("Starting year", 30, LT.INK, true))
	yt.add_child(LT.label("The same calendar for both of you", 22, LT.MUTED))
	yh.add_child(yt)
	var year := int(view.get("startYear", 2026))
	yh.add_child(_stepper(str(year), func(d: int) -> void: _send({"type": "year", "year": year + d}), false))
	v.add_child(yp)

	# You
	var mp := LT.panel(LT.SURFACE, 28, 20)
	var mv := LT.vbox(14)
	mp.add_child(mv)
	var age := int(st.get("age", 27))
	var ah := LT.hbox(12)
	var at := LT.vbox(0)
	at.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	at.add_child(LT.label("Your age", 30, LT.INK, true))
	at.add_child(LT.label("Born %d  -  %d to %d" % [year - age, int(view.get("minAge", 18)), int(view.get("maxAge", 45))], 22, LT.MUTED))
	ah.add_child(at)
	ah.add_child(_stepper(str(age), func(d: int) -> void: _send({"type": "setup", "age": age + d}), ready))
	mv.add_child(ah)
	mv.add_child(_text_field("Profession", str(st.get("profession", "")), "e.g. nurse, carpenter, lawyer", "profession", "Your profession", ready))
	mv.add_child(_text_field("Current position", str(st.get("position", "")), "optional, e.g. head nurse", "position", "Your current position", ready))
	mv.add_child(LT.label("Career level", 28, LT.INK, true))
	var lf := LT.flow(8)
	var levels: Array = view.get("levels", [])
	var max_level := int(st.get("maxLevel", 0))
	var level := int(st.get("level", 0))
	for i in levels.size():
		var on := i == level
		var b := LT.button(str(levels[i]), LT.deck_color("career") if on else Color(0, 0, 0, 0.06), Color.WHITE if on else LT.INK, 64, 24)
		b.custom_minimum_size.x = 150
		if i > max_level:
			b.modulate.a = 0.35
			var lv := str(levels[i]).to_lower()
			b.pressed.connect(func() -> void: _show_toast("Too young to start as %s" % lv))
		elif not ready:
			b.pressed.connect(func() -> void: _send({"type": "setup", "level": i}))
		lf.add_child(b)
	mv.add_child(lf)
	mv.add_child(_text_field("Ambition", str(st.get("ambition", "")), "optional, e.g. open my own clinic", "ambition", "Your professional ambition", ready))
	v.add_child(mp)

	# Secret life vision
	var vp := LT.panel(LT.SURFACE, 28, 20)
	var vv := LT.vbox(10)
	vp.add_child(vv)
	var total := int(st.get("total", 0))
	var vh := LT.hbox(12)
	var vt := LT.vbox(0)
	vt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vt.add_child(LT.label("Your life vision", 30, LT.INK, true))
	vt.add_child(LT.wrap(LT.label("Secret! Share 100% between what matters to you. Revealed at the end.", 22, LT.MUTED)))
	vh.add_child(vt)
	var tl := LT.label("%d%%" % total, 40, LT.GOOD if total == 100 else LT.ACCENT, true)
	tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	vh.add_child(tl)
	vv.add_child(vh)
	var vision: Dictionary = st.get("vision", {})
	for c in view.get("cats", []):
		var cid := str(c.get("id"))
		var row := LT.hbox(10)
		var n := LT.wrap(LT.label(str(c.get("name")), 26, LT.INK))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		row.add_child(_stepper("%d%%" % int(vision.get(cid, 0)), func(d: int) -> void: _send({"type": "setup", "cat": cid, "delta": d}), ready, false))
		vv.add_child(row)
	v.add_child(vp)

	# Partner
	var pst: Dictionary = view.get("setups", {}).get(_partner_id(), {})
	var pp := LT.panel(LT.SURFACE, 28, 16, false)
	var ph := LT.hbox(14)
	pp.add_child(ph)
	ph.add_child(LifeCard.badge("check" if pst.get("ready", false) else "person", LT.PARTNER, 48))
	var pt := LT.vbox(0)
	pt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pt.add_child(LT.fit(LT.label(_partner_name(), 28, LT.INK, true)))
	var prof := str(pst.get("profession", ""))
	var desc := "%d%s" % [int(pst.get("age", 27)), (", " + prof) if prof != "" else ""]
	pt.add_child(LT.fit(LT.label(desc + ("  -  ready" if pst.get("ready", false) else "  -  still choosing"), 22, LT.GOOD if pst.get("ready", false) else LT.MUTED)))
	ph.add_child(pt)
	v.add_child(pp)
	v.add_child(LT.spacer(6))

	if ready:
		var h := LT.hbox(12)
		var w := LT.panel(Color(LT.GOOD, 0.14), 38, 18, false)
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.custom_minimum_size.y = 100
		var wh := LT.hbox(12)
		wh.alignment = BoxContainer.ALIGNMENT_CENTER
		w.add_child(wh)
		wh.add_child(LtIcon.make("check", LT.GOOD, 36))
		wh.add_child(LT.label("Waiting for %s" % _partner_name(), 30, LT.GOOD, true))
		h.add_child(w)
		var undo := LT.ghost_button("Change", LT.INK, 100, 30)
		undo.custom_minimum_size.x = 180
		undo.pressed.connect(func() -> void: _send({"type": "setupReady", "on": false}))
		h.add_child(undo)
		root.add_child(h)
	else:
		var problem := str(st.get("problem", ""))
		var go := LT.button("I'm ready" if problem == "" else problem, LT.ACCENT if problem == "" else Color(LT.INK, 0.35), Color.WHITE, 100, 34 if problem == "" else 26)
		go.pressed.connect(func() -> void: _send({"type": "setupReady", "on": true}))
		root.add_child(go)
	return root


## [-] value [+]. `big`: also -5/+5 is not offered; just one step each way.
func _stepper(value: String, on_step: Callable, locked: bool, wide := true) -> Control:
	var h := LT.hbox(6)
	h.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var minus := LT.button("-", Color(0, 0, 0, 0.07), LT.INK, 68, 36)
	minus.custom_minimum_size.x = 68
	var plus := LT.button("+", Color(0, 0, 0, 0.07), LT.INK, 68, 36)
	plus.custom_minimum_size.x = 68
	var l := LT.label(value, 32, LT.INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.custom_minimum_size.x = 110 if wide else 86
	h.add_child(minus)
	h.add_child(l)
	h.add_child(plus)
	if locked:
		h.modulate.a = 0.5
	else:
		minus.pressed.connect(func() -> void: on_step.call(-1))
		plus.pressed.connect(func() -> void: on_step.call(1))
	return h


## A tappable row that asks for text (phone keyboard) and sends it as a setup field.
func _text_field(title: String, value: String, hint: String, field: String, question: String, locked: bool) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 96
	for stn in ["normal", "hover", "pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(stn, LT.box(Color(0, 0, 0, 0.1 if stn == "pressed" else 0.05), 20, 10))
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.add_theme_constant_override("margin_left", 20)
	m.add_theme_constant_override("margin_right", 20)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(m)
	var t := LT.vbox(0)
	t.alignment = BoxContainer.ALIGNMENT_CENTER
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(t)
	t.add_child(LT.label(title, 22, LT.MUTED, true))
	t.add_child(LT.fit(LT.label(value if value != "" else hint, 30, LT.INK if value != "" else Color(LT.MUTED, 0.7), value != "")))
	if locked:
		b.modulate.a = 0.6
	else:
		b.pressed.connect(func() -> void:
			if not OS.has_feature("web"):
				_show_toast("Text input works in the web version")
				return
			var text: String = await client.ask_text(question, value)
			if text != "" and text != value:
				_send({"type": "setup", field: text}))
	return b


# --- Board ----------------------------------------------------------------------

func _build_board() -> Control:
	var root := LT.vbox(12)
	root.add_child(_hero())
	root.add_child(_partner_card())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body := LT.vbox(12)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)

	var ev = view.get("event")
	if ev is Dictionary:
		body.add_child(_event_card(ev))
	var hidden = _hidden_shared_banner()
	if hidden != null:
		body.add_child(hidden)
	body.add_child(_together_card())
	body.add_child(_me_card())
	body.add_child(LT.spacer(6))

	root.add_child(_end_button())
	return root


## Illustrated header: the couple's life as a little picture, period, buttons and stats.
func _hero() -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", LT.box(LT.SURFACE, 30, 0, true))
	card.clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
	var v := LT.vbox(0)
	card.add_child(v)

	var pic := Control.new()
	pic.custom_minimum_size.y = 220 if get_viewport_rect().size.y > 1400 else 170
	pic.clip_contents = true
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(pic)
	var scene := LifeScene.new()
	scene.set_anchors_preset(Control.PRESET_FULL_RECT)
	scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scene.setup(view)
	pic.add_child(scene)
	var top := MarginContainer.new()
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	for side in ["left", "right", "top"]:
		top.add_theme_constant_override("margin_" + side, 18)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.add_child(top)
	var h := LT.hbox(10)
	top.add_child(h)
	var t := LT.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	var dark := int(view.get("stage", 1)) >= 7
	var ink := Color.WHITE if dark else LT.INK
	var title := LT.label("%d - %d" % [int(view.get("yearFrom", 0)), int(view.get("yearTo", 0))], 40, ink, true)
	t.add_child(title)
	t.add_child(LT.fit(LT.label("You %d  -  %s %d" % [int(_me().get("age", 0)), _partner_name(), int(_partner().get("age", 0))], 26, Color(ink, 0.75), true)))
	t.add_child(LT.label("Period %d of %d" % [int(view.get("period", 1)), int(view.get("periods", 8))], 22, Color(ink, 0.6)))
	for b in [["?", 64, func() -> void:
				_help_open = true
				_render_overlay()],
			["Story", 120, func() -> void:
				_story_open = true
				_render_overlay()]]:
		var btn := LT.button(b[0], Color(1, 1, 1, 0.75), LT.INK, 64, 26)
		btn.custom_minimum_size.x = b[1]
		btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		btn.pressed.connect(b[2])
		h.add_child(btn)

	var stats := MarginContainer.new()
	for side in ["left", "right"]:
		stats.add_theme_constant_override("margin_" + side, 8)
	stats.add_theme_constant_override("margin_top", 10)
	stats.add_theme_constant_override("margin_bottom", 10)
	v.add_child(stats)
	var sh := LT.hbox(0)
	stats.add_child(sh)
	var money := int(view.get("money", 0))
	var stab := int(view.get("stability", 0))
	var cl := int(view.get("closeness", 0))
	sh.add_child(_stat("coin", LT.MONEY, str(money), "Money", _delta("money", money)))
	sh.add_child(_divider())
	sh.add_child(_stat("shield", LT.STABLE, str(stab), "Stability", _delta("stability", stab)))
	sh.add_child(_divider())
	sh.add_child(_stat("heart", LT.CLOSE, "%d/10" % cl, "Closeness", _delta("closeness", cl)))
	return card


## Change since the last render (0 the first time).
func _delta(key: String, value: int) -> int:
	var d := 0
	if _last_stats.has(key):
		d = value - int(_last_stats[key])
	_last_stats[key] = value
	return d


func _place_pop(pop: Control, n: Control) -> void:
	if is_instance_valid(pop) and is_instance_valid(n):
		pop.global_position = n.global_position + Vector2(n.size.x + 6, -12)


func _stat(icon: String, col: Color, value: String, caption: String, delta := 0) -> Control:
	var v := LT.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := LT.hbox(10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(LtIcon.make(icon, col, 40))
	var n := LT.label(value, 40, LT.INK, true)
	row.add_child(n)
	v.add_child(row)
	if delta != 0:
		# Number flashes and a "+3" floats up and fades.
		var c := LT.GOOD if delta > 0 else LT.BAD
		n.add_theme_color_override("font_color", c)
		var pop := LT.label(LT.signed(delta), 30, c, true)
		pop.top_level = true
		row.add_child(pop)
		# Tweens are bound to the label: if a new state redraws the board
		# mid-animation, they die with it instead of touching freed nodes
		# (that crashed web builds).
		var tw := n.create_tween()
		tw.tween_interval(0.05)
		tw.tween_callback(_place_pop.bind(pop, n))
		tw.tween_property(pop, "position:y", -44.0, 1.6).as_relative() \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.parallel().tween_property(pop, "modulate:a", 0.0, 1.0).set_delay(0.7)
		var tw2 := n.create_tween()
		tw2.tween_interval(0.6)
		tw2.tween_property(n, "theme_override_colors/font_color", LT.INK, 1.2)
	var cap := LT.label(caption, 22, LT.MUTED)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	return v


func _divider() -> Control:
	var d := ColorRect.new()
	d.color = LT.LINE
	d.custom_minimum_size = Vector2(2, 70)
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d


func _event_card(ev: Dictionary) -> Control:
	var tone := str(ev.get("tone", ""))
	var col := LT.GOOD if tone == "good" else (LT.BAD if tone == "bad" else LT.MUTED)
	var p := LT.panel(LT.SURFACE.lerp(col, 0.1), 22, 14, false)
	p.get_theme_stylebox("panel").content_margin_left = 20
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", 26)
	r.add_theme_font_size_override("bold_font_size", 26)
	r.add_theme_font_override("bold_font", LT.bold)
	r.add_theme_color_override("default_color", LT.INK)
	r.text = "[b][color=#%s]%s[/color][/b]  %s" % [col.to_html(false), str(ev.get("name", "")).replace("[", "("), str(ev.get("text", "")).replace("[", "(")]
	p.add_child(r)
	return p


func _section_head(title: String, sub: String, time_left: int, time_total: int, icon_col: Color, icon: String) -> Control:
	var h := LT.hbox(14)
	h.add_child(LifeCard.badge(icon, icon_col, 48))
	var t := LT.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(LT.label(title, 32, LT.INK, true))
	if sub != "" and int(view.get("period", 1)) == 1:
		t.add_child(LT.fit(LT.label(sub, 24, LT.MUTED)))
	var tv := LT.vbox(2)
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pips := LT.pips("clock", LT.TIME, time_left, time_total, 30 if time_total <= 4 else 22, 5 if time_total <= 4 else 2)
	pips.alignment = BoxContainer.ALIGNMENT_END
	tv.add_child(pips)
	var tl := LT.label("%d time left" % time_left, 22, LT.MUTED)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tv.add_child(tl)
	h.add_child(tv)
	return h


func _deck_tiles(decks: Array, drawn: Array, time_left: int, blocked: String, draws := 1) -> Control:
	var h := LT.hbox(12)
	var empty: Array = view.get("emptyDecks", [])
	for d in decks:
		var deck := str(d)
		var used := drawn.count(deck) >= draws
		var why := blocked
		if why == "" and empty.has(deck):
			why = "Nothing new in %s for you right now" % LT.deck_name(deck).to_lower()
		h.add_child(_deck_tile(deck, used, time_left <= 0 or why != "", why))
	return h


func _deck_tile(deck: String, used: bool, disabled: bool, blocked: String) -> Control:
	var col := LT.deck_color(deck)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 118)
	var faded := used or disabled
	var bg := col if not faded else Color(col, 0.12)
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := LT.box(bg.darkened(0.1) if st == "pressed" else bg, 24, 8)
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_stylebox_override("disabled", LT.box(Color(col, 0.12), 24, 8))
	var v := LT.vbox(6)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(v)
	var icon := LtIcon.make("check" if used else LT.DECKS[deck][1], Color(col, 0.75 if used else 0.4) if faded else Color.WHITE, 48)
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(icon)
	var deck_label: String = LT.DECKS[deck][0]
	if deck == "together":
		deck_label = "Hobby"
	var l := LT.label(deck_label, 24, Color(col.darkened(0.2), 1.0 if used else 0.5) if faded else Color.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	if used:
		b.disabled = true
	elif disabled:
		b.pressed.connect(func() -> void:
			_show_toast(blocked if blocked != "" else "No time left for this this period"))
	else:
		b.pressed.connect(func() -> void: _send({"type": "draw", "deck": deck}))
	return b


func _together_card() -> Control:
	var p := LT.panel(LT.SURFACE, 28, 20)
	var v := LT.vbox(14)
	p.add_child(v)
	var st := int(view.get("sharedTime", 0))
	var me := _me()
	v.add_child(_section_head("Together", "Choose as a couple", st, int(view.get("sharedPerPeriod", 8)), LT.ACCENT, "heart"))
	var blocked := ""
	if me.get("ready", false):
		blocked = "You've ended this period"
	elif view.get("sharedOffer") is Dictionary:
		blocked = "Finish the open shared cards first"
	v.add_child(_deck_tiles(["home", "family", "trip", "together"], view.get("sharedDrawn", []), st, blocked, int(view.get("sharedDraws", 2))))
	var f := LT.flow(8)
	var home = view.get("home")
	f.add_child(LT.chip("home", LT.deck_color("home"), str(home.get("name")) if home is Dictionary else "Renting", Color(LT.deck_color("home"), 0.12), LT.INK, 24))
	if view.get("married", false):
		f.add_child(LT.chip("heart", LT.CLOSE, "Married", Color(LT.CLOSE, 0.12), LT.INK, 24))
	for ka in view.get("kidAges", []):
		var a := int(ka)
		if a < 20:
			f.add_child(LT.chip("child", LT.deck_color("family"), "Child, newborn" if a <= 0 else "Child, %d" % a, Color(LT.deck_color("family"), 0.12), LT.INK, 24))
		else:
			f.add_child(LT.chip("child", LT.MUTED, "Grown up, %d" % a, Color(0, 0, 0, 0.05), LT.INK, 24))
	var pet = view.get("pet")
	if pet is Dictionary:
		f.add_child(LT.chip("pet", Color("a0703c"), str(pet.get("name")).trim_prefix("Adopt a ").capitalize(), Color(Color("a0703c"), 0.12), LT.INK, 24))
	var tog = view.get("together")
	if tog is Dictionary:
		f.add_child(LT.chip("together", LT.deck_color("together"), str(tog.get("name")), Color(LT.deck_color("together"), 0.12), LT.INK, 24))
	for t in view.get("trips", []):
		f.add_child(LT.chip("trip", LT.deck_color("trip"), str(t), Color(LT.deck_color("trip"), 0.12), LT.INK, 24))
	v.add_child(f)
	return p


func _me_card() -> Control:
	var me := _me()
	var p := LT.panel(LT.SURFACE, 28, 20)
	var v := LT.vbox(14)
	p.add_child(v)
	var time := int(me.get("time", 0))
	v.add_child(_section_head("You", "Tap a deck to see 3 cards", time, int(view.get("timePerPool", 4)), LT.ME, "person"))
	v.add_child(_energy_row(int(me.get("energy", 0)), 22))
	var blocked := ""
	if me.get("ready", false):
		blocked = "You've ended this period"
	v.add_child(_deck_tiles(["career", "learning", "hobby", "travel"], me.get("drawn", []), time, blocked))
	v.add_child(_life_chips(me))
	return p


func _energy_row(e: int, height: float) -> Control:
	var h := LT.hbox(12)
	h.add_child(LtIcon.make("energy", LT.ENERGY, 34))
	var b := LT.bar(e, 10, LT.ENERGY, height)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(b)
	h.add_child(LT.label("%d" % e, 28, LT.INK, true))
	return h


func _life_chips(p: Dictionary) -> Control:
	var f := LT.flow(8)
	var work := str(p.get("work", "full"))
	var cc := LT.deck_color("career")
	var bg := Color(cc, 0.12)
	match work:
		"none":
			f.add_child(LT.chip("career", LT.BAD, "%s - looking for work" % p.get("profession", ""), Color(LT.BAD, 0.12), LT.INK, 24))
		"retired":
			f.add_child(LT.chip("career", LT.MUTED, "Retired - pension %d/yr" % int(p.get("pension", 0)), Color(0, 0, 0, 0.05), LT.INK, 24))
		_:
			var extra := " (part-time)" if work == "part" else (" (own business)" if work == "business" else "")
			f.add_child(LT.chip("career", cc, "%s%s  %d/yr" % [p.get("title", ""), extra, int(p.get("salary", 0))], bg, LT.INK, 24))
	var sk: Dictionary = p.get("skills", {})
	f.add_child(LT.chip("learning", LT.deck_color("learning"), "Skills %d / %d / %d" % [int(sk.get("craft", 0)), int(sk.get("people", 0)), int(sk.get("biz", 0))], Color(LT.deck_color("learning"), 0.12), LT.INK, 24))
	var hob = p.get("hobby")
	if hob is Dictionary:
		f.add_child(LT.chip("hobby", LT.deck_color("hobby"), str(hob.get("name")), Color(LT.deck_color("hobby"), 0.12), LT.INK, 24))
	var box := LT.vbox(8)
	box.add_child(f)
	var notes: Array = ["Skills: profession / people / business"]
	var amb := str(p.get("ambition", ""))
	if amb != "":
		notes.append("Ambition: " + amb)
	var vis = p.get("vision")
	if vis is Array and not vis.is_empty():
		var parts: Array = []
		for c in vis:
			parts.append("%s %d%%" % [str(c.get("name")), int(c.get("weight", 0))])
		notes.append("Your secret vision: " + ", ".join(parts))
	for t in notes:
		box.add_child(LT.wrap(LT.label(t, 22, LT.MUTED)))
	return box


func _partner_card() -> Control:
	var pp := _partner()
	var p := LT.panel(LT.SURFACE, 40, 0, false)
	var psb := LT.box(LT.SURFACE, 40, 12)
	psb.content_margin_left = 14
	psb.content_margin_right = 22
	p.add_theme_stylebox_override("panel", psb)
	var h := LT.hbox(14)
	p.add_child(h)
	var online := true
	for pl in players:
		if str(pl.get("id")) == _partner_id():
			online = pl.get("online", false)
	var status := "Thinking..."
	var col := LT.MUTED
	if not online:
		status = "Offline"
	elif pp.get("ready", false):
		status = "Done - waiting for you"
		col = LT.GOOD
	elif pp.get("offer") is Dictionary:
		var d := str(pp.get("offer").get("deck"))
		status = "Looking at %s cards" % LT.deck_name(d).to_lower()
		col = LT.deck_color(d)
	h.add_child(LifeCard.badge("check" if pp.get("ready", false) else "person", LT.PARTNER if online else LT.MUTED, 48))
	var t := LT.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(LT.fit(LT.label("%s, %d" % [_partner_name(), int(pp.get("age", 0))], 28, LT.INK, true)))
	t.add_child(LT.fit(LT.label(status, 22, col, true)))
	var stats := LT.vbox(4)
	stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var e := LT.hbox(6)
	e.alignment = BoxContainer.ALIGNMENT_END
	e.add_child(LtIcon.make("energy", LT.ENERGY, 24))
	e.add_child(LT.label("%d" % int(pp.get("energy", 0)), 24, LT.INK, true))
	var pw := str(pp.get("work", "full"))
	e.add_child(LtIcon.make("career", LT.BAD if pw == "none" else LT.deck_color("career"), 24))
	var jt := "Retired" if pw == "retired" else ("No job" if pw == "none" else str(pp.get("title", "")))
	if jt.length() > 18:
		jt = jt.left(17) + "..."
	var jl := LT.label(jt, 22, LT.INK)
	e.add_child(jl)
	stats.add_child(e)
	var pips := LT.pips("clock", LT.TIME, int(pp.get("time", 0)), int(view.get("timePerPool", 4)), 22, 4)
	pips.alignment = BoxContainer.ALIGNMENT_END
	stats.add_child(pips)
	h.add_child(stats)
	return p


func _end_button() -> Control:
	var me := _me()
	if me.get("ready", false):
		var h := LT.hbox(12)
		var w := LT.panel(Color(LT.GOOD, 0.14), 38, 18, false)
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.custom_minimum_size.y = 100
		var wh := LT.hbox(12)
		wh.alignment = BoxContainer.ALIGNMENT_CENTER
		w.add_child(wh)
		wh.add_child(LtIcon.make("check", LT.GOOD, 36))
		wh.add_child(LT.label("Waiting for %s" % _partner_name(), 30, LT.GOOD, true))
		h.add_child(w)
		var undo := LT.ghost_button("Not yet", LT.INK, 100, 30)
		undo.custom_minimum_size.x = 180
		undo.pressed.connect(func() -> void: _send({"type": "ready", "on": false}))
		h.add_child(undo)
		return h
	var st := int(view.get("sharedTime", 0))
	var text := "End %d - %d" % [int(view.get("yearFrom", 0)), int(view.get("yearTo", 0))]
	if _confirm_end:
		text = "Sure? %d shared time still unused" % st
	var b := LT.button(text, LT.INK if not _confirm_end else LT.BAD)
	if _confirm_end:
		b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(func() -> void:
		if st >= 2 and not _confirm_end:
			_confirm_end = true
			_render()
			return
		_send({"type": "ready", "on": true}))
	return b


func _hidden_shared_banner() -> Variant:
	var o = view.get("sharedOffer")
	if not (o is Dictionary) or _shared_key(o) != _shared_hidden:
		return null
	var col := LT.deck_color(str(o.get("deck")))
	var b := LT.button("Open: %s cards (shared)" % LT.deck_name(str(o.get("deck"))), col, Color.WHITE, 84, 28)
	b.pressed.connect(func() -> void:
		_shared_hidden = ""
		_render_overlay())
	return b


# --- Overlays: report, card sheets, story ----------------------------------------

func _render_overlay() -> void:
	for c in _overlay.get_children():
		c.queue_free()
	_overlay.visible = false
	_overlay_kind = ""
	if not _screen.visible or view.is_empty():
		return
	var phase := str(view.get("phase", ""))
	var report = view.get("report")
	if report is Dictionary and _report_key(report) != _report_seen and _report_seen != "debug" and phase in ["play", "over"]:
		_overlay_kind = "report%d" % int(report.get("seq", 0))
		_open_overlay(_report_sheet(report), true)
		return
	if _help_open:
		_overlay_kind = "help"
		_open_overlay(_help_sheet(), false)
		return
	if _story_open:
		_overlay_kind = "story"
		_open_overlay(_story_sheet(), false)
		return
	if phase != "play":
		_overlay_anim_key = ""
		return
	var me := _me()
	var o = view.get("sharedOffer")
	if o is Dictionary and o.get("proposed") != null and str(o.get("proposedBy")) != client.player_id:
		_overlay_kind = "proposal" + str(o.get("proposed"))
		_open_overlay(_proposal_sheet(o), true)
		return
	if me.get("offer") is Dictionary:
		_overlay_kind = "offer" + str(me.get("offer").get("deck"))
		_open_overlay(_offer_sheet(me.get("offer"), false), true)
		return
	if o is Dictionary and _shared_key(o) != _shared_hidden:
		_overlay_kind = "shared" + str(o.get("deck"))
		_open_overlay(_offer_sheet(o, true), true)
		return
	_overlay_anim_key = ""


func _shared_key(o: Dictionary) -> String:
	return "%s|%s|%s|%s" % [view.get("period"), o.get("deck"), o.get("by"), o.get("proposed")]


const _SEEN_PATH := "user://life_together.cfg"


func _report_key(report: Dictionary) -> String:
	return "%s|%s|%s|%s" % [client.room, report.get("seq"), report.get("title"), view.get("period")]


func _open_overlay(sheet: Control, from_bottom: bool) -> void:
	_overlay.visible = true
	var dim := ColorRect.new()
	dim.color = Color(0.12, 0.08, 0.1, 0.5)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_overlay.add_child(dim)
	var holder := MarginContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.add_theme_constant_override("margin_left", 16)
	holder.add_theme_constant_override("margin_right", 16)
	holder.add_theme_constant_override("margin_top", 60)
	holder.add_theme_constant_override("margin_bottom", 16)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(holder)
	var col := LT.vbox(0)
	holder.add_child(col)
	if from_bottom:
		col.add_child(LT.spacer(0, true))
	sheet.size_flags_vertical = Control.SIZE_SHRINK_END if from_bottom else Control.SIZE_EXPAND_FILL
	col.add_child(sheet)
	if not _offline and _overlay_anim_key != _overlay_kind:
		# Slide in only when a different sheet opens, not on every redraw.
		holder.position.y = 160.0 if from_bottom else 60.0
		dim.modulate.a = 0.0
		sheet.modulate.a = 0.0
		var tw := holder.create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tw.tween_property(holder, "position:y", 0.0, 0.28)
		tw.tween_property(sheet, "modulate:a", 1.0, 0.2)
		tw.tween_property(dim, "modulate:a", 1.0, 0.2)
	_overlay_anim_key = _overlay_kind


func _sheet_panel() -> PanelContainer:
	var p := LT.panel(LT.BG, 36, 26, true)
	return p


func _sheet_title(icon: String, col: Color, title: String, sub: String) -> Control:
	var h := LT.hbox(16)
	h.add_child(LifeCard.badge(icon, col, 64))
	var t := LT.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(LT.wrap(LT.label(title, 38, LT.INK, true)))
	if sub != "":
		t.add_child(LT.wrap(LT.label(sub, 26, LT.MUTED)))
	return h


func _offer_sheet(offer: Dictionary, shared: bool) -> Control:
	var deck := str(offer.get("deck"))
	var cards: Array = offer.get("cards", [])
	var key := "%s|%s|%s" % [deck, shared, cards.map(func(c): return str(c.get("id")))]
	if key != _sel_key:
		_sel_key = key
		_sel = ""
	var p := _sheet_panel()
	var v := LT.vbox(16)
	p.add_child(v)
	var sub := "Pick one, or skip."
	if shared:
		var by := str(offer.get("by"))
		var proposed = offer.get("proposed")
		if proposed != null:
			sub = "Waiting for %s to agree..." % _partner_name()
		elif by == client.player_id:
			sub = "Pick one to propose to %s." % _partner_name()
		else:
			sub = "%s opened these. Either of you can propose one." % _name(by)
	var title := LT.deck_name(deck) + (" - together" if shared and deck != "together" else "")
	var head := _sheet_title(LT.DECKS[deck][1], LT.deck_color(deck), title, sub)
	v.add_child(head)
	if shared:
		var hide := LT.ghost_button("Later", LT.INK, 64, 24)
		hide.custom_minimum_size.x = 120
		hide.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hide.pressed.connect(func() -> void:
			_shared_hidden = _shared_key(offer)
			_render())
		head.add_child(hide)

	var proposed_id := str(offer.get("proposed")) if offer.get("proposed") != null else ""
	for c in cards:
		var id := str(c.get("id"))
		var is_sel := id == (proposed_id if proposed_id != "" else _sel)
		var lc := LifeCard.create(c, is_sel)
		if proposed_id == "":
			lc.tapped.connect(func() -> void:
				if not c.get("ok", true):
					_show_toast(str(c.get("why", "Can't take this now")))
					return
				_sel = "" if _sel == id else id
				_render_overlay())
		elif id != proposed_id:
			lc.modulate.a = 0.4
		v.add_child(lc)

	var row := LT.hbox(12)
	v.add_child(row)
	if proposed_id != "":
		var back := LT.ghost_button("Take it back")
		back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		back.pressed.connect(func() -> void: _send({"type": "answer", "yes": false}))
		row.add_child(back)
		return p
	var skip := LT.ghost_button("Skip", LT.INK, 100, 32)
	skip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skip.pressed.connect(func() -> void: _send({"type": "skipShared" if shared else "skip"}))
	row.add_child(skip)
	var go_text := ("Propose" if shared else "Take it") if _sel != "" else "Pick a card"
	var go := LT.button(go_text, LT.deck_color(deck))
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.disabled = _sel == ""
	go.pressed.connect(func() -> void:
		if _sel == "switch":
			_ask_new_profession()
			return
		_send({"type": "propose" if shared else "take", "card": _sel}))
	row.add_child(go)
	return p


func _ask_new_profession() -> void:
	if not OS.has_feature("web"):
		_show_toast("Text input works in the web version")
		return
	var text: String = await client.ask_text("Your new profession")
	if text != "":
		_send({"type": "take", "card": "switch", "text": text})


func _proposal_sheet(o: Dictionary) -> Control:
	var deck := str(o.get("deck"))
	var p := _sheet_panel()
	var v := LT.vbox(18)
	p.add_child(v)
	var who := _name(str(o.get("proposedBy")))
	v.add_child(_sheet_title("heart", LT.ACCENT, "%s proposes" % who, "A decision for both of you."))
	for c in o.get("cards", []):
		if str(c.get("id")) == str(o.get("proposed")):
			v.add_child(LifeCard.create(c, true))
	var hint := LT.wrap(LT.label("Agreeing spends shared time and money. Saying no is fine - the other cards stay open.", 24, LT.MUTED))
	v.add_child(hint)
	var row := LT.hbox(12)
	v.add_child(row)
	var no := LT.ghost_button("Rather not", LT.BAD)
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	no.pressed.connect(func() -> void: _send({"type": "answer", "yes": false}))
	row.add_child(no)
	var yes := LT.button("Agree", LT.deck_color(deck))
	yes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	yes.size_flags_stretch_ratio = 1.6
	yes.pressed.connect(func() -> void: _send({"type": "answer", "yes": true}))
	row.add_child(yes)
	return p


func _report_sheet(report: Dictionary) -> Control:
	var p := _sheet_panel()
	var v := LT.vbox(14)
	p.add_child(v)
	var lines: Array = report.get("lines", [])
	var first := int(lines[0].get("p", 1)) if not lines.is_empty() else 1
	var cur := int(view.get("period", 1))
	var is_start := int(report.get("seq", 0)) == 1
	v.add_child(_sheet_title("book", LT.ACCENT, str(report.get("title", "")), "" if is_start else "What happened at the end of the period"))

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = mini(860, 78 * lines.size() + 130)
	v.add_child(scroll)
	var list := LT.vbox(10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var banner_done := false
	for line in lines:
		var lp := int(line.get("p", 1))
		if not banner_done and (lp != first or is_start) and str(view.get("phase")) == "play":
			banner_done = true
			list.add_child(_chapter_banner(cur))
		list.add_child(_note_row(line))
	var ok := LT.button("Continue" if str(view.get("phase")) == "play" else "See your life story")
	var key := _report_key(report)
	ok.pressed.connect(func() -> void:
		_report_seen = key
		var cfg := ConfigFile.new()
		cfg.set_value("seen", "report", key)
		cfg.save(_SEEN_PATH)
		_render())
	v.add_child(ok)
	return p


func _chapter_banner(per: int) -> Control:
	var b := LT.panel(LT.ACCENT, 22, 18, false)
	var h := LT.hbox(14)
	b.add_child(h)
	var t := LT.vbox(0)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(t)
	t.add_child(LT.label("NEW CHAPTER", 22, Color(1, 1, 1, 0.8), true))
	t.add_child(LT.label("%d - %d" % [int(view.get("yearFrom", 0)), int(view.get("yearTo", 0))], 32, Color.WHITE, true))
	t.add_child(LT.fit(LT.label("Period %d of %d  -  you %d, %s %d" % [per, int(view.get("periods", 8)), int(_me().get("age", 0)), _partner_name(), int(_partner().get("age", 0))], 22, Color(1, 1, 1, 0.85))))
	h.add_child(LtIcon.make("heart", Color(1, 1, 1, 0.9), 44))
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 4)
	m.add_child(b)
	return m


func _note_row(line: Dictionary) -> Control:
	var tone := str(line.get("tone", ""))
	var col := LT.GOOD if tone == "good" else (LT.BAD if tone == "bad" else LT.MUTED)
	var h := LT.hbox(14)
	var dot := LtIcon.make("heart" if tone == "good" else ("cross" if tone == "bad" else "clock"), col, 26)
	dot.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 6)
	m.add_child(dot)
	h.add_child(m)
	h.add_child(LT.wrap(LT.label(str(line.get("t", "")), 28, LT.INK)))
	return h


func _story_sheet() -> Control:
	var p := _sheet_panel()
	var v := LT.vbox(16)
	p.add_child(v)
	var head := _sheet_title("book", LT.ACCENT, "Your story", "Keepsakes, memories and the diary")
	var close := LT.ghost_button("Close", LT.INK, 70, 26)
	close.custom_minimum_size.x = 130
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func() -> void:
		_story_open = false
		_render_overlay())
	head.add_child(close)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	scroll.add_child(_story_body(true))
	return p


func _story_body(with_diary: bool) -> Control:
	var body := LT.vbox(14)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var me_col := LT.ME
	var partner_col := LT.PARTNER
	var legend := LT.flow(8)
	legend.add_child(LT.chip("heart", LT.CLOSE, "Together", Color(LT.CLOSE, 0.12), LT.INK, 22))
	legend.add_child(LT.chip("person", me_col, "You", Color(me_col, 0.12), LT.INK, 22))
	legend.add_child(LT.chip("person", partner_col, _partner_name(), Color(partner_col, 0.12), LT.INK, 22))
	body.add_child(legend)

	# One row per life period: ages on the left, everything remembered on the right.
	var rows := {}
	var ps: Dictionary = view.get("players", {})
	var add := func(item: Dictionary, icon: String, col: Color) -> void:
		var per := clampi(int(item.get("p", 1)), 1, int(view.get("periods", 8)))
		if not rows.has(per):
			rows[per] = []
		rows[per].append([icon, col, str(item.get("t", ""))])
	for it in view.get("keepsakes", []):
		add.call(it, "heart", LT.CLOSE)
	if ps.has(client.player_id):
		for it in ps[client.player_id].get("memories", []):
			add.call(it, "person", me_col)
	if ps.has(_partner_id()):
		for it in ps[_partner_id()].get("memories", []):
			add.call(it, "person", partner_col)

	var line := LT.panel(LT.SURFACE, 24, 20, false)
	var lv := LT.vbox(0)
	line.add_child(lv)
	var timeline: Array = view.get("timeline", [])
	var cur := int(view.get("period", 1))
	var last := cur if str(view.get("phase")) != "over" else timeline.size()
	for per in range(1, mini(last, timeline.size()) + 1):
		var tp: Dictionary = timeline[per - 1]
		var tages: Dictionary = tp.get("ages", {})
		var r := LT.hbox(16)
		var left := LT.vbox(0)
		left.custom_minimum_size.x = 150
		left.add_child(LT.label("%d-%d" % [int(tp.get("from", 0)), int(tp.get("to", 0)) % 100], 26, LT.INK, true))
		left.add_child(LT.label("ages %d / %d" % [int(tages.get(client.player_id, 0)), int(tages.get(_partner_id(), 0))], 20, LT.MUTED))
		r.add_child(left)
		var f := LT.flow(8)
		f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var items: Array = rows.get(per, [])
		if items.is_empty():
			f.add_child(LT.label("now" if per == cur and str(view.get("phase")) != "over" else "-", 24, LT.MUTED))
		for it in items:
			f.add_child(LT.chip(it[0], it[1], it[2], Color(it[1], 0.1), LT.INK, 22))
		r.add_child(f)
		lv.add_child(r)
		if per < last:
			var sep := ColorRect.new()
			sep.color = LT.LINE
			sep.custom_minimum_size.y = 2
			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_top", 12)
			m.add_theme_constant_override("margin_bottom", 12)
			m.add_child(sep)
			lv.add_child(m)
	body.add_child(line)

	if with_diary:
		var entries: Array = view.get("log", [])
		var d := LT.panel(LT.SURFACE, 24, 20, false)
		var dv := LT.vbox(10)
		d.add_child(dv)
		dv.add_child(LT.label("Diary", 32, LT.INK, true))
		for i in range(entries.size() - 1, -1, -1):
			dv.add_child(_note_row(entries[i]))
		if entries.is_empty():
			dv.add_child(LT.label("Nothing yet.", 26, LT.MUTED))
		body.add_child(d)
	return body


const HELP := [
	["heart", "Goal", "Live together until you are both 65. At the end you get three results: how stable your shared life was, how close you stayed, and how much of each one's secret life vision came true."],
	["clock", "Time", "Life moves in 5-year periods on one shared calendar. Each period you each have 4 personal time, plus 8 shared time. Every card costs 1-4 time."],
	["career", "Your decks", "Career, skills, hobby and travel: tap one to see the cards, take one or skip. Each personal deck once per period."],
	["star", "Career", "Learn skills in three branches (profession, people, business) to unlock promotions, your own business or an easier switch to a new profession. You retire at 65 on half pay, and keep playing."],
	["home", "Together decks", "Home, family, trips and a hobby for two, each deck twice per period. One of you proposes a card, the other agrees or says no - saying no costs nothing."],
	["coin", "Money", "Salaries and pensions go into one purse at the start of each period. Living costs, rent and kids cost money every year. Debt costs interest and stability."],
	["energy", "Energy", "You rest +2 each period. Stressful jobs and kids drain it, hobbies refill it. At 0 you burn out (-1 stability)."],
	["shield", "Stability", "Grows with a home, kids, shared hobbies and closeness 7+. Drops when you drift apart, burn out or go into debt."],
	["book", "Surprises", "Two unexpected events every period: one at the start, one at the end."],
]


func _help_sheet() -> Control:
	var p := _sheet_panel()
	var v := LT.vbox(16)
	p.add_child(v)
	var head := _sheet_title("book", LT.ACCENT, "How to play", "Co-op: you win or lose together")
	var close := LT.ghost_button("Close", LT.INK, 70, 26)
	close.custom_minimum_size.x = 130
	close.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func() -> void:
		_help_open = false
		_render_overlay())
	head.add_child(close)
	v.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var list := LT.vbox(12)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var cols := [LT.CLOSE, LT.TIME, LT.deck_color("career"), Color("f59f00"), LT.deck_color("home"), LT.MONEY, LT.ENERGY, LT.STABLE, LT.ACCENT]
	for i in HELP.size():
		var item: Array = HELP[i]
		var row := LT.panel(LT.SURFACE, 22, 18, false)
		var h := LT.hbox(16)
		row.add_child(h)
		var ic := LifeCard.badge(item[0], cols[i], 56)
		ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		h.add_child(ic)
		var tv := LT.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_child(LT.label(item[1], 30, LT.INK, true))
		tv.add_child(LT.wrap(LT.label(item[2], 26, LT.MUTED)))
		h.add_child(tv)
		list.add_child(row)
	return p


# --- Final ----------------------------------------------------------------------

func _build_final() -> Control:
	var root := LT.vbox(14)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var v := LT.vbox(18)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var fin: Dictionary = view.get("final", {}) if view.get("final") is Dictionary else {}
	v.add_child(LT.spacer(10))
	v.add_child(_hearts_art(150))
	var age := LT.label("Both retired in %d" % int(view.get("yearTo", 0)), 30, LT.ACCENT, true)
	age.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(age)
	var t := LT.wrap(LT.label("Your life together", 54, LT.INK, true))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var stab: Dictionary = fin.get("stability", {})
	var clo: Dictionary = fin.get("closeness", {})
	v.add_child(_result_card("shield", LT.STABLE, "Stability of your shared life", "%d points" % int(stab.get("points", 0)), str(stab.get("title", "")), str(stab.get("text", ""))))
	v.add_child(_result_card("heart", LT.CLOSE, "Closeness", "%d%%" % int(clo.get("pct", 0)), str(clo.get("title", "")), str(clo.get("text", "")) + " (average closeness over all periods)"))
	var visions: Dictionary = fin.get("visions", {})
	for pid in [client.player_id, _partner_id()]:
		if visions.has(pid):
			v.add_child(_vision_card(pid, visions[pid]))
	v.add_child(_story_body(false))

	var again := LT.button("Live another life")
	again.pressed.connect(func() -> void: _send({"type": "restart"}))
	root.add_child(again)
	return root


func _result_card(icon: String, col: Color, title: String, value: String, verdict: String, text: String) -> Control:
	var p := LT.panel(LT.SURFACE, 28, 20)
	var h := LT.hbox(16)
	p.add_child(h)
	h.add_child(LifeCard.badge(icon, col, 64))
	var tv := LT.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(LT.wrap(LT.label(title, 24, LT.MUTED, true)))
	tv.add_child(LT.wrap(LT.label(verdict, 34, LT.INK, true)))
	tv.add_child(LT.wrap(LT.label(text, 22, LT.MUTED)))
	h.add_child(tv)
	var n := LT.label(value, 36, col, true)
	n.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	h.add_child(n)
	return p


func _vision_card(pid: String, vis: Dictionary) -> Control:
	var mine := pid == client.player_id
	var col := LT.ME if mine else LT.PARTNER
	var p := LT.panel(LT.SURFACE, 28, 20)
	var v := LT.vbox(10)
	p.add_child(v)
	var h := LT.hbox(16)
	h.add_child(LifeCard.badge("person", col, 56))
	var tv := LT.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(LT.label("Your life vision" if mine else "%s's life vision" % _partner_name(), 30, LT.INK, true))
	var amb := str(view.get("players", {}).get(pid, {}).get("ambition", ""))
	tv.add_child(LT.wrap(LT.label("Secret until now" + ((" - ambition: " + amb) if amb != "" else ""), 22, LT.MUTED)))
	h.add_child(tv)
	h.add_child(LT.label("%d%%" % int(vis.get("pct", 0)), 44, col, true))
	v.add_child(h)
	for part in vis.get("parts", []):
		var row := LT.hbox(10)
		var n := LT.wrap(LT.label("%s  (%d%% important)" % [part.get("name"), int(part.get("weight", 0))], 24, LT.INK))
		n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(n)
		var got := int(part.get("got", 0))
		var b := LT.bar(roundi(got / 10.0), 10, col, 14)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.size_flags_horizontal = Control.SIZE_SHRINK_END
		b.custom_minimum_size.x = 170
		row.add_child(b)
		var gl := LT.label("%d%%" % got, 24, LT.INK, true)
		gl.custom_minimum_size.x = 76
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(gl)
		v.add_child(row)
	var hint := LT.wrap(LT.label("Each line: how important it was, and how much of it came true.", 20, LT.MUTED))
	v.add_child(hint)
	return p


# --- Shell ----------------------------------------------------------------------

func _build_shell() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = LT.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var deco := Control.new()
	deco.set_anchors_preset(Control.PRESET_FULL_RECT)
	deco.mouse_filter = Control.MOUSE_FILTER_IGNORE
	deco.draw.connect(func() -> void:
		var w := deco.size.x
		var hh := deco.size.y
		deco.draw_circle(Vector2(w * 1.02, hh * 0.08), w * 0.42, Color(LT.ACCENT, 0.07), true, -1.0, true)
		deco.draw_circle(Vector2(-w * 0.1, hh * 0.55), w * 0.38, Color(LT.MONEY, 0.07), true, -1.0, true)
		deco.draw_circle(Vector2(w * 0.9, hh * 1.0), w * 0.5, Color(LT.STABLE, 0.06), true, -1.0, true))
	deco.resized.connect(deco.queue_redraw)
	add_child(deco)

	# Menu
	_menu = MarginContainer.new()
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		_menu.add_theme_constant_override("margin_" + side, 48)
	_menu.add_theme_constant_override("margin_top", 60)
	_menu.add_theme_constant_override("margin_bottom", 60)
	add_child(_menu)
	var mv := LT.vbox(26)
	_menu.add_child(mv)
	mv.add_child(LT.spacer(0, true))
	mv.add_child(_hearts_art(300))
	var title := LT.label("Life Together", 76, LT.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(title)
	var sub := LT.wrap(LT.label("A life for two, all the way to 65.\nEach of you plays on your own phone.", 30, LT.MUTED))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(sub)
	_menu_note = LT.wrap(LT.label("", 28, LT.BAD))
	_menu_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_menu_note)
	mv.add_child(LT.spacer(0, true))
	var ng := LT.button("New game")
	ng.pressed.connect(_on_new_game)
	mv.add_child(ng)
	var jn := LT.ghost_button("Join with a code")
	jn.pressed.connect(_on_join)
	mv.add_child(jn)
	_rejoin_btn = LT.ghost_button("Rejoin")
	_rejoin_btn.pressed.connect(_on_rejoin)
	mv.add_child(_rejoin_btn)
	var share := LT.ghost_button("Share this game")
	Share.attach(share, "Life Together")
	mv.add_child(share)

	# Game screen
	_screen = MarginContainer.new()
	_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		_screen.add_theme_constant_override("margin_" + side, 22)
	_screen.add_theme_constant_override("margin_top", 26)
	_screen.add_theme_constant_override("margin_bottom", 22)
	_screen.visible = false
	add_child(_screen)

	_overlay = Control.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	add_child(_overlay)

	_warning = LT.label("Can't reach the server - retrying...", 26, Color.WHITE, true)
	_warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning.set_anchors_preset(Control.PRESET_TOP_WIDE)
	var wsb := LT.box(LT.BAD, 0, 10)
	_warning.add_theme_stylebox_override("normal", wsb)
	_warning.visible = false
	add_child(_warning)

	_toast = LT.panel(LT.INK, 30, 22, true)
	_toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_toast.anchor_left = 0.08
	_toast.anchor_right = 0.92
	_toast.offset_left = 0
	_toast.offset_right = 0
	_toast.offset_top = -260
	_toast.offset_bottom = -170
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast_label = LT.wrap(LT.label("", 28, Color.WHITE))
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_child(_toast_label)
	add_child(_toast)


func _show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_left = 3.0
	_toast.visible = true
	_toast.modulate.a = 1.0


## Little drawing for the title screens: a house with two hearts.
func _hearts_art(px: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(px, px * 0.8)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var house := LtIcon.make("home", LT.deck_color("home"), px * 0.72)
	house.position = Vector2(px * 0.14, px * 0.04)
	house.size = Vector2(px * 0.72, px * 0.72)
	c.add_child(house)
	var h1 := LtIcon.make("heart", LT.CLOSE, px * 0.26)
	h1.position = Vector2(px * 0.0, px * 0.5)
	h1.size = Vector2(px * 0.26, px * 0.26)
	h1.rotation = -0.25
	c.add_child(h1)
	var h2 := LtIcon.make("heart", LT.ACCENT.lightened(0.2), px * 0.2)
	h2.position = Vector2(px * 0.8, px * 0.46)
	h2.size = Vector2(px * 0.2, px * 0.2)
	h2.rotation = 0.25
	c.add_child(h2)
	return c


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 30
	t.set_color("font_color", "Label", LT.INK)
	# Thin scrollbars that don't fight the touch scrolling.
	var grab := LT.box(Color(0, 0, 0, 0.18), 4, 0)
	grab.content_margin_left = 4
	grab.content_margin_right = 4
	var empty := StyleBoxEmpty.new()
	for part in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(part, "VScrollBar", grab)
	t.set_stylebox("scroll", "VScrollBar", empty)
	t.set_stylebox("scroll_focus", "VScrollBar", empty)
	return t
