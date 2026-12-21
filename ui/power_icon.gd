class_name PowerIcon
extends Control
## Ícone de um poder de arma, desenhado em código: círculo na cor do
## elemento e um símbolo do tipo de poder. Usado na barra de poderes da HUD
## e na tela de escolher poderes (tecla K).

var info: Dictionary = {}
var cooldown := 0.0 ## 0..1 (a parte escura que vai sumindo)
var key_text := ""
var selected := false
var dim := false


func _init(p_info := {}, p_size := 44.0) -> void:
	info = p_info
	custom_minimum_size = Vector2(p_size, p_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_info(p_info: Dictionary) -> void:
	info = p_info
	queue_redraw()


func _draw() -> void:
	draw_power(self, Rect2(Vector2.ZERO, size), info, cooldown, selected, dim)
	if key_text != "":
		UiStyle.draw_text(self, Vector2(size.x * 0.5, size.y + 12), key_text, 11, UiStyle.TEXT, true)


## Cor de fundo de um poder (pelo elemento da arma e pelo tipo).
static func power_color(info: Dictionary) -> Color:
	var el: String = info.get("element", "")
	match info.get("type", ""):
		"fire_arrow", "meteor": return Color("e0642a") if el != "gelo" else Color("6ab8e8")
		"poison": return Color("6aa83a")
		"frost": return Color("6ab8e8")
		"chain": return Color("8a7ae8")
		"slam", "fissure": return Color("a8845a")
	return Defs.element_color(el, Color("8a8296"))


static func draw_power(ci: CanvasItem, r: Rect2, info: Dictionary, cd := 0.0, selected := false, dim := false) -> void:
	var c := r.get_center()
	var rad := minf(r.size.x, r.size.y) * 0.5 - 1.0
	var col := power_color(info)
	if dim:
		col = col.darkened(0.5)
	ci.draw_circle(c, rad, Color(0.08, 0.07, 0.1, 0.95))
	ci.draw_circle(c, rad - 2.0, col.darkened(0.45))
	ci.draw_circle(c + Vector2(-rad * 0.2, -rad * 0.25), rad * 0.55, Color(col.lightened(0.2), 0.25))
	if not info.is_empty():
		_symbol(ci, c, rad * 0.62, info, Color(1, 1, 1, 0.5 if dim else 0.95), col)
	# recarga: fatia escura no sentido do relógio
	if cd > 0.0:
		var pts := PackedVector2Array([c])
		var n := 24
		for i in n + 1:
			var a := -PI / 2.0 + TAU * cd * i / n
			pts.append(c + Vector2(cos(a), sin(a)) * (rad - 1.0))
		ci.draw_colored_polygon(pts, Color(0, 0, 0, 0.62))
	ci.draw_arc(c, rad, 0.0, TAU, 32, UiStyle.SLOT_SELECTED if selected else Color(col.lightened(0.3), 0.9), 2.5 if selected else 1.5, true)


## Símbolo de cada tipo de poder (linhas simples, legíveis em 40 px).
static func _symbol(ci: CanvasItem, c: Vector2, s: float, info: Dictionary, w: Color, col: Color) -> void:
	var lw := maxf(1.5, s * 0.14)
	var t: String = info.get("type", "")
	if t == "attack":
		t = "orb" if info.has("area") else "attack_" + str(info.get("kind", "melee"))
	match t:
		"attack_melee":
			ci.draw_arc(c + Vector2(-s * 0.3, s * 0.3), s * 1.1, -PI * 0.5, 0.0, 12, w, lw * 1.2, true)
			ci.draw_line(c + Vector2(-s * 0.6, s * 0.6), c + Vector2(s * 0.55, -s * 0.55), Color(w, 0.6), lw * 0.7)
		"attack_shot", "charge":
			_arrow(ci, c + Vector2(-s * 0.7, s * 0.7), c + Vector2(s * 0.7, -s * 0.7), w, lw)
			if t == "charge":
				ci.draw_arc(c, s * 0.95, 0.0, TAU, 20, Color(1, 0.9, 0.5, 0.7), lw * 0.6)
		"orb":
			ci.draw_circle(c, s * 0.75, Color(w, 0.25))
			ci.draw_circle(c, s * 0.5, Color(w, 0.9))
			ci.draw_line(c + Vector2(-s, s * 0.6), c + Vector2(-s * 0.45, s * 0.25), Color(w, 0.5), lw)
		"dash":
			_arrow(ci, c + Vector2(-s * 0.4, 0), c + Vector2(s * 0.8, 0), w, lw)
			for k in 3:
				var y := (k - 1) * s * 0.4
				ci.draw_line(c + Vector2(-s, y), c + Vector2(-s * 0.55, y), Color(w, 0.6), lw * 0.7)
		"frost":
			for k in 3:
				var a := PI * k / 3.0
				var d := Vector2(cos(a), sin(a)) * s * 0.9
				ci.draw_line(c - d, c + d, w, lw)
		"slam":
			ci.draw_line(c + Vector2(-s, s * 0.5), c + Vector2(s, s * 0.5), w, lw)
			for k in 3:
				var x := (k - 1) * s * 0.55
				ci.draw_line(c + Vector2(x, s * 0.3), c + Vector2(x * 1.3, -s * 0.5), Color(w, 0.8), lw * 0.8)
		"spin":
			ci.draw_arc(c, s * 0.75, 0.3, TAU - 0.6, 20, w, lw, true)
			var tip := c + Vector2(cos(TAU - 0.6), sin(TAU - 0.6)) * s * 0.75
			ci.draw_line(tip, tip + Vector2(-s * 0.35, -s * 0.1), w, lw)
			ci.draw_line(tip, tip + Vector2(-s * 0.05, s * 0.35), w, lw)
		"poison":
			var pts := PackedVector2Array([c + Vector2(0, -s * 0.9)])
			for k in 13:
				var a := PI * k / 12.0
				pts.append(c + Vector2(cos(a) * s * 0.55, sin(a) * s * 0.55 + s * 0.2))
			ci.draw_colored_polygon(pts, w)
		"volley", "knives", "burst_shot":
			for k in 3:
				var a := (k - 1) * 0.35
				var d := Vector2(cos(-PI / 4.0 + a), sin(-PI / 4.0 + a))
				_arrow(ci, c - d * s * 0.7, c + d * s * 0.8, w, lw * 0.8)
		"wave":
			ci.draw_arc(c + Vector2(-s * 0.4, 0), s * 0.9, -PI * 0.45, PI * 0.45, 14, w, lw * 1.4, true)
			ci.draw_arc(c + Vector2(-s * 0.75, 0), s * 0.75, -PI * 0.4, PI * 0.4, 12, Color(w, 0.45), lw, true)
		"rain":
			for k in 4:
				var x := (k - 1.5) * s * 0.45
				var y := (k % 2) * s * 0.3
				_arrow(ci, c + Vector2(x - s * 0.1, -s * 0.8 + y), c + Vector2(x, s * 0.3 + y), w, lw * 0.7)
		"fire_arrow", "field":
			if info.get("element", "") == "gelo":
				for k in 3:
					var x := (k - 1) * s * 0.55
					ci.draw_colored_polygon(PackedVector2Array([c + Vector2(x - s * 0.22, s * 0.7), c + Vector2(x, -s * (0.5 + 0.3 * (k % 2))), c + Vector2(x + s * 0.22, s * 0.7)]), w)
			else:
				_flame(ci, c + Vector2(0, s * 0.15), s * 0.9, w)
			if t == "fire_arrow":
				_arrow(ci, c + Vector2(-s * 0.8, s * 0.8), c + Vector2(s * 0.3, -s * 0.3), Color(1, 1, 1, 0.9), lw * 0.7)
			else:
				ci.draw_line(c + Vector2(-s, s * 0.8), c + Vector2(s, s * 0.8), Color(w, 0.6), lw)
		"meteor":
			ci.draw_line(c + Vector2(-s * 0.9, -s * 0.9), c + Vector2(-s * 0.1, -s * 0.1), Color(w, 0.45), lw * 2.0)
			ci.draw_circle(c + Vector2(s * 0.15, s * 0.15), s * 0.45, w)
			ci.draw_line(c + Vector2(-s, s * 0.85), c + Vector2(s, s * 0.85), Color(w, 0.6), lw)
		"chain":
			var pts := PackedVector2Array([c + Vector2(s * 0.3, -s), c + Vector2(-s * 0.35, s * 0.05), c + Vector2(s * 0.25, s * 0.05), c + Vector2(-s * 0.3, s)])
			ci.draw_polyline(pts, w, lw * 1.3, true)
		"fissure":
			var pts := PackedVector2Array([c + Vector2(-s, s * 0.6), c + Vector2(-s * 0.4, s * 0.1), c + Vector2(0, s * 0.4), c + Vector2(s * 0.4, -s * 0.2), c + Vector2(s, -s * 0.1)])
			ci.draw_polyline(pts, w, lw * 1.3, true)
		"throw":
			ci.draw_line(c + Vector2(-s, s), c + Vector2(s * 0.5, -s * 0.5), w, lw)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s, -s), c + Vector2(s * 0.3, -s * 0.6), c + Vector2(s * 0.6, -s * 0.3)]), w)
		"explosive":
			var pts := PackedVector2Array()
			for k in 16:
				var rr := s * (0.9 if k % 2 == 0 else 0.4)
				var a := TAU * k / 16.0
				pts.append(c + Vector2(cos(a), sin(a)) * rr)
			ci.draw_colored_polygon(pts, w)
		_:
			ci.draw_circle(c, s * 0.4, w)


static func _arrow(ci: CanvasItem, from: Vector2, to: Vector2, col: Color, lw: float) -> void:
	ci.draw_line(from, to, col, lw)
	var d := (to - from).normalized()
	var n := d.orthogonal()
	var h := lw * 2.6
	ci.draw_colored_polygon(PackedVector2Array([to + d * h * 0.4, to - d * h + n * h * 0.7, to - d * h - n * h * 0.7]), col)


## Chama: gota virada para cima, com miolo claro.
static func _flame(ci: CanvasItem, base: Vector2, s: float, w: Color) -> void:
	var outer := PackedVector2Array([base + Vector2(0, -s * 1.05)])
	var inner := PackedVector2Array([base + Vector2(0, -s * 0.35)])
	for k in 17:
		var a := -PI * 0.0 + PI * k / 16.0 # 0..PI: metade de baixo, da direita p/ esquerda
		outer.append(base + Vector2(cos(a) * s * 0.55, sin(a) * s * 0.45))
		inner.append(base + Vector2(cos(a) * s * 0.28, sin(a) * s * 0.25 + s * 0.12))
	ci.draw_colored_polygon(outer, Color(1.0, 0.72, 0.3).lerp(w, 0.25))
	ci.draw_colored_polygon(inner, Color(1.0, 0.95, 0.7))
