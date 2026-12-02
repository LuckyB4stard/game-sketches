class_name LifeCard
extends PanelContainer

## One decision card: deck badge, name, what it costs, what it gives.
## Tapping it emits `tapped`. card = the server's card view dictionary.

signal tapped

var card: Dictionary = {}
var selected := false
var compact := false


static func create(c: Dictionary, is_selected := false, is_compact := false) -> LifeCard:
	var lc := LifeCard.new()
	lc.card = c
	lc.selected = is_selected
	lc.compact = is_compact
	lc._build()
	return lc


static func badge(icon: String, color: Color, px := 64.0) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := LT.box(color, int(px / 2), int(px * 0.2), false)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(px, px)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var i := LtIcon.make(icon, Color.WHITE, px * 0.6)
	p.add_child(i)
	return p


func _build() -> void:
	var deck := str(card.get("deck", ""))
	var col := LT.deck_color(deck)
	var ok: bool = card.get("ok", true)
	var sb := LT.box(LT.SURFACE, 26, 22 if compact else 24, true)
	if selected:
		sb.border_color = col
		sb.set_border_width_all(6)
		sb.bg_color = LT.SURFACE.lerp(col, 0.06)
	else:
		sb.border_color = LT.LINE
		sb.set_border_width_all(2)
	add_theme_stylebox_override("panel", sb)

	var v := LT.vbox(14)
	add_child(v)
	if not ok:
		v.modulate = Color(1, 1, 1, 0.55)

	var head := LT.hbox(18)
	v.add_child(head)
	head.add_child(badge(LT.DECKS.get(deck, ["", "career"])[1], col, 52.0 if compact else 64.0))
	var names := LT.vbox(0)
	names.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(names)
	var title := LT.wrap(LT.label(str(card.get("name", "?")), 32 if compact else 36, LT.INK, true))
	names.add_child(title)
	var sub := _subtitle()
	if sub != "":
		names.add_child(LT.wrap(LT.label(sub, 24, col)))
	var t := int(card.get("time", 0))
	if t > 0:
		var tv := LT.vbox(2)
		tv.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var pips := LT.pips("clock", LT.TIME, t, t, 26, 3)
		pips.alignment = BoxContainer.ALIGNMENT_END
		tv.add_child(pips)
		var tl := LT.label("%d time" % t, 20, LT.TIME, true)
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tv.add_child(tl)
		head.add_child(tv)

	# Costs (neutral pills) then what it gives (coloured pills).
	var row := LT.flow(8)
	v.add_child(row)
	var m := int(card.get("money", 0))
	var e := int(card.get("energy", 0))
	var grey := Color(0, 0, 0, 0.06)
	if m > 0:
		row.add_child(LT.chip("coin", LT.MONEY, "-%d" % m, grey, LT.INK, 24))
	if e > 0:
		var each := " each" if deck in ["home", "family", "trip", "together"] else ""
		row.add_child(LT.chip("energy", LT.ENERGY, "-%d%s" % [e, each], grey, LT.INK, 24))
	if m > 0 or e > 0:
		var arrow := LT.label("gives", 22, LT.MUTED)
		arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(arrow)
	for fx in card.get("fx", []):
		if str(fx.get("k")) != "salary":
			row.add_child(_fx_chip(fx))

	var note := str(card.get("note", ""))
	var why := str(card.get("why", ""))
	if not ok and why != "":
		var w := LT.wrap(LT.label(why, 24, LT.BAD, true))
		v.add_child(w)
	elif note != "":
		v.add_child(LT.wrap(LT.label(note, 24, LT.MUTED)))

	var hit := Button.new()
	hit.flat = true
	hit.focus_mode = Control.FOCUS_NONE
	var empty := StyleBoxEmpty.new()
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		hit.add_theme_stylebox_override(st, empty)
	hit.pressed.connect(func() -> void: tapped.emit())
	add_child(hit)


func _subtitle() -> String:
	var deck := str(card.get("deck", ""))
	if str(card.get("sub", "")) != "":
		return str(card.get("sub"))
	if card.get("salary") != null:
		var req = card.get("req")
		var pay := "Job, %d per year" % int(card.get("salary"))
		if req != null and int(req) > 0:
			return pay + "  -  needs level %d" % int(req)
		return pay
	if card.get("once", false):
		return "Once in a lifetime"
	match deck:
		"family":
			return "Family"
		"learning":
			return "A new skill"
		"hobby", "together":
			return "Stays until you replace it"
		"home":
			return "Price %d" % int(card.get("listMoney", 0)) if str(card.get("id")) != "renovate" else "Home improvement"
		"trip":
			return "Becomes a keepsake"
		"travel":
			return "Becomes a memory"
	return LT.deck_name(deck)


func _fx_chip(fx: Dictionary) -> Control:
	var k := str(fx.get("k", ""))
	var v := int(fx.get("v", 0))
	var meta: Array = LT.FX.get(k, ["", LT.MUTED])
	var text := LT.signed(v)
	match k:
		"salary":
			text = "%d/yr" % v
		"level":
			text = "+%d level" % v
		"child":
			text = "baby"
		"skill":
			text = "+1 skill"
	if fx.get("per", false):
		text += " /period"
	var col: Color = meta[1]
	var bg := Color(col, 0.15)
	if v < 0 and k != "salary":
		bg = Color(LT.BAD, 0.13)
	return LT.chip(meta[0], col, text, bg, LT.INK, 24)
