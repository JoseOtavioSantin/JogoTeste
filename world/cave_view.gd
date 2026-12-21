class_name CaveView
extends Node
## Entrar numa caverna: o teto some (dá para ver lá dentro), o mundo escurece
## e só ficam a luz em volta do jogador e o brilho dos cogumelos e cristais.
## Sair faz o contrário. Só visual: não mexe em nada da simulação.

const DARK := Color(0.12, 0.1, 0.18) ## cor do mundo lá dentro
const NIGHT := Color(0.24, 0.28, 0.48) ## lá fora, de noite
const FADE_TIME := 0.45 ## segundos para entrar/sair do escuro
const GLOW_RADIUS := 13 ## tiles em volta do jogador onde acendemos brilhos
const MAX_GLOWS := 20
const VOID_RADIUS := 30 ## tiles em volta do jogador cobertos de breu (o que não é caverna)

var chunks: ChunkManager
var player: Player
var world: Node2D ## onde ficam o escurecimento e as luzes

var inside := false
var rain := 0.0 ## chuva onde o jogador está (AmbientFX): céu cinza e chão molhado
var _amount := 0.0 # 0 = fora .. 1 = dentro
var _dark := CanvasModulate.new()
## Quão escuro está (0 = dia lá fora, 1 = caverna/noite): os efeitos (Vfx) acendem luz.
static var darkness := 0.0
var _player_light := PointLight2D.new()
var _glows: Array[PointLight2D] = []
var _last_tile := Vector2i(1 << 30, 0)
var _void_cells: Dictionary[Vector2i, bool] = {}
var _void_center := Vector2i(1 << 30, 0)
var _xray := ShaderMaterial.new()
var _dark_target := DARK
var _ground_mat := ShaderMaterial.new()
var _tex_theme := -2 # tema cujas texturas estão nos shaders (-1 = nenhum)
static var _tex_cache := {}

## Enfeites que brilham: Defs.Feature -> [cor, energia, escala da luz].
const FEATURE_GLOWS := {
	Defs.Feature.COGUMELO: [Color(0.45, 1.0, 0.9), 0.6, 0.3],
	Defs.Feature.BRASEIRO: [Color(1.0, 0.62, 0.3), 1.0, 0.55],
	Defs.Feature.BRASEIRO_ROXO: [Color(0.72, 0.42, 1.0), 1.0, 0.55],
	Defs.Feature.CRISTAL_GRANDE: [Color(0.8, 0.45, 1.0), 0.7, 0.4],
	Defs.Feature.CRISTAL_GELO: [Color(0.5, 0.85, 1.0), 0.7, 0.4],
	Defs.Feature.CR_TOCHA: [Color(1.0, 0.62, 0.3), 0.9, 0.45],
	Defs.Feature.CR_BRASEIRO: [Color(1.0, 0.62, 0.3), 1.0, 0.55],
	Defs.Feature.CR_CANDELABRO: [Color(1.0, 0.78, 0.45), 0.8, 0.4],
}

## "Raio-x": paredes (e árvores) que estão NA FRENTE do jogador ficam
## transparentes num círculo em volta dele. Cada linha de tiles da camada de
## objetos é desenhada com a origem na sua altura (Y), então MODEL_MATRIX diz
## se a linha está na frente (y maior) ou atrás do jogador.
## Masmorras com arte do usuário: o chão e as laterais das paredes vêm do atlas
## com uma cor-chave (G = 0) e aqui viram a textura, presa à posição no mundo
## (o piso segue a grade isométrica; a parede, a altura da face).
const XRAY_SHADER := """
shader_type canvas_item;
uniform vec2 player_pos;
uniform float radius = 72.0;
uniform float strength = 0.0;
uniform bool use_tex = false;
uniform sampler2D floor_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D wall_tex : repeat_enable, filter_linear_mipmap;
uniform float floor_tiles = 7.0;
uniform float wall_px = 128.0;
uniform float wall_h = 24.0;
uniform bool world_tex = false;
uniform sampler2DArray world_floor : repeat_enable, filter_linear_mipmap;
uniform sampler2DArray world_wall : repeat_enable, filter_linear_mipmap;
uniform float world_tiles = 5.0;
uniform float world_wall_px = 96.0;
uniform bool macro_tint = false;
uniform float wet = 0.0; // chuva: chão mais escuro e frio
// Vento: objetos da linha de enfeites do atlas balançam (o pé fica parado).
uniform bool wind = false;
uniform vec2 atlas_px = vec2(1.0);
uniform vec2 cell_px = vec2(120.0, 288.0);
uniform float sep_px = 4.0;
uniform int fvariants = 3;
uniform int sway_lo = 0;
uniform int sway_hi = 0;
uniform float wind_px = 4.0; // deslocamento máximo no topo (pixels da imagem)
varying vec4 vcolor;
varying float row_y;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x), mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}
varying vec2 world_pos;
void vertex() {
	row_y = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	vcolor = COLOR;
}
void fragment() {
	vec2 uv = UV;
	if (wind) {
		vec2 px = UV * atlas_px;
		vec2 pitch = cell_px + vec2(sep_px);
		vec2 cell = floor((px - vec2(sep_px)) / pitch);
		if (cell.y == 1.0) { // linha dos enfeites (TileArt.ROW_FEATURE)
			int f = int(cell.x) / fvariants;
			bool sw = f < 30 ? ((sway_lo >> f) & 1) == 1 : ((sway_hi >> (f - 30)) & 1) == 1;
			if (sw) {
				vec2 local = px - vec2(sep_px) - cell * pitch;
				float above = max(cell_px.y * 0.5 - local.y, 0.0); // altura acima do pé (o pé fica no meio da célula)
				float gust = 0.55 + 0.45 * sin(TIME * 0.37 + world_pos.x * 0.004 + world_pos.y * 0.003);
				float s = sin(TIME * 1.8 + world_pos.x * 0.006 + world_pos.y * 0.004) * gust;
				float x = clamp(local.x - s * min(above * 0.075, wind_px), 0.5, cell_px.x - 0.5);
				uv.x = (sep_px + cell.x * pitch.x + x) / atlas_px.x;
				COLOR = texture(TEXTURE, uv) * vcolor;
			}
		}
	}
	vec4 raw = texture(TEXTURE, uv);
	if (raw.a > 0.01) {
		// cor sem dividir pelo alfa: na borda do tile (alfa baixo) a chave continua certa
		vec3 k = raw.rgb;
		if (k.g < 0.04 && k.b > 0.2) {
			vec2 g = vec2(world_pos.x / 16.0 + world_pos.y / 8.0, world_pos.y / 8.0 - world_pos.x / 16.0) * 0.5;
			if (k.b > 0.83 && k.r < 0.9) {
				// chão do mundo de fora (TileArt.floor_key)
				if (world_tex)
					COLOR.rgb = texture(world_floor, vec3(g / world_tiles, floor(k.r * 16.0))).rgb;
			} else if (k.b > 0.40 && k.b < 0.60) {
				// lateral de rochedo/montanha (TileArt.wall_key): R = luz da face
				if (world_tex)
					COLOR.rgb = texture(world_wall, vec3(world_pos / world_wall_px, round((k.b - 0.42) / 0.04))).rgb * (0.35 + k.r * 1.15);
			} else if (!use_tex) {
				// quina onde a chave do topo se mistura com a da lateral: linha escura
				if (world_tex)
					COLOR.rgb = vec3(0.13, 0.12, 0.14);
			} else {
			vec3 t;
			if (k.b > 0.83) {
				t = texture(floor_tex, g / floor_tiles).rgb;
			} else {
				float fv = k.r;
				vec2 uv = vec2(world_pos.x / wall_px, 1.0 - (1.0 - fv) * wall_h / wall_px);
				t = texture(wall_tex, uv).rgb;
				t *= k.b > 0.5 ? 1.0 : 0.7;
				t *= mix(1.0, 0.7, smoothstep(0.8, 1.0, fv));
				t *= mix(1.25, 1.0, smoothstep(0.0, 0.06, fv));
			}
			COLOR.rgb = t;
			}
		}
	}
	// Água e lava (marcadas no alfa pelo TileArt): brilho que corre / pulsa.
	if (abs(raw.a - 0.97) < 0.008) {
		float w = sin(TIME * 1.7 + world_pos.x * 0.21 + world_pos.y * 0.37) * sin(TIME * 1.1 - world_pos.x * 0.13 + world_pos.y * 0.29);
		COLOR.rgb *= 1.0 + 0.10 * w;
		COLOR.rgb += vec3(0.5, 0.7, 0.8) * smoothstep(0.82, 1.0, w) * 0.22;
		// ondinhas finas que correm e reflexos que piscam
		float r = sin(world_pos.x * 0.55 + world_pos.y * 1.1 - TIME * 2.3 + 3.0 * vnoise(world_pos / 24.0 + TIME * 0.2));
		COLOR.rgb += vec3(0.55, 0.75, 0.85) * smoothstep(0.93, 1.0, r) * 0.16;
		float glint = step(0.992, hash21(floor(world_pos / 2.0) + floor(TIME * 2.5)));
		COLOR.rgb += vec3(0.8, 0.9, 1.0) * glint * 0.45;
		COLOR.a = 1.0;
	} else if (abs(raw.a - 0.94) < 0.008) {
		float h = 0.5 + 0.5 * sin(TIME * 1.3 + world_pos.x * 0.09 - world_pos.y * 0.17);
		COLOR.rgb *= 0.9 + 0.3 * h;
		COLOR.a = 1.0;
	}
	// Chão: manchas grandes mais claras/escuras e áreas mais secas (amareladas),
	// para não parecer um tabuleiro de tiles iguais.
	if (macro_tint) {
		float n = vnoise(world_pos / 340.0) * 0.65 + vnoise(world_pos / 110.0 + 17.0) * 0.35;
		COLOR.rgb *= mix(0.85, 1.1, n);
		float dry = smoothstep(0.58, 0.9, vnoise(world_pos / 520.0 + 41.0));
		COLOR.rgb = mix(COLOR.rgb, COLOR.rgb * vec3(1.07, 1.02, 0.82), dry * 0.75);
		// chuva: chão molhado (mais escuro, levemente azulado)
		COLOR.rgb *= mix(vec3(1.0), vec3(0.8, 0.83, 0.9), wet);
	}
	float front = step(player_pos.y + 0.5, row_y);
	vec2 d = (world_pos - (player_pos + vec2(0.0, -4.0))) * vec2(0.75, 1.0);
	float hole = 1.0 - smoothstep(radius * 0.55, radius, length(d));
	COLOR.a *= 1.0 - front * hole * strength * 0.85;
}
"""


func _ready() -> void:
	var sh := Shader.new()
	sh.code = XRAY_SHADER
	_xray.shader = sh
	chunks.object_layer.material = _xray
	_ground_mat.shader = sh # mesmo shader, sem raio-x: só a textura do chão
	chunks.ground_layer.material = _ground_mat
	chunks.roof_layer.material = _ground_mat # o teto da caverna usa a mesma pedra
	_ground_mat.set_shader_parameter("macro_tint", true)
	# Vento nos enfeites do mapa (árvores, capim, flores...).
	var sway := TileArt.sway_mask()
	_xray.set_shader_parameter("wind", true)
	_xray.set_shader_parameter("atlas_px", Vector2(TileArt.tall_atlas_size))
	_xray.set_shader_parameter("cell_px", Vector2(TileArt.TALL_SIZE * TileArt.K))
	_xray.set_shader_parameter("sep_px", float(TileArt.SEP))
	_xray.set_shader_parameter("fvariants", TileArt.FEATURE_VARIANTS)
	_xray.set_shader_parameter("sway_lo", sway.x)
	_xray.set_shader_parameter("sway_hi", sway.y)
	_xray.set_shader_parameter("wind_px", 4.0 * TileArt.K)
	for l in chunks.blend_layers: # transições: mesmas manchas de cor do chão
		l.material = _ground_mat
	# Texturas do mundo de fora (assets/terrain), se houver.
	var floors := _terrain_array(TileArt.FLOOR_TEXTURES)
	var walls := _terrain_array(TileArt.WALL_TEXTURES)
	for m: ShaderMaterial in [_xray, _ground_mat]:
		m.set_shader_parameter("world_tex", floors != null and walls != null)
		m.set_shader_parameter("world_floor", floors)
		m.set_shader_parameter("world_wall", walls)
		m.set_shader_parameter("world_tiles", TileArt.WORLD_TILES)
	var tex := _radial_texture(256)
	_dark.color = Color.WHITE
	_dark.visible = false
	world.add_child(_dark)

	# Luz de "tocha" em volta do jogador.
	_player_light.texture = tex
	_player_light.texture_scale = 1.7
	_player_light.color = Color(1.0, 0.86, 0.62)
	_player_light.enabled = false
	_player_light.position = Vector2(0, -10)
	player.add_child(_player_light)

	for i in MAX_GLOWS:
		var l := PointLight2D.new()
		l.texture = tex
		l.enabled = false
		world.add_child(l)
		_glows.append(l)


func _process(delta: float) -> void:
	var tile := Vector2i((player.state.grid_pos + Vector2(0.5, 0.5)).floor())
	# Masmorra: também é "dentro" (escuro + tochas), com a cor do tema.
	var in_dungeon := chunks.get_biome(tile) == Defs.Biome.MASMORRA
	inside = in_dungeon or chunks.is_roofed(tile)
	if in_dungeon and tile != _last_tile:
		var d := Game.dungeons.dungeon_at(tile)
		_dark_target = DungeonLayouts.theme_info(d["theme"])["dark"] if not d.is_empty() else DARK
		_set_theme_textures(d["theme"] if not d.is_empty() else -1)
	elif not in_dungeon:
		_dark_target = DARK
	_amount = move_toward(_amount, 1.0 if inside else 0.0, delta / FADE_TIME)

	chunks.roof_layer.modulate.a = 1.0 - _amount
	chunks.roof_layer.visible = _amount < 0.999
	# Noite lá fora: tudo azulado e escuro (a tocha do jogador acende).
	var night := Game.night_amount()
	var outdoor := Color.WHITE.lerp(Color(0.74, 0.77, 0.84), rain * 0.85).lerp(NIGHT, night)
	_dark.visible = _amount > 0.001 or night > 0.001 or rain > 0.001
	_ground_mat.set_shader_parameter("wet", rain)
	_dark.color = outdoor.lerp(_dark_target, _amount)
	var leve: bool = Settings.get_value("modo_leve")
	if leve: # sem luzes: escuridão bem mais clara para ainda dar para ver
		_dark.color = _dark.color.lerp(Color.WHITE, 0.55)
	_player_light.enabled = _dark.visible and not leve and (_amount > 0.001 or night > 0.001)
	_player_light.energy = 1.3 * maxf(_amount, night * 0.85)
	darkness = 0.0 if leve else maxf(_amount, night)
	_xray.set_shader_parameter("strength", _amount)
	_xray.set_shader_parameter("player_pos", Game.grid_to_world(player.state.grid_pos))

	# Lá dentro, o lado de fora vira breu (blocos pretos da altura do paredão).
	# (Na masmorra não precisa: em volta das salas já é breu.)
	chunks.void_layer.visible = _amount > 0.001 and not in_dungeon
	chunks.void_layer.modulate.a = _amount
	if _amount > 0.001 and not in_dungeon and tile != _void_center:
		_update_void(tile)
	elif (_amount <= 0.001 or in_dungeon) and not _void_cells.is_empty():
		for t in _void_cells:
			chunks.void_layer.erase_cell(t)
		_void_cells.clear()
		_void_center = Vector2i(1 << 30, 0)

	if not _dark.visible or Settings.get_value("modo_leve"):
		if _last_tile.x != 1 << 30:
			for l in _glows:
				l.enabled = false
			_last_tile = Vector2i(1 << 30, 0)
		return
	if tile != _last_tile:
		_last_tile = tile
		_place_glows(tile)
	for l in _glows:
		# Luz com força zero ainda custa caro (redesenha tudo em volta): desliga.
		if l.has_meta("energy"):
			l.energy = float(l.get_meta("energy")) * _amount
			l.visible = l.enabled and l.energy > 0.01


## Acende luzes nos cogumelos e cristais mais perto do jogador.
func _place_glows(center: Vector2i) -> void:
	var found: Array = [] # [distância², tile, cor, energia, escala]
	var r2 := GLOW_RADIUS * GLOW_RADIUS
	for dy in range(-GLOW_RADIUS, GLOW_RADIUS + 1):
		for dx in range(-GLOW_RADIUS, GLOW_RADIUS + 1):
			var d2 := dx * dx + dy * dy
			if d2 > r2:
				continue
			var t := center + Vector2i(dx, dy)
			if not Game.is_revealed(t):
				continue
			var f := chunks.get_feature(t)
			if FEATURE_GLOWS.has(f):
				var g: Array = FEATURE_GLOWS[f]
				found.append([d2, t, g[0], g[1], g[2]])
			elif chunks.get_ground(t) == Defs.Ground.LAVA and (t.x + t.y) % 3 == 0:
				found.append([d2 + 20, t, Color(1.0, 0.5, 0.15), 0.7, 0.45])
			elif chunks.get_ore(t) == Defs.Ore.CRISTAL_PULSANTE:
				found.append([d2, t, Color(0.8, 0.45, 1.0), 0.55, 0.28])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in _glows.size():
		var l := _glows[i]
		if i >= found.size():
			l.enabled = false
			continue
		var g: Array = found[i]
		l.position = Game.grid_to_world(g[1]) + Vector2(0, -5)
		l.color = g[2]
		l.set_meta("energy", g[3])
		l.texture_scale = g[4]
		l.enabled = true


static func _radial_texture(size: int) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.45, Color(1, 1, 1, 0.6))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = size
	t.height = size
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


## Põe breu em todo tile que não é caverna perto do jogador (e tira o que
## ficou longe). Chunk não carregado também conta como "fora".
func _update_void(center: Vector2i) -> void:
	_void_center = center
	var wanted: Dictionary[Vector2i, bool] = {}
	for dy in range(-VOID_RADIUS, VOID_RADIUS + 1):
		for dx in range(-VOID_RADIUS, VOID_RADIUS + 1):
			var t := center + Vector2i(dx, dy)
			if chunks.get_biome(t) != Defs.Biome.CAVERNAS:
				wanted[t] = true
	for t in _void_cells:
		if not wanted.has(t):
			chunks.void_layer.erase_cell(t)
	for t in wanted:
		if not _void_cells.has(t):
			chunks.void_layer.set_cell(t, TileArt.SRC_TALL, TileArt.VOID_COORDS)
	_void_cells = wanted


## Liga (ou desliga) as texturas do usuário para o tema da masmorra atual.
func _set_theme_textures(theme: int) -> void:
	if theme == _tex_theme:
		return
	_tex_theme = theme
	var floor_tex: Texture2D = null
	var wall_tex: Texture2D = null
	if theme >= 0:
		var info := DungeonLayouts.theme_info(theme)
		floor_tex = _ground_texture(info["floor"])
		wall_tex = _ground_texture(info["wall"])
	for m: ShaderMaterial in [_xray, _ground_mat]:
		m.set_shader_parameter("use_tex", floor_tex != null and wall_tex != null)
		m.set_shader_parameter("floor_tex", floor_tex)
		m.set_shader_parameter("wall_tex", wall_tex)
		m.set_shader_parameter("wall_h", float(Defs.GROUND_INFO[DungeonLayouts.theme_info(maxi(theme, 0))["wall"]]["height"] * Defs.LEVEL_HEIGHT))


## Junta as texturas do terreno (assets/terrain/<nome>.jpeg) numa só, na ordem
## da lista (o índice é o da cor-chave do TileArt). Arquivo que falta vira
## cinza (o TileArt nem usa a chave dele). null se não houver nenhum.
static func _terrain_array(names: Array[String]) -> Texture2DArray:
	const SIZE := 512
	var images: Array[Image] = []
	var any := false
	for n in names:
		var img: Image
		if TileArt.terrain_tex_exists(n):
			img = (load(TileArt.TERRAIN_DIR + n + ".jpeg") as Texture2D).get_image()
			if img.is_compressed():
				img.decompress()
			any = true
		else:
			img = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
			img.fill(Color(0.5, 0.5, 0.5))
		img.convert(Image.FORMAT_RGBA8)
		img.clear_mipmaps()
		img.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		images.append(img)
	if not any:
		return null
	var arr := Texture2DArray.new()
	arr.create_from_images(images)
	return arr


## Textura de um terreno (Defs.GROUND_INFO "texture"), com mipmaps.
static func _ground_texture(ground: int) -> Texture2D:
	var name: String = Defs.GROUND_INFO[ground].get("texture", "")
	if name == "":
		return null
	if not _tex_cache.has(name):
		var src: Texture2D = load(TileArt.DG_ART_DIR + name + ".jpeg")
		var img := src.get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.resize(512, 512, Image.INTERPOLATE_LANCZOS)
		img.generate_mipmaps()
		_tex_cache[name] = ImageTexture.create_from_image(img)
	return _tex_cache[name]
