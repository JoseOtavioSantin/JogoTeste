class_name CombatFx
extends Node2D
## Efeitos rápidos do combate, desenhados em código e apagados sozinhos:
##   SLASH  -> rastro do golpe em arco (espada, machado)
##   RING   -> onda em volta (anel de gelo, golpe no chão)
##   BURST  -> explosão do orbe do cajado
##   NUMBER -> número de dano subindo
## Criar com CombatFx.spawn(...) passando o nó com Y-sort.

enum Kind { SLASH, RING, BURST, NUMBER }

var kind := Kind.SLASH
var color := Color.WHITE
var life := 0.25
var radius := 20.0 ## px (SLASH/RING/BURST)
var angle := 0.0 ## direção do golpe (rad, na tela)
var arc := PI * 0.6
var text := ""
var _t := 0.0


static func spawn(parent: Node, at: Vector2, p_kind: Kind, p_color: Color, p_radius := 20.0, p_angle := 0.0, p_arc := PI * 0.6, p_text := "") -> CombatFx:
	var fx := CombatFx.new()
	fx.kind = p_kind
	fx.color = p_color
	fx.radius = p_radius
	fx.angle = p_angle
	fx.arc = p_arc
	fx.text = p_text
	fx.position = at
	match p_kind:
		Kind.SLASH: fx.life = 0.24
		Kind.RING: fx.life = 0.4
		Kind.BURST: fx.life = 0.3
		Kind.NUMBER: fx.life = 0.8
	# Números ficam por cima de tudo; o resto entra na ordenação normal.
	if p_kind == Kind.NUMBER:
		fx.z_index = 60
	parent.add_child(fx)
	return fx


func _process(delta: float) -> void:
	_t += delta
	if _t >= life:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k := _t / life # 0..1
	match kind:
		Kind.SLASH:
			# Meia-lua que "varre" de um lado ao outro: a ponta corre na
			# frente, o rabo vem atrás afinando, e tudo some.
			var head := arc * minf(k * 2.2, 1.0)
			var tail := arc * clampf((k - 0.25) / 0.75, 0.0, 1.0)
			if head - tail < 0.02:
				return
			var a0 := angle - arc / 2.0
			var thick := clampf(radius * 0.32, 5.0, 16.0) * (1.0 - k * 0.4)
			var alpha := 1.0 - k * k
			_crescent(a0 + tail, a0 + head, radius, thick * 1.9, Color(color, 0.22 * alpha)) # brilho
			_crescent(a0 + tail, a0 + head, radius, thick, Color(color, 0.85 * alpha))
			_crescent(a0 + tail, a0 + head, radius + thick * 0.18, thick * 0.35, Color(1, 1, 1, 0.9 * alpha))
		Kind.RING:
			var r := radius * (0.3 + 0.7 * (1.0 - pow(1.0 - k, 2.0)))
			var c := color
			c.a = 0.9 * (1.0 - k)
			draw_texture_rect(Vfx.soft_tex(), Rect2(Vector2(-r, -r * 0.5 - 2.0) * 1.1, Vector2(r, r * 0.5) * 2.2), false, Color(color, 0.35 * (1.0 - k)))
			_ellipse_line(r, Color(c, c.a * 0.35), 7.0 * (1.0 - k) + 1.0)
			_ellipse_line(r, c, 2.5)
			_ellipse_line(r * 0.92, Color(1, 1, 1, c.a * 0.5), 1.0)
		Kind.BURST:
			var r := radius * (0.4 + 0.6 * k)
			var c := color
			c.a = 0.9 * (1.0 - k)
			_ellipse_fill(r, c)
			_ellipse_line(r, Color(1, 1, 1, c.a), 1.5)
		Kind.NUMBER:
			var c := color
			c.a = 1.0 - maxf(k - 0.5, 0.0) * 2.0
			UiStyle.draw_text(self, Vector2(0, -28 - k * 16.0), text, 13, c, true)


## Faixa curva (meia-lua) de a_from até a_to: grossa no meio, fina nas pontas.
func _crescent(a_from: float, a_to: float, r: float, thick: float, c: Color) -> void:
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var n := 16
	for i in n + 1:
		var f := float(i) / n
		var a := lerpf(a_from, a_to, f)
		var w := thick * pow(sin(PI * f), 0.6) * (0.4 + 0.6 * f) * 0.5 + 0.05
		var d := Vector2(cos(a), sin(a) * 0.5)
		outer.append(d * (r + w) + Vector2(0, -10))
		inner.append(d * (r - w) + Vector2(0, -10))
	inner.reverse()
	var poly := outer + inner
	if Geometry2D.triangulate_polygon(poly).is_empty():
		draw_polyline(outer, c, thick * 0.5, true)
		return
	draw_colored_polygon(poly, c)


func _ellipse_fill(r: float, c: Color) -> void:
	var pts := PackedVector2Array()
	for i in 20:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.5))
	draw_colored_polygon(pts, c)


func _ellipse_line(r: float, c: Color, w: float) -> void:
	var pts := PackedVector2Array()
	for i in 21:
		var a := TAU * i / 20.0
		pts.append(Vector2(cos(a) * r, sin(a) * r * 0.5))
	draw_polyline(pts, c, w, true)


## Partículas rápidas (poeira, lascas, faíscas): somem sozinhas.
static func puff(parent: Node, at: Vector2, color: Color, amount := 10, speed := 40.0, up := true) -> void:
	if parent == null or Settings.get_value("modo_leve"):
		return
	var p := CPUParticles2D.new()
	p.position = at
	p.one_shot = true
	p.emitting = true
	p.amount = amount
	p.lifetime = 0.55
	p.explosiveness = 0.95
	p.direction = Vector2(0, -1) if up else Vector2.ZERO
	p.spread = 70.0 if up else 180.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, 120)
	p.scale_amount_min = 1.2
	p.scale_amount_max = 2.4
	p.color = color
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 1))
	ramp.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = ramp
	p.z_index = 5
	parent.add_child(p)
	p.finished.connect(p.queue_free)
