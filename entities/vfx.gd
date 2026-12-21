class_name Vfx
extends RefCounted
## Efeitos visuais "bonitos" reaproveitados por todo o combate:
##   flash     -> clarão suave (brilho somado, não escurece à noite)
##   light     -> luz de verdade que ilumina o chão em volta (só no escuro)
##   sparks    -> faíscas rápidas que brilham
##   smoke     -> fumaça que sobe e se espalha
##   scorch    -> marca de queimado/rachado no chão que some devagar
##   flames    -> fogo contínuo feito de partículas (para o chão em chamas)
##   explosion -> tudo junto: clarão + onda + faíscas + fumaça + luz + marca
##   hit       -> acerto: clarãozinho + faíscas
## Tudo some sozinho. No "modo leve" só o essencial aparece.

const SOFT_SIZE := 64

static var _soft: GradientTexture2D
static var _light_tex: GradientTexture2D
static var _add: CanvasItemMaterial
static var _unshaded: CanvasItemMaterial
## Golpes "de fundo" (tique do chão em chamas): sem clarão de acerto.
static var quiet_hits := false


static func leve() -> bool:
	return Settings.get_value("modo_leve")


static func _radial(size: int, mid: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, mid), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## Bolinha suave (branca no meio, transparente na borda).
static func soft_tex() -> Texture2D:
	if _soft == null:
		_soft = _radial(SOFT_SIZE, 0.55)
	return _soft


static func light_tex() -> Texture2D:
	if _light_tex == null:
		_light_tex = _radial(128, 0.5)
	return _light_tex


## Material que SOMA a cor (brilho) e ignora a escuridão.
static func add_mat() -> CanvasItemMaterial:
	if _add == null:
		_add = CanvasItemMaterial.new()
		_add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_add.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _add


## Material normal que ignora a escuridão (gelo, raio).
static func unshaded_mat() -> CanvasItemMaterial:
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	return _unshaded


static func ramp(colors: Array, offsets: Array) -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	return g


static func curve(points: Array) -> Curve:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	return c


# ---------------------------------------------------------------------------

## Clarão suave que cresce e some. "squash" achata (fica deitado no chão).
static func flash(parent: Node, pos: Vector2, color: Color, radius_px: float, life := 0.25, squash := 0.7, grow := 1.35) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var s := Sprite2D.new()
	s.texture = soft_tex()
	s.material = add_mat()
	s.position = pos
	s.z_index = 6
	s.modulate = color
	var k := radius_px * 2.0 / SOFT_SIZE
	s.scale = Vector2(k, k * squash)
	parent.add_child(s)
	var tw := s.create_tween().set_parallel(true)
	tw.tween_property(s, "scale", s.scale * grow, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(s, "modulate:a", 0.0, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(s.queue_free)


## Luz que ilumina o chão em volta e apaga (só quando está escuro).
## life <= 0: fica acesa (quem chamou cuida de apagar).
static func light(parent: Node, pos: Vector2, color: Color, energy := 1.2, radius_px := 90.0, life := 0.4) -> PointLight2D:
	if parent == null or leve() or CaveView.darkness < 0.05 or not parent.is_inside_tree():
		return null
	var l := PointLight2D.new()
	l.texture = light_tex()
	l.texture_scale = radius_px * 2.0 / 128.0
	l.color = color
	l.energy = energy * CaveView.darkness
	l.position = pos
	parent.add_child(l)
	if life > 0.0:
		var tw := l.create_tween()
		tw.tween_property(l, "energy", 0.0, life).set_ease(Tween.EASE_IN)
		tw.tween_callback(l.queue_free)
	return l


## Faíscas brilhantes espalhando (com um pouco de gravidade).
static func sparks(parent: Node, pos: Vector2, color: Color, amount := 12, speed := 110.0, life := 0.45, up := false) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	if leve():
		amount = maxi(3, amount / 3)
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.95
	p.randomness = 0.4
	p.texture = soft_tex()
	p.material = add_mat()
	p.direction = Vector2(0, -1)
	p.spread = 75.0 if up else 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.8
	p.damping_max = speed * 1.6
	p.gravity = Vector2(0, 160)
	p.scale_amount_min = 0.06
	p.scale_amount_max = 0.16
	p.scale_amount_curve = curve([Vector2(0, 1), Vector2(1, 0.2)])
	p.color_ramp = ramp([Color(1, 1, 1, 1), color.lightened(0.2), Color(color, 0.0)], [0.0, 0.25, 1.0])
	p.z_index = 7
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## Fumaça que sobe devagar e se espalha.
static func smoke(parent: Node, pos: Vector2, amount := 8, radius_px := 20.0, color := Color(0.22, 0.2, 0.19, 0.55), life := 1.1) -> void:
	if parent == null or leve() or not parent.is_inside_tree():
		return
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 0.85
	p.randomness = 0.5
	p.texture = soft_tex()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius_px * 0.5
	p.direction = Vector2(0, -1)
	p.spread = 60.0
	p.initial_velocity_min = 8.0
	p.initial_velocity_max = 26.0
	p.gravity = Vector2(0, -14)
	p.scale_amount_min = radius_px / SOFT_SIZE * 0.8
	p.scale_amount_max = radius_px / SOFT_SIZE * 1.4
	p.scale_amount_curve = curve([Vector2(0, 0.5), Vector2(1, 1.0)])
	p.color_ramp = ramp([Color(color, 0.0), color, Color(color, 0.0)], [0.0, 0.2, 1.0])
	p.z_index = 6
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## Marca no chão (queimado ou rachado), some devagar.
static func scorch(parent: Node, pos: Vector2, radius_px: float, life := 6.0, color := Color(0.06, 0.04, 0.03)) -> void:
	if parent == null or not parent.is_inside_tree():
		return
	var s := Scorch.new()
	s.position = pos
	s.radius = radius_px
	s.life = life
	s.color = color
	parent.add_child(s)


## Fogo contínuo (partículas) cobrindo uma elipse do chão. Devolve o emissor
## para parar com emitting = false.
static func flames(parent: Node, extents: Vector2, color: Color, density := 1.0) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = int(clampf((extents.x * extents.y) / 34.0 * density, 10, 70) * (0.4 if leve() else 1.0))
	p.lifetime = 0.75
	p.randomness = 0.4
	p.texture = soft_tex()
	p.material = add_mat()
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = extents * 0.7
	p.direction = Vector2(0, -1)
	p.spread = 12.0
	p.initial_velocity_min = 22.0
	p.initial_velocity_max = 48.0
	p.gravity = Vector2(0, -30)
	p.scale_amount_min = 0.13
	p.scale_amount_max = 0.26
	p.scale_amount_curve = curve([Vector2(0, 0.6), Vector2(0.25, 1.0), Vector2(1, 0.1)])
	p.color_ramp = ramp([Color(1, 0.95, 0.7, 0.0), Color(1, 0.85, 0.45, 0.6), Color(color, 0.55), Color(color.darkened(0.5), 0.0)],
		[0.0, 0.12, 0.5, 1.0])
	parent.add_child(p)
	p.emitting = true
	return p


## Explosão completa no ponto (na tela). "fire": fumaça e marca queimada.
static func explosion(parent: Node, pos: Vector2, color: Color, radius_px: float, fire := true) -> void:
	flash(parent, pos + Vector2(0, -6), Color(1, 1, 0.9), radius_px * 0.45, 0.12, 0.9, 1.6)
	flash(parent, pos + Vector2(0, -4), color, radius_px * 1.15, 0.38, 0.75)
	CombatFx.spawn(parent, pos, CombatFx.Kind.RING, color.lightened(0.3), radius_px * 1.1)
	sparks(parent, pos + Vector2(0, -6), color.lightened(0.25), int(10 + radius_px * 0.4), 90.0 + radius_px * 2.0, 0.55, true)
	if fire:
		smoke(parent, pos + Vector2(0, -8), 7, radius_px * 0.8)
		scorch(parent, pos, radius_px * 0.85)
	light(parent, pos + Vector2(0, -10), color, 1.8, radius_px * 3.0, 0.55)


## Acerto num bicho.
static func hit(parent: Node, pos: Vector2, color := Color(1.0, 0.9, 0.6)) -> void:
	if quiet_hits:
		return
	flash(parent, pos, color, 9.0, 0.14, 1.0, 1.6)
	sparks(parent, pos, color, 6, 90.0, 0.3)


## Marca de queimado no chão (manchas escuras irregulares).
class Scorch extends Node2D:
	var radius := 20.0
	var life := 6.0
	var color := Color(0.06, 0.04, 0.03)
	var _t := 0.0
	var _blobs: Array = []

	func _ready() -> void:
		z_index = -1
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		for i in 9:
			var a := rng.randf() * TAU
			var r := sqrt(rng.randf()) * radius * 0.6
			_blobs.append([Vector2(cos(a) * r, sin(a) * r), rng.randf_range(0.35, 0.6) * radius])

	func _process(delta: float) -> void:
		_t += delta
		if _t >= life:
			queue_free()
			return
		if _t > life - 2.0:
			queue_redraw()

	func _draw() -> void:
		var a := clampf((life - _t) / 2.0, 0.0, 1.0) * 0.45
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
		for b: Array in _blobs:
			draw_circle(b[0], b[1], Color(color, a * 0.6))
		draw_circle(Vector2.ZERO, radius * 0.55, Color(color, a))
		draw_set_transform(Vector2.ZERO)
