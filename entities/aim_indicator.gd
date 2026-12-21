class_name AimIndicator
extends Node2D
## Mira dos poderes lançados num ponto (estilo Albion), desenhada no chão:
##  - segurando a tecla: círculo do ALCANCE em volta do jogador e a ÁREA do
##    poder onde o mouse está (preso ao alcance);
##  - conjurando: a área marcada no ponto escolhido e uma barrinha em cima do
##    boneco enquanto ele fica parado.
## Filho do PlayerCombat (só do jogador local); desenha em coordenadas do mundo.

var combat: PlayerCombat


func _ready() -> void:
	top_level = true
	z_as_relative = false
	z_index = 20


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if combat == null:
		return
	var st := combat.player.state
	var lift := Vector2(0, -st.height_level * Defs.LEVEL_HEIGHT)
	var me := Game.grid_to_world(st.grid_pos) + lift
	var t := Time.get_ticks_msec() * 0.001
	var cf := combat.cast_frac()
	if cf >= 0.0:
		var cinfo := _info_for(combat._cast_slot)
		_area(Game.grid_to_world(combat._cast_point) + lift, cinfo, 0.55 + 0.45 * cf, t)
		var r := Rect2(me + Vector2(-14, -40), Vector2(28, 4))
		draw_rect(r.grow(1.0), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(r.position, Vector2(r.size.x * cf, r.size.y)), Color("f0c860"))
		return
	var info := combat.aiming_info()
	if info.is_empty():
		return
	var rng: float = info.get("range", 6.0)
	_ring(me, rng, Color(1, 1, 1, 0.55), 1.5, t)
	var at := combat._target_point(rng)
	_area(Game.grid_to_world(at) + lift, info, 0.45, t)


func _info_for(slot: int) -> Dictionary:
	var w := combat.weapon()
	if slot < 0 or w == Defs.Item.NONE:
		return {}
	return Defs.power_info(w, combat.player.state.power_loadout(w)[slot])


## Círculo (na grade) de raio r em volta de c, tracejado e girando devagar.
func _ring(c: Vector2, r: float, col: Color, width: float, t: float) -> void:
	var n := 64
	for k in n:
		if k % 2 == 1:
			continue
		var a0 := k * TAU / n + t * 0.3
		var a1 := (k + 1) * TAU / n + t * 0.3
		draw_line(c + BuildingRenderer.iso(Vector2.from_angle(a0) * r), c + BuildingRenderer.iso(Vector2.from_angle(a1) * r), col, width, true)


## Área do poder no chão (cheia, translúcida) com a borda.
func _area(c: Vector2, info: Dictionary, alpha: float, t: float) -> void:
	var r: float = info.get("radius", 0.8)
	var fire: bool = info.get("type", "") in ["meteor", "field"]
	var col := Defs.element_color(info.get("element", ""), Color("ff9a4a") if fire else Color("f0d890"))
	var pts := PackedVector2Array()
	for k in 40:
		pts.append(c + BuildingRenderer.iso(Vector2.from_angle(k * TAU / 40.0) * r))
	draw_colored_polygon(pts, Color(col, 0.18 * alpha + 0.06 * sin(t * 6.0)))
	pts.append(pts[0])
	draw_polyline(pts, Color(col, 0.9 * alpha), 1.5, true)
	draw_circle(c, 1.5, Color(col, alpha))
