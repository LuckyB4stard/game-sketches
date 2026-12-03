extends RefCounted

## Bigger pictures for the menus: the title scene and the podium.

const Style = preload("res://ui/style.gd")
const Draw = preload("res://ui/draw.gd")


## Night highway with a rig rolling past and the game's title.
static func title(ci: Control, t: float) -> void:
	var w := ci.size.x
	var h := ci.size.y
	if w <= 0.0:
		return
	# sky
	for i in 12:
		var k := float(i) / 12.0
		ci.draw_rect(Rect2(0, h * 0.72 * k, w, h * 0.06 + 1), Color("0d1426").lerp(Color("5a2a4a"), k))
	for i in 26:  # stars
		var sx := fmod(i * 197.3, w)
		var sy := fmod(i * 61.7, h * 0.45)
		var tw := 0.4 + 0.4 * sin(t * 2.0 + i)
		ci.draw_circle(Vector2(sx, sy), 1.5 + (i % 3), Color(1, 1, 1, tw))
	ci.draw_circle(Vector2(w * 0.82, h * 0.16), 34, Color("fff4d6"))
	ci.draw_circle(Vector2(w * 0.82 + 14, h * 0.16 - 8), 30, Color("1a1d36"))
	# mesas
	var pts := PackedVector2Array([Vector2(0, h * 0.72), Vector2(0, h * 0.5), Vector2(w * 0.12, h * 0.5), Vector2(w * 0.16, h * 0.6),
			Vector2(w * 0.42, h * 0.6), Vector2(w * 0.46, h * 0.46), Vector2(w * 0.62, h * 0.46), Vector2(w * 0.66, h * 0.62),
			Vector2(w, h * 0.62), Vector2(w, h * 0.72)])
	ci.draw_colored_polygon(pts, Color("2a1830"))
	# road
	ci.draw_rect(Rect2(0, h * 0.72, w, h * 0.28), Style.ASPHALT)
	ci.draw_rect(Rect2(0, h * 0.72, w, 6), Color("4a505a"))
	var off := fmod(t * 420.0, 120.0)
	var x := -off
	while x < w:
		ci.draw_rect(Rect2(x, h * 0.86, 60, 8), Style.LINE)
		x += 120.0
	# the rig drives across, wraps around
	var span := w + 700.0
	var tx := fmod(t * 160.0, span) - 300.0
	Draw.truck_side(ci, Vector2(tx, h * 0.84), 0.62, Style.AMBER, Color("e9e6de"), "RALLY", t * 8.0)
	# headlight beam
	var hb := Vector2(tx + 162 * 0.62 + 40, h * 0.84 - 26)
	ci.draw_colored_polygon(PackedVector2Array([hb, hb + Vector2(260, -40), hb + Vector2(260, 40)]), Color(1, 0.95, 0.6, 0.12))
	# title
	var bob := sin(t * 2.0) * 4.0
	Draw.text_outlined(ci, Vector2(w / 2, h * 0.2 + bob), "BIG RIG", 112, Style.AMBER, Color("2a1500"))
	Draw.text_outlined(ci, Vector2(w / 2, h * 0.2 + 104 + bob), "RALLY", 92, Style.WHITE, Color("2a1500"))


## Podium for the top three. `top` = [{name, color, total}] best first.
static func podium(ci: Control, top: Array, t: float) -> void:
	var w := ci.size.x
	var h := ci.size.y
	if w <= 0.0:
		return
	var base_y := h - 10
	var slots := [[1, 0.5, 0.62], [2, 0.18, 0.44], [3, 0.82, 0.32]]  # place, x, height
	for s in slots:
		var place: int = s[0]
		if place > top.size():
			continue
		var d: Dictionary = top[place - 1]
		var grow := clampf(t * 1.6 - (3 - place) * 0.35, 0.0, 1.0)
		var bh: float = h * float(s[2]) * (1.0 - pow(1.0 - grow, 3.0))
		var bw := w * 0.3
		var cx: float = w * float(s[1])
		var r := Rect2(cx - bw / 2, base_y - bh, bw, bh)
		var col: Color = d["color"]
		Draw.rrect(ci, r, col.darkened(0.45), 12)
		ci.draw_rect(Rect2(r.position, Vector2(r.size.x, 10)), col)
		if grow > 0.2:
			Draw.text(ci, Vector2(cx, r.position.y + 50), str(place), 64, Color(1, 1, 1, 0.9))
			Draw.text(ci, Vector2(cx, r.position.y + 100), str(d["total"]), 30, Style.WHITE)
		if grow >= 1.0:
			Draw.truck_side(ci, Vector2(cx + 4, r.position.y - 4), 0.36, col, Color("e9e6de"))
			var nm := str(d["name"])
			if nm.length() > 12:
				nm = nm.substr(0, 11) + "."
			Draw.text_outlined(ci, Vector2(cx, r.position.y - 100), nm, 30, Style.WHITE)
	# confetti
	if t > 1.2:
		for i in 40:
			var px := fmod(i * 83.0 + sin(t + i) * 30.0, w)
			var py := fmod(t * (90.0 + i % 7 * 20.0) + i * 47.0, h)
			ci.draw_rect(Rect2(px, py, 8, 14), Style.driver_color(i))
