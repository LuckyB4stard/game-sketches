extends Control

## Big Rig Rally - a party of short trucking mini-games. Play online (each
## driver on their own phone, rules on the server: server/src/games/big-rig.ts)
## or offline against bots (local_room.gd, same rules). The mini-games run on
## the phone (minigames/), and only the score goes to the room.
## Every screen is rebuilt in code from the latest view.

const Share = preload("res://share/share.gd")
const Style = preload("res://ui/style.gd")
const Draw = preload("res://ui/draw.gd")
const Art = preload("res://ui/art.gd")
const Data = preload("res://data.gd")
const LocalRoom = preload("res://local_room.gd")

const MINIGAMES := {
	"cb": preload("res://minigames/mg_cb.gd"),
	"scale": preload("res://minigames/mg_scale.gd"),
	"dispatch": preload("res://minigames/mg_dispatch.gd"),
	"highway": preload("res://minigames/mg_highway.gd"),
	"brakes": preload("res://minigames/mg_brakes.gd"),
	"hours": preload("res://minigames/mg_hours.gd"),
	"rulebull": preload("res://minigames/mg_rulebull.gd"),
}
const LEVEL_NAMES := {"easy": "Rookie", "normal": "Pro", "hard": "Legend"}

var client: RoomClient
var net: Node = null  # client (online) or a LocalRoom (offline)
var offline := false

var _view: Dictionary = {}
var _players: Array = []
var _screen := ""
var _screen_key := ""
var _content: VBoxContainer
var _margin: MarginContainer
var _minigame: Control = null
var _playing_key := ""
var _sent_key := ""
var _wait_t := 0.0
var _skip_btn: Button
var _warning: Label
var _toast: Label
var _toast_left := 0.0
var _anim_t := 0.0
var _menu_note := ""
var _last_room := ""


func _ready() -> void:
	theme = Style.theme()
	client = RoomClient.new()
	client.game_id = "big-rig"
	add_child(client)
	client.state_changed.connect(_on_state.bind(client))
	client.error_received.connect(_on_error.bind(client))
	client.online_changed.connect(func(_on: bool) -> void: _refresh_header())

	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		_margin.add_theme_constant_override("margin_" + side, 36)
	_margin.add_theme_constant_override("margin_top", 30)
	_margin.add_theme_constant_override("margin_bottom", 36)
	add_child(_margin)
	_content = VBoxContainer.new()
	_content.add_theme_constant_override("separation", 22)
	_margin.add_child(_content)

	_toast = Style.label("", 32, Style.WHITE, true)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_stylebox_override("normal", Style.panel_box(Color(0, 0, 0, 0.8), 20, 18))
	_toast.anchor_left = 0.0
	_toast.anchor_right = 1.0
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_left = 40
	_toast.offset_right = -40
	_toast.offset_top = -260
	_toast.offset_bottom = -170
	_toast.modulate.a = 0.0
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.z_index = 10
	add_child(_toast)

	var code := client.room_from_link()
	if code != "":
		offline = false
		net = client
		_show_message("Joining room %s..." % code)
		await client.ensure_name()
		client.join_room(code)
	else:
		_show_menu()


func _process(delta: float) -> void:
	_anim_t += delta
	_wait_t += delta
	if _toast_left > 0.0:
		_toast_left -= delta
		_toast.modulate.a = clampf(_toast_left * 2.0, 0.0, 1.0)
	if _warning != null and is_instance_valid(_warning):
		_warning.visible = not offline and net != null and not client.online and client.trying_for > 4.0
	if _skip_btn != null and is_instance_valid(_skip_btn):
		_skip_btn.visible = not offline and _wait_t > 15.0
	queue_redraw()


func _draw() -> void:
	Draw.background(self, size)
	# faint highway lines along the edges
	var off := fmod(_anim_t * 60.0, 90.0)
	var y := -90.0 + off
	while y < size.y:
		draw_rect(Rect2(10, y, 6, 44), Color(1, 1, 1, 0.05))
		draw_rect(Rect2(size.x - 16, y, 6, 44), Color(1, 1, 1, 0.05))
		y += 90.0


# --- Modes ------------------------------------------------------------------------

func _start_offline() -> void:
	_leave_mode()
	offline = true
	var who := client.player_name if client.player_name != "" else "You"
	var local := LocalRoom.new(who)
	add_child(local)
	local.state_changed.connect(_on_state.bind(local))
	local.error_received.connect(_on_error.bind(local))
	net = local
	local.send_action({"type": "addBot", "level": "normal"})


func _start_online(code: String) -> void:
	_leave_mode()
	offline = false
	net = client
	await client.ensure_name()
	if code == "":
		client.create_room()
		_show_message("Opening a room...")
	else:
		client.join_room(code)
		_show_message("Joining room %s..." % code)


func _leave_mode() -> void:
	_abort_minigame()
	if offline and net != null:
		net.queue_free()
	elif net == client and client.room != "":
		_last_room = client.room
		client.leave_room()
	net = null
	offline = false
	_view = {}
	_playing_key = ""
	_sent_key = ""


func _act(action: Dictionary) -> void:
	if net != null:
		net.send_action(action)


func _my_id() -> String:
	return "me" if offline else client.player_id


# --- Server / local events ------------------------------------------------------------

func _on_error(message: String, fatal: bool, source: Node) -> void:
	if source != net:
		return
	if fatal:
		_leave_mode()
		_last_room = ""
		_menu_note = message
		_show_menu()
	else:
		_show_toast(message)


func _on_state(view: Dictionary, players: Array, source: Node) -> void:
	if net == null or source != net:
		return  # a stale message from the other mode
	_view = view
	_players = players
	var phase := str(view.get("phase", "lobby"))
	var key := "%d:%d" % [int(view.get("match", 0)), int(view.get("round", 0))]
	match phase:
		"lobby":
			_abort_minigame()
			_show_lobby()
		"play":
			if _playing_key == key:
				return  # keep playing; others finishing doesn't interrupt
			_abort_minigame()
			var done: Array = view.get("done", [])
			if not view.get("inMatch", false):
				_show_waiting("Match in progress. You'll drive in the next one.")
			elif done.has(_my_id()) or _sent_key == key:
				_show_waiting("Nice driving! Waiting for the others...")
			elif not (_screen == "intro" and _screen_key == key):
				_show_intro(key)
		"results":
			_abort_minigame()
			_show_results()
		"final":
			_abort_minigame()
			_show_final()


func _on_minigame_finished(points: int) -> void:
	var key := _playing_key
	_sent_key = key
	_abort_minigame()
	_act({"type": "score", "round": int(_view.get("round", 0)), "match": int(_view.get("match", 0)), "points": points})
	if not offline:
		_show_waiting("Nice driving! Waiting for the others...")


func _abort_minigame() -> void:
	if _minigame != null and is_instance_valid(_minigame):
		_minigame.queue_free()
	_minigame = null
	_playing_key = ""
	_margin.visible = true


# --- Drivers -------------------------------------------------------------------------

## Everyone at the table: humans (join order), then bots. Each gets a colour.
func _drivers() -> Array:
	var out: Array = []
	var totals: Dictionary = _view.get("totals", {})
	for p in _players:
		var id := str(p.get("id"))
		out.append({"id": id, "name": str(p.get("name", "?")), "bot": false, "online": p.get("online", true),
				"level": "", "total": int(totals.get(id, 0))})
	for b in _view.get("bots", []):
		var id := str(b.get("id"))
		out.append({"id": id, "name": str(b.get("name", "Bot")), "bot": true, "online": true,
				"level": str(b.get("level", "normal")), "total": int(totals.get(id, 0))})
	for i in out.size():
		out[i]["color"] = Style.driver_color(i)
	return out


func _in_match(drivers: Array) -> Array:
	var roster: Array = _view.get("roster", [])
	return drivers.filter(func(d: Dictionary) -> bool: return d["bot"] or roster.has(d["id"]))


func _my_color() -> Color:
	for d in _drivers():
		if d["id"] == _my_id():
			return d["color"]
	return Style.AMBER


# --- Screens ---------------------------------------------------------------------------

func _clear(screen: String, key := "") -> void:
	_screen = screen
	_screen_key = key
	_skip_btn = null
	_warning = null
	for c in _content.get_children():
		c.queue_free()
	_margin.visible = true


func _header(show_room := true) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_content.add_child(row)
	var title := Style.label("BIG RIG RALLY", 34, Style.AMBER, true)
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(title)
	if show_room and not offline and client.room != "":
		var room := Style.label("ROOM %s" % client.room, 26, Style.MUTED, true)
		room.name = "RoomLabel"
		room.autowrap_mode = TextServer.AUTOWRAP_OFF
		room.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(room)
		var inv := Style.button("Invite", _on_invite, "FlatButton", 80)
		inv.custom_minimum_size.x = 150
		row.add_child(inv)
	elif offline:
		var tag := Style.label("VS BOTS", 26, Style.MUTED, true)
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(tag)
	_warning = Style.label("Can't reach the server - retrying...", 28, Color("ffb4a8"))
	_warning.visible = false
	_content.add_child(_warning)


func _refresh_header() -> void:
	var lbl := _content.find_child("RoomLabel", true, false) as Label
	if lbl != null:
		lbl.text = "ROOM %s%s" % [client.room, "" if client.online else " ..."]


func _spacer() -> Control:
	var c := Control.new()
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(c)
	return c


func _art(height: float, painter: Callable) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, height)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func() -> void: painter.call(c))
	var redraw := func() -> void:
		if is_instance_valid(c):
			c.queue_redraw()
	get_tree().process_frame.connect(redraw)
	c.tree_exiting.connect(func() -> void: get_tree().process_frame.disconnect(redraw))
	return c


func _show_message(text: String) -> void:
	_clear("message")
	_header()
	_spacer()
	var l := Style.label(text, 40, Style.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(l)
	_spacer()
	_content.add_child(Style.button("Back to menu", _back_to_menu, "FlatButton", 100))


# Menu -----------------------------------------------------------------------------

func _show_menu() -> void:
	_clear("menu")
	var art := _art(520, func(c: Control) -> void: Art.title(c, _anim_t))
	_margin.add_theme_constant_override("margin_top", 30)
	_content.add_child(art)
	var sub := Style.label("7 trucker mini-games. Score big - mistakes cost points!", 30, Style.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(sub)
	if _menu_note != "":
		var note := Style.label(_menu_note, 30, Style.RED)
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_content.add_child(note)
		_menu_note = ""
	_spacer()
	_content.add_child(Style.button("PLAY VS BOTS", _start_offline, "AmberButton", 120))
	_content.add_child(Style.button("NEW ONLINE ROOM", _start_online.bind(""), "", 110))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_content.add_child(row)
	var join := Style.button("JOIN ROOM", _on_join, "", 110)
	join.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(join)
	if _last_room != "":
		var rejoin := Style.button("BACK TO %s" % _last_room, _start_online.bind(_last_room), "", 110)
		rejoin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(rejoin)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 18)
	_content.add_child(row2)
	var name_btn := Style.button("Driver: %s" % (client.player_name if client.player_name != "" else "?"), _on_change_name, "FlatButton", 96)
	name_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_btn.clip_text = true
	row2.add_child(name_btn)
	var share := Style.button("Share", func() -> void: pass, "FlatButton", 96)
	share.custom_minimum_size.x = 200
	Share.attach(share, "Big Rig Rally")
	row2.add_child(share)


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
	_start_online(code)


func _on_change_name() -> void:
	if OS.has_feature("web"):
		var n := await client.ask_text("Your driver name", client.player_name)
		if n.strip_edges() != "":
			client.set_player_name(n.strip_edges())
	else:
		client.set_player_name("Driver %d" % randi_range(10, 99))
	_show_menu()


func _back_to_menu() -> void:
	_leave_mode()
	_show_menu()


func _on_invite() -> void:
	match client.share_invite():
		"copied":
			_show_toast("Invite link copied")
		"":
			_show_toast("Room code: %s" % client.room)


# Lobby ----------------------------------------------------------------------------

func _show_lobby() -> void:
	_clear("lobby")
	_header()
	var drivers := _drivers()
	var h := Style.label("DRIVERS (%d/8)" % drivers.size(), 30, Style.MUTED, true)
	_content.add_child(h)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 12)
	scroll.add_child(list)
	for d in drivers:
		list.add_child(_driver_row(d, "", true))
	if not offline and _players.size() < 2:
		var tip := Style.label("Tap Invite to send the link to friends - or add bots below.", 28, Style.MUTED)
		list.add_child(tip)

	var add := Style.label("ADD A BOT DRIVER", 26, Style.MUTED, true)
	_content.add_child(add)
	var bots := HBoxContainer.new()
	bots.add_theme_constant_override("separation", 14)
	_content.add_child(bots)
	for level in ["easy", "normal", "hard"]:
		var b := Style.button("+ " + LEVEL_NAMES[level], _act.bind({"type": "addBot", "level": level}), "FlatButton", 90)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = drivers.size() >= 8
		bots.add_child(b)

	var length := int(_view.get("length", 5))
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 14)
	_content.add_child(lrow)
	var ll := Style.label("STOPS", 26, Style.MUTED, true)
	ll.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ll.custom_minimum_size.x = 120
	lrow.add_child(ll)
	for n in [5, 7]:
		var b := Style.button("%d games" % n, _act.bind({"type": "length", "length": n}), "AmberButton" if n == length else "FlatButton", 90)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lrow.add_child(b)

	var enough := drivers.size() >= 2
	var start := Style.button("START THE RALLY" if enough else "NEED 2+ DRIVERS", _act.bind({"type": "start"}), "AmberButton", 130)
	start.disabled = not enough
	start.add_theme_font_size_override("font_size", 42)
	_content.add_child(start)
	_content.add_child(Style.button("Leave", _back_to_menu, "FlatButton", 84))


func _driver_row(d: Dictionary, right_text: String, removable := false, right_color := Style.WHITE) -> Control:
	var p := Style.panel(Color(1, 1, 1, 0.06), 18, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	p.add_child(row)
	var chip := Control.new()
	chip.custom_minimum_size = Vector2(70, 56)
	var col: Color = d["color"]
	chip.draw.connect(func() -> void: Draw.truck_side(chip, Vector2(36, 50), 0.13, col))
	row.add_child(chip)
	var name_text := str(d["name"])
	if d["id"] == _my_id() and name_text != "You":
		name_text += " (you)"
	var nl := Style.label(name_text, 34, Style.WHITE, true)
	nl.autowrap_mode = TextServer.AUTOWRAP_OFF
	nl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if not d["online"]:
		nl.modulate.a = 0.5
	row.add_child(nl)
	var sub := ""
	if d["bot"]:
		sub = "BOT - " + LEVEL_NAMES.get(d["level"], "Pro").to_upper()
	elif not d["online"]:
		sub = "OFFLINE"
	if sub != "" and right_text == "":
		var sl := Style.label(sub, 22, Style.MUTED, true)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(sl)
	if right_text != "":
		var rl := Style.label(right_text, 34, right_color, true)
		rl.autowrap_mode = TextServer.AUTOWRAP_OFF
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(rl)
	if removable and d["bot"]:
		var x := Style.button("X", _act.bind({"type": "removeBot", "id": d["id"]}), "FlatButton", 64)
		x.custom_minimum_size.x = 70
		row.add_child(x)
	return p


# Intro ----------------------------------------------------------------------------

func _show_intro(key: String) -> void:
	_clear("intro", key)
	_header()
	var rounds: Array = _view.get("rounds", [])
	var r := int(_view.get("round", 0))
	var id := str(rounds[r]) if r < rounds.size() else "cb"
	var info: Dictionary = Data.GAMES[id]
	var shield := _art(150, func(c: Control) -> void: Draw.shield(c, Vector2(c.size.x / 2, 75), 135, str(r + 1)))
	_content.add_child(shield)
	var stop := Style.label("STOP %d OF %d" % [r + 1, rounds.size()], 28, Style.MUTED, true)
	stop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(stop)
	var title := Style.label(str(info["title"]).to_upper(), 66, info["color"], true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(title)
	var tag := Style.label("\"%s\"" % info["tag"], 32, Style.WHITE)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(tag)
	var how := Style.panel(Color(1, 1, 1, 0.07), 22, 22)
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 8)
	how.add_child(hv)
	hv.add_child(Style.label("HOW TO PLAY", 24, Style.AMBER, true))
	hv.add_child(Style.label(str(info["how"]), 32, Style.WHITE))
	_content.add_child(how)
	var fact := Style.panel(Color(0.06, 0.44, 0.25, 0.35), 22, 22)
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 8)
	fact.add_child(fv)
	fv.add_child(Style.label("DID YOU KNOW?", 24, Style.GOOD, true))
	fv.add_child(Style.label(str(info["fact"]), 30, Style.WHITE))
	_content.add_child(fact)
	_spacer()
	var go := Style.button("LET'S ROLL!", _play.bind(key, id), "AmberButton", 130)
	go.add_theme_font_size_override("font_size", 48)
	_content.add_child(go)


func _play(key: String, id: String) -> void:
	if _screen_key != key or _minigame != null:
		return
	var script: GDScript = MINIGAMES.get(id)
	if script == null:
		return
	var mg: Control = script.new()
	var r := int(_view.get("round", 0))
	mg.setup(id, int(_view.get("seed", 0)) + r * 7919, _my_color())
	mg.finished.connect(_on_minigame_finished)
	_playing_key = key
	_minigame = mg
	_margin.visible = false
	_screen = "play"
	add_child(mg)
	move_child(_toast, -1)


# Waiting --------------------------------------------------------------------------

func _show_waiting(text: String) -> void:
	_clear("waiting")
	_wait_t = 0.0
	_header()
	_spacer()
	var truck := _art(150, func(c: Control) -> void:
		Draw.truck_side(c, Vector2(c.size.x / 2 + sin(_anim_t * 2.0) * 10, 140), 0.5, _my_color(), Color("e9e6de"), "", _anim_t * 6.0))
	_content.add_child(truck)
	var l := Style.label(text, 40, Style.WHITE, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(l)
	var done: Array = _view.get("done", [])
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	_content.add_child(list)
	for d in _in_match(_drivers()):
		if d["bot"]:
			continue
		var fin: bool = done.has(d["id"])
		list.add_child(_driver_row(d, "DONE" if fin else "DRIVING...", false, Style.GOOD if fin else Style.MUTED))
	_spacer()
	_skip_btn = Style.button("Don't wait - go on", _act.bind({"type": "skip"}), "FlatButton", 96)
	_skip_btn.visible = false
	_content.add_child(_skip_btn)
	_content.add_child(Style.button("Leave", _back_to_menu, "FlatButton", 84))


# Results ---------------------------------------------------------------------------

func _show_results() -> void:
	var key := "%d:%d" % [int(_view.get("match", 0)), int(_view.get("round", 0))]
	var fresh := not (_screen == "results" and _screen_key == key)
	_clear("results", key)
	if fresh:
		_wait_t = 0.0
	_header()
	var rounds: Array = _view.get("rounds", [])
	var r := int(_view.get("round", 0))
	var id := str(rounds[r]) if r < rounds.size() else "cb"
	var info: Dictionary = Data.GAMES[id]
	var t := Style.label(str(info["title"]).to_upper(), 56, info["color"], true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(t)
	var st := Style.label("STOP %d OF %d - RESULTS" % [r + 1, rounds.size()], 26, Style.MUTED, true)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(st)
	var scores: Array = _view.get("scores", [])
	var row_scores: Dictionary = scores[r] if r < scores.size() else {}
	var drivers := _in_match(_drivers())
	drivers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(row_scores.get(a["id"], 0)) > int(row_scores.get(b["id"], 0)))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	for d in drivers:
		var pts := int(row_scores.get(d["id"], 0))
		list.add_child(_driver_row(d, Style.signed(pts), false, Style.GOOD if pts > 0 else (Style.RED if pts < 0 else Style.MUTED)))
	_content.add_child(list)
	_content.add_child(Style.label("STANDINGS", 26, Style.MUTED, true))
	_content.add_child(_standings(drivers, fresh))
	_spacer()
	var ready: Array = _view.get("ready", [])
	var last := r + 1 >= rounds.size()
	var me_ready := ready.has(_my_id())
	var label := ("FINAL STANDINGS" if last else "NEXT STOP")
	if me_ready:
		var humans := _in_match(_drivers()).filter(func(d: Dictionary) -> bool: return not d["bot"])
		label = "Waiting for %d driver(s)..." % maxi(1, humans.size() - ready.size())
	var next := Style.button(label, _act.bind({"type": "next"}), "AmberButton", 130)
	next.disabled = me_ready
	next.add_theme_font_size_override("font_size", 42)
	_content.add_child(next)
	_skip_btn = Style.button("Don't wait - go on", _act.bind({"type": "skip"}), "FlatButton", 90)
	_skip_btn.visible = false
	_content.add_child(_skip_btn)


func _standings(drivers: Array, animate: bool) -> Control:
	var sorted := drivers.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["total"]) > int(b["total"]))
	var best := 1
	for d in sorted:
		best = maxi(best, absi(int(d["total"])))
	var row_h := 46.0
	var start := _anim_t if animate else -10.0
	var c := _art(row_h * sorted.size() + 8, func(ci: Control) -> void:
		var k := clampf((_anim_t - start) * 1.5, 0.0, 1.0)
		k = 1.0 - pow(1.0 - k, 3.0)
		for i in sorted.size():
			var d: Dictionary = sorted[i]
			var y := i * row_h
			var name_w := 230.0
			var nm := str(d["name"])
			if nm.length() > 11:
				nm = nm.substr(0, 10) + "."
			Draw.text_left(ci, Vector2(0, y + row_h / 2), "%d. %s" % [i + 1, nm], 26, Style.WHITE)
			var bar_w := (ci.size.x - name_w - 120) * maxf(0.0, float(d["total"])) / best * k
			Draw.rrect(ci, Rect2(name_w, y + 8, maxf(8.0, bar_w), row_h - 16), d["color"], 8)
			Draw.text_left(ci, Vector2(name_w + maxf(8.0, bar_w) + 12, y + row_h / 2), str(int(d["total"] * k)), 26, Style.WHITE))
	return c


# Final -----------------------------------------------------------------------------

func _show_final() -> void:
	var key := "final:%d" % int(_view.get("match", 0))
	var fresh := not (_screen == "final" and _screen_key == key)
	if not fresh:
		return
	_clear("final", key)
	_header()
	var drivers := _in_match(_drivers())
	drivers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["total"]) > int(b["total"]))
	var winner: Dictionary = drivers[0] if not drivers.is_empty() else {"name": "?", "id": ""}
	var crown := Style.label("TOP TRUCKER", 34, Style.MUTED, true)
	crown.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(crown)
	var wn := Style.label("YOU WIN!" if winner["id"] == _my_id() else "%s WINS!" % str(winner["name"]).to_upper(), 64, Style.AMBER, true)
	wn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_content.add_child(wn)
	var start := _anim_t
	var top := drivers.slice(0, 3)
	_content.add_child(_art(330, func(c: Control) -> void: Art.podium(c, top, _anim_t - start)))
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	for i in drivers.size():
		var d: Dictionary = drivers[i]
		list.add_child(_driver_row(d, str(d["total"]), false, Style.AMBER if i == 0 else Style.WHITE))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	_content.add_child(scroll)
	_content.add_child(Style.button("REMATCH", _act.bind({"type": "start"}), "AmberButton", 120))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	_content.add_child(row)
	var lobby := Style.button("Change drivers", _act.bind({"type": "lobby"}), "FlatButton", 90)
	lobby.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(lobby)
	var menu := Style.button("Menu", _back_to_menu, "FlatButton", 90)
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(menu)


# --- Misc ------------------------------------------------------------------------------

func _show_toast(text: String) -> void:
	_toast.text = text
	_toast_left = 3.0
	_toast.modulate.a = 1.0
