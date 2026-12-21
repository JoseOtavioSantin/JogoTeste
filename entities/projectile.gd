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
var _glow: Sprite2D
var _light: PointLight2D
## Nível de altura em que o tiro voa (começa no de quem atirou e acompanha o
## terreno: desce morro e sobe 1 nível por vez; paredão mais alto segura).
var level := -1
var _vis_level := 0.0

var _travel := 0.0
var _hit: Array[Creature] = []
var _t := 0.0


func _ready() -> void:
	if level < 0:
		# Altura de quem atirou (o tiro nasce um pouco à frente dele).
		level = maxi(Game.chunks.get_walk_level(Vector2i((grid_pos - dir * 0.4).round())), 0) if Game.chunks else 0
	_vis_level = level
	position = Game.grid_to_world(grid_pos)
	if hostile and damage > 0 and Net.is_host:
		Net.send_projectile({"g": grid_pos, "d": dir, "s": speed, "r": max_range, "k": kind, "c": color, "a": area, "b": bolt})
	# Rastro brilhante (orbe, onda, flecha de fogo) + brilho e luz em volta.
	var magic := kind in [Kind.ORB, Kind.WAVE] or not ground_field.is_empty()
	if magic and not Vfx.leve():
		_trail = CPUParticles2D.new()
		_trail.local_coords = false
		_trail.amount = 36
		_trail.lifetime = 0.4
		_trail.position = Vector2(0, -FLY_HEIGHT)
		_trail.texture = Vfx.soft_tex()
		_trail.material = Vfx.add_mat()
		_trail.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		_trail.emission_sphere_radius = 2.5
		_trail.direction = Vector2(0, -1)
		_trail.spread = 180.0
		_trail.initial_velocity_min = 3.0
		_trail.initial_velocity_max = 12.0
		_trail.gravity = Vector2(0, -20)
		_trail.scale_amount_min = 0.12
		_trail.scale_amount_max = 0.24
		_trail.scale_amount_curve = Vfx.curve([Vector2(0, 1), Vector2(1, 0.1)])
		_trail.color_ramp = Vfx.ramp([Color(1, 1, 1, 0.9), Color(color.lightened(0.2), 0.7), Color(color, 0.0)], [0.0, 0.3, 1.0])
		add_child(_trail)
	if magic:
		_glow = Sprite2D.new()
		var glow := _glow
		glow.texture = Vfx.soft_tex()
		glow.material = Vfx.add_mat()
		glow.modulate = Color(color, 0.85)
		glow.position = Vector2(0, -FLY_HEIGHT)
		glow.scale = Vector2.ONE * (0.42 if kind == Kind.ORB else 0.3)
		add_child(glow)
		_light = Vfx.light(self, Vector2(0, -FLY_HEIGHT), color, 1.0, 70.0, 0.0)


func _physics_process(delta: float) -> void:
	_t += delta
	var step := speed * delta
	# Passos pequenos para não "pular" um bicho em alta velocidade.
	var parts := int(ceil(step / 0.25))
	for _i in parts:
		grid_pos += dir * (step / parts)
		_travel += step / parts
		var lvl := Game.chunks.get_move_level(Vector2i(grid_pos.round()))
		# Sólido (parede, rocha), tronco de árvore ou paredão 2+ níveis acima: para.
		if lvl < 0 or lvl > level + 1 or Game.chunks.trunk_hit(grid_pos, 0.05):
			_finish()
			return
		level = lvl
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
				Vfx.hit(get_parent(), Game.grid_to_world(grid_pos) + Vector2(0, -FLY_HEIGHT), color.lightened(0.3))
				_hit.append(cr)
				if not pierce:
					_leave_field()
					queue_free()
					return
		if _travel >= max_range:
			_finish()
			return
	position = Game.grid_to_world(grid_pos)
	_vis_level = move_toward(_vis_level, level, delta * 8.0)
	var lift := Vector2(0, -FLY_HEIGHT - _vis_level * Defs.LEVEL_HEIGHT)
	for n: Node2D in [_trail, _glow, _light]:
		if n:
			n.position = lift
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
			Vfx.explosion(get_parent(), Game.grid_to_world(grid_pos), color, area * Defs.TILE_W * 0.5, color.r > color.b)
			queue_free()
			return
		for c in get_tree().get_nodes_in_group("creatures"):
			var cr := c as Creature
			if cr and not cr.is_dead() and cr.grid_pos.distance_to(grid_pos) <= area:
				cr.take_hit(damage, grid_pos, knock, owner_state)
		Vfx.explosion(get_parent(), Game.grid_to_world(grid_pos), color, area * Defs.TILE_W * 0.5, color.r > color.b)
	queue_free()


func _draw() -> void:
	var ground := Vector2(0, -_vis_level * Defs.LEVEL_HEIGHT)
	var lift := ground + Vector2(0, -FLY_HEIGHT)
	var s := BuildingRenderer.iso(dir).normalized()
	match kind:
		Kind.ARROW:
			var tail := lift - s * 9.0
			var tip := lift + s * 4.0
			draw_line(tail, tail - s * 16.0, Color(1, 1, 1, 0.16), 1.0) # risco do movimento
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
	draw_circle(ground, 2.0, Color(0, 0, 0, 0.25))
