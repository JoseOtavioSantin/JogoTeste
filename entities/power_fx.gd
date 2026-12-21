class_name PowerFx
extends Node2D
## Efeitos dos poderes das armas que ficam no mundo por um tempo:
##   FIELD   -> chão em chamas / congelado / arcano: machuca quem estiver dentro
##   METEOR  -> marca no chão; a bola cai do céu, explode e deixa o chão queimando
##   RAIN    -> flechas caindo do céu numa área
##   CHAIN   -> desenho do raio pulando entre os inimigos (o dano já foi dado)
##   FISSURE -> o chão abre em linha reta, ferindo e atordoando
## O dano só é dado por quem lançou (cada jogador cuida do seu, como os tiros).
## Criar com os PowerFx.field/meteor/... passando o nó com Y-sort.

enum Kind { FIELD, METEOR, RAIN, CHAIN, FISSURE }

const TICK := 0.5 ## s entre os danos do chão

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
	# Brilha no escuro (a noite/caverna não apaga o fogo).
	if kind != Kind.RAIN and kind != Kind.FISSURE:
		var m := CanvasItemMaterial.new()
		m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
		material = m
	if kind != Kind.CHAIN:
		position = Game.grid_to_world(grid_pos)
	match kind:
		Kind.FIELD:
			_embers()
		Kind.METEOR:
			Sfx.play_at("magic", position, -4.0, 0.7)
		Kind.RAIN:
			var n: int = p["count"]
			for i in n:
				var a := randf() * TAU
				var r := sqrt(randf()) * radius
				_drops.append([randf() * float(p["duration"]), grid_pos + Vector2(cos(a), sin(a)) * r, false])
			Sfx.play_at("bow", position, -2.0, 0.6)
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
						c.take_hit(maxi(1, int(round(dps * TICK))), grid_pos, 0.0, owner_state)
						if element == "gelo":
							c.slow(1.0)
		Kind.METEOR:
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
			for c in _creatures():
				if _hit.has(c):
					continue
				var to: Vector2 = c.grid_pos - grid_pos
				var along := to.dot(dir)
				if along >= 0.0 and along <= reach and absf(to.cross(dir)) <= 0.8 + c.hit_radius() * 0.5:
					_hit.append(c)
					c.take_hit(damage, c.grid_pos - dir, 0.3, owner_state)
					c.stun(p["stun_time"])
	var end := duration + (0.5 if kind == Kind.FIELD else 0.0) + (0.4 if kind == Kind.METEOR else 0.0)
	if _t >= end:
		queue_free()
		return
	queue_redraw()


func _impact() -> void:
	for c in _creatures():
		if c.grid_pos.distance_to(grid_pos) <= radius + c.hit_radius() * 0.5:
			c.take_hit(damage, grid_pos, 0.7, owner_state)
	var parent := get_parent()
	CombatFx.spawn(parent, position + Vector2(0, -4), CombatFx.Kind.BURST, color, radius * Defs.TILE_W * 0.6)
	CombatFx.spawn(parent, position, CombatFx.Kind.RING, color, radius * Defs.TILE_W * 0.75)
	CombatFx.puff(parent, position, color.lightened(0.3), 24, 90.0)
	CombatFx.puff(parent, position, Color(0.3, 0.27, 0.25), 14, 50.0)
	Sfx.play_at("explosion", position, -2.0)
	Game.shake(6.0)
	if float(p.get("field_time", 0.0)) > 0.0:
		PowerFx.field(parent, grid_pos, radius * 0.85, p["field_time"], int(p.get("dps", 5)), element, owner_state)


func _creatures() -> Array[Creature]:
	var out: Array[Creature] = []
	for n in get_tree().get_nodes_in_group("creatures"):
		var c := n as Creature
		if c and not c.is_dead():
			out.append(c)
	return out


## Faíscas subindo do chão em chamas (ou flocos caindo no congelado).
func _embers() -> void:
	if Settings.get_value("modo_leve"):
		return
	var e := CPUParticles2D.new()
	e.use_parent_material = true
	e.amount = int(10 + radius * 10)
	e.lifetime = 0.9
	e.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	e.emission_rect_extents = Vector2(radius * Defs.TILE_W * 0.6, radius * Defs.TILE_H * 0.6)
	e.direction = Vector2(0, -1)
	e.spread = 20.0
	e.initial_velocity_min = 12.0
	e.initial_velocity_max = 30.0
	e.gravity = Vector2(0, 20) if element == "gelo" else Vector2(0, -10)
	e.scale_amount_min = 1.0
	e.scale_amount_max = 2.0
	var g := Gradient.new()
	g.set_color(0, Color(color.lightened(0.35), 1.0))
	g.set_color(1, Color(color, 0.0))
	e.color_ramp = g
	add_child(e)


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
	var fade := clampf((duration + 0.5 - _t) / 0.5, 0.0, 1.0) * clampf(_t / 0.25, 0.0, 1.0)
	var e := _ell(radius)
	# brasa no chão
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, e.x, Color(color.darkened(0.4), 0.35 * fade))
	draw_circle(Vector2.ZERO, e.x * 0.7, Color(color, 0.25 * fade))
	draw_set_transform(Vector2.ZERO)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	if element == "gelo":
		# cristais de gelo espetados no chão
		for i in int(6 + radius * 5):
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf())
			var base := Vector2(cos(a) * e.x, sin(a) * e.y) * r
			var h := rng.randf_range(4.0, 9.0) * fade
			var w := rng.randf_range(1.5, 2.5)
			draw_colored_polygon(PackedVector2Array([base + Vector2(-w, 0), base + Vector2(0, -h), base + Vector2(w, 0)]),
				Color(0.8, 0.95, 1.0, 0.85 * fade))
			draw_line(base + Vector2(0, -h), base + Vector2(w * 0.5, -h * 0.4), Color(1, 1, 1, 0.8 * fade), 1.0)
		return
	# labaredas que tremem
	for i in int(8 + radius * 7):
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf())
		var base := Vector2(cos(a) * e.x, sin(a) * e.y) * r
		var ph := rng.randf() * TAU
		var flick := 0.6 + 0.4 * sin(_t * 14.0 + ph)
		var h := rng.randf_range(6.0, 13.0) * flick * fade
		var w := rng.randf_range(2.0, 3.5) * maxf(fade, 0.01)
		var sway := sin(_t * 9.0 + ph) * 1.5
		var outer := Color(color, 0.85 * fade)
		var inner := Color(1.0, 0.92, 0.55, 0.9 * fade) if element == "fogo" else Color(color.lightened(0.5), 0.8 * fade)
		draw_colored_polygon(PackedVector2Array([base + Vector2(-w, 0), base + Vector2(sway, -h - 0.5), base + Vector2(w, 0)]), outer)
		draw_colored_polygon(PackedVector2Array([base + Vector2(-w * 0.45, 0), base + Vector2(sway * 0.6, -h * 0.55 - 0.5), base + Vector2(w * 0.45, 0)]), inner)


func _draw_meteor() -> void:
	var k := clampf(_t / duration, 0.0, 1.0)
	var e := _ell(radius)
	if _done:
		return
	# marca no chão que vai fechando
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_circle(Vector2.ZERO, e.x, Color(color, 0.12))
	draw_circle(Vector2.ZERO, maxf(e.x * k, 0.5), Color(color, 0.25))
	draw_arc(Vector2.ZERO, e.x, 0.0, TAU, 40, Color(color, 0.9), 2.0)
	draw_circle(Vector2.ZERO, 3.0 + 6.0 * k, Color(0, 0, 0, 0.3 * k)) # sombra crescendo
	draw_set_transform(Vector2.ZERO)
	# a bola caindo (vem de cima, meio de lado), com rastro
	var start := Vector2(-70, -260)
	var target := Vector2(0, -6)
	var pos := start.lerp(target, k * k)
	var dir := (target - start).normalized()
	var size := 7.0 + 3.0 * k
	for i in 6:
		draw_circle(pos - dir * (i * 9.0), size * (1.0 - i * 0.14), Color(color, 0.35 - i * 0.05))
	if element == "gelo":
		var pts := PackedVector2Array([pos + Vector2(0, -size * 1.2), pos + Vector2(size, 0), pos + Vector2(0, size * 1.2), pos + Vector2(-size, 0)])
		draw_colored_polygon(pts, Color(0.85, 0.96, 1.0))
		pts.append(pts[0])
		draw_polyline(pts, Color(0.4, 0.7, 0.95), 1.5)
	else:
		draw_circle(pos, size * 1.25, Color(1.0, 0.55, 0.15, 0.5))
		draw_circle(pos, size, Color("6a3a2a"))
		draw_circle(pos + Vector2(-2, -2), size * 0.55, Color("ffb040"))
		draw_circle(pos + Vector2(-2.5, -2.5), size * 0.25, Color(1, 0.95, 0.7))


func _draw_rain() -> void:
	var e := _ell(radius)
	var a := clampf(1.0 - (_t - duration + 0.4) / 0.4, 0.0, 1.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	draw_arc(Vector2.ZERO, e.x, 0.0, TAU, 40, Color(color, 0.6 * a), 1.5)
	draw_circle(Vector2.ZERO, e.x, Color(color, 0.08 * a))
	draw_set_transform(Vector2.ZERO)
	for d: Array in _drops:
		var local := Game.grid_to_world(d[1]) - position
		var f: float = (_t - d[0]) / 0.22
		if f < 0.0:
			continue
		if f < 1.0:
			var tip := local + Vector2(6, -90) * (1.0 - f)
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
		var n := 7
		for j in range(1, n):
			pts.append(p0.lerp(p1, float(j) / n) + nrm * rng.randf_range(-6.0, 6.0))
		pts.append(p1)
		draw_polyline(pts, Color(color, 0.45 * a), 5.0)
		draw_polyline(pts, Color(1, 1, 1, a), 1.6)
		draw_circle(p1, 4.0 * a + 0.1, Color(1, 1, 1, a))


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
		draw_line(prev, s, Color(0.12, 0.08, 0.06, 0.9 * fade), 3.0)
		draw_line(prev + Vector2(0, -1), s + Vector2(0, -1), Color(1.0, 0.75, 0.4, 0.5 * fade), 1.0)
		if along > reach - 0.6 and fade > 0.9: # lascas de pedra subindo na ponta
			draw_rect(Rect2(s + Vector2(rng.randf_range(-4, 4), -rng.randf_range(3, 9)), Vector2(2, 2)), Color(0.55, 0.5, 0.45))
		prev = s
