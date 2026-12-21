class_name PowerFx
extends Node2D
## Efeitos dos poderes das armas que ficam no mundo por um tempo:
##   FIELD   -> chão em chamas / congelado / arcano: machuca quem estiver dentro
##   METEOR  -> marca no chão; a bola cai do céu, explode e deixa o chão queimando
##   RAIN    -> flechas caindo do céu numa área
##   CHAIN   -> desenho do raio pulando entre os inimigos (o dano já foi dado)
##   FISSURE -> o chão abre em linha reta, ferindo e atordoando
## O dano só é dado por quem lançou (cada jogador cuida do seu, como os tiros).
## O visual bonito (brilho, partículas, luz, fumaça) vem de Vfx.
## Criar com os PowerFx.field/meteor/... passando o nó com Y-sort.

enum Kind { FIELD, METEOR, RAIN, CHAIN, FISSURE }

const TICK := 0.5 ## s entre os danos do chão
const METEOR_FROM := Vector2(-80, -280) ## de onde a bola vem (px, relativo ao alvo)

var kind := Kind.FIELD
var grid_pos := Vector2.ZERO
var radius := 1.5
var duration := 3.0
var damage := 0
var dps := 0
var element := "fogo"
var color := Color("ff7a2a")
var owner_state: PlayerState
var p := {} ## números do poder (meteoro, chuva, fenda)
var points := PackedVector2Array() ## CHAIN: pontos na tela

var _t := 0.0
var _tick := 0.0
var _done := false
var _drops: Array = [] # RAIN: [tempo, posição na grade, acertou?]
var _hit: Array = [] # FISSURE: bichos já acertados
var _seed := 0
var _fire: CPUParticles2D # FIELD: chamas
var _light: PointLight2D # FIELD/METEOR: luz no chão
var _ball: Node2D # METEOR: a bola caindo (leva o rastro)
var _dust_step := 0 # FISSURE: até onde já levantou poeira


# --- Criar ---------------------------------------------------------------------

static func field(parent: Node, at: Vector2, p_radius: float, p_time: float, p_dps: int, p_element: String, by: PlayerState) -> PowerFx:
	var f := PowerFx.new()
	f.kind = Kind.FIELD
	f.grid_pos = at
	f.radius = p_radius
	f.duration = p_time
	f.dps = p_dps
	f.element = p_element
	f.color = Defs.element_color(p_element, Color("b07ae8"))
	f.owner_state = by
	parent.add_child(f)
	return f


static func meteor(parent: Node, at: Vector2, info: Dictionary, by: PlayerState) -> PowerFx:
	var f := PowerFx.new()
	f.kind = Kind.METEOR
	f.grid_pos = at
	f.radius = info["radius"]
	f.duration = info["delay"]
	f.damage = info["damage"]
	f.element = "gelo" if info["element"] == "gelo" else "fogo"
	f.color = Defs.element_color(f.element, Color("ff7a2a"))
	f.p = info
	f.owner_state = by
	parent.add_child(f)
	return f


static func rain(parent: Node, at: Vector2, info: Dictionary, col: Color, by: PlayerState) -> PowerFx:
	var f := PowerFx.new()
	f.kind = Kind.RAIN
	f.grid_pos = at
	f.radius = info["radius"]
	f.duration = info["duration"] + 0.4
	f.damage = info["damage"]
	f.color = col
	f.p = info
	f.owner_state = by
	parent.add_child(f)
	return f


static func chain(parent: Node, world_points: PackedVector2Array, col: Color) -> PowerFx:
	var f := PowerFx.new()
	f.kind = Kind.CHAIN
	f.points = world_points
	f.duration = 0.35
	f.color = col
	f.z_index = 40
	parent.add_child(f)
	return f


static func fissure(parent: Node, from: Vector2, dir: Vector2, info: Dictionary, by: PlayerState) -> PowerFx:
	var f := PowerFx.new()
	f.kind = Kind.FISSURE
	f.grid_pos = from
	f.damage = info["damage"]
	f.p = info.duplicate()
	f.p["dir"] = dir
	f.duration = 1.3
	f.color = Color("d8b080")
	f.owner_state = by
	parent.add_child(f)
	return f


# --- Andamento -----------------------------------------------------------------

func _ready() -> void:
	_seed = randi()
	if kind != Kind.CHAIN:
		position = Game.grid_to_world(grid_pos)
	match kind:
		Kind.FIELD:
			material = Vfx.unshaded_mat()
			_start_field()
		Kind.METEOR:
			material = Vfx.unshaded_mat()
			_start_meteor()
			Sfx.play_at("magic", position, -4.0, 0.7)
		Kind.RAIN:
			var n: int = p["count"]
			for i in n:
				var a := randf() * TAU
				var r := randf() * radius # mais flechas perto do centro
				_drops.append([randf() * float(p["duration"]), grid_pos + Vector2(cos(a), sin(a)) * r, false])
			Sfx.play_at("bow", position, -2.0, 0.6)
		Kind.CHAIN:
			material = Vfx.add_mat()
			var parent := get_parent()
			for i in range(1, points.size()):
				Vfx.flash(parent, points[i], color, 16.0, 0.3, 1.0, 1.5)
				Vfx.sparks(parent, points[i], color.lightened(0.4), 7, 100.0, 0.35)
			if points.size() > 1:
				Vfx.light(parent, points[points.size() / 2], color, 2.0, 140.0, 0.35)
		Kind.FISSURE:
			Sfx.play_at("slam", position, 0.0, 0.8)
			Game.shake(3.0)


func _process(delta: float) -> void:
	_t += delta
	match kind:
		Kind.FIELD:
			_tick -= delta
			if _tick <= 0.0 and _t < duration:
				_tick = TICK
				for c in _creatures():
					if c.grid_pos.distance_to(grid_pos) <= radius + c.hit_radius() * 0.5:
						Vfx.quiet_hits = true
						c.take_hit(maxi(1, int(round(dps * TICK))), grid_pos, 0.0, owner_state)
						Vfx.quiet_hits = false
						c._flash = minf(c._flash, 0.3) # não fica piscando branco dentro do fogo
						if element == "gelo":
							c.slow(1.0, owner_state)
			if _t >= duration and _fire and _fire.emitting:
				_fire.emitting = false # as últimas chamas sobem e somem
			if _light:
				var fade := clampf((duration + 0.5 - _t) / 0.8, 0.0, 1.0) * clampf(_t / 0.2, 0.0, 1.0)
				_light.energy = (1.2 + 0.25 * sin(_t * 17.0) + 0.15 * sin(_t * 31.0)) * fade * CaveView.darkness
		Kind.METEOR:
			if _ball:
				var k := clampf(_t / duration, 0.0, 1.0)
				_ball.position = METEOR_FROM.lerp(Vector2(0, -6), k * k)
			if not _done and _t >= duration:
				_done = true
				_impact()
		Kind.RAIN:
			for d: Array in _drops:
				if not d[2] and _t >= d[0] + 0.22:
					d[2] = true
					for c in _creatures():
						if c.grid_pos.distance_to(d[1]) <= 0.7 + c.hit_radius() * 0.5:
							c.take_hit(damage, d[1], 0.1, owner_state)
					CombatFx.puff(get_parent(), Game.grid_to_world(d[1]), Color(0.75, 0.65, 0.5), 4, 30.0)
		Kind.FISSURE:
			var length: float = p["length"]
			var reach := minf(_t / 0.45, 1.0) * length
			var dir: Vector2 = p["dir"]
			# poeira e lascas subindo conforme a fenda avança
			while _dust_step * 0.9 < reach:
				var at := Game.grid_to_world(grid_pos + dir * (_dust_step * 0.9))
				Vfx.smoke(get_parent(), at + Vector2(0, -4), 4, 14.0, Color(0.55, 0.47, 0.38, 0.5), 0.8)
				CombatFx.puff(get_parent(), at, Color(0.55, 0.5, 0.45), 5, 60.0)
				_dust_step += 1
			for c in _creatures():
				if _hit.has(c):
					continue
				var to: Vector2 = c.grid_pos - grid_pos
				var along := to.dot(dir)
				if along >= 0.0 and along <= reach and absf(to.cross(dir)) <= 0.8 + c.hit_radius() * 0.5:
					_hit.append(c)
					c.take_hit(damage, c.grid_pos - dir, 0.3, owner_state)
					c.stun(p["stun_time"], owner_state)
	var end := duration + (0.8 if kind == Kind.FIELD else 0.0) + (0.4 if kind == Kind.METEOR else 0.0)
	if _t >= end:
		queue_free()
		return
	queue_redraw()


func _creatures() -> Array[Creature]:
	var out: Array[Creature] = []
	for n in get_tree().get_nodes_in_group("creatures"):
		var c := n as Creature
		if c and not c.is_dead():
			out.append(c)
	return out


## Chão em chamas: chamas de partículas, brasas, marca queimada e luz tremendo.
func _start_field() -> void:
	var e := _ell(radius)
	if element == "gelo":
		# névoa fria subindo devagar
		_fire = Vfx.flames(self, e, Color(0.6, 0.85, 1.0, 0.5), 0.45)
		_fire.gravity = Vector2(0, -6)
		_fire.initial_velocity_min = 3.0
		_fire.initial_velocity_max = 10.0
		_fire.lifetime = 1.2
		_fire.color_ramp = Vfx.ramp([Color(0.8, 0.95, 1.0, 0.0), Color(0.75, 0.92, 1.0, 0.5), Color(0.6, 0.85, 1.0, 0.0)], [0.0, 0.3, 1.0])
		Vfx.scorch(get_parent(), position, e.x, duration + 2.5, Color(0.8, 0.93, 1.0))
	else:
		_fire = Vfx.flames(self, e, color)
		_embers(e)
		Vfx.scorch(get_parent(), position, e.x, duration + 4.0)
	_light = Vfx.light(self, Vector2(0, -8), color, 1.2, e.x * 3.4, 0.0)


## Brasas subindo bem alto (pontinhos que brilham).
func _embers(e: Vector2) -> void:
	if Vfx.leve():
		return
	var b := CPUParticles2D.new()
	b.amount = int(6 + radius * 6)
	b.lifetime = 1.3
	b.randomness = 0.6
	b.texture = Vfx.soft_tex()
	b.material = Vfx.add_mat()
	b.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	b.emission_rect_extents = e * 0.6
	b.direction = Vector2(0, -1)
	b.spread = 25.0
	b.initial_velocity_min = 25.0
	b.initial_velocity_max = 55.0
	b.gravity = Vector2(0, -10)
	b.scale_amount_min = 0.04
	b.scale_amount_max = 0.08
	b.color_ramp = Vfx.ramp([Color(1, 0.9, 0.5, 1), Color(color, 0.8), Color(color, 0.0)], [0.0, 0.5, 1.0])
	b.position = Vector2(0, -4)
	add_child(b)
	b.emitting = true


## Meteoro: bola com brilho, rastro de fogo e luz que vai chegando no chão.
func _start_meteor() -> void:
	_ball = Node2D.new()
	_ball.position = METEOR_FROM
	add_child(_ball)
	var glow := Sprite2D.new()
	glow.texture = Vfx.soft_tex()
	glow.material = Vfx.add_mat()
	glow.modulate = color
	glow.scale = Vector2.ONE * 0.75
	_ball.add_child(glow)
	if not Vfx.leve():
		var tr := CPUParticles2D.new()
		tr.local_coords = false
		tr.amount = 46
		tr.lifetime = 0.5
		tr.texture = Vfx.soft_tex()
		tr.material = Vfx.add_mat()
		tr.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
		tr.emission_sphere_radius = 4.0
		tr.direction = Vector2(-0.3, -1)
		tr.spread = 30.0
		tr.initial_velocity_min = 5.0
		tr.initial_velocity_max = 20.0
		tr.scale_amount_min = 0.2
		tr.scale_amount_max = 0.36
		tr.scale_amount_curve = Vfx.curve([Vector2(0, 1), Vector2(1, 0.15)])
		if element == "gelo":
			tr.color_ramp = Vfx.ramp([Color(1, 1, 1, 0.9), Color(0.6, 0.85, 1.0, 0.6), Color(0.4, 0.6, 0.9, 0.0)], [0.0, 0.4, 1.0])
		else:
			tr.color_ramp = Vfx.ramp([Color(1, 0.95, 0.7, 0.95), Color(1.0, 0.55, 0.15, 0.75), Color(0.35, 0.12, 0.05, 0.0)], [0.0, 0.35, 1.0])
		_ball.add_child(tr)
		tr.emitting = true
	_light = Vfx.light(self, Vector2(0, -10), color, 0.0, _ell(radius).x * 3.0, 0.0)
	if _light:
		var tw := _light.create_tween()
		tw.tween_property(_light, "energy", 1.6 * CaveView.darkness, duration).set_ease(Tween.EASE_IN)


func _impact() -> void:
	for c in _creatures():
		if c.grid_pos.distance_to(grid_pos) <= radius + c.hit_radius() * 0.5:
			c.take_hit(damage, grid_pos, 0.7, owner_state)
	if _ball:
		_ball.queue_free()
		_ball = null
	if _light:
		_light.queue_free()
		_light = null
	var parent := get_parent()
	var px := _ell(radius).x
	var gelo := element == "gelo"
	Vfx.explosion(parent, position, color, px, not gelo)
	Vfx.flash(parent, position + Vector2(0, -2), color, px * 1.6, 0.5, 0.5, 1.2) # onda de calor deitada
	CombatFx.puff(parent, position, Color(0.45, 0.38, 0.32), 14, 110.0) # pedras
	if gelo:
		Vfx.sparks(parent, position + Vector2(0, -6), Color(0.85, 0.95, 1.0), 22, 160.0, 0.6, true)
		Vfx.scorch(parent, position, px * 0.9, 5.0, Color(0.85, 0.95, 1.0))
	Sfx.play_at("explosion", position, -2.0)
	Game.shake(7.0)
	if float(p.get("field_time", 0.0)) > 0.0:
		PowerFx.field(parent, grid_pos, radius * 0.85, p["field_time"], int(p.get("dps", 5)), element, owner_state)


# --- Desenho -------------------------------------------------------------------

## Meio-eixos (px) da elipse no chão para um raio em tiles.
func _ell(r: float) -> Vector2:
	var x := r * Defs.TILE_W * 0.5 * 1.41
	return Vector2(x, x * 0.5)


func _draw() -> void:
	match kind:
		Kind.FIELD: _draw_field()
		Kind.METEOR: _draw_meteor()
		Kind.RAIN: _draw_rain()
		Kind.CHAIN: _draw_chain()
		Kind.FISSURE: _draw_fissure()


func _draw_field() -> void:
	var fade := clampf((duration + 0.8 - _t) / 0.8, 0.0, 1.0) * clampf(_t / 0.25, 0.0, 1.0)
	var e := _ell(radius)
	var soft := Vfx.soft_tex()
	# brilho no chão (suave, sem borda)
	var flick := 1.0 + 0.08 * sin(_t * 13.0)
	draw_texture_rect(soft, Rect2(-e * 1.25 * flick, e * 2.5 * flick), false, Color(color, 0.42 * fade))
	draw_texture_rect(soft, Rect2(-e * 0.7, e * 1.4), false, Color(color.lightened(0.3), 0.3 * fade))
	if element != "gelo":
		return
	# cristais de gelo espetados no chão
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var grow := clampf(_t / 0.3, 0.0, 1.0)
	for i in int(7 + radius * 5):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 0.9
		var base := Vector2(cos(a) * e.x, sin(a) * e.y) * r
		var h := maxf(rng.randf_range(5.0, 11.0) * fade * grow, 0.5)
		var w := rng.randf_range(1.6, 2.8)
		var lean := rng.randf_range(-2.0, 2.0)
		draw_colored_polygon(PackedVector2Array([base + Vector2(-w, 0), base + Vector2(lean, -h), base + Vector2(w, 0)]),
			Color(0.75, 0.92, 1.0, 0.9 * fade))
		draw_colored_polygon(PackedVector2Array([base + Vector2(0, 0.01), base + Vector2(lean, -h), base + Vector2(w, 0)]),
			Color(0.55, 0.78, 0.98, 0.9 * fade))
		draw_line(base + Vector2(lean, -h), base + Vector2(lean * 0.5 - w * 0.4, -h * 0.4), Color(1, 1, 1, 0.9 * fade), 1.0)


func _draw_meteor() -> void:
	if _done:
		return
	var k := clampf(_t / duration, 0.0, 1.0)
	var e := _ell(radius)
	# aviso no chão que vai fechando + sombra crescendo
	draw_texture_rect(Vfx.soft_tex(), Rect2(-e * 1.1, e * 2.2), false, Color(color, 0.25 + 0.25 * k))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, e.x, 0.0, TAU, 48, Color(color.lightened(0.3), 0.9), 2.0, true)
	draw_arc(Vector2.ZERO, maxf(e.x * (1.0 - k), 1.0), 0.0, TAU, 40, Color(color, 0.7), 1.5, true)
	draw_circle(Vector2.ZERO, 3.0 + 9.0 * k, Color(0, 0, 0, 0.35 * k))
	draw_set_transform(Vector2.ZERO)
	# a pedra (o brilho e o rastro estão no _ball)
	if _ball == null:
		return
	var pos := _ball.position
	var size := 6.0 + 3.0 * k
	if element == "gelo":
		var pts := PackedVector2Array([pos + Vector2(0, -size * 1.3), pos + Vector2(size, 0), pos + Vector2(0, size * 1.3), pos + Vector2(-size, 0)])
		draw_colored_polygon(pts, Color(0.88, 0.97, 1.0))
		draw_colored_polygon(PackedVector2Array([pos, pos + Vector2(size, 0), pos + Vector2(0, size * 1.3)]), Color(0.6, 0.82, 0.98))
	else:
		draw_circle(pos, size, Color("5a2e20"))
		draw_circle(pos + Vector2(-1.5, -1.5), size * 0.7, Color("ff8a2a"))
		draw_circle(pos + Vector2(-2.5, -2.5), size * 0.35, Color(1, 0.95, 0.7))


func _draw_rain() -> void:
	var e := _ell(radius)
	var a := clampf(1.0 - (_t - duration + 0.4) / 0.4, 0.0, 1.0)
	draw_texture_rect(Vfx.soft_tex(), Rect2(-e * 1.1, e * 2.2), false, Color(color, 0.18 * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, e.x, 0.0, TAU, 40, Color(color, 0.6 * a), 1.5, true)
	draw_set_transform(Vector2.ZERO)
	for d: Array in _drops:
		var local := Game.grid_to_world(d[1]) - position
		var f: float = (_t - d[0]) / 0.22
		if f < 0.0:
			continue
		if f < 1.0:
			var tip := local + Vector2(6, -90) * (1.0 - f)
			draw_line(tip + Vector2(-5, -26), tip, Color(1, 1, 1, 0.18), 1.0) # risco do movimento
			draw_line(tip + Vector2(-2, -11), tip, Color("6b4428"), 1.6)
			draw_line(tip + Vector2(-0.6, -3), tip, Color("d8dce4"), 2.0)
		elif f < 6.0:
			# flecha espetada no chão, sumindo
			var fade := clampf(1.0 - (f - 1.0) / 5.0, 0.0, 1.0)
			draw_line(local + Vector2(-1.5, -7), local, Color("6b4428", fade), 1.4)
			draw_line(local + Vector2(-2.5, -8), local + Vector2(-0.5, -8), Color(color, fade), 1.2)


func _draw_chain() -> void:
	var a := clampf(1.0 - _t / duration, 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed + int(_t * 30.0) # treme
	for i in points.size() - 1:
		var p0 := points[i]
		var p1 := points[i + 1]
		var pts := PackedVector2Array([p0])
		var nrm := (p1 - p0).orthogonal().normalized()
		var n := 8
		for j in range(1, n):
			pts.append(p0.lerp(p1, float(j) / n) + nrm * rng.randf_range(-7.0, 7.0))
		pts.append(p1)
		draw_polyline(pts, Color(color, 0.25 * a), 9.0)
		draw_polyline(pts, Color(color, 0.6 * a), 4.0)
		draw_polyline(pts, Color(1, 1, 1, a), 1.6)
		# galhinho saindo do meio
		var mid := pts[n / 2]
		draw_line(mid, mid + nrm.rotated(rng.randf_range(-0.6, 0.6)) * rng.randf_range(6.0, 12.0), Color(color, 0.6 * a), 1.2)


func _draw_fissure() -> void:
	var length: float = p["length"]
	var dir: Vector2 = p["dir"]
	var reach := minf(_t / 0.45, 1.0) * length
	var fade := clampf((duration - _t) / 0.5, 0.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var prev := Vector2.ZERO
	var steps := int(length / 0.35)
	for i in range(1, steps + 1):
		var along := i * 0.35
		var side := rng.randf_range(-0.25, 0.25)
		if along > reach:
			break
		var g := dir * along + dir.orthogonal() * side
		var s := Game.grid_to_world(grid_pos + g) - position
		var wd := 4.0 * (1.0 - along / length) + 1.5
		draw_line(prev, s, Color(0.1, 0.07, 0.05, 0.9 * fade), wd + 1.5)
		draw_line(prev + Vector2(0, -0.5), s + Vector2(0, -0.5), Color(1.0, 0.7, 0.35, 0.7 * fade), maxf(wd * 0.35, 1.0))
		prev = s
