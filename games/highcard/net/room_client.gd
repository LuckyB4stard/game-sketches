class_name RoomClient
extends Node

## Connects a game to the shared room server (server/ in the repo root).
##
## Copy this file into a game (e.g. res://net/room_client.gd), then:
##   var client := RoomClient.new()
##   client.game_id = "<game folder name>"   # = key in server/src/games/index.ts
##   add_child(client)
##   client.state_changed.connect(...)       # re-draw the game from `view`
##   client.create_room() / client.join_room(code) / client.send_action({...})
##
## It handles the room code in the page link (?room=ABCD), a saved player id
## and name, reconnecting after the phone sleeps, and keep-alive pings.
## JSON numbers arrive as floats: use int() for ranks, counts, etc.

signal joined(room: String)
signal state_changed(view: Dictionary, players: Array)
signal error_received(message: String, fatal: bool)
signal online_changed(is_online: bool)

## Address of the room server. The same for every game.
const DEFAULT_SERVER := "wss://game-rooms.ilijasoskic19.workers.dev"

## Server-side game id: the key in server/src/games/index.ts (use the game folder name).
@export var game_id := ""
## Server override. Off the web you can also pass `-- --server=ws://127.0.0.1:8787`.
@export var server_url := DEFAULT_SERVER

var room := ""              ## Current room code ("" before joining).
var player_id := ""         ## This browser's player id (saved).
var player_name := ""       ## Display name (saved).
var players: Array = []     ## [{id, name, online}] in join order; first = room creator.
var view: Dictionary = {}   ## Latest view of the game from the server rules.
var online := false         ## Connected and in the room.
## Seconds spent trying to get into the room without success (0 when online
## or idle). Show a "can't reach the server" hint once this passes ~4.
var trying_for := 0.0

const _SAVE_PATH := "user://player.cfg"
const _PING_EVERY := 15.0
const _PONG_TIMEOUT := 6.0
const _CONNECT_TIMEOUT := 8.0

signal _text_answered(text)

var _ws: WebSocketPeer = null
var _target := ""         # room we want to be in: "" (none), "new" or a code
var _retry_in := -1.0
var _retries := 0
var _ping_in := 0.0
var _pong_wait := -1.0
var _connecting_for := 0.0
var _text_callback: JavaScriptObject  # must stay referenced while the text box is open


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server="):
			server_url = arg.trim_prefix("--server=")
	_load_identity()
	if OS.has_feature("web"):
		JavaScriptBridge.eval(_TEXT_BOX_JS, true)


# --- Public API -------------------------------------------------------------

## Room code from the page link (?room=ABCD), or "".
func room_from_link() -> String:
	return _url_param("room").strip_edges().to_upper()


func create_room() -> void:
	_start("new")


func join_room(code: String) -> void:
	_start(code.strip_edges().to_upper())


func leave_room() -> void:
	_target = ""
	room = ""
	_drop_socket()
	_set_link_room("")


func send_action(action: Dictionary) -> void:
	if online:
		_ws.send_text(JSON.stringify({"type": "action", "action": action}))


func is_me(id: String) -> bool:
	return id == player_id


func name_of(id: String) -> String:
	for p in players:
		if p.get("id") == id:
			return str(p.get("name", "?"))
	return "?"


func set_player_name(new_name: String) -> void:
	player_name = new_name.strip_edges().left(20)
	_save_identity()


## Asks the player for text in a small HTML text box over the game (Godot's
## LineEdit can't open the phone keyboard in web builds). Use with await:
##   var code := await client.ask_text("Room code")
## Returns "" if cancelled, and always "" off the web.
func ask_text(question: String, default := "") -> String:
	if not OS.has_feature("web"):
		return ""
	_text_callback = JavaScriptBridge.create_callback(_on_text_answered)
	JavaScriptBridge.get_interface("window").godotAskText(question, default, _text_callback)
	var answer = await _text_answered
	_text_callback = null
	return str(answer).strip_edges()


## Makes sure the player has a name, asking once if needed. Use with await.
func ensure_name() -> void:
	if player_name != "":
		return
	var n: String = await ask_text("Your name")
	if n == "":
		n = "Player %d" % randi_range(10, 99)
	set_player_name(n)


func _on_text_answered(args: Array) -> void:
	_text_answered.emit("" if args.is_empty() or args[0] == null else str(args[0]))


# The text box closes by blurring a real <input>, which reliably hides the
# phone keyboard (the browser's prompt() can leave it stuck open).
const _TEXT_BOX_JS := """
window.godotAskText = function (question, initial, callback) {
	var old = document.getElementById('godot-ask');
	if (old) old.remove();
	var wrap = document.createElement('div');
	wrap.id = 'godot-ask';
	wrap.style.cssText = 'position:fixed;inset:0;z-index:9999;background:rgba(0,0,0,.55);display:flex;'
		+ 'align-items:flex-start;justify-content:center;padding-top:18vh;font-family:sans-serif';
	var form = document.createElement('form');
	form.style.cssText = 'background:#fbfaf5;border-radius:18px;padding:22px;width:min(86vw,440px);box-sizing:border-box';
	var label = document.createElement('div');
	label.textContent = question;
	label.style.cssText = 'font-size:20px;margin-bottom:12px;color:#1b1b1b';
	var input = document.createElement('input');
	input.value = initial || '';
	input.autocomplete = 'off';
	input.setAttribute('enterkeyhint', 'done');
	input.style.cssText = 'width:100%;box-sizing:border-box;font-size:22px;padding:12px;border:1px solid #999;border-radius:12px';
	var row = document.createElement('div');
	row.style.cssText = 'display:flex;gap:10px;justify-content:flex-end;margin-top:16px';
	var cancel = document.createElement('button');
	cancel.type = 'button';
	cancel.textContent = 'Cancel';
	cancel.style.cssText = 'font-size:18px;padding:12px 18px;border:0;border-radius:12px;background:#ddd';
	var ok = document.createElement('button');
	ok.type = 'submit';
	ok.textContent = 'OK';
	ok.style.cssText = 'font-size:18px;padding:12px 22px;border:0;border-radius:12px;background:#f2c14e;font-weight:bold';
	row.append(cancel, ok);
	form.append(label, input, row);
	wrap.append(form);
	var finished = false;
	function done(value) {
		if (finished) return;
		finished = true;
		input.blur();  // closes the phone keyboard
		wrap.remove();
		var canvas = document.getElementById('canvas');
		if (canvas) canvas.focus();
		callback(value);
	}
	form.addEventListener('submit', function (e) { e.preventDefault(); done(input.value); });
	cancel.addEventListener('click', function () { done(null); });
	document.body.append(wrap);
	input.focus();
	input.select();
};
"""


## Link others can open to join this room.
func invite_link() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval(
			"(function(c){var u=new URL(location.href);u.searchParams.delete('p');u.searchParams.set('room',c);return u.toString();})(%s)"
			% JSON.stringify(room)))
	return "?room=" + room


## Opens the phone's share sheet with the invite link, or copies it.
## Returns "shared", "copied" or "".
func share_invite() -> String:
	var link := invite_link()
	if OS.has_feature("web"):
		var how = JavaScriptBridge.eval("""(function(l){
			if (navigator.share) { navigator.share({url: l}).catch(function(){}); return 'shared'; }
			if (navigator.clipboard) { navigator.clipboard.writeText(l); return 'copied'; }
			return '';
		})(%s)""" % JSON.stringify(link))
		return "" if how == null else str(how)
	DisplayServer.clipboard_set(link)
	return "copied"


# --- Connection -------------------------------------------------------------

func _start(target: String) -> void:
	_drop_socket()
	_target = target
	_retries = 0
	_connect()


func _connect() -> void:
	_retry_in = -1.0
	_connecting_for = 0.0
	var url := "%s/ws?game=%s&room=%s&player=%s&name=%s" % [
		server_url, game_id.uri_encode(), _target.uri_encode(), player_id, player_name.uri_encode()]
	_ws = WebSocketPeer.new()
	if _ws.connect_to_url(url) != OK:
		_ws = null
		_schedule_retry()


func _process(delta: float) -> void:
	trying_for = trying_for + delta if _target != "" and not online else 0.0
	if _ws == null:
		if _retry_in >= 0.0:
			_retry_in -= delta
			if _retry_in < 0.0 and _target != "":
				_connect()
		return

	_ws.poll()
	var state := _ws.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		_connecting_for += delta
		if _connecting_for > _CONNECT_TIMEOUT:  # stuck (bad network, unreachable host)
			_drop_socket()
			_schedule_retry()
			return
	while _ws != null and _ws.get_available_packet_count() > 0:
		_handle(_ws.get_packet().get_string_from_utf8())
	if _ws == null:
		return

	if state == WebSocketPeer.STATE_OPEN:
		_ping_in -= delta
		if _ping_in <= 0.0:
			_ping_in = _PING_EVERY
			_pong_wait = _PONG_TIMEOUT
			_ws.send_text("ping")
		if _pong_wait >= 0.0:
			_pong_wait -= delta
			if _pong_wait < 0.0:
				# Connection silently died (typical after the phone slept).
				_drop_socket()
				_schedule_retry()
	elif state == WebSocketPeer.STATE_CLOSED:
		var code := _ws.get_close_code()
		var reason := _ws.get_close_reason()
		_ws = null
		_set_online(false)
		if code >= 4000:
			# Server said don't come back. Godot may drop the error message sent
			# right before the close, so fall back to the close reason.
			if _target != "":
				_target = ""
				error_received.emit(reason if reason != "" else "Disconnected by the server", true)
		elif _target != "":
			_schedule_retry()


func _handle(text: String) -> void:
	if text == "pong":
		_pong_wait = -1.0
		return
	var msg = JSON.parse_string(text)
	if not msg is Dictionary:
		return
	match str(msg.get("type", "")):
		"welcome":
			room = str(msg.get("room", ""))
			_target = room  # reconnects go back to this room, never a new one
			_retries = 0
			_ping_in = _PING_EVERY
			_set_link_room(room)
			_set_online(true)
			joined.emit(room)
		"state":
			players = msg.get("players", [])
			var v = msg.get("view")
			view = v if v is Dictionary else {}
			state_changed.emit(view, players)
		"error":
			var fatal := bool(msg.get("fatal", false))
			if fatal:
				_target = ""
			error_received.emit(str(msg.get("message", "")), fatal)


func _schedule_retry() -> void:
	_retry_in = minf(0.5 * pow(2.0, _retries), 5.0)
	_retries += 1


func _drop_socket() -> void:
	if _ws != null:
		_ws.close()
		_ws = null
	_pong_wait = -1.0
	_set_online(false)


func _set_online(value: bool) -> void:
	if online != value:
		online = value
		online_changed.emit(value)


# --- Identity & page link ---------------------------------------------------

func _load_identity() -> void:
	# ?p=2 in the link gives a second identity in the same browser (for testing
	# with two tabs).
	var suffix := _url_param("p")
	var cfg := ConfigFile.new()
	cfg.load(_SAVE_PATH)
	player_id = str(cfg.get_value("player", "id" + suffix, ""))
	player_name = str(cfg.get_value("player", "name" + suffix, ""))
	if player_id == "":
		player_id = Crypto.new().generate_random_bytes(12).hex_encode()
		_save_identity()


func _save_identity() -> void:
	var suffix := _url_param("p")
	var cfg := ConfigFile.new()
	cfg.load(_SAVE_PATH)
	cfg.set_value("player", "id" + suffix, player_id)
	cfg.set_value("player", "name" + suffix, player_name)
	cfg.save(_SAVE_PATH)


func _url_param(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("new URLSearchParams(location.search).get(%s) || ''" % JSON.stringify(key))
	return "" if v == null else str(v)


func _set_link_room(code: String) -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval(
		"(function(c){var u=new URL(location.href);if(c){u.searchParams.set('room',c);}else{u.searchParams.delete('room');}history.replaceState(null,'',u);})(%s)"
		% JSON.stringify(code))
