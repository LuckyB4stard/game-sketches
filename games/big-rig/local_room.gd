extends Node

## Offline room: the same rules as server/src/games/big-rig.ts, run on the
## phone, for playing against bots without a connection. Same signals and
## view as RoomClient + the server, so main.gd treats both alike.
## Keep in step with the server file.

signal state_changed(view: Dictionary, players: Array)
signal error_received(message: String, fatal: bool)

const PAR := {"cb": 1300, "scale": 950, "dispatch": 1200, "highway": 700, "brakes": 750, "hours": 700, "rulebull": 900}
const SKILL := {"easy": 0.5, "normal": 0.8, "hard": 1.05}
const BOT_NAMES := ["Big Earl", "Rosie Diesel", "Dusty Miles", "Tex Ramirez", "Mama Jo", "Cowboy Cal", "Night Owl Nate", "Lucky Lou"]
const MAX_DRIVERS := 8

var player_id := "me"
var player_name := "You"
var players: Array = []
var online := true
var trying_for := 0.0
var room := ""

var _s := {}


func _init(name_: String) -> void:
	player_name = name_
	players = [{"id": player_id, "name": player_name, "online": true}]
	_s = {
		"phase": "lobby", "match": 0, "length": 5, "rounds": [], "round": 0, "seed": 0,
		"bots": [], "nextBot": 1, "roster": [], "scores": [], "ready": [],
	}


func start_room() -> void:
	_emit()


func is_me(id: String) -> bool:
	return id == player_id


func send_action(action: Dictionary) -> void:
	var err := _action(action)
	if err != "":
		error_received.emit(err, false)
	# Defer like a network round trip, so callers never re-enter themselves.
	_emit.call_deferred()


func _action(a: Dictionary) -> String:
	var phase: String = _s["phase"]
	var in_lobby := phase == "lobby" or phase == "final"
	match str(a.get("type", "")):
		"length":
			if in_lobby and int(a.get("length", 5)) in [5, 7]:
				_s["length"] = int(a["length"])
		"addBot":
			if not in_lobby:
				return "Add bots before the match"
			if players.size() + _s["bots"].size() >= MAX_DRIVERS:
				return "The lot is full (8 drivers)"
			var level := str(a.get("level", "normal"))
			if not SKILL.has(level):
				level = "normal"
			var used := []
			for b in _s["bots"]:
				used.append(b["name"])
			var bname := "Bot %d" % _s["nextBot"]
			for n in BOT_NAMES:
				if not used.has(n):
					bname = n
					break
			_s["bots"].append({"id": "bot%d" % _s["nextBot"], "name": bname, "level": level})
			_s["nextBot"] += 1
		"removeBot":
			if in_lobby:
				_s["bots"] = _s["bots"].filter(func(b: Dictionary) -> bool: return b["id"] != a.get("id"))
		"start":
			if not in_lobby:
				return "The match is already on"
			if _s["bots"].is_empty():
				return "Add a bot driver first"
			var ids := PAR.keys()
			ids.shuffle()
			_s["rounds"] = ids.slice(0, _s["length"])
			_s["match"] += 1
			_s["round"] = 0
			_s["seed"] = randi() % 1000000000
			_s["roster"] = [player_id]
			_s["scores"] = [{}]
			_s["ready"] = []
			_s["phase"] = "play"
		"score":
			if phase != "play" or int(a.get("round", -1)) != _s["round"] or int(a.get("match", -1)) != _s["match"]:
				return ""
			_s["scores"][_s["round"]][player_id] = clampi(int(a.get("points", 0)), -5000, 5000)
			_finish_round()
		"next":
			if phase == "results":
				_next_round()
		"skip":
			if phase == "play":
				_finish_round()
			elif phase == "results":
				_next_round()
		"lobby":
			if phase == "final":
				_s["phase"] = "lobby"
	return ""


func _finish_round() -> void:
	var game: String = _s["rounds"][_s["round"]]
	var row: Dictionary = _s["scores"][_s["round"]]
	for id in _s["roster"]:
		if not row.has(id):
			row[id] = 0
	for b in _s["bots"]:
		var raw: float = PAR.get(game, 800) * SKILL[b["level"]] * (0.75 + 0.5 * randf())
		row[b["id"]] = int(round(raw / 10.0)) * 10
	_s["phase"] = "results"
	_s["ready"] = []


func _next_round() -> void:
	if _s["round"] + 1 >= _s["rounds"].size():
		_s["phase"] = "final"
	else:
		_s["round"] += 1
		_s["scores"].append({})
		_s["phase"] = "play"
	_s["ready"] = []


func _emit() -> void:
	var playing: bool = _s["phase"] == "play"
	var shown: Array = _s["scores"].slice(0, _s["round"]) if playing else _s["scores"]
	var totals := {}
	for row in shown:
		for id in row:
			totals[id] = int(totals.get(id, 0)) + int(row[id])
	var view := {
		"phase": _s["phase"], "match": _s["match"], "length": _s["length"], "rounds": _s["rounds"],
		"round": _s["round"], "seed": _s["seed"], "bots": _s["bots"].duplicate(true),
		"roster": _s["roster"].duplicate(), "inMatch": _s["roster"].has(player_id),
		"done": _s["scores"][_s["round"]].keys() if playing else [],
		"scores": shown.duplicate(true), "totals": totals, "ready": _s["ready"].duplicate(),
	}
	state_changed.emit(view, players)
