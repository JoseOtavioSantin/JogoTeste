class_name WorldStatus
extends Control
## Cantinho de cima: dia/hora (sol ou lua) e o medidor do Despertar
## (ataques à base). Fica embaixo do quadro do personagem.

var raids: Raids


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	position = Vector2(16, 112)
	custom_minimum_size = Vector2(230, 44)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_PASS
	tooltip_text = "Despertar: sobe com o tempo e com as máquinas.\nCheio = ataque à base (monstros roubam o estoque).\nTorres de defesa ajudam."


var _redraw_t := 0.0


func _process(delta: float) -> void:
	_redraw_t -= delta
	if _redraw_t <= 0.0:
		_redraw_t = 0.25
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.07, 0.06, 0.09, 0.72))
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiStyle.PANEL_BORDER, 0.8), false, 1.5)
	# Sol/lua.
	var night := Game.night_amount()
	var c := Vector2(16, 14)
	if night < 0.5:
		draw_circle(c, 6.0, Color("ffd860"))
		for k in 8:
			var a := k * TAU / 8.0
			draw_line(c + Vector2.from_angle(a) * 8.0, c + Vector2.from_angle(a) * 10.5, Color("ffd860"), 1.2)
	else:
		draw_circle(c, 6.5, Color("dde6ff"))
		draw_circle(c + Vector2(3, -2), 5.5, Color(0.07, 0.06, 0.09))
	var mins := int(Game.day_phase() * 24.0 * 60.0)
	var txt := "Dia %d  ·  %02d:%02d" % [Game.day_number(), mins / 60, mins % 60]
	draw_string_outline(font, Vector2(32, 19), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(32, 19), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UiStyle.TEXT)
	# Medidor do Despertar.
	var v := raids.level() / 100.0 if raids else 0.0
	var r := Rect2(8, 28, size.x - 16, 8)
	draw_rect(r, Color(0, 0, 0, 0.6))
	var col := Color("8a6ad8").lerp(Color("ff5a4a"), smoothstep(0.6, 1.0, v))
	if v >= 0.8:
		col = col.lightened(0.25 * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.01)))
	draw_rect(Rect2(r.position, Vector2(r.size.x * v, r.size.y)), col)
	draw_string(font, Vector2(r.end.x - 70, 25), "Despertar", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, UiStyle.TEXT_DIM)
