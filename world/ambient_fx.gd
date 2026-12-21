class_name AmbientFX
extends Node2D
## Clima e vida no ar, em volta da câmera: chuva, neve, nevasca, folhas caindo
## (floresta), poeira (deserto), névoa (pântano) e vagalumes (à noite).
##
## Cada efeito é um emissor de partículas que segue a câmera; as partículas
## ficam no mundo (local_coords = false), então andar faz elas passarem certo.
## A força de cada um vai e vem devagar conforme o bioma, a hora e a chuva.
## Dentro de cavernas e masmorras, nada. No "modo leve", só o escurecer da chuva.

const FADE := 1.0 ## por segundo

var player: Player
var cave_view: CaveView

var _fx := {} # nome -> CPUParticles2D
var _w := {} # nome -> força atual 0..1
var _rain := 0.0
var _was_raining := false


func _ready() -> void:
	z_index = 20 # acima do mundo
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

	# Chuva: riscos azulados caindo inclinados.
	var rain := _emitter("chuva", 650, 0.5, _streak_texture())
	rain.direction = Vector2(-0.22, 1.0)
	rain.spread = 2.0
	rain.initial_velocity_min = 520.0
	rain.initial_velocity_max = 620.0
	rain.gravity = Vector2.ZERO
	rain.scale_amount_min = 0.55
	rain.scale_amount_max = 0.75
	rain.particle_flag_align_y = true
	rain.color = Color(0.8, 0.88, 1.0, 0.7)

	# Respingos no chão durante a chuva.
	var splash := _emitter("respingos", 120, 0.3, _dot_texture(6, 0.0))
	splash.direction = Vector2(0, -1)
	splash.spread = 70.0
	splash.initial_velocity_min = 8.0
	splash.initial_velocity_max = 22.0
	splash.gravity = Vector2(0, 90)
	splash.scale_amount_min = 0.12
	splash.scale_amount_max = 0.2
	splash.color_ramp = _fade_ramp(Color(0.85, 0.92, 1.0, 0.7))

	# Neve: flocos lentos que vão de lado (na nevasca, rápidos e muitos).
	var snow := _emitter("neve", 260, 7.0, _dot_texture(8, 0.55))
	snow.direction = Vector2(-0.35, 1.0)
	snow.spread = 25.0
	snow.initial_velocity_min = 18.0
	snow.initial_velocity_max = 40.0
	snow.gravity = Vector2(0, 4)
	snow.scale_amount_min = 0.25
	snow.scale_amount_max = 0.5
	snow.color = Color(1, 1, 1, 0.85)
	var storm := _emitter("nevasca", 380, 1.6, _dot_texture(8, 0.55))
	storm.direction = Vector2(-1.0, 0.35)
	storm.spread = 10.0
	storm.initial_velocity_min = 170.0
	storm.initial_velocity_max = 260.0
	storm.gravity = Vector2.ZERO
	storm.scale_amount_min = 0.3
	storm.scale_amount_max = 0.55
	storm.color = Color(1, 1, 1, 0.9)
	# Rajadas de bruma branca da nevasca (deixam tudo meio apagado).
	var gust := _emitter("bruma", 30, 4.0, _dot_texture(64, 0.0))
	gust.direction = Vector2(-1.0, 0.3)
	gust.spread = 8.0
	gust.initial_velocity_min = 120.0
	gust.initial_velocity_max = 180.0
	gust.gravity = Vector2.ZERO
	gust.scale_amount_min = 3.0
	gust.scale_amount_max = 5.5
	gust.color_ramp = _fade_ramp(Color(0.95, 0.97, 1.0, 0.35))

	# Floresta: folhas girando devagar.
	var leaves := _emitter("folhas", 90, 9.0, _leaf_texture())
	leaves.direction = Vector2(0.4, 1.0)
	leaves.spread = 30.0
	leaves.initial_velocity_min = 10.0
	leaves.initial_velocity_max = 22.0
	leaves.gravity = Vector2(0, 3)
	leaves.angular_velocity_min = -120.0
	leaves.angular_velocity_max = 120.0
	leaves.angle_min = 0.0
	leaves.angle_max = 360.0
	leaves.scale_amount_min = 0.5
	leaves.scale_amount_max = 0.7
	leaves.color_initial_ramp = _palette([Color("6f9a3a"), Color("c98a2c"), Color("a5482a"), Color("8fae45")])
	leaves.color_ramp = _fade_ramp(Color.WHITE)

	# Deserto: poeira levada pelo vento.
	var dust := _emitter("poeira", 110, 3.5, _dot_texture(16, 0.0))
	dust.direction = Vector2(1.0, 0.12)
	dust.spread = 8.0
	dust.initial_velocity_min = 50.0
	dust.initial_velocity_max = 110.0
	dust.gravity = Vector2.ZERO
	dust.scale_amount_min = 0.1
	dust.scale_amount_max = 0.35
	dust.color_ramp = _fade_ramp(Color(0.92, 0.8, 0.58, 0.55))

	# Pântano: bancos de névoa bem fracos passando.
	var mist := _emitter("nevoa", 26, 14.0, _dot_texture(64, 0.0))
	mist.direction = Vector2(1.0, 0.2)
	mist.spread = 15.0
	mist.initial_velocity_min = 6.0
	mist.initial_velocity_max = 12.0
	mist.gravity = Vector2.ZERO
	mist.scale_amount_min = 2.5
	mist.scale_amount_max = 4.5
	mist.color_ramp = _fade_ramp(Color(0.82, 0.9, 0.84, 0.2))
	var pale := CanvasItemMaterial.new() # névoa clara também à noite (luar)
	pale.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	mist.material = pale

	# Vagalumes: pontinhos que acendem e apagam, à noite.
	var flies := _emitter("vagalumes", 70, 5.0, _dot_texture(8, 0.3))
	flies.direction = Vector2(0, -1)
	flies.spread = 180.0
	flies.initial_velocity_min = 3.0
	flies.initial_velocity_max = 9.0
	flies.gravity = Vector2.ZERO
	flies.orbit_velocity_min = -0.05
	flies.orbit_velocity_max = 0.05
	flies.scale_amount_min = 0.5
	flies.scale_amount_max = 0.8
	var glow := CanvasItemMaterial.new() # brilham no escuro (a noite não apaga)
	glow.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	glow.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	flies.material = glow
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.5, 0.7, 1.0])
	g.colors = PackedColorArray([Color(0.85, 1.0, 0.45, 0.0), Color(0.85, 1.0, 0.45, 1.0),
		Color(0.85, 1.0, 0.45, 0.2), Color(0.95, 1.0, 0.55, 1.0), Color(0.85, 1.0, 0.45, 0.0)])
	flies.color_ramp = g


func _emitter(id: String, amount: int, life: float, tex: Texture2D) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = id
	p.amount = amount
	p.lifetime = life
	p.texture = tex
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.modulate.a = 0.0
	add_child(p)
	_fx[id] = p
	_w[id] = 0.0
	return p


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	if cam == null or player == null or player.state == null:
		return
	var center := cam.get_screen_center_position()
	var half := get_viewport_rect().size / cam.zoom / 2.0
	global_position = center

	var tile := Vector2i((player.state.grid_pos + Vector2(0.5, 0.5)).floor())
	var biome := Game.chunks.get_biome(tile) if Game.chunks != null else Defs.Biome.PLANALTO
	var inside := cave_view != null and cave_view.inside
	var night := Game.night_amount()
	var rain := Game.rain_amount()
	var leve: bool = Settings.get_value("modo_leve")

	# Chuva "de verdade" aqui (nada no deserto; na tundra vira nevasca).
	var rain_here := 0.0 if (inside or biome == Defs.Biome.DESERTO or biome == Defs.Biome.TUNDRA) else rain
	_rain = move_toward(_rain, rain_here, delta * 0.5)
	if cave_view != null:
		cave_view.rain = _rain
	var raining := rain_here > 0.3
	if raining and not _was_raining:
		Game.notify("Começou a chover", Color("9ec3e6"))
	_was_raining = raining

	var target := {
		"chuva": _rain,
		"respingos": _rain,
		"neve": 1.0 if biome == Defs.Biome.TUNDRA else 0.0,
		"nevasca": rain if biome == Defs.Biome.TUNDRA else 0.0,
		"bruma": rain if biome == Defs.Biome.TUNDRA else 0.0,
		"folhas": (1.0 - rain * 0.5) if biome == Defs.Biome.FLORESTA else 0.0,
		"poeira": 1.0 if biome == Defs.Biome.DESERTO else 0.0,
		"nevoa": 1.0 if biome == Defs.Biome.PANTANO else 0.0,
		"vagalumes": night * (1.0 - rain) if biome in [Defs.Biome.PLANALTO, Defs.Biome.FLORESTA, Defs.Biome.PANTANO] else 0.0,
	}
	for id: String in _fx:
		var want: float = 0.0 if (inside or leve) else target[id]
		_w[id] = move_toward(_w[id], want, delta * FADE)
		var p: CPUParticles2D = _fx[id]
		p.modulate.a = _w[id]
		p.emitting = _w[id] > 0.02
		p.visible = _w[id] > 0.0 or p.emitting
		if not p.emitting:
			continue
		# A área de onde nascem cobre a tela (um pouco além, para não "aparecerem" na borda).
		var ext := half * 1.25
		if id == "chuva":
			p.position = Vector2(0, -half.y * 0.5) # cai de cima e atravessa a tela
		elif id == "neve" or id == "folhas":
			p.position = Vector2(0, -half.y * 0.3)
		elif id in ["nevasca", "bruma", "poeira", "nevoa"]:
			p.position = Vector2(-half.x * 0.4, 0) # vêm da esquerda
		else:
			p.position = Vector2.ZERO
		p.emission_rect_extents = ext


# --- Texturas pequenas geradas em código ----------------------------------------

func _dot_texture(size: int, hard: float) -> Texture2D:
	var img := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) / 2.0
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length() / (size / 2.0)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = lerpf(a * a, 1.0 if d < 0.8 else 0.0, hard)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _streak_texture() -> Texture2D:
	var img := Image.create_empty(3, 24, false, Image.FORMAT_RGBA8)
	for y in 24:
		var a := float(y) / 23.0 # mais forte na ponta de baixo
		img.set_pixel(1, y, Color(1, 1, 1, a))
		img.set_pixel(0, y, Color(1, 1, 1, a * 0.25))
		img.set_pixel(2, y, Color(1, 1, 1, a * 0.25))
	return ImageTexture.create_from_image(img)


func _leaf_texture() -> Texture2D:
	var img := Image.create_empty(8, 6, false, Image.FORMAT_RGBA8)
	for y in 6:
		for x in 8:
			var e := pow((x - 3.5) / 4.0, 2) + pow((y - 2.5) / 2.6, 2)
			if e < 1.0:
				var shade := 1.0 if y < 3 else 0.82
				img.set_pixel(x, y, Color(shade, shade, shade, 1.0))
	return ImageTexture.create_from_image(img)


func _fade_ramp(c: Color) -> Gradient:
	var g := Gradient.new()
	var clear := Color(c.r, c.g, c.b, 0.0)
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.75, 1.0])
	g.colors = PackedColorArray([clear, c, c, clear])
	return g


func _palette(colors: Array) -> Gradient:
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in colors.size():
		offs.append(float(i) / colors.size())
		cols.append(colors[i])
	g.offsets = offs
	g.colors = cols
	return g
