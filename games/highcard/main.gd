extends Control

## High Card – multiplayer test game. Everyone gets one hidden card, reveals it,
## highest rank wins. The rules run on the server: server/src/games/highcard.ts.
## The whole UI is built in code.

const Share = preload("res://share/share.gd")

var client: RoomClient

var _menu: VBoxContainer
var _menu_note: Label
var _rejoin_btn: Button
var _code_edit: LineEdit
var _game: VBoxContainer
var _room_label: Label
var _status: Label
var _warning: Label
var _table: VBoxContainer
var _my_card: CardView
var _action_btn: Button
var _toast: Label
var _toast_left := 0.0
var _action := ""  # what the big button does right now: "deal" / "reveal" / ""


func _ready() -> void:
	client = RoomClient.new()
	client.game_id = "highcard"
	add_child(client)
	client.joined.connect(_on_joined)
	client.state_changed.connect(_on_state)
	client.error_received.connect(_on_error)
	client.online_changed.connect(func(_is_online: bool) -> void: _update_room_label())

	theme = _make_theme()
	_build_ui()

	var code := client.room_from_link()
	if code != "":
		_show_game("Joining room %s..." % code)
		await client.ensure_name()
		client.join_room(code)
	else:
		_show_menu("")


func _process(delta: float) -> void:
	_warning.visible = _game.visible and not client.online and client.trying_for > 4.0
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left, 0.0, 1.0)


# --- Buttons ------------------------------------------------------------------

func _on_new_game() -> void:
	await client.ensure_name()
	client.create_room()
	_show_game("Creating room...")


func _on_join() -> void:
	var code := _code_edit.text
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
	_show_game("Joining room %s..." % code)


func _on_rejoin() -> void:
	client.join_room(client.room)
	_show_game("Joining room %s..." % client.room)


func _on_invite() -> void:
	match client.share_invite():
		"copied":
			_show_toast("Invite link copied")
		"":
			_show_toast("Room code: %s" % client.room)


func _on_action() -> void:
	if _action != "":
		client.send_action({"type": _action})


# --- Server events ------------------------------------------------------------

func _on_joined(_room: String) -> void:
	_update_room_label()


func _on_error(message: String, fatal: bool) -> void:
	if fatal:
		_show_menu(message)
	else:
		_show_toast(message)


func _on_state(view: Dictionary, players: Array) -> void:
	_show_game("")
	var phase := str(view.get("phase", "lobby"))
	var table: Dictionary = view.get("table", {})
	var winners: Array = view.get("winners", [])

	for child in _table.get_children():
		child.queue_free()
	for p in players:
		var id := str(p.get("id"))
		var info: Dictionary = table.get(id, {})
		_table.add_child(_player_row(p, info, id in winners))

	var my_card = view.get("myCard")
	_my_card.visible = my_card != null
	_my_card.card = my_card
	_my_card.highlight = client.player_id in winners

	var enough := players.size() >= 2
	match phase:
		"lobby":
			_status.text = "Invite friends, then deal." if not enough else "Ready! Anyone can deal."
			_set_action("deal", "Deal", enough)
		"playing":
			var me: Dictionary = table.get(client.player_id, {})
			_status.text = "Round %d - reveal when ready" % int(view.get("round", 0))
			if me.get("inRound", false) and not me.get("revealed", false):
				_set_action("reveal", "Reveal my card", true)
			elif me.get("inRound", false):
				_set_action("", "Waiting for the others...", false)
			else:
				_set_action("", "You're in the next round", false)
		"done":
			var names := PackedStringArray()
			for id in winners:
				names.append("You" if client.is_me(str(id)) else client.name_of(str(id)))
			var plural := names.size() > 1 or (names.size() == 1 and names[0] == "You")
			_status.text = "%s %s!" % [" & ".join(names), "win" if plural else "wins"]
			_set_action("deal", "Deal again", enough)


# --- UI -----------------------------------------------------------------------

func _player_row(p: Dictionary, info: Dictionary, winner: bool) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var label := Label.new()
	var text := str(p.get("name", "?"))
	if client.is_me(str(p.get("id"))):
		text += " (you)"
	if not p.get("online", false):
		text += " - offline"
	label.text = text
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if winner:
		label.add_theme_color_override("font_color", Color("f2c14e"))
	elif not p.get("online", false):
		label.modulate.a = 0.5
	row.add_child(label)

	if info.get("inRound", false):
		var mini := CardView.new()
		mini.custom_minimum_size = Vector2(64, 90)
		mini.card = info.get("card")
		mini.face_up = info.get("revealed", false)
		mini.highlight = winner
		row.add_child(mini)
	else:
		var waiting := Label.new()
		waiting.text = "-"
		waiting.custom_minimum_size = Vector2(64, 90)
		waiting.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		waiting.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(waiting)
	return row


func _set_action(action: String, text: String, enabled: bool) -> void:
	_action = action if enabled else ""
	_action_btn.text = text
	_action_btn.disabled = not enabled


func _show_menu(note: String) -> void:
	_menu.visible = true
	_game.visible = false
	_menu_note.text = note
	_rejoin_btn.visible = client.room != ""
	_rejoin_btn.text = "Rejoin room %s" % client.room


func _show_game(status: String) -> void:
	_menu.visible = false
	_game.visible = true
	if status != "":
		_status.text = status
		_set_action("", "...", false)
	_update_room_label()


func _update_room_label() -> void:
	if client.room == "":
		_room_label.text = ""
	else:
		_room_label.text = "Room %s%s" % [client.room, "" if client.online else "  (reconnecting...)"]


func _show_toast(text: String) -> void:
	_toast.text = text
	_toast_left = 3.0
	_toast.modulate.a = 1.0


func _build_ui() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color("1d5a3a")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)

	# Menu
	_menu = VBoxContainer.new()
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	_menu.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_menu.add_theme_constant_override("separation", 30)
	root.add_child(_menu)
	var title := Label.new()
	title.text = "High Card"
	title.add_theme_font_size_override("font_size", 84)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu.add_child(title)
	_menu_note = Label.new()
	_menu_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu.add_child(_menu_note)
	_menu.add_child(_button("New game", _on_new_game))
	_code_edit = LineEdit.new()
	_code_edit.placeholder_text = "Room code"
	_code_edit.max_length = 4
	_code_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_code_edit.visible = not OS.has_feature("web")  # on phones the browser prompt is used
	_menu.add_child(_code_edit)
	_menu.add_child(_button("Join with code", _on_join))
	_rejoin_btn = _button("Rejoin", _on_rejoin)
	_menu.add_child(_rejoin_btn)
	var share := Button.new()
	share.text = "Share game"
	share.custom_minimum_size = Vector2(0, 110)
	Share.attach(share, "High Card")
	_menu.add_child(share)

	# Game
	_game = VBoxContainer.new()
	_game.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_game.add_theme_constant_override("separation", 24)
	root.add_child(_game)
	var top := HBoxContainer.new()
	_game.add_child(top)
	_room_label = Label.new()
	_room_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_room_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(_room_label)
	var invite := _button("Invite", _on_invite)
	invite.custom_minimum_size = Vector2(200, 90)
	top.add_child(invite)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 44)
	_game.add_child(_status)
	_warning = Label.new()
	_warning.text = "Can't reach the server - retrying..."
	_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_warning.add_theme_color_override("font_color", Color("ffb4a8"))
	_warning.visible = false
	_game.add_child(_warning)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_game.add_child(scroll)
	_table = VBoxContainer.new()
	_table.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_table.add_theme_constant_override("separation", 12)
	scroll.add_child(_table)
	_my_card = CardView.new()
	_my_card.custom_minimum_size = Vector2(220, 308)
	_my_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_my_card.visible = false
	_game.add_child(_my_card)
	_action_btn = _button("...", _on_action)
	_action_btn.custom_minimum_size.y = 130
	_game.add_child(_action_btn)

	_toast = Label.new()
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	root.add_child(_toast)


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 110)
	b.pressed.connect(callback)
	return b


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 38
	var states := {"normal": Color("f2c14e"), "hover": Color("f5cd6a"), "pressed": Color("d9a730"),
			"disabled": Color(1, 1, 1, 0.2), "focus": Color(0, 0, 0, 0)}
	for state in states:
		var sb := StyleBoxFlat.new()
		sb.bg_color = states[state]
		sb.set_corner_radius_all(20)
		sb.set_content_margin_all(16)
		if state == "focus":
			sb.draw_center = false
		t.set_stylebox(state, "Button", sb)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", Color("1b1b1b"))
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.7))
	var edit := StyleBoxFlat.new()
	edit.bg_color = Color(1, 1, 1, 0.9)
	edit.set_corner_radius_all(16)
	edit.set_content_margin_all(16)
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_color("font_color", "LineEdit", Color("1b1b1b"))
	return t
