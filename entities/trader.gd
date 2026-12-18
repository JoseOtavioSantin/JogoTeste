class_name Trader
extends Node2D
## O mascate: fica ao lado do acampamento com a carroça. As trocas mudam
## todo dia (Defs.trades_today). E perto dele abre as trocas (StationPanel).

var _t := 0.0


## Onde ele fica (tile do mundo): à direita do acampamento.
static func spot() -> Vector2:
	return WorldGen.TRADER_SPOT


func _ready() -> void:
	position = Game.grid_to_world(spot())
	add_to_group("trader")


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _draw() -> void:
	# Carroça atrás dele.
	var cart := Vector2(18, -4)
	draw_colored_polygon(PackedVector2Array([cart + Vector2(-14, 0), cart + Vector2(14, -6), cart + Vector2(14, -16), cart + Vector2(-14, -10)]), Color("7a5232"))
	draw_colored_polygon(PackedVector2Array([cart + Vector2(-14, -10), cart + Vector2(14, -16), cart + Vector2(10, -28), cart + Vector2(-12, -22)]), Color("d8c8a0"))
	draw_line(cart + Vector2(-14, -10), cart + Vector2(14, -16), Color("8a6a4a"), 1.0)
	for w in [Vector2(-8, 1), Vector2(9, -3)]:
		draw_circle(cart + w, 4.5, Color("3a2418"))
		draw_circle(cart + w, 2.0, Color("8a6a4a"))
	# Sombra e corpo.
	var pts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		pts.append(Vector2(cos(a) * 7.0, sin(a) * 2.6))
	draw_colored_polygon(pts, Color(0, 0, 0, 0.35))
	var bob := sin(_t * 2.0) * 0.6
	draw_rect(Rect2(-4, -12 + bob, 8, 11), Color("6a3a6a")) # manto
	draw_colored_polygon(PackedVector2Array([Vector2(-5, -1), Vector2(5, -1), Vector2(4, -12 + bob), Vector2(-4, -12 + bob)]), Color("7a4a7a"))
	draw_circle(Vector2(0, -15 + bob), 3.6, Color("e8c0a0")) # rosto
	draw_colored_polygon(PackedVector2Array([Vector2(-6, -17 + bob), Vector2(6, -17 + bob), Vector2(0, -25 + bob)]), Color("3a6a8a")) # chapéu
	draw_rect(Rect2(-7, -17.5 + bob, 14, 1.5), Color("2a4a6a"))
	draw_circle(Vector2(1.5, -15 + bob), 0.6, Color.BLACK)
	draw_rect(Rect2(4, -9 + bob, 4, 5), Color("a87a3a")) # bolsa
	# Nome em cima.
	var font := ThemeDB.fallback_font
	var title := "Mascate"
	var w := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
	draw_string_outline(font, Vector2(-w / 2.0, -30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0, 0, 0, 0.8))
	draw_string(font, Vector2(-w / 2.0, -30), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color("f0d080"))
