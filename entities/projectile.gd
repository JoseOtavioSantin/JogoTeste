class_name Projectile
extends Node2D
## Flecha ou orbe mágico. Anda na grade (em tiles), em linha reta, até
## acertar um bicho, bater em algo sólido (árvore, parede, montanha) ou
## chegar ao alcance máximo.
##  - flecha: acerta 1 bicho (ou atravessa todos, se "pierce")
##  - orbe:   explode em área ("area" > 0) ao tocar em algo

enum Kind { ARROW, ORB, WAVE, KNIFE, SPEAR }

const HIT_RADIUS := 0.5 ## tiles
const FLY_HEIGHT := 12.0 ## px acima do chão

var kind := Kind.ARROW
var grid_pos := Vector2.ZERO
var dir := Vector2.RIGHT ## na grade, normalizado
var speed := 12.0
var max_range := 10.0
var damage := 10
var knock := 0.2
var area := 0.0
var pierce := false
var color := Color.WHITE
var owner_state: PlayerState
## Tiro de inimigo: acerta jogadores (não bichos).
var hostile := false
## Virote de besta (mais grosso).
var bolt := false
## Deixa o chão pegando fogo onde cai: {"radius", "time", "dps", "element"} (vazio = não).
var ground_field := {}
var _trail: CPUParticles2D

var _travel := 0.0
var _hit: Array[Creature] = []
var _t := 0.0


func _ready() -> void:
	position = Game.grid_to_world(grid_pos)
	if hostile and damage > 0 and Net.is_host:
		Net.send_projectile({"g": grid_pos, "d": dir, "s": speed, "r": max_range, "k": kind, "c": color, "a": area, "b": bolt})
	# Rastro brilhante (orbe, onda, flecha de fogo).
	if (kind in [Kind.ORB, Kind.WAVE] or not ground_field.is_empty()) and not Settings.get_value("modo_leve"):
		_trail = CPUParticles2D.new()
		_trail.local_coords = false
		_trail.amount = 24
		_trail.lifetime = 0.35
		_trail.position = Vector2(0, -FLY_HEIGHT)
		_trail.direction = Vector2(0, -1)
		_trail.spread = 180.0
		_trail.initial_velocity_min = 4.0
		_trail.initial_velocity_max = 14.0
		_trail.gravity = Vector2(0, -20)
		_trail.scale_amount_min = 1.0
		_trail.scale_amount_max = 2.2
		var g := Gradient.new()
		g.set_color(0, Color(color.lightened(0.4), 0.9))
		g.set_color(1, Color(color, 0.0))
		_trail.color_ramp = g
		add_child(_trail)
	# Rastro brilhante (orbe, onda, flecha de fogo).
	if (kind in [Kind.ORB, Kind.WAVE] or not ground_field.is_empty()) and not Settings.get_value("modo_leve"):
		_trail = CPUParticles2D.new()
		_trail.local_coords = false
		_trail.amount = 24
		_trail.lifetime = 0.35
		_trail.position = Vector2(0, -FLY_HEIGHT)
		_trail.direction = Vector2(0, -1)
		_trail.spread = 180.0
		_trail.initial_velocity_min = 4.0
		_trail.initial_velocity_max = 14.0
		_trail.gravity = Vector2(0, -20)
		_trail.scale_amount_min = 1.0
		_trail.scale_amount_max = 2.2
		var g := Gradient.new()
		g.set_color(0, Color(color.lightened(0.4), 0.9))
		g.set_color(1, Color(color, 0.0))
		_trail.color_ramp = g
		add_child(_trail)


func _physics_process(delta: float) -> void:
	_t += delta
	var step := speed * delta
	# Passos pequenos para não "pular" um bicho em alta velocidade.
	var parts := int(ceil(step / 0.25))
	for _i in parts:
		grid_pos += dir * (step / parts)
		_travel += step / parts
		if Game.chunks.get_walk_level(Vector2i(grid_pos.round())) != 0:
			_finish()
			return
		if hostile:
			for n in get_tree().get_nodes_in_group("players"):
				var pl := n as Player
				if pl and pl.state.grid_pos.distance_to(grid_pos) <= HIT_RADIUS * 0.9:
					if area <= 0.0:
						pl.combat.hurt(damage, grid_pos - dir)
					_finish()
					return
			if _travel >= max_range:
				_finish()
				return
			continue
		for c in get_tree().get_nodes_in_group("creatures"):
			var cr := c as Creature
			if cr == null or cr.is_dead() or _hit.has(cr):
				continue
			if cr.grid_pos.distance_to(grid_pos) <= HIT_RADIUS + cr.hit_radius():
				if area > 0.0:
					_finish()
					return
				cr.take_hit(damage, grid_pos - dir, knock, owner_state)
				CombatFx.puff(get_parent(), Game.grid_to_world(grid_pos) + Vector2(0, -FLY_HEIGHT), color.lightened(0.3), 6, 50.0, false)
				_hit.append(cr)
				if not pierce:
					_leave_field()
					queue_free()
					return
		if _travel >= max_range:
			_finish()
			return
	position = Game.grid_to_world(grid_pos)
	queue_redraw()


## Chão em chamas onde o tiro parou (flecha incendiária, armas de fogo).
func _leave_field() -> void:
	if ground_field.is_empty() or hostile:
		return
	PowerFx.field(get_parent(), grid_pos, ground_field["radius"], ground_field["time"], ground_field["dps"], ground_field["element"], owner_state)
	ground_field = {}


## Fim do voo: o orbe explode; a flecha só some.
func _finish() -> void:
	_leave_field()
	if area > 0.0:
		if hostile:
			for n in get_tree().get_nodes_in_group("players"):
				var pl := n as Player
				if pl and pl.state.grid_pos.distance_to(grid_pos) <= area:
					pl.combat.hurt(damage, grid_pos)
			CombatFx.spawn(get_parent(), Game.grid_to_world(grid_pos) + Vector2(0, -6), CombatFx.Kind.BURST, color, area * Defs.TILE_W * 0.5)
			queue_free()
			return
		for c in get_tree().get_nodes_in_group("creatures"):
			var cr := c as Creature
			if cr and not cr.is_dead() and cr.grid_pos.distance_to(grid_pos) <= area:
				cr.take_hit(damage, grid_pos, knock, owner_state)
		CombatFx.spawn(get_parent(), Game.grid_to_world(grid_pos) + Vector2(0, -6), CombatFx.Kind.BURST, color, area * Defs.TILE_W * 0.5)
	queue_free()


func _draw() -> void:
	var lift := Vector2(0, -FLY_HEIGHT)
	var s := BuildingRenderer.iso(dir).normalized()
	match kind:
		Kind.ARROW:
			var tail := lift - s * 9.0
			var tip := lift + s * 4.0
			draw_line(tail, tip, Color("6b4428"), (2.4 if bolt else 1.6))
			draw_line(tip, tip - s * 3.0 + s.orthogonal() * 1.8, Color("d8dce4"), 1.4)
			draw_line(tip, tip - s * 3.0 - s.orthogonal() * 1.8, Color("d8dce4"), 1.4)
			draw_line(tail, tail - s * 2.0 + s.orthogonal() * 2.0, color, 1.2)
			draw_line(tail, tail - s * 2.0 - s.orthogonal() * 2.0, color, 1.2)
			if pierce:
				draw_line(lift - s * 16.0, tail, Color(1, 0.95, 0.7, 0.5), 2.0)
		Kind.ORB:
			var pulse := 1.0 + sin(_t * 30.0) * 0.15
			draw_circle(lift, 5.5 * pulse, Color(color, 0.3))
			draw_circle(lift, 3.5 * pulse, color)
			draw_circle(lift + Vector2(-1, -1), 1.4, Color.WHITE)
			draw_line(lift - s * 4.0, lift - s * 11.0, Color(color, 0.4), 3.0)
	# sombra no chão
	draw_circle(Vector2.ZERO, 2.0, Color(0, 0, 0, 0.25))
