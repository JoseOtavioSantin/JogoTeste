class_name Hazard
extends Node2D
## Ataque "avisado" de chefe: um círculo no chão que vai enchendo e, quando
## fecha, machuca quem estiver dentro (dá tempo de sair de perto).

var grid_pos := Vector2.ZERO
var radius := 1.5 ## tiles
var delay := 1.0 ## segundos até explodir
var damage := 10
var color := Color(1.0, 0.4, 0.3)
var _t := 0.0
var _done := false


static func spawn(parent: Node, at: Vector2, p_radius: float, p_delay: float, p_damage: int, p_color: Color) -> Hazard:
	var h := Hazard.new()
	h.grid_pos = at
	h.radius = p_radius
	h.delay = p_delay
	h.damage = p_damage
	h.color = p_color
	parent.add_child(h)
	if p_damage > 0 and Net.is_host:
		Net.send_hazard(at, p_radius, p_delay, p_color)
	return h


func _ready() -> void:
	position = Game.grid_to_world(grid_pos)
	z_index = -1 # no chão, embaixo dos bonecos


func _process(delta: float) -> void:
	_t += delta
	if not _done and _t >= delay:
		_done = true
		for n in get_tree().get_nodes_in_group("players"):
			var pl := n as Player
			if pl and pl.state.grid_pos.distance_to(grid_pos) <= radius:
				pl.combat.hurt(damage, grid_pos)
		CombatFx.spawn(get_parent(), position + Vector2(0, -4), CombatFx.Kind.BURST, color, radius * Defs.TILE_W * 0.5)
		Sfx.play_at("explosion", position, -6.0)
	if _t >= delay + 0.2:
		queue_free()
	queue_redraw()


func _draw() -> void:
	var k := clampf(_t / delay, 0.0, 1.0)
	var rx := radius * Defs.TILE_W * 0.5 * 1.41
	var ry := rx * 0.5
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, ry / rx))
	draw_circle(Vector2.ZERO, rx, Color(color, 0.12))
	draw_circle(Vector2.ZERO, rx * k, Color(color, 0.3))
	draw_arc(Vector2.ZERO, rx, 0.0, TAU, 32, Color(color, 0.8), 1.5)
	draw_set_transform(Vector2.ZERO)
