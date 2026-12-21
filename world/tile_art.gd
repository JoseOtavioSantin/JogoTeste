class_name TileArt
extends RefCounted
## Gera em código o TileSet isométrico do mundo: chão, minério, névoa,
## montanhas e objetos naturais. Não depende de imagens.
##
## ALTA RESOLUÇÃO: tudo é desenhado com K pixels de imagem por pixel do mundo,
## como a arte dos prédios e do personagem. As camadas que usam este TileSet
## ficam com escala 1/K (setup_layer), então no mundo um tile continua tendo
## 32x16 e nenhuma conta de posição muda.
##
## Fonte 0 ("chão"): o losango do chão fica no meio de cada célula.
##   coluna = terreno * GROUND_VARIANTS + variação (sorteada por tile)
##   linha 0 = só o terreno; linhas 1..5 = terreno + minério N; ROW_FOG = névoa
## Fonte 1 ("altos"): o centro do tile fica no meio da célula.
##   linha 0 -> blocos de parede/montanha, coluna = terreno
##   linha 1 -> objetos naturais, coluna = objeto * FEATURE_VARIANTS + variação
##
## Desenhar tudo leva alguns segundos, então o resultado fica guardado em
## user://tile_cache. Mude ART_VERSION sempre que alterar algum desenho.

const K := 3
const ART_VERSION := 26
## Marcas no alfa (o shader do chão anima): água e lava.
const WATER_ALPHA := 0.97
const LAVA_ALPHA := 0.94

const SRC_FLAT := 0
const SRC_TALL := 1
const ROW_GROUND := 0
const ROW_FOG := 6 # = Defs.Ore.size()
const ROW_BLOCK := 0
const ROW_FEATURE := 1
const ROW_ROOF := 2 # teto das cavernas (coluna = variação)
const ROW_VOID := 3 # bloco preto: esconde o lado de fora quando se está na caverna
const GROUND_VARIANTS := 4
const FEATURE_VARIANTS := 3
const BLOCK_VARIANTS := 3

## Tamanho das células em pixels do MUNDO (a imagem tem K vezes isso).
const FLAT_SIZE := Vector2i(32, 22) # losango 32x16 + folga (névoa, cristais)
const TALL_SIZE := Vector2i(40, 96) # árvores podem passar um pouco do losango
const SEP := 4 # pixels de imagem entre células: com mipmaps, uma não "vaza" na outra

const CACHE_DIR := "user://tile_cache"
const NONE := Color(0, 0, 0, 0)

# --- Texturas do usuário no mundo de fora (assets/terrain) -------------------
# O atlas pinta uma cor-chave e o shader do CaveView troca pela textura, presa
# à posição no mundo (contínua de um tile para o outro). Sem o arquivo, o
# terreno continua desenhado em código.
#   chão:   G = 0, B = 1, R = (índice + 0.5) / 16  (masmorra usa R = 1)
#   parede: G = 0, B = 0.42 + índice * 0.04, R = luz da face (0..1)
const TERRAIN_DIR := "res://assets/terrain/"
const FLOOR_TEXTURES: Array[String] = ["grama", "terra", "rocha", "lama", "caverna", "areia", "floresta", "neve", "gelo"]
const WALL_TEXTURES: Array[String] = ["rochedo", "caverna_parede", "arenito", "rocha_neve"]
const FLOOR_TEX := {
	Defs.Ground.PLANALTO_GRAMA: "grama", Defs.Ground.PLANALTO_TERRA: "terra", Defs.Ground.PLANALTO_ROCHA: "rocha",
	Defs.Ground.PANTANO_LAMA: "lama", Defs.Ground.CAVERNA_CHAO: "caverna", Defs.Ground.AREIA: "areia",
	Defs.Ground.FLORESTA_CHAO: "floresta", Defs.Ground.NEVE: "neve", Defs.Ground.GELO: "gelo",
}
## Bloco -> [textura das laterais, textura do chão usada no topo].
const BLOCK_TEX := {
	Defs.Ground.PLANALTO_PAREDE: ["rochedo", "rocha"], Defs.Ground.MONTANHA: ["rochedo", "rocha"],
	Defs.Ground.MONTANHA_ALTA: ["rochedo", "rocha"], Defs.Ground.CAVERNA_PAREDE: ["caverna_parede", "caverna"],
	Defs.Ground.ARENITO: ["arenito", "areia"], Defs.Ground.ROCHA_GELADA: ["rocha_neve", "neve"],
	Defs.Ground.PICO_NEVADO: ["rocha_neve", "neve"],
}


## Desligado: o usuário não gostou das texturas geradas (2026-12-21). O terreno
## volta a ser desenhado em código; ligue de novo quando houver imagens melhores.
const USE_TERRAIN_TEXTURES := false


static func terrain_tex_exists(name: String) -> bool:
	return USE_TERRAIN_TEXTURES and ResourceLoader.exists(TERRAIN_DIR + name + ".jpeg")


## Tiles do chão por repetição da textura (o shader do CaveView usa o mesmo).
const WORLD_TILES := 5.0
const TERRAIN_SIZE := 512
static var _img_cache := {}


## Textura do terreno como Image (TERRAIN_SIZE², RGBA8, sem mipmaps).
static func terrain_image(name: String) -> Image:
	if not _img_cache.has(name):
		var img := (load(TERRAIN_DIR + name + ".jpeg") as Texture2D).get_image()
		if img.is_compressed():
			img.decompress()
		img.convert(Image.FORMAT_RGBA8)
		img.clear_mipmaps()
		img.resize(TERRAIN_SIZE, TERRAIN_SIZE, Image.INTERPOLATE_LANCZOS)
		_img_cache[name] = img
	return _img_cache[name]


## Pinta a textura do chão direto no losango (tiles de minério: o minério por
## cima não pode se misturar com a cor-chave). Mesma projeção do shader.
static func _paint_textured_floor(cv: Cv, name: String, v: int) -> void:
	var tex := terrain_image(name)
	var s := TERRAIN_SIZE / WORLD_TILES
	var off := Vector2(v * 1.37 + 0.31, v * 2.11 + 0.73)
	cv.fill(-17, -9, 17, 9, func(x: float, y: float) -> Color:
		if absf(x) / 16.0 + absf(y) / 8.0 > 1.04:
			return NONE
		var u := (x / 32.0 + y / 16.0 + off.x) * s
		var w := (y / 16.0 - x / 32.0 + off.y) * s
		return tex.get_pixel(posmod(int(u), TERRAIN_SIZE), posmod(int(w), TERRAIN_SIZE)))


## Índice da textura de chão deste terreno (-1 = desenhado em código).
static func floor_tex_index(ground: int) -> int:
	var name: String = FLOOR_TEX.get(ground, "")
	return FLOOR_TEXTURES.find(name) if name != "" and terrain_tex_exists(name) else -1


## Cor-chave do chão com textura de índice i.
static func floor_key(i: int) -> Color:
	return Color((i + 0.5) / 16.0, 0.0, 1.0)


## Cor-chave da lateral de parede com textura i e luz t (0..1).
static func wall_key(i: int, t: float) -> Color:
	return Color(clampf(t, 0.0, 1.0), 0.0, 0.42 + i * 0.04)

## Luz vindo de cima-esquerda (x para a direita, y para baixo, z para a tela).
static var LIGHT := Vector3(-0.55, -0.6, 0.58).normalized()


# ===========================================================================
#  API usada pelo jogo
# ===========================================================================

## Atlas do chão do último build_tileset (usado pelo TerrainBlend).
static var flat_image: Image
static var tall_atlas_size := Vector2i.ONE

## Objetos que balançam com o vento (o resto fica parado).
const SWAYING: Array[int] = [Defs.Feature.ARVORE, Defs.Feature.PINHEIRO, Defs.Feature.ARBUSTO,
	Defs.Feature.ARVORE_PANTANO, Defs.Feature.JUNCO, Defs.Feature.ARVORE_GRANDE,
	Defs.Feature.PINHEIRO_NEVE, Defs.Feature.FLORES, Defs.Feature.GRAMA_ALTA]


## Bits dos objetos que balançam, em dois inteiros (objetos 0..29 e 30..59).
static func sway_mask() -> Vector2i:
	var m := Vector2i.ZERO
	for f in SWAYING:
		assert(f < 60, "Feature demais para a máscara do vento")
		if f < 30:
			m.x |= 1 << f
		else:
			m.y |= 1 << (f - 30)
	return m


static func build_tileset() -> TileSet:
	var flat_cell := FLAT_SIZE * K
	var tall_cell := TALL_SIZE * K
	var flat_cols := Defs.Ground.size() * GROUND_VARIANTS
	var tall_cols := maxi(Defs.Ground.size() * BLOCK_VARIANTS, Defs.Feature.size() * FEATURE_VARIANTS)

	var flat := _load_cache("flat", _atlas_size(flat_cell, flat_cols, ROW_FOG + 1))
	if flat == null:
		flat = Image.create_empty(_atlas_size(flat_cell, flat_cols, ROW_FOG + 1).x, _atlas_size(flat_cell, flat_cols, ROW_FOG + 1).y, false, Image.FORMAT_RGBA8)
		_paint_flat(flat, flat_cell)
		_save_cache(flat, "flat")
	var tall := _load_cache("tall", _atlas_size(tall_cell, tall_cols, 4))
	if tall == null:
		tall = Image.create_empty(_atlas_size(tall_cell, tall_cols, 4).x, _atlas_size(tall_cell, tall_cols, 4).y, false, Image.FORMAT_RGBA8)
		_paint_tall(tall, tall_cell)
		_save_cache(tall, "tall")

	flat_image = flat # as transições entre terrenos recortam deste atlas
	tall_atlas_size = tall.get_size() # o vento (shader) acha a célula pelo UV
	var tileset := TileSet.new()
	tileset.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	tileset.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	tileset.tile_size = Vector2i(Defs.TILE_W, Defs.TILE_H) * K
	tileset.add_source(_make_source(flat, flat_cell, _flat_cells()), SRC_FLAT)
	tileset.add_source(_make_source(tall, tall_cell, _tall_cells()), SRC_TALL)
	return tileset


## Prepara uma TileMapLayer para este TileSet: escala 1/K e filtro suave.
static func setup_layer(layer: TileMapLayer, tileset: TileSet) -> void:
	layer.tile_set = tileset
	layer.scale = Vector2.ONE / K
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS


## Variação (0..n-1) de um tile: sempre a mesma para o mesmo tile.
static func variant(tile: Vector2i, n: int) -> int:
	var h := (tile.x * 73856093) ^ (tile.y * 19349663)
	return posmod(h ^ (h >> 13), n)


static func ground_coords(ground: int, ore: int, tile: Vector2i) -> Vector2i:
	return Vector2i(ground * GROUND_VARIANTS + variant(tile, GROUND_VARIANTS), ore)


static func block_coords(ground: int, tile: Vector2i) -> Vector2i:
	return Vector2i(ground * BLOCK_VARIANTS + variant(tile + Vector2i(3, 11), BLOCK_VARIANTS), ROW_BLOCK)


const VOID_COORDS := Vector2i(0, ROW_VOID)


static func roof_coords(tile: Vector2i) -> Vector2i:
	return Vector2i(variant(tile + Vector2i(5, 2), BLOCK_VARIANTS), ROW_ROOF)


static func feature_coords(feature: int, tile: Vector2i) -> Vector2i:
	return Vector2i(feature * FEATURE_VARIANTS + variant(tile + Vector2i(7, 3), FEATURE_VARIANTS), ROW_FEATURE)


# ===========================================================================
#  Atlas, cache
# ===========================================================================

static func _atlas_size(cell: Vector2i, cols: int, rows: int) -> Vector2i:
	return Vector2i(SEP, SEP) + Vector2i(cols, rows) * (cell + Vector2i(SEP, SEP))


static func _cell_origin(coords: Vector2i, cell: Vector2i) -> Vector2i:
	return Vector2i(SEP, SEP) + coords * (cell + Vector2i(SEP, SEP))


static func _cache_path(name: String) -> String:
	return "%s/%s_v%d_k%d.png" % [CACHE_DIR, name, ART_VERSION, K]


static func _load_cache(name: String, size: Vector2i) -> Image:
	var path := _cache_path(name)
	if not FileAccess.file_exists(path):
		return null
	var img := Image.load_from_file(path)
	if img == null or img.get_size() != size:
		return null
	img.convert(Image.FORMAT_RGBA8)
	return img


static func _save_cache(img: Image, name: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CACHE_DIR))
	img.save_png(_cache_path(name))


static func _make_source(img: Image, cell: Vector2i, cells: Array[Vector2i]) -> TileSetAtlasSource:
	var tex_img := img.duplicate() as Image
	# Pixels transparentes ganham a cor do vizinho (alfa continua 0): o filtro
	# suave não mistura preto na borda (senão aparece uma linha escura).
	tex_img.fix_alpha_edges()
	tex_img.generate_mipmaps()
	var src := TileSetAtlasSource.new()
	src.texture = ImageTexture.create_from_image(tex_img)
	src.margins = Vector2i(SEP, SEP)
	src.separation = Vector2i(SEP, SEP)
	src.texture_region_size = cell
	for c in cells:
		src.create_tile(c)
	return src


static func _flat_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for id: int in Defs.GROUND_INFO:
		for v in GROUND_VARIANTS:
			cells.append(Vector2i(id * GROUND_VARIANTS + v, ROW_GROUND))
			if not Defs.GROUND_INFO[id]["solid"]:
				for ore: int in Defs.ORE_INFO:
					cells.append(Vector2i(id * GROUND_VARIANTS + v, ore))
	cells.append(Vector2i(0, ROW_FOG))
	return cells


static func _tall_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for id: int in Defs.GROUND_INFO:
		if Defs.GROUND_INFO[id]["height"] > 0:
			for v in BLOCK_VARIANTS:
				cells.append(Vector2i(id * BLOCK_VARIANTS + v, ROW_BLOCK))
	for f: int in Defs.FEATURE_INFO:
		for v in FEATURE_VARIANTS:
			cells.append(Vector2i(f * FEATURE_VARIANTS + v, ROW_FEATURE))
	for v in BLOCK_VARIANTS:
		cells.append(Vector2i(v, ROW_ROOF))
	cells.append(VOID_COORDS)
	return cells


# ===========================================================================
#  "Tela" de uma célula
# ===========================================================================

## Uma célula do atlas. As funções de desenho usam pixels do MUNDO, com (0,0)
## no centro do tile (y para baixo); cada pixel do mundo vira K x K na imagem.
class Cv:
	var img: Image
	var ox: int
	var oy: int
	var w: int
	var h: int
	var cx: float
	var cy: float
	# caixa do que já foi desenhado (para o contorno não varrer a célula toda)
	var bx0 := 1 << 30
	var by0 := 1 << 30
	var bx1 := -1
	var by1 := -1

	func _init(p_img: Image, origin: Vector2i, size: Vector2i) -> void:
		img = p_img
		ox = origin.x
		oy = origin.y
		w = size.x
		h = size.y
		cx = w / 2.0
		cy = h / 2.0

	## Chama fn(x, y) -> Color para cada pixel da imagem dentro do retângulo
	## [x0, x1] x [y0, y1] do mundo. Alfa 0 = não pinta.
	## under = pinta POR BAIXO do que já existe (sombras, brilhos).
	func fill(x0: float, y0: float, x1: float, y1: float, fn: Callable, under := false) -> void:
		var k := float(TileArt.K)
		var hx0 := maxi(0, floori(cx + x0 * k))
		var hx1 := mini(w - 1, ceili(cx + x1 * k))
		var hy0 := maxi(0, floori(cy + y0 * k))
		var hy1 := mini(h - 1, ceili(cy + y1 * k))
		for hy in range(hy0, hy1 + 1):
			var y := (hy + 0.5 - cy) / k
			for hx in range(hx0, hx1 + 1):
				var c: Color = fn.call((hx + 0.5 - cx) / k, y)
				if c.a > 0.004:
					put(hx, hy, c, under)

	func put(hx: int, hy: int, c: Color, under := false) -> void:
		var px := ox + hx
		var py := oy + hy
		bx0 = mini(bx0, hx)
		by0 = mini(by0, hy)
		bx1 = maxi(bx1, hx)
		by1 = maxi(by1, hy)
		if c.a >= 0.999 and not under:
			img.set_pixel(px, py, c)
			return
		var d := img.get_pixel(px, py)
		img.set_pixel(px, py, c.blend(d) if under else d.blend(c))

	func alpha_at(hx: int, hy: int) -> float:
		if hx < 0 or hy < 0 or hx >= w or hy >= h:
			return 0.0
		return img.get_pixel(ox + hx, oy + hy).a

	## Contorno escuro de 1 pixel da imagem em volta do que foi desenhado.
	func outline(col: Color) -> void:
		if bx1 < 0:
			return
		var add := PackedInt32Array()
		for hy in range(maxi(0, by0 - 1), mini(h, by1 + 2)):
			for hx in range(maxi(0, bx0 - 1), mini(w, bx1 + 2)):
				if alpha_at(hx, hy) > 0.5:
					continue
				if alpha_at(hx - 1, hy) > 0.9 or alpha_at(hx + 1, hy) > 0.9 or alpha_at(hx, hy - 1) > 0.9 or alpha_at(hx, hy + 1) > 0.9:
					add.append(hy * w + hx)
		for i in add:
			put(i % w, i / w, col)


# ===========================================================================
#  Ferramentas de desenho
# ===========================================================================

static func _noise(seed: int, freq: float, cellular := false) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	n.noise_type = FastNoiseLite.TYPE_CELLULAR if cellular else FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	if cellular:
		n.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
	return n


## Paleta de 5 tons (sombra fria -> luz quente) a partir de uma cor.
static func _pal(base: Color) -> PackedColorArray:
	var shadow := Color("1a1626")
	var light := Color("fff4d8")
	return PackedColorArray([base.lerp(shadow, 0.62), base.lerp(shadow, 0.36), base, base.lerp(light, 0.18), base.lerp(light, 0.4)])


static func _hex_pal(hexes: Array) -> PackedColorArray:
	var p := PackedColorArray()
	for hx in hexes:
		p.append(Color(hx))
	return p


## Tom da paleta para t em 0..1 (faixas bem definidas, estilo pixel art).
static func _ramp(pal: PackedColorArray, t: float) -> Color:
	return pal[clampi(int(t * pal.size()), 0, pal.size() - 1)]


## Quanto de luz uma superfície com normal n recebe (-1..1).
static func _light(n: Vector3) -> float:
	return n.normalized().dot(LIGHT)


## Ponto aleatório dentro do losango do chão (margin < 1 afasta da borda).
static func _spot(rng: RandomNumberGenerator, margin: float) -> Vector2:
	for i in 100:
		var p := Vector2(rng.randf_range(-16, 16), rng.randf_range(-8, 8))
		if absf(p.x) / 16.0 + absf(p.y) / 8.0 < margin:
			return p
	return Vector2.ZERO


## Distância de p ao segmento a-b (x) e posição ao longo dele, 0..1 (y).
static func _seg(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return Vector2(p.distance_to(a + ab * t), t)


## Traço de a até b, cor indo de c0 (em a) a c1 (em b).
static func _stroke(cv: Cv, a: Vector2, b: Vector2, width: float, c0: Color, c1: Color) -> void:
	var r := width / 2.0
	cv.fill(minf(a.x, b.x) - r, minf(a.y, b.y) - r, maxf(a.x, b.x) + r, maxf(a.y, b.y) + r,
		func(x: float, y: float) -> Color:
			var s := TileArt._seg(Vector2(x, y), a, b)
			return NONE if s.x > r else c0.lerp(c1, s.y))


static func _disc(cv: Cv, c: Vector2, r: float, col: Color, under := false) -> void:
	cv.fill(c.x - r, c.y - r, c.x + r, c.y + r, func(x: float, y: float) -> Color:
		return col if Vector2(x, y).distance_squared_to(c) <= r * r else NONE, under)


## Sombra suave no chão.
static func _shadow(cv: Cv, c: Vector2, rx: float, ry: float, strength := 0.4) -> void:
	cv.fill(c.x - rx, c.y - ry, c.x + rx, c.y + ry, func(x: float, y: float) -> Color:
		var nx := (x - c.x) / rx
		var ny := (y - c.y) / ry
		var r2 := nx * nx + ny * ny
		if r2 > 1.0:
			return NONE
		return Color(0.04, 0.06, 0.1, strength * clampf((1.0 - r2) * 2.2, 0.0, 1.0)), true)


## Brilho suave (luz de cristal/cogumelo) por baixo do desenho.
static func _glow(cv: Cv, c: Vector2, rx: float, ry: float, col: Color, under := true) -> void:
	cv.fill(c.x - rx, c.y - ry, c.x + rx, c.y + ry, func(x: float, y: float) -> Color:
		var nx := (x - c.x) / rx
		var ny := (y - c.y) / ry
		var r2 := nx * nx + ny * ny
		if r2 > 1.0:
			return NONE
		return Color(col, col.a * (1.0 - r2) * (1.0 - r2)), under)


## Bola/elipse com volume: o tom vem da luz. Opções:
##   noise   -> textura (folhas, facetas de pedra)
##   rim     -> escurece a borda de baixo (separa bolos de folhas)
##   ring    -> escurece a borda toda (pedrinhas no chão, sem contorno)
##   gc, gr  -> forma maior de que esta bola faz parte (copa da árvore):
##              mistura a normal dela, para a copa toda ter luz e sombra
static func _blob(cv: Cv, c: Vector2, rx: float, ry: float, pal: PackedColorArray, opts := {}) -> void:
	var noise: FastNoiseLite = opts.get("noise", null)
	var noise_amp: float = opts.get("noise_amp", 0.14)
	var rim: bool = opts.get("rim", false)
	var ring: bool = opts.get("ring", false)
	var gc: Vector2 = opts.get("gc", Vector2.INF)
	var gr: Vector2 = opts.get("gr", Vector2.ONE)
	var bias: float = opts.get("bias", 0.0)
	cv.fill(c.x - rx, c.y - ry, c.x + rx, c.y + ry, func(x: float, y: float) -> Color:
		var nx := (x - c.x) / rx
		var ny := (y - c.y) / ry
		var r2 := nx * nx + ny * ny
		if r2 > 1.0:
			return NONE
		var n := Vector3(nx, ny, sqrt(1.0 - r2))
		if gc != Vector2.INF:
			var gx := clampf((x - gc.x) / gr.x, -1.0, 1.0)
			var gy := clampf((y - gc.y) / gr.y, -1.0, 1.0)
			n = n * 0.5 + Vector3(gx, gy, sqrt(maxf(0.0, 1.0 - gx * gx - gy * gy))) * 0.5
		var t := TileArt._light(n) * 0.55 + 0.28 + bias
		if noise:
			t += noise.get_noise_2d(x * 3.0, y * 3.0) * noise_amp
		if rim and r2 > 0.72 and ny > 0.05:
			t -= 0.22
		if ring and r2 > 0.7:
			t -= 0.3
		return TileArt._ramp(pal, t))


# ===========================================================================
#  Fonte 0: chão, minério e névoa
# ===========================================================================

static func _paint_flat(img: Image, cell: Vector2i) -> void:
	for id: int in Defs.GROUND_INFO:
		for v in GROUND_VARIANTS:
			var col := id * GROUND_VARIANTS + v
			var base_o := _cell_origin(Vector2i(col, ROW_GROUND), cell)
			_paint_ground(Cv.new(img, base_o, cell), id, v)
			if Defs.GROUND_INFO[id]["solid"]:
				continue
			var base_img := img.get_region(Rect2i(base_o, cell))
			var tex_i := floor_tex_index(id)
			for ore: int in Defs.ORE_INFO:
				var o := _cell_origin(Vector2i(col, ore), cell)
				var rng := RandomNumberGenerator.new()
				rng.seed = ore * 977 + v * 31 + id * 7
				if tex_i < 0:
					img.blit_rect(base_img, Rect2i(Vector2i.ZERO, cell), o)
					_paint_ore(Cv.new(img, o, cell), ore, rng)
					continue
				# Chão com textura: a textura vai pintada no tile e o minério por
				# cima (misturado à cor-chave, o shader não a reconheceria).
				var ocv := Cv.new(img, o, cell)
				_paint_textured_floor(ocv, FLOOR_TEXTURES[tex_i], v)
				_paint_ore(ocv, ore, rng)

	# Névoa: losango preto um pouco MAIOR que o tile, para não sobrar fresta.
	var fog := Cv.new(img, _cell_origin(Vector2i(0, ROW_FOG), cell), cell)
	var fog_col := Color(0.02, 0.02, 0.04)
	fog.fill(-16, -11, 16, 11, func(x: float, y: float) -> Color:
		return fog_col if absf(x) / 16.0 + absf(y) / 8.0 <= 1.15 else NONE)


static func _paint_ground(cv: Cv, id: int, v: int) -> void:
	var info: Dictionary = Defs.GROUND_INFO[id]
	if info.has("style") or info.get("liquid", false) or id == Defs.Ground.PONTE:
		_paint_dg_ground(cv, id, v) # masmorras
		return
	var tex_i := floor_tex_index(id)
	if tex_i >= 0 and not info["solid"]:
		# Textura do usuário: cor-chave que o shader troca (CaveView).
		var key := floor_key(tex_i)
		cv.fill(-17, -9, 17, 9, func(x: float, y: float) -> Color:
			return NONE if absf(x) / 16.0 + absf(y) / 8.0 > 1.04 else key)
		return
	var base: Color = info["color"]
	var solid: bool = info["solid"]
	if solid:
		base = base.darkened(0.3) # fica embaixo de um bloco
	var seed := id * 101 + v * 7
	var big := _noise(seed, 0.09)
	var fine := _noise(seed + 1, 0.5)
	var water := id == Defs.Ground.PANTANO_AGUA
	var deep := base.darkened(0.3)
	# Preenche um pouco além do losango (1.04): vizinhos se sobrepõem e não
	# aparece fresta entre eles com o filtro suave.
	cv.fill(-17, -9, 17, 9, func(x: float, y: float) -> Color:
		var d := absf(x) / 16.0 + absf(y) / 8.0
		if d > 1.04:
			return NONE
		var t := big.get_noise_2d(x, y * 2.0) * 0.65 + fine.get_noise_2d(x, y * 2.0) * 0.35
		var c := base.lightened(t * 0.13) if t > 0.0 else base.darkened(-t * 0.17)
		if water:
			c = Color(c.lerp(deep, clampf(1.0 - d, 0.0, 1.0) * 0.45), WATER_ALPHA)
		if d > 0.985:
			c = c.darkened(0.025) # borda bem sutil: dá para perceber a grade
		return c)
	if solid:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 13 + 5
	match id:
		Defs.Ground.PLANALTO_GRAMA:
			_grass(cv, base, rng, 18, true)
		Defs.Ground.PLANALTO_ROCHA:
			_specks(cv, base, rng, 14)
			_grass(cv, base.lerp(Color("5b7f3e"), 0.4), rng, 5, false)
			_pebbles_flat(cv, Color("8f9284"), rng, rng.randi_range(1, 3))
		Defs.Ground.PLANALTO_TERRA:
			_specks(cv, base, rng, 22)
			_pebbles_flat(cv, Color("a3977a"), rng, rng.randi_range(2, 4))
		Defs.Ground.CAVERNA_CHAO:
			_cracks(cv, base.darkened(0.4), rng, 2)
			_specks(cv, base, rng, 12)
			_pebbles_flat(cv, Color("5a4f68"), rng, rng.randi_range(1, 3))
		Defs.Ground.PANTANO_LAMA:
			_puddles(cv, base, rng)
			_grass(cv, Color("4f5f30"), rng, 4, false)
		Defs.Ground.PANTANO_AGUA:
			_ripples(cv, base, rng)
		Defs.Ground.AREIA:
			_dunes(cv, base, rng)
			_specks(cv, base, rng, 10)
		Defs.Ground.FLORESTA_CHAO:
			_grass(cv, base.lightened(0.05), rng, 10, false)
			_leaves(cv, rng)
		Defs.Ground.NEVE:
			_specks(cv, base.lightened(0.1), rng, 8)
			for i in rng.randi_range(2, 5):
				_disc(cv, _spot(rng, 0.85), 0.25, Color.WHITE)
		Defs.Ground.GELO:
			_cracks(cv, Color("d8eef8"), rng, 3)
			for i in 2:
				var p := _spot(rng, 0.6)
				_stroke(cv, p, p + Vector2(3, -1.5), 0.35, Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.2))


## Tufos de grama: lâminas finas, escuras na base e claras na ponta.
static func _grass(cv: Cv, base: Color, rng: RandomNumberGenerator, count: int, flowers: bool, at := Vector2.ZERO) -> void:
	var tip := base.lightened(0.32)
	var root := base.darkened(0.22)
	for i in count:
		var p := _spot(rng, 0.86) + at
		for b in rng.randi_range(2, 4):
			var bx := p.x + rng.randf_range(-1.1, 1.1)
			var by := p.y + rng.randf_range(-0.3, 0.3)
			var length := rng.randf_range(1.4, 2.8)
			_stroke(cv, Vector2(bx, by), Vector2(bx + rng.randf_range(-0.6, 0.6), by - length), 0.42, root, tip)
	if flowers and rng.randf() < 0.6:
		var colors := [Color("f3ecd2"), Color("ecc955"), Color("d98ab4"), Color("8fb6e8")]
		for i in rng.randi_range(1, 3):
			var p := _spot(rng, 0.75)
			var c: Color = colors[rng.randi() % colors.size()]
			_disc(cv, p, 0.55, c)
			_disc(cv, p + Vector2(-0.15, -0.15), 0.22, c.lightened(0.5))


## Pontinhos claros e escuros (terra, cascalho).
static func _specks(cv: Cv, base: Color, rng: RandomNumberGenerator, count: int) -> void:
	for i in count:
		var p := _spot(rng, 0.92)
		var c := base.darkened(rng.randf_range(0.15, 0.3)) if rng.randf() < 0.6 else base.lightened(rng.randf_range(0.12, 0.25))
		_disc(cv, p, rng.randf_range(0.25, 0.45), c)


## Pedrinhas deitadas no chão (com sombra e borda escura, sem contorno).
static func _pebbles_flat(cv: Cv, color: Color, rng: RandomNumberGenerator, count: int) -> void:
	var pal := _pal(color)
	for i in count:
		var p := _spot(rng, 0.7)
		var rx := rng.randf_range(0.8, 1.5)
		_shadow(cv, p + Vector2(0.4, 0.35), rx * 1.1, rx * 0.7, 0.5)
		_blob(cv, p, rx, rx * 0.72, pal, {"ring": true})


static func _cracks(cv: Cv, col: Color, rng: RandomNumberGenerator, count: int, at := Vector2.ZERO) -> void:
	for i in count:
		var p := _spot(rng, 0.6) + at
		for s in rng.randi_range(2, 4):
			var q := p + Vector2(rng.randf_range(-3.5, 3.5), rng.randf_range(-1.8, 1.8))
			if absf(q.x - at.x) / 16.0 + absf(q.y - at.y) / 8.0 > 0.9:
				break
			_stroke(cv, p, q, 0.38, col, col)
			p = q


## Poças escuras e brilhantes na lama.
static func _puddles(cv: Cv, base: Color, rng: RandomNumberGenerator) -> void:
	var wet := base.darkened(0.35).lerp(Color("2c4a4a"), 0.35)
	for i in rng.randi_range(1, 2):
		var p := _spot(rng, 0.55)
		var rx := rng.randf_range(2.5, 4.5)
		var ry := rx * 0.45
		cv.fill(p.x - rx, p.y - ry, p.x + rx, p.y + ry, func(x: float, y: float) -> Color:
			var nx := (x - p.x) / rx
			var ny := (y - p.y) / ry
			var r2 := nx * nx + ny * ny
			if r2 > 1.0:
				return NONE
			if ny < -0.2 and nx < 0.1 and nx > -0.6 and r2 > 0.45 and r2 < 0.7:
				return wet.lightened(0.45) # reflexo
			return wet if r2 < 0.85 else wet.lerp(base, 0.5))


## Água: ondinhas claras, reflexos e, às vezes, uma folha de nenúfar.
static func _ripples(cv: Cv, base: Color, rng: RandomNumberGenerator) -> void:
	var shine := base.lightened(0.42)
	for i in rng.randi_range(4, 7):
		var p := _spot(rng, 0.75)
		var length := rng.randf_range(1.5, 4.0)
		var bend := rng.randf_range(-0.3, 0.3)
		_stroke(cv, p, p + Vector2(length * 0.5, bend), 0.36, base.lightened(0.12), shine)
		_stroke(cv, p + Vector2(length * 0.5, bend), p + Vector2(length, 0.0), 0.36, shine, base.lightened(0.12))
	for i in rng.randi_range(1, 3):
		_disc(cv, _spot(rng, 0.6), 0.3, shine.lightened(0.35))
	if rng.randf() < 0.35: # nenúfar
		var p := _spot(rng, 0.5)
		var pad := _hex_pal(["1f4a2a", "2e6b38", "3f8a45", "5aa858", "86c878"])
		_shadow(cv, p + Vector2(0.3, 0.3), 2.2, 1.2, 0.35)
		cv.fill(p.x - 2.0, p.y - 1.1, p.x + 2.0, p.y + 1.1, func(x: float, y: float) -> Color:
			var nx := (x - p.x) / 2.0
			var ny := (y - p.y) / 1.1
			if nx * nx + ny * ny > 1.0 or (nx > 0.0 and absf(ny) < nx * 0.35):
				return NONE # recorte em "V"
			return TileArt._ramp(pad, 0.6 - nx * 0.25 - ny * 0.2))
		if rng.randf() < 0.5:
			_disc(cv, p + Vector2(-0.6, -0.4), 0.45, Color("f2d6e8"))
			_disc(cv, p + Vector2(-0.6, -0.5), 0.2, Color("f7e07a"))


## Minério: pedras com a cor do minério (cristais e metal vivo brilham).
static func _paint_ore(cv: Cv, ore: int, rng: RandomNumberGenerator) -> void:
	var color: Color = Defs.ORE_INFO[ore]["color"]
	match ore:
		Defs.Ore.CRISTAL_PULSANTE:
			_glow(cv, Vector2(0, -1), 12, 6, Color(0.75, 0.4, 1.0, 0.35), false)
			var shards: Array[Vector2] = []
			for i in rng.randi_range(4, 6):
				shards.append(_spot(rng, 0.6))
			shards.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
			for p in shards:
				_shard(cv, p, rng.randf_range(3.5, 6.5), rng.randf_range(0.9, 1.5), rng.randf_range(-1.5, 1.5),
					_hex_pal(["3a1260", "6a2a9e", "9b4fd6", "c98cff", "f3e2ff"]))
		_:
			var pal := _pal(color)
			if ore == Defs.Ore.CARVAO:
				pal = _hex_pal(["0d0d10", "1c1c22", "2e2e36", "4a4b57", "8a90a8"])
			elif ore == Defs.Ore.METAL_VIVO:
				pal = _hex_pal(["0f3d26", "1f7a48", "3fbf73", "7ff0a8", "e6fff0"])
				_glow(cv, Vector2(0, 0), 12, 6, Color(0.4, 1.0, 0.6, 0.28), false)
			_ore_bed(cv, rng)
			var facets := _noise(rng.randi(), 0.25, true)
			var nuggets: Array[Vector2] = []
			for i in rng.randi_range(4, 6):
				nuggets.append(_spot(rng, 0.66))
			nuggets.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
			for p in nuggets:
				var rx := rng.randf_range(1.7, 2.7)
				_shadow(cv, p + Vector2(0.5, 0.5), rx * 1.15, rx * 0.75, 0.55)
				_blob(cv, p + Vector2(0, -0.4), rx, rx * 0.78, pal, {"ring": true, "noise": facets, "noise_amp": 0.22})
				# veio/brilho no topo
				_disc(cv, p + Vector2(-rx * 0.3, -rx * 0.55), 0.3, pal[4])


## Cristal pontudo saindo do chão em p (altura h, meia largura w, inclinação lean).
static func _shard(cv: Cv, p: Vector2, h: float, w: float, lean: float, pal: PackedColorArray) -> void:
	cv.fill(p.x - w - absf(lean) - 0.5, p.y - h - 0.5, p.x + w + absf(lean) + 0.5, p.y + 0.6, func(x: float, y: float) -> Color:
		var s := (p.y - y) / h # 0 base .. 1 ponta
		if s < -0.12 or s > 1.0:
			return NONE
		var xc := p.x + lean * maxf(s, 0.0)
		var half := w * (1.0 - maxf(s, 0.0))
		var u := (x - xc) / maxf(half, 0.01)
		if absf(u) > 1.0:
			return NONE
		if s < 0.0 and u * u + (s / 0.12) * (s / 0.12) > 1.0:
			return NONE
		var t := 0.72 if u < 0.0 else 0.38 # face da esquerda na luz
		if absf(u) > 0.82:
			t -= 0.3 # quina
		if u < -0.1 and u > -0.45 and s > 0.15:
			t = 0.95 # reflexo
		t += s * 0.15
		return TileArt._ramp(pal, t))


# ===========================================================================
#  Fonte 1: blocos altos e objetos naturais
# ===========================================================================

static func _paint_tall(img: Image, cell: Vector2i) -> void:
	for id: int in Defs.GROUND_INFO:
		if Defs.GROUND_INFO[id]["height"] > 0:
			for v in BLOCK_VARIANTS:
				var bcv := Cv.new(img, _cell_origin(Vector2i(id * BLOCK_VARIANTS + v, ROW_BLOCK), cell), cell)
				if Defs.GROUND_INFO[id].has("style"):
					_paint_dg_wall(bcv, id, v) # parede de masmorra
				else:
					_paint_block(bcv, id, v)
	for v in BLOCK_VARIANTS: # teto da caverna: mesma pedra do topo da parede
		_paint_block(Cv.new(img, _cell_origin(Vector2i(v, ROW_ROOF), cell), cell), Defs.Ground.CAVERNA_PAREDE, v, 6.0)
	_paint_void(Cv.new(img, _cell_origin(VOID_COORDS, cell), cell))
	for f: int in Defs.FEATURE_INFO:
		for v in FEATURE_VARIANTS:
			var cv := Cv.new(img, _cell_origin(Vector2i(f * FEATURE_VARIANTS + v, ROW_FEATURE), cell), cell)
			var rng := RandomNumberGenerator.new()
			rng.seed = f * 7919 + v * 104729
			if Defs.FEATURE_INFO[f].has("sprite"):
				_paint_sprite(cv, Defs.FEATURE_INFO[f]["sprite"], v)
				continue
			match f:
				Defs.Feature.ARVORE: _tree(cv, rng, v)
				Defs.Feature.PINHEIRO: _pine(cv, rng, v)
				Defs.Feature.ARBUSTO: _bush(cv, rng, v)
				Defs.Feature.PEDRA: _boulder(cv, rng, v)
				Defs.Feature.PEDRINHAS: _pebbles(cv, rng)
				Defs.Feature.ARVORE_PANTANO: _swamp_tree(cv, rng, v)
				Defs.Feature.JUNCO: _reeds(cv, rng)
				Defs.Feature.ESTALAGMITE: _stalagmite(cv, rng, v)
				Defs.Feature.COGUMELO: _mushrooms(cv, rng, v)
				Defs.Feature.PILAR: _pillar(cv, rng, v)
				Defs.Feature.BRASEIRO: _brazier(cv, rng, v, false)
				Defs.Feature.BRASEIRO_ROXO: _brazier(cv, rng, v, true)
				Defs.Feature.OSSOS: _bones(cv, rng)
				Defs.Feature.BARRIL: _barrel(cv, rng, v)
				Defs.Feature.CRISTAL_GRANDE: _crystal_cluster(cv, rng, v, _hex_pal(["3a1260", "6a2a9e", "9b4fd6", "c98cff", "f3e2ff"]), Color(0.75, 0.4, 1.0, 0.4))
				Defs.Feature.CRISTAL_GELO: _crystal_cluster(cv, rng, v, _hex_pal(["1d4a6e", "3a7fb0", "6cb8e0", "aee2f6", "f2fcff"]), Color(0.5, 0.85, 1.0, 0.35))
				Defs.Feature.VASO: _vase(cv, rng, v)
				Defs.Feature.CACTO: _cactus(cv, rng, v)
				Defs.Feature.CRANIO: _skull(cv, rng)
				Defs.Feature.ARVORE_GRANDE: _big_tree(cv, rng, v)
				Defs.Feature.TOCO: _stump(cv, rng)
				Defs.Feature.PINHEIRO_NEVE: _snow_pine(cv, rng, v)
				Defs.Feature.RUINA_PILAR: _ruin_pillar(cv, rng, v)
				Defs.Feature.RUINA_MURO: _ruin_wall(cv, rng, v)
				Defs.Feature.RELICARIO: _reliquary(cv, rng, false)
				Defs.Feature.RELICARIO_ABERTO: _reliquary(cv, rng, true)
				Defs.Feature.FLORES: _flowers(cv, rng, v)
				Defs.Feature.GRAMA_ALTA: _tall_grass(cv, rng, v)


## Bloco isométrico (rochedo, montanha, parede de caverna): face de cima e
## duas laterais de pedra em camadas. A face da esquerda pega a luz.
## lip > 0: desenha só uma "beirada" de lip pixels das laterais (teto da
## caverna: visto de fora, a borda do teto vira a boca de pedra da entrada).
static func _paint_block(cv: Cv, id: int, v: int, lip := 0.0) -> void:
	var info: Dictionary = Defs.GROUND_INFO[id]
	var hgt: float = info["height"] * Defs.LEVEL_HEIGHT
	var base: Color = info["color"]
	var snow: bool = info.get("snow", false)
	var cave := id == Defs.Ground.CAVERNA_PAREDE
	var mossy := id == Defs.Ground.PLANALTO_PAREDE or id == Defs.Ground.MONTANHA
	var side_pal := _pal(base.darkened(0.05))
	var top_pal := _pal(base.lightened(0.08 if not cave else 0.02))
	var snow_pal := _hex_pal(["8a97ab", "aebbd0", "cfdae6", "e9f0f6", "ffffff"])
	var moss_pal := _hex_pal(["2c4a26", "3d6530", "52803c", "6f9c4a", "93bb62"])
	var facets := _noise(id * 31, 0.32, true)
	var grain := _noise(id * 31 + 1, 0.6)
	var moss := _noise(id * 31 + 2, 0.18)
	var lh := float(Defs.LEVEL_HEIGHT)
	# Texturas do usuário (laterais e topo), se existirem.
	var wall_i := -1
	var top_i := -1
	if BLOCK_TEX.has(id):
		var names: Array = BLOCK_TEX[id]
		if terrain_tex_exists(names[0]):
			wall_i = WALL_TEXTURES.find(names[0])
		if terrain_tex_exists(names[1]):
			top_i = FLOOR_TEXTURES.find(names[1])

	# Laterais
	cv.fill(-16, -hgt - 0.5, 16, 8.5, func(x: float, y: float) -> Color:
		var ye := -hgt + 8.0 * (1.0 - absf(x) / 16.0) # borda de baixo da face de cima
		var fv := y - ye
		if fv < 0.0 or fv > hgt + 0.3:
			return NONE
		if lip > 0.0:
			# beirada com pontas de estalactite penduradas
			var drip := 2.2 * maxf(0.0, sin(x * 1.9 + v) * sin(x * 0.7 + 1.3 * v))
			if fv > lip + drip:
				return NONE
			if fv > lip - 1.0:
				return TileArt._ramp(side_pal, 0.12)
		var left := x < 0.0
		var t := 0.55 if left else 0.3
		if wall_i >= 0:
			# só a luz: o desenho da pedra vem da textura
			if fv < 0.45:
				t += 0.18
			if fv > hgt - 1.6:
				t -= 0.14
			if absf(x) < 0.4:
				t += 0.12
			return TileArt.wall_key(wall_i, t)
		var f := facets.get_noise_2d(x * 1.2 + (0.0 if left else 50.0) + v * 37.0, fv * 1.6)
		t += f * 0.17 + grain.get_noise_2d(x * 2.0, fv * 4.0) * 0.06
		if fmod(fv, lh) > lh - 0.55:
			t -= 0.2 # linha entre camadas
		if fv < 0.45:
			t += 0.18 # quina de cima pega luz
		if fv > hgt - 1.6:
			t -= 0.14 # encostado no chão: mais escuro
		if absf(x) < 0.4:
			t += 0.12 # quina da frente
		if snow and fv < 2.2 + 1.6 * grain.get_noise_2d(x * 1.5, 0.0) + 0.6:
			return TileArt._ramp(snow_pal, t + 0.15)
		return TileArt._ramp(side_pal, t))

	# Face de cima (sem borda clara: topos vizinhos se emendam sem grade)
	if top_i >= 0:
		var key := floor_key(top_i)
		cv.fill(-17.5, -hgt - 9.0, 17.5, -hgt + 9.0, func(x: float, y: float) -> Color:
			return NONE if absf(x) / 16.0 + absf(y + hgt) / 8.0 > 1.07 else key)
		return
	var vseed := v * 977
	cv.fill(-17.5, -hgt - 9.0, 17.5, -hgt + 9.0, func(x: float, y: float) -> Color:
		var d := absf(x) / 16.0 + absf(y + hgt) / 8.0
		if d > 1.07:
			return NONE
		var ty := (y + hgt) * 2.0
		var t := 0.47 + v * 0.035 + facets.get_noise_2d(x * 0.8 + 100.0 + vseed, ty * 0.8) * 0.12 + grain.get_noise_2d(x * 2.0 + vseed, ty * 2.0) * 0.08
		if snow:
			var drift := moss.get_noise_2d(x + vseed, ty)
			return TileArt._ramp(snow_pal, 0.68 + drift * 0.3 + grain.get_noise_2d(x * 3.0, ty * 3.0) * 0.05)
		if cave:
			t = 0.45 + facets.get_noise_2d(x * 0.8 + vseed, ty * 0.8) * 0.12 + grain.get_noise_2d(x * 2.0, ty * 2.0) * 0.05
		if mossy and moss.get_noise_2d(x + vseed, ty) > 0.05:
			return TileArt._ramp(moss_pal, t + 0.1)
		return TileArt._ramp(top_pal, t))
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 131 + v * 17
	var top := Vector2(0, -hgt)
	if snow:
		for i in rng.randi_range(3, 6): # brilhos na neve
			_disc(cv, top + _spot(rng, 0.85), 0.28, Color.WHITE)
	elif cave:
		var stone := _pal(base.lightened(0.05))
		for i in rng.randi_range(1, 3):
			_blob(cv, top + _spot(rng, 0.75), 0.9, 0.65, stone, {"ring": true})
	else:

		var stone := _pal(base.lightened(0.1))
		for i in rng.randi_range(0, 2):
			var p := top + _spot(rng, 0.75)
			_blob(cv, p, 0.9, 0.65, stone, {"ring": true})
		if mossy:
			_grass(cv, moss_pal[2], rng, 4, false, top)


## Tronco de árvore: mais largo na base (raízes), casca com veios.
static func _trunk(cv: Cv, height: float, w_base: float, w_top: float, bark: PackedColorArray, rng: RandomNumberGenerator, sway := 0.0) -> void:
	var grain := _noise(rng.randi(), 0.5)
	cv.fill(-w_base - 3.0 - absf(sway), -height - 1.0, w_base + 3.0 + absf(sway), 1.2, func(x: float, y: float) -> Color:
		var t := clampf(-y / height, 0.0, 1.0) # 0 base, 1 topo
		var xc := sin(t * 3.2) * sway
		var hw := lerpf(w_base, w_top, t)
		if t < 0.18:
			hw += 1.6 * pow(1.0 - t / 0.18, 2.0) # raízes
		var u := (x - xc) / hw
		if absf(u) > 1.0 or y < -height:
			return NONE
		if y > 0.9 * (1.0 - u * u): # base arredondada (pé no chão)
			return NONE
		var s := 0.5 - u * 0.35 + grain.get_noise_2d(x * 4.0, y * 0.5) * 0.3
		return TileArt._ramp(bark, s))


## Copa de folhas: um corpo grande + vários bolos de folhas por cima.
static func _crown(cv: Cv, rng: RandomNumberGenerator, center: Vector2, rad: Vector2, pal: PackedColorArray, count: int, rmin: float, rmax: float) -> void:
	var leaves := _noise(rng.randi(), 0.45)
	var glob := rad + Vector2(4, 4)
	_blob(cv, center, rad.x, rad.y, pal, {"noise": leaves, "gc": center, "gr": glob, "bias": -0.08})
	var blobs: Array[Vector3] = []
	for i in count:
		var a := rng.randf() * TAU
		var dist := sqrt(rng.randf()) * 0.75
		blobs.append(Vector3(center.x + cos(a) * dist * rad.x, center.y + sin(a) * dist * rad.y, rng.randf_range(rmin, rmax)))
	blobs.sort_custom(func(p: Vector3, q: Vector3) -> bool: return p.y < q.y)
	for b in blobs:
		_blob(cv, Vector2(b.x, b.y), b.z, b.z * 0.85, pal, {"noise": leaves, "rim": true, "gc": center, "gr": glob})


static func _tree(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var bark := _hex_pal(["2a1a12", "45291b", "603c27", "7d5236", "9a6b48"])
	var leaves := _hex_pal(["173a24", "245a2e", "357637", "4f9541", "80bb55"])
	if v == 2:
		leaves = _hex_pal(["1d3a1c", "2f5a26", "467a2f", "65993a", "98c055"]) # mais amarelada
	var trunk_h := 16.0 + v
	_trunk(cv, trunk_h, 2.4, 1.6, bark, rng)
	var center := Vector2(rng.randf_range(-1.0, 1.0), -trunk_h - 9.5)
	_crown(cv, rng, center, Vector2(11.5 + v * 0.8, 9.5), leaves, 16, 4.2, 6.2)
	cv.outline(Color("0e1a12"))
	_shadow(cv, Vector2(2.0, 0.6), 12.0, 4.6)


static func _pine(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var bark := _hex_pal(["2a1a12", "45291b", "603c27", "7d5236", "9a6b48"])
	var pal := _hex_pal(["0d2418", "163a26", "205033", "2d6a42", "4b8c57"])
	var needles := _noise(rng.randi(), 0.6)
	_trunk(cv, 9.0, 1.7, 1.3, bark, rng)
	var tiers := 5
	var top_extra := float(v) * 1.5
	for k in tiers: # de baixo para cima: o andar de cima cobre o de baixo
		var yb := -5.0 - k * 7.6 - top_extra * k / tiers
		var th := 13.5 - k * 0.9
		var yt := yb - th
		var hw := 12.0 - k * 2.0
		var ph := float(k) * 1.7 + v
		cv.fill(-hw - 0.5, yt, hw + 0.5, yb + 1.6, func(x: float, y: float) -> Color:
			var jag := 1.3 * absf(sin(x * 1.25 + ph)) # pontas de galho caídas
			if y < yt or y > yb + jag:
				return NONE
			var s := clampf((y - yt) / (yb - yt), 0.0, 1.0)
			if absf(x) > hw * pow(s, 0.85):
				return NONE
			var t := 0.55 - (x / hw) * 0.35 + needles.get_noise_2d(x * 3.0, y * 3.0) * 0.16
			if y > yb + jag - 0.6:
				t += 0.15 # pontas pegam luz
			elif s < 0.35 and k < tiers - 1:
				t -= 0.1
			return TileArt._ramp(pal, t))
	# pontinha
	var tip_y := -5.0 - (tiers - 1) * 7.6 - top_extra - (13.5 - (tiers - 1) * 0.9)
	_stroke(cv, Vector2(0, tip_y + 1.0), Vector2(0, tip_y - 1.5), 0.7, pal[3], pal[4])
	cv.outline(Color("09160f"))
	_shadow(cv, Vector2(2.0, 0.6), 10.5, 4.0)


static func _bush(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var pal := _hex_pal(["1e4526", "2f6633", "468a3e", "66a84c", "98cb6a"])
	_crown(cv, rng, Vector2(0, -4.0), Vector2(6.5 + v * 0.5, 3.8), pal, 7, 2.4, 3.4)
	if v != 1: # frutinhas
		for i in rng.randi_range(3, 5):
			var p := Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(-6.5, -1.5))
			_disc(cv, p, 0.6, Color("b8322a"))
			_disc(cv, p + Vector2(-0.2, -0.2), 0.22, Color("ff9a8a"))
	cv.outline(Color("11261a"))
	_shadow(cv, Vector2(1.0, 0.4), 8.5, 3.2)


## Canteiro de flores: hastes finas com miolo claro (cor muda com a variação).
static func _flowers(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var colors: Array[Color] = [Color("e8c04a"), Color("f1ead6"), Color("b77fdc")]
	var light: Array[Color] = [Color("fff1a8"), Color("ffffff"), Color("ecd6ff")]
	var spots: Array[Vector2] = []
	for i in rng.randi_range(5, 8):
		spots.append(_spot(rng, 0.68))
	spots.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for p in spots:
		var h := rng.randf_range(2.4, 4.4)
		var top := p + Vector2(rng.randf_range(-0.6, 0.6), -h)
		_stroke(cv, p, top, 0.45, Color("2c5226"), Color("5e8f3c"))
		_stroke(cv, p + Vector2(0, -h * 0.4), p + Vector2(1.1, -h * 0.55), 0.4, Color("3a6a2e"), Color("6fa046")) # folhinha
		var c: Color = colors[(v + int(p.x * 7.0)) % 3] if v == 0 else colors[v]
		_disc(cv, top, 0.85, c.darkened(0.3))
		_disc(cv, top + Vector2(-0.15, -0.2), 0.62, c)
		_disc(cv, top + Vector2(-0.3, -0.35), 0.24, light[colors.find(c)])
	cv.outline(Color("1f2e18"))
	_shadow(cv, Vector2(0.6, 0.3), 5.0, 2.0, 0.22)


## Touceira de capim alto: lâminas compridas que se abrem em leque
## (a variação 2 é capim seco, amarelado).
static func _tall_grass(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var root := Color("2a4720") if v != 2 else Color("4a4a22")
	var tip := Color("9ccb5e") if v != 2 else Color("d6c878")
	for c in rng.randi_range(2, 3):
		var p := _spot(rng, 0.5)
		var blades: Array[Vector2] = []
		for b in rng.randi_range(7, 10):
			blades.append(Vector2(p.x + rng.randf_range(-1.8, 1.8), p.y + rng.randf_range(-0.3, 0.3)))
		blades.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
		for s in blades:
			var length := rng.randf_range(3.6, 6.8)
			var lean := (s.x - p.x) * 0.7 + rng.randf_range(-0.7, 0.7)
			_stroke(cv, s, s + Vector2(lean, -length), 0.55, root, tip)
	_shadow(cv, Vector2(0.6, 0.3), 6.0, 2.4, 0.25)


static func _boulder(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var pal := _hex_pal(["2c2d31", "45474c", "64666a", "87888a", "b1b0aa"])
	var facets := _noise(rng.randi(), 0.12, true)
	var moss_pal := _hex_pal(["2c4a26", "3d6530", "52803c", "6f9c4a", "93bb62"])
	var s := 1.0 + v * 0.12
	var c := Vector2(0, -5.5 * s)
	var opts := {"noise": facets, "noise_amp": 0.3, "gc": c, "gr": Vector2(10, 8) * s}
	_blob(cv, Vector2(-4.0, -3.0) * s, 5.0 * s, 4.0 * s, pal, opts)
	_blob(cv, c, 8.5 * s, 7.0 * s, pal, opts)
	_blob(cv, Vector2(4.5, -2.6) * s, 5.0 * s, 3.6 * s, pal, opts)
	# musgo no topo
	var moss := _noise(rng.randi(), 0.35)
	cv.fill(c.x - 8.5 * s, c.y - 7.0 * s, c.x + 8.5 * s, c.y, func(x: float, y: float) -> Color:
		var nx := (x - c.x) / (8.5 * s)
		var ny := (y - c.y) / (7.0 * s)
		if nx * nx + ny * ny > 0.92 or ny > -0.35 or moss.get_noise_2d(x, y) < 0.05:
			return NONE
		return TileArt._ramp(moss_pal, 0.6 - nx * 0.3 + moss.get_noise_2d(x * 3.0, y * 3.0) * 0.2))
	cv.outline(Color("17171b"))
	_shadow(cv, Vector2(1.5, 0.6), 11.5 * s, 4.4 * s)


static func _pebbles(cv: Cv, rng: RandomNumberGenerator) -> void:
	var pal := _hex_pal(["3d3c38", "5c5a54", "7f7c73", "a29e93", "c9c5b8"])
	var stones: Array[Vector2] = []
	for i in rng.randi_range(4, 6):
		stones.append(_spot(rng, 0.65))
	stones.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.y < b.y)
	for p in stones:
		var rx := rng.randf_range(1.1, 1.9)
		_blob(cv, p + Vector2(0, -rx * 0.45), rx, rx * 0.75, pal)
	cv.outline(Color("26251f"))
	for p in stones:
		_shadow(cv, p + Vector2(0.4, 0.2), 2.4, 1.1, 0.45)


static func _swamp_tree(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var bark := _hex_pal(["1d1712", "2f261d", "443829", "5b4c38", "75644a"])
	var pal := _hex_pal(["13221b", "1e382a", "2c503a", "426d4b", "618d5c"])
	var trunk_h := 19.0 + v
	# raízes
	for r in [Vector2(-5.5, 1.0), Vector2(5.0, 1.2), Vector2(-2.5, 2.0), Vector2(3.0, 2.2)]:
		_stroke(cv, Vector2(r.x * 0.25, -2.0), r, 1.1, bark[2], bark[1])
	_trunk(cv, trunk_h, 2.2, 1.5, bark, rng, 1.6)
	var center := Vector2(rng.randf_range(-1.0, 1.0), -trunk_h - 7.0)
	var rad := Vector2(13.0, 7.0)
	_crown(cv, rng, center, rad, pal, 15, 3.8, 5.6)
	# cipós pendurados
	for i in 9:
		var x := center.x + rng.randf_range(-rad.x * 0.85, rad.x * 0.85)
		var y0 := center.y + rad.y * rng.randf_range(0.2, 0.6)
		var length := rng.randf_range(5.0, 13.0)
		var a := Vector2(x, y0)
		var b := Vector2(x + rng.randf_range(-1.0, 1.0), y0 + length)
		_stroke(cv, a, b, 0.55, Color("2d4a2c"), Color("5d8a4e"))
		for j in rng.randi_range(1, 3):
			_disc(cv, a.lerp(b, rng.randf_range(0.3, 1.0)), 0.55, Color("4f7a44"))
	cv.outline(Color("0b140f"))
	_shadow(cv, Vector2(2.0, 0.8), 13.0, 4.8)


static func _reeds(cv: Cv, rng: RandomNumberGenerator) -> void:
	var blades: Array[Vector4] = []
	for i in rng.randi_range(8, 11):
		var bx := rng.randf_range(-6.0, 6.0)
		var by := rng.randf_range(-1.5, 2.5)
		blades.append(Vector4(bx, by, rng.randf_range(-1.6, 1.6), rng.randf_range(6.0, 12.0)))
	blades.sort_custom(func(a: Vector4, b: Vector4) -> bool: return a.y < b.y)
	for b in blades:
		var a := Vector2(b.x, b.y)
		var tip := Vector2(b.x + b.z, b.y - b.w)
		_stroke(cv, a, tip, 0.6, Color("4b5a26"), Color("aebb62"))
		if rng.randf() < 0.55: # cabeça marrom (taboa)
			var hc := a.lerp(tip, 0.78)
			_blob(cv, hc, 0.65, 1.7, _hex_pal(["3a2414", "5a3a20", "7a5230", "9a6c42", "b88a5a"]))
	cv.outline(Color("1c2410"))
	_shadow(cv, Vector2(0.5, 0.8), 7.0, 2.6, 0.3)


static func _stalagmite(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var pal := _hex_pal(["1f1927", "352c41", "4f4460", "6c6080", "988bab"])
	var grain := _noise(rng.randi(), 0.4)
	var cones: Array[Vector4] = [Vector4(0.0, 0.0, 22.0 + v * 2.5, 6.0)]
	if v != 1:
		cones.append(Vector4(5.5, 1.8, 9.0 + v, 2.8))
	if v == 2:
		cones.push_front(Vector4(-5.0, -1.5, 12.0, 3.2))
	for cn in cones:
		var px := cn.x
		var py := cn.y
		var h := cn.z
		var bw := cn.w
		var lean := rng.randf_range(-1.2, 1.2)
		cv.fill(px - bw - 1.5, py - h - 0.5, px + bw + 1.5, py + 1.2, func(x: float, y: float) -> Color:
			var s := (py - y) / h # 0 base .. 1 ponta
			if s > 1.0:
				return NONE
			var sc := maxf(s, 0.0)
			var xc := px + lean * sc * sc
			var hw := bw * pow(1.0 - sc, 0.85) * (1.0 + 0.07 * sin(sc * 34.0))
			var u := (x - xc) / maxf(hw, 0.01)
			if absf(u) > 1.0:
				return NONE
			if s < 0.0 and y - py > 1.0 * (1.0 - u * u):
				return NONE
			var t := 0.52 - u * 0.36 + grain.get_noise_2d(x * 3.0, y * 1.0) * 0.12 + sin(sc * 34.0) * 0.06
			if s > 0.85:
				t += 0.12
			return TileArt._ramp(pal, t))
	# lasquinhas de cristal na base
	for i in 2:
		_shard(cv, Vector2(rng.randf_range(-5.0, 5.0), rng.randf_range(0.5, 2.5)), rng.randf_range(1.8, 2.8), 0.6, rng.randf_range(-0.6, 0.6),
			_hex_pal(["1c4a5a", "2a7a8a", "45b5c0", "8fe6ec", "e6ffff"]))
	cv.outline(Color("120e17"))
	_shadow(cv, Vector2(1.5, 0.8), 8.0, 3.2)


static func _mushrooms(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var cap := _hex_pal(["16585c", "238a8a", "3fc2b6", "86ecdc", "dcfff8"])
	var stem := _hex_pal(["6e6858", "a39c86", "cfc8b0", "e8e2cc", "fbf8ee"])
	var list: Array[Vector3] = [Vector3(0.0, 0.5, 3.6 + v * 0.4), Vector3(-4.5, 2.0, 2.2), Vector3(4.2, 2.6, 2.4)]
	if v == 1:
		list.append(Vector3(-1.5, 3.4, 1.6))
	list.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y < b.y)
	for m in list:
		var base := Vector2(m.x, m.y)
		var sz := m.z
		var top := base + Vector2(rng.randf_range(-0.4, 0.4), -sz * 1.5)
		_stroke(cv, base, top, sz * 0.55, stem[2], stem[3])
		_stroke(cv, base + Vector2(sz * 0.12, 0), top + Vector2(sz * 0.12, 0), sz * 0.2, stem[1], stem[2])
		# chapéu: meia elipse com aba
		var rx := sz * 1.3
		var ry := sz * 0.9
		cv.fill(top.x - rx, top.y - ry, top.x + rx, top.y + ry * 0.35, func(x: float, y: float) -> Color:
			var nx := (x - top.x) / rx
			var ny := (y - top.y) / ry
			if nx * nx + ny * ny > 1.0 or ny > 0.3:
				return NONE
			if ny > 0.05:
				return cap[1] # aba de baixo, na sombra
			var t := TileArt._light(Vector3(nx, ny, sqrt(maxf(0.0, 1.0 - nx * nx - ny * ny)))) * 0.55 + 0.4
			return TileArt._ramp(cap, t))
		for k in 3: # pintinhas
			_disc(cv, top + Vector2(rng.randf_range(-rx * 0.6, rx * 0.6), rng.randf_range(-ry * 0.7, -ry * 0.2)), sz * 0.14, cap[4])
	cv.outline(Color("0c2224"))
	for m in list:
		_glow(cv, Vector2(m.x, m.y - m.z * 1.6), m.z * 3.2, m.z * 2.4, Color(0.45, 1.0, 0.92, 0.4))
	_shadow(cv, Vector2(0.5, 1.5), 7.0, 2.6, 0.3)


## "Leito" de rocha escura embaixo do minério: a jazida se destaca do chão.
static func _ore_bed(cv: Cv, rng: RandomNumberGenerator) -> void:
	var shape := _noise(rng.randi(), 0.16)
	var grain := _noise(rng.randi(), 0.7)
	var rock := Color(0.2, 0.19, 0.2, 0.55)
	cv.fill(-16, -8, 16, 8, func(x: float, y: float) -> Color:
		var d := absf(x) / 16.0 + absf(y) / 8.0
		var n := shape.get_noise_2d(x, y * 2.0) + (0.75 - d) * 0.9
		if n < 0.15:
			return NONE
		var a := clampf((n - 0.15) * 4.0, 0.0, 1.0) * rock.a
		return Color(rock, a * (0.8 + grain.get_noise_2d(x * 2.0, y * 4.0) * 0.4)))


## Bloco preto da altura do paredão da caverna (sem desenho): lá de dentro,
## o lado de fora vira breu, e o paredão fica na frente dele.
static func _paint_void(cv: Cv) -> void:
	var col := Color(0.02, 0.02, 0.04)
	var top := float(Defs.GROUND_INFO[Defs.Ground.CAVERNA_PAREDE]["height"] * Defs.LEVEL_HEIGHT)
	cv.fill(-17, -top - 9.0, 17, 9.0, func(x: float, y: float) -> Color:
		var w := 1.0 - absf(x) / 16.5
		if w < 0.0:
			return NONE
		return col if y >= -top - 8.5 * w and y <= 8.5 * w else NONE)


# ===========================================================================
#  Masmorras: chão, paredes e enfeites
# ===========================================================================

## Chão das masmorras: lajes (2x2 por tile), terra, gelo, ponte e líquidos.
static func _paint_dg_ground(cv: Cv, id: int, v: int) -> void:
	if Defs.GROUND_INFO[id].has("texture"):
		# Cor-chave: o shader das masmorras troca pela textura do usuário,
		# contínua de um tile para o outro (CaveView.DG_SHADER).
		cv.fill(-17, -9, 17, 9, func(x: float, y: float) -> Color:
			return NONE if absf(x) / 16.0 + absf(y) / 8.0 > 1.05 else Color(1.0, 0.0, 1.0))
		return
	var info: Dictionary = Defs.GROUND_INFO[id]
	var base: Color = info["color"]
	var style: String = info.get("style", "")
	var moss: bool = info.get("moss", false)
	var seed := id * 101 + v * 7
	var big := _noise(seed, 0.12)
	var fine := _noise(seed + 1, 0.5)
	var patch := _noise(seed + 2, 0.18)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 13 + 5
	var shades: Array[float] = []
	for i in 4:
		shades.append(rng.randf_range(-0.07, 0.07))
	var moss_col := Color("4f7a3a")
	cv.fill(-17, -9, 17, 9, func(x: float, y: float) -> Color:
		var d := absf(x) / 16.0 + absf(y) / 8.0
		if d > 1.05:
			return NONE
		var u := x / 16.0 + y / 8.0 # eixos do losango (-1..1)
		var w := y / 8.0 - x / 16.0
		var n := big.get_noise_2d(x, y * 2.0) * 0.6 + fine.get_noise_2d(x * 1.5, y * 3.0) * 0.4
		var c := base
		match id:
			Defs.Ground.DG_VAZIO:
				return base
			Defs.Ground.ABISMO:
				return base.lerp(Color("030406"), clampf(1.0 - d, 0.0, 1.0) * 0.8)
			Defs.Ground.AGUA_FUNDA:
				return Color(base.darkened(0.15 + n * 0.12).lerp(Color("0d2638"), clampf(1.0 - d, 0.0, 1.0) * 0.35), WATER_ALPHA)
			Defs.Ground.LAVA:
				var heat := clampf(0.55 + n * 0.9, 0.0, 1.0)
				var crust := Color("5a1a0c")
				var hot := Color("ffd24a")
				if heat < 0.35:
					return Color(crust.lerp(Color("a8300e"), heat / 0.35), LAVA_ALPHA)
				return Color(Color("e0601c").lerp(hot, (heat - 0.35) / 0.65), LAVA_ALPHA)
			Defs.Ground.PONTE:
				# tábuas atravessadas, separadas por frestas escuras
				var k := (u + 1.0) * 3.0
				var plank := int(k)
				var c2 := base.darkened(0.06 * (plank % 3)).lightened(fine.get_noise_2d(x * 3.0, y * 0.5) * 0.08)
				if k - plank < 0.12:
					return base.darkened(0.55)
				if absf(w) > 0.88:
					return Color("4a3520") # corda/viga da borda
				return c2
		match style:
			"lajes":
				var q := (1 if u > 0.0 else 0) + (2 if w > 0.0 else 0)
				c = base.lightened(shades[q]) if shades[q] > 0.0 else base.darkened(-shades[q])
				c = c.lightened(n * 0.07) if n > 0.0 else c.darkened(-n * 0.1)
				var seam := minf(absf(u), absf(w))
				if seam < 0.05:
					c = c.darkened(0.38)
				elif seam < 0.09:
					c = c.darkened(0.12)
				if maxf(absf(u), absf(w)) > 0.94:
					c = c.darkened(0.32)
				# Basalto da forja: rachaduras com lava (pulsam no shader).
				if id == Defs.Ground.FORJA_CHAO and seam < 0.035 and fine.get_noise_2d(x * 0.7, y * 1.4) > 0.05:
					return Color(Color("e0601c").lerp(Color("ffb040"), fine.get_noise_2d(x * 2.0, y * 2.0) * 0.5 + 0.5), LAVA_ALPHA)
			"terra":
				c = base.lightened(n * 0.12) if n > 0.0 else base.darkened(-n * 0.18)
				if d > 0.985:
					c = c.darkened(0.03)
			"gelo":
				c = base.lightened(n * 0.1) if n > 0.0 else base.darkened(-n * 0.12)
				if sin((x + y * 2.0) * 0.55 + n * 4.0) > 0.93:
					c = c.lightened(0.3) # reflexo do gelo
				if d > 0.97:
					c = c.darkened(0.06)
		if moss and patch.get_noise_2d(x, y * 2.0) > 0.3:
			c = c.lerp(moss_col, 0.55 + fine.get_noise_2d(x * 2.0, y * 4.0) * 0.2)
		return c)
	match id:
		Defs.Ground.AGUA_FUNDA:
			_ripples(cv, base, rng)
		Defs.Ground.LAVA:
			for i in rng.randi_range(2, 4):
				_disc(cv, _spot(rng, 0.7), rng.randf_range(0.4, 0.8), Color("fff2a8"))
		Defs.Ground.MINA_CHAO:
			_specks(cv, base, rng, 16)
			_pebbles_flat(cv, Color("8a7560"), rng, rng.randi_range(1, 3))
		Defs.Ground.GELO_CHAO:
			_specks(cv, base.lightened(0.2), rng, 10)
		Defs.Ground.CRIPTA_CHAO, Defs.Ground.CASTELO_CHAO, Defs.Ground.FORJA_CHAO, Defs.Ground.TEMPLO_CHAO:
			if rng.randf() < 0.5:
				_cracks(cv, base.darkened(0.45), rng, 1)


## Parede de masmorra: bloco alto com laterais de tijolo, rocha, gelo ou
## basalto (com rachaduras de lava). A face da esquerda pega a luz.
static func _paint_dg_wall(cv: Cv, id: int, v: int) -> void:
	var info: Dictionary = Defs.GROUND_INFO[id]
	var hgt: float = info["height"] * Defs.LEVEL_HEIGHT
	var base: Color = info["color"]
	var style: String = info["style"]
	var moss: bool = info.get("moss", false)
	var textured: bool = info.has("texture")
	var side_pal := _pal(base)
	var top_pal := _pal(base.darkened(0.45) if textured else base.lightened(0.1))
	var moss_pal := _hex_pal(["2c4a26", "3d6530", "52803c", "6f9c4a", "93bb62"])
	var ice_pal := _hex_pal(["2f5878", "4f86ad", "7fb6d8", "b8e0f2", "f0fbff"])
	var facets := _noise(id * 31 + v, 0.32, true)
	var grain := _noise(id * 31 + 1, 0.6)
	var mossn := _noise(id * 31 + 2, 0.2)
	var cracks := FastNoiseLite.new()
	cracks.seed = id * 77 + v
	cracks.frequency = 0.22
	cracks.noise_type = FastNoiseLite.TYPE_CELLULAR
	cracks.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
	var lava_pal := _hex_pal(["7a200c", "c2410f", "f07a1a", "ffbf40", "fff0a0"])

	# Laterais
	cv.fill(-16, -hgt - 0.5, 16, 8.5, func(x: float, y: float) -> Color:
		var ye := -hgt + 8.0 * (1.0 - absf(x) / 16.0)
		var fv := y - ye
		if fv < 0.0 or fv > hgt + 0.3:
			return NONE
		var left := x < 0.0
		if textured:
			# chave: R = altura na parede (0 em cima, 1 no chão), B = qual face
			return Color(clampf(fv / hgt, 0.0, 1.0), 0.0, 0.66 if left else 0.33)
		var t := 0.6 if left else 0.32
		match style:
			"tijolos":
				var row := int(fv / 4.0)
				var along := x + (3.0 if row % 2 == 1 else 0.0) + 40.0
				var brick := int(along / 6.0)
				var h := float(hash(Vector3i(row, brick, v)) & 0xff) / 255.0
				t += (h - 0.5) * 0.14 + grain.get_noise_2d(x * 2.0, fv * 3.0) * 0.05
				if fmod(fv, 4.0) < 0.55 or fmod(along, 6.0) < 0.55:
					t -= 0.26 # argamassa
			"gelo":
				t += sin(x * 1.1 + grain.get_noise_2d(x, fv) * 3.0) * 0.07 + fv / hgt * -0.1
				if fv < 1.2:
					return TileArt._ramp(ice_pal, 0.7)
				return TileArt._ramp(ice_pal, t + 0.1)
			_: # rocha / basalto
				t += facets.get_noise_2d(x * 1.2 + (0.0 if left else 50.0), fv * 1.6) * 0.17 + grain.get_noise_2d(x * 2.0, fv * 4.0) * 0.06
				if style == "basalto":
					var e := cracks.get_noise_2d(x * 2.0 + (0.0 if left else 40.0), fv * 2.0)
					if e > -0.06 and fv > 3.0:
						return TileArt._ramp(lava_pal, 0.5 + (e + 0.06) * 6.0)
		if fv < 0.45:
			t += 0.18 # quina de cima pega luz
		if fv > hgt - 1.6:
			t -= 0.14 # encostado no chão
		if absf(x) < 0.4:
			t += 0.12 # quina da frente
		if moss and fv > hgt * 0.55 and mossn.get_noise_2d(x * 1.5, fv * 2.0) > 0.15:
			return TileArt._ramp(moss_pal, t + 0.05)
		return TileArt._ramp(side_pal, t))

	# Face de cima
	cv.fill(-17.5, -hgt - 9.0, 17.5, -hgt + 9.0, func(x: float, y: float) -> Color:
		var d := absf(x) / 16.0 + absf(y + hgt) / 8.0
		if d > 1.07:
			return NONE
		var ty := (y + hgt) * 2.0
		var t := 0.45 + facets.get_noise_2d(x * 0.8 + 100.0 + v * 37.0, ty * 0.8) * 0.1 + grain.get_noise_2d(x * 2.0, ty * 2.0) * 0.06
		if style == "gelo":
			return TileArt._ramp(ice_pal, 0.5 + grain.get_noise_2d(x * 2.0, ty * 2.0) * 0.12)
		if moss and mossn.get_noise_2d(x + v * 9.0, ty) > 0.05:
			return TileArt._ramp(moss_pal, t + 0.1)
		return TileArt._ramp(top_pal, t))

	# Cristais presos na rocha da mina
	if info.get("crystals", false):
		var rng := RandomNumberGenerator.new()
		rng.seed = id * 131 + v * 17
		var pal := _hex_pal(["3a1260", "6a2a9e", "9b4fd6", "c98cff", "f3e2ff"])
		if v != 1:
			var side := -1.0 if v == 0 else 1.0
			var p := Vector2(side * rng.randf_range(5.0, 10.0), -hgt * 0.35 + 6.0)
			_glow(cv, p + Vector2(0, -3), 7, 5, Color(0.75, 0.4, 1.0, 0.45), false)
			_shard(cv, p, 6.0, 1.4, side * 1.5, pal)
			_shard(cv, p + Vector2(side * 2.2, 0.8), 4.0, 1.0, side * 2.0, pal)


# --- Enfeites -------------------------------------------------------------

static func _pillar(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var pal := _hex_pal(["2a2a30", "44454c", "5e5f66", "7a7b80", "98979a"])
	var h := 30.0 + v * 2.0
	_shadow(cv, Vector2(2.0, 0.8), 9.0, 3.4, 0.45)
	# base e capitel (mais largos), fuste cilíndrico
	var parts := [[0.0, 3.0, 6.5], [-3.0, -h + 3.0, 4.6], [-h + 3.0, -h, 6.2]]
	for p: Array in parts:
		var y0: float = p[1]
		var y1: float = p[0]
		var r: float = p[2]
		cv.fill(-r, y0 - r * 0.5, r, y1 + r * 0.5, func(x: float, y: float) -> Color:
			var nx := x / r
			if absf(nx) > 1.0:
				return NONE
			var cap := sqrt(1.0 - nx * nx) * r * 0.5
			if y < y0 - cap or y > y1 + cap:
				return NONE
			var t := TileArt._light(Vector3(nx, 0.0, sqrt(1.0 - nx * nx))) * 0.6 + 0.45
			if y < y0 + cap:
				t += 0.2 # topo de cada parte
			if absf(fmod(x + 20.0, 2.4)) < 0.35 and r < 5.0:
				t -= 0.12 # caneluras
			return TileArt._ramp(pal, t))
	cv.outline(Color("1c1c22"))


static func _brazier(cv: Cv, rng: RandomNumberGenerator, v: int, purple: bool) -> void:
	var metal := _hex_pal(["1e1a1a", "352e2c", "4e4542", "6e625c", "958a80"])
	var flame := _hex_pal(["7a1f0a", "d0481a", "f39a2a", "ffd760", "fff6c8"])
	var glow := Color(1.0, 0.6, 0.25, 0.45)
	if purple:
		flame = _hex_pal(["3a1260", "6a2ab0", "a052f0", "d39cff", "f6e8ff"])
		glow = Color(0.7, 0.4, 1.0, 0.45)
	_shadow(cv, Vector2(1.0, 0.6), 6.5, 2.6, 0.4)
	# pés
	for sx in [-3.0, 3.0]:
		_stroke(cv, Vector2(sx * 1.3, 0.5), Vector2(sx * 0.7, -6.0), 0.9, metal[1], metal[2])
	# bacia
	cv.fill(-5.5, -10.0, 5.5, -5.0, func(x: float, y: float) -> Color:
		var nx := x / 5.5
		var ny := (y + 7.5) / 2.5
		if nx * nx + maxf(ny, 0.0) * maxf(ny, 0.0) > 1.0 or ny < -1.0:
			return NONE
		return TileArt._ramp(metal, 0.65 - nx * 0.25 + (0.15 if ny < -0.6 else 0.0)))
	# chamas
	for i in 5:
		var px := rng.randf_range(-3.0, 3.0)
		var fh := rng.randf_range(4.5, 8.0) + v
		var b := Vector2(px, -9.5)
		cv.fill(px - 2.0, b.y - fh, px + 2.0, b.y + 0.5, func(x: float, y: float) -> Color:
			var s := (b.y - y) / fh
			if s < 0.0 or s > 1.0:
				return NONE
			var half := 1.8 * (1.0 - s) * (0.6 + 0.4 * sin(s * 3.0))
			if absf(x - px - sin(s * 4.0 + px) * 0.6) > half:
				return NONE
			return TileArt._ramp(flame, 0.95 - s * 0.7 - absf(x - px) * 0.15))
	cv.outline(Color("120c0c"))
	_glow(cv, Vector2(0, -12), 12, 9, glow)


static func _bones(cv: Cv, rng: RandomNumberGenerator) -> void:
	var bone := _hex_pal(["6e6656", "a39a84", "cfc6ae", "e8e0cc", "faf6ea"])
	for i in rng.randi_range(2, 4):
		var p := _spot(rng, 0.6)
		var a := rng.randf_range(0.0, TAU)
		var dv := Vector2(cos(a), sin(a) * 0.5) * rng.randf_range(2.0, 3.5)
		_stroke(cv, p - dv, p + dv, 0.7, bone[2], bone[3])
		_disc(cv, p - dv, 0.55, bone[3])
		_disc(cv, p + dv, 0.55, bone[3])
	if rng.randf() < 0.7: # crânio
		var s := _spot(rng, 0.4)
		_blob(cv, s + Vector2(0, -1.2), 1.8, 1.6, bone)
		_disc(cv, s + Vector2(-0.6, -1.2), 0.38, Color("1a1612"))
		_disc(cv, s + Vector2(0.6, -1.2), 0.38, Color("1a1612"))
	cv.outline(Color("2a251e"))


static func _barrel(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var wood := _hex_pal(["3a2414", "5a3a20", "7a5430", "9c7044", "c2955e"])
	var band := _hex_pal(["1e1e22", "34343a", "50505a", "72727c", "9a9aa4"])
	var h := 12.0 + v
	var r := 5.0
	_shadow(cv, Vector2(1.5, 0.6), 7.0, 2.8, 0.45)
	cv.fill(-r - 0.6, -h - r * 0.5, r + 0.6, r * 0.5, func(x: float, y: float) -> Color:
		var bulge := r + 0.6 * sin(clampf(-y / h, 0.0, 1.0) * PI)
		var nx := x / bulge
		if absf(nx) > 1.0:
			return NONE
		var cap := sqrt(1.0 - nx * nx) * r * 0.5
		if y > cap or y < -h - cap:
			return NONE
		if y < -h + cap:
			return TileArt._ramp(wood, 0.55 + nx * 0.1) # tampa
		var t := TileArt._light(Vector3(nx, 0.0, sqrt(1.0 - nx * nx))) * 0.6 + 0.42
		if absf(fmod(x + 30.0, 2.2)) < 0.3:
			t -= 0.15 # aduelas
		var fy := -y / h
		if absf(fy - 0.2) < 0.05 or absf(fy - 0.8) < 0.05:
			return TileArt._ramp(band, t)
		return TileArt._ramp(wood, t))
	cv.outline(Color("1a0f08"))


static func _crystal_cluster(cv: Cv, rng: RandomNumberGenerator, v: int, pal: PackedColorArray, glow: Color) -> void:
	_glow(cv, Vector2(0, -6), 13, 9, glow, false)
	_shadow(cv, Vector2(1.0, 0.8), 8.0, 3.0, 0.4)
	var shards: Array[Vector3] = [Vector3(0.0, 0.0, 14.0 + v * 2.0), Vector3(-3.5, 1.2, 8.0), Vector3(3.8, 1.6, 9.0), Vector3(-1.2, 2.6, 5.0)]
	shards.sort_custom(func(a: Vector3, b: Vector3) -> bool: return a.y < b.y)
	for s in shards:
		_shard(cv, Vector2(s.x, s.y), s.z, 1.6 + s.z * 0.08, s.x * 0.25 + rng.randf_range(-0.6, 0.6), pal)
	cv.outline(pal[0].darkened(0.5))


static func _vase(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var clay := _hex_pal(["4a2618", "7a3e22", "a65a32", "c87d4a", "e8a870"])
	_shadow(cv, Vector2(1.2, 0.6), 5.5, 2.2, 0.45)
	var h := 10.0 + v
	cv.fill(-5.0, -h - 1.5, 5.0, 1.5, func(x: float, y: float) -> Color:
		var s := clampf(-y / h, 0.0, 1.0)
		var r := 2.2 + 2.6 * sin(clampf(s * 1.15, 0.0, 1.0) * PI) # barriga e gargalo
		if s > 0.82:
			r = 2.0 + (s - 0.82) * 4.0 # boca
		var nx := x / r
		if absf(nx) > 1.0 or y > 1.0 or y < -h - 1.0:
			return NONE
		var t := TileArt._light(Vector3(nx, 0.0, sqrt(1.0 - nx * nx))) * 0.6 + 0.42
		if absf(s - 0.45) < 0.04:
			t += 0.25 # faixa pintada
		return TileArt._ramp(clay, t))
	cv.outline(Color("24120a"))


# --- Arte do usuário (folhas em assets/dungeons) ----------------------------

const DG_ART_DIR := "res://assets/dungeons/"
static var _sheet_cache := {}


## Folha de objetos processada (png + json de tools/process_sprite.gd).
static func _sprite_sheet(sheet: String) -> Dictionary:
	if not _sheet_cache.has(sheet):
		var tex: Texture2D = load(DG_ART_DIR + sheet + ".png")
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DG_ART_DIR + sheet + ".json"))
		var im := tex.get_image()
		if im.is_compressed():
			im.decompress()
		im.convert(Image.FORMAT_RGBA8)
		# Resto do fundo magenta (teias, brilho das chamas): vira cinza/laranja.
		for y in im.get_height():
			for x in im.get_width():
				var c := im.get_pixel(x, y)
				if c.a > 0.0 and c.r - c.g > 0.18 and c.b - c.g > 0.18 and absf(c.r - c.b) < 0.4:
					var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
					var warm := c.r > c.b + 0.05
					var g := Color(l * 1.2, l * 0.95, l * 0.7, c.a) if warm else Color(l * 1.05, l * 1.05, l * 1.1, c.a)
					im.set_pixel(x, y, g.clamp())
		_sheet_cache[sheet] = {"img": im, "fw": int(meta["frame_w"]), "fh": int(meta["frame_h"]),
			"cols": int(meta["cols"]), "detail": int(meta.get("detail", K))}
	return _sheet_cache[sheet]


## Objeto tirado da folha: [folha, quadro, escala, subida]. Fica em pé no
## centro do tile; a variação 1 sai espelhada.
static func _paint_sprite(cv: Cv, spec: Array, v: int) -> void:
	var sh := _sprite_sheet(spec[0])
	var frame: int = spec[1]
	var s: float = float(spec[2]) * K / float(sh["detail"])
	var lift: float = spec[3]
	var fw: int = sh["fw"]
	var fh: int = sh["fh"]
	var fr: Image = sh["img"].get_region(Rect2i((frame % sh["cols"]) * fw, (frame / sh["cols"]) * fh, fw, fh))
	var used := fr.get_used_rect()
	if used.size.x <= 0:
		return
	fr = fr.get_region(used)
	var nw := maxi(1, roundi(used.size.x * s))
	var nh := maxi(1, roundi(used.size.y * s))
	fr.resize(nw, nh, Image.INTERPOLATE_LANCZOS)
	if v == 1:
		fr.flip_x()
	if lift <= 0.0:
		_shadow(cv, Vector2(1.5, 0.5), nw / float(K) * 0.42, nw / float(K) * 0.16, 0.4)
	var x := cv.ox + int(cv.cx) - nw / 2
	var y := cv.oy + int(cv.cy) + 3 * K - int(lift * K) - nh
	var src := Rect2i(0, 0, nw, nh)
	# não passa da célula (senão invade a vizinha do atlas)
	if x < cv.ox:
		src.position.x = cv.ox - x
		src.size.x -= src.position.x
		x = cv.ox
	src.size.x = mini(src.size.x, cv.ox + cv.w - x)
	if y < cv.oy:
		src.position.y = cv.oy - y
		src.size.y -= src.position.y
		y = cv.oy
	cv.img.blend_rect(fr, src, Vector2i(x, y))


# =============================================================================
#  Biomas distantes e ruínas
# =============================================================================

## Ondinhas de areia (faixas claras e escuras).
static func _dunes(cv: Cv, base: Color, rng: RandomNumberGenerator) -> void:
	var ph := rng.randf() * TAU
	cv.fill(-16, -8, 16, 8, func(x: float, y: float) -> Color:
		if absf(x) / 16.0 + absf(y) / 8.0 > 0.95:
			return NONE
		var w := sin(x * 0.45 + y * 1.3 + ph)
		if w > 0.86:
			return Color(base.lightened(0.14), 0.7)
		if w < -0.9:
			return Color(base.darkened(0.12), 0.6)
		return NONE)


## Folhas caídas no chão da floresta.
static func _leaves(cv: Cv, rng: RandomNumberGenerator) -> void:
	var cols := [Color("8a6a2a"), Color("a0702a"), Color("6a7a2a"), Color("7a4a22")]
	for i in rng.randi_range(4, 8):
		var p := _spot(rng, 0.85)
		_disc(cv, p, rng.randf_range(0.5, 0.8), cols[rng.randi() % cols.size()])


static func _cactus(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var pal := _hex_pal(["1e4a2a", "2d6a36", "3f8a44", "5aa85a", "8acb78"])
	var h := 15.0 + v * 3.0
	_stroke(cv, Vector2(0, 0), Vector2(0, -h), 2.6, pal[2], pal[3])
	var arm_y := -h * rng.randf_range(0.45, 0.6)
	_stroke(cv, Vector2(0, arm_y), Vector2(-4.5, arm_y), 1.5, pal[1], pal[2])
	_stroke(cv, Vector2(-4.5, arm_y), Vector2(-4.5, arm_y - 5.5), 1.5, pal[2], pal[3])
	if v != 1:
		var y2 := arm_y + 3.0
		_stroke(cv, Vector2(0, y2), Vector2(4.0, y2), 1.4, pal[1], pal[2])
		_stroke(cv, Vector2(4.0, y2), Vector2(4.0, y2 - 4.5), 1.4, pal[2], pal[3])
	for i in 6: # espinhos
		var p := Vector2(rng.randf_range(-2, 2), -rng.randf_range(2, h))
		_disc(cv, p, 0.22, Color("f0e8c0"))
	if v == 2:
		_disc(cv, Vector2(0, -h - 1.2), 1.1, Color("e85a8a")) # flor
	cv.outline(Color("10261a"))
	_shadow(cv, Vector2(1.5, 0.5), 6.0, 2.4)


static func _skull(cv: Cv, rng: RandomNumberGenerator) -> void:
	var bone := Color("e8dcc0")
	_disc(cv, Vector2(0, -2.5), 2.6, bone)
	_disc(cv, Vector2(-0.9, -2.7), 0.6, Color("3a3028"))
	_disc(cv, Vector2(0.9, -2.7), 0.6, Color("3a3028"))
	for i in 3:
		var a := Vector2(rng.randf_range(-6, 6), rng.randf_range(-1, 2))
		_stroke(cv, a, a + Vector2(rng.randf_range(-3, 3), rng.randf_range(-1, 1)), 0.5, bone, bone.darkened(0.2))
	cv.outline(Color("4a3e30"))


static func _big_tree(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var bark := _hex_pal(["1e140e", "35221a", "4e3424", "6a4a32", "86603f"])
	var leaves := _hex_pal(["0f2a18", "18402a", "245a34", "347a40", "5a9e52"])
	if v == 1:
		leaves = _hex_pal(["1a2e14", "2a4a1e", "3e6a28", "588a34", "86b04a"])
	var trunk_h := 22.0 + v * 2.0
	_trunk(cv, trunk_h, 3.6, 2.4, bark, rng)
	_crown(cv, rng, Vector2(rng.randf_range(-1.5, 1.5), -trunk_h - 11.0), Vector2(15.0, 12.0), leaves, 22, 5.0, 7.5)
	cv.outline(Color("0a160e"))
	_shadow(cv, Vector2(2.0, 0.6), 15.0, 5.6)


static func _stump(cv: Cv, rng: RandomNumberGenerator) -> void:
	var bark := _hex_pal(["2a1a12", "45291b", "603c27", "7d5236", "9a6b48"])
	_trunk(cv, 4.0, 3.0, 2.8, bark, rng)
	_blob(cv, Vector2(0, -4.0), 2.8, 1.3, _hex_pal(["7a5a3a", "9a7a52", "b89a6a", "d0b482", "e8d0a0"]))
	cv.outline(Color("1e140e"))


static func _snow_pine(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	_pine(cv, rng, v)
	# neve nos andares
	for k in 5:
		var yb := -5.0 - k * 7.6 - float(v) * 1.5 * k / 5.0
		var th := 13.5 - k * 0.9
		var hw := 12.0 - k * 2.0
		for i in 5:
			var x := rng.randf_range(-hw * 0.6, hw * 0.6)
			_disc(cv, Vector2(x, yb - th * 0.35 + absf(x) * 0.3), rng.randf_range(0.8, 1.4), Color("eef4fa"))


static func _ruin_stone() -> PackedColorArray:
	return _hex_pal(["4a463e", "6a655a", "8a8476", "aaa392", "cfc8b4"])


static func _ruin_pillar(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	var pal := _ruin_stone()
	var h := 18.0 + v * 4.0
	cv.fill(-4.5, -h - 1.0, 4.5, 1.0, func(x: float, y: float) -> Color:
		if absf(x) > 3.5 or y < -h:
			return NONE
		var t := 0.55 - x * 0.08 + (0.15 if fmod(absf(x) + 0.5, 1.75) < 0.4 else 0.0)
		return TileArt._ramp(pal, t))
	_blob(cv, Vector2(0, -h), 4.6, 2.0, pal) # capitel
	_blob(cv, Vector2(0, -0.5), 4.8, 2.0, pal)
	if v == 0: # quebrado: pedaço no chão
		_blob(cv, Vector2(5.0, 0.5), 2.2, 1.4, pal)
	var moss := _hex_pal(["2c4a26", "3d6530", "52803c", "6f9c4a", "93bb62"])
	for i in 4:
		_disc(cv, Vector2(rng.randf_range(-3, 3), -rng.randf_range(1, h * 0.5)), 0.8, moss[2])
	cv.outline(Color("1e1c18"))
	_shadow(cv, Vector2(1.5, 0.5), 7.0, 2.6)


static func _ruin_wall(cv: Cv, rng: RandomNumberGenerator, v: int) -> void:
	# Bloco isométrico baixo de pedra em fiadas (como um pedaço de muro),
	# com o topo irregular (quebrado) e musgo.
	var pal := _ruin_stone()
	var h := 9.0 + v * 2.5
	var ph := rng.randf() * TAU
	cv.fill(-13, -h - 7.0, 13, 7.0, func(x: float, y: float) -> Color:
		var e := 11.0
		if absf(x) > e:
			return NONE
		var base_y := 5.5 * (1.0 - absf(x) / e) # borda de baixo (losango)
		var top := -h + 2.0 * sin(x * 0.7 + ph) + base_y - 5.5
		if y > base_y or y < top - 5.5 * (1.0 - absf(x) / e) * 0.0:
			return NONE
		var fv := y - top
		if fv < 0.0:
			return NONE
		var left := x < 0.0
		var t := 0.55 if left else 0.35
		var row := floori(fv / 3.0)
		var bx := x + (1.6 if row % 2 == 1 else 0.0)
		if fmod(fv, 3.0) < 0.45 or fmod(absf(bx) + 10.0, 3.2) < 0.4:
			t -= 0.22 # rejunte
		if fv < 1.0:
			t += 0.2 # topo pega luz
		return TileArt._ramp(pal, t))
	var moss := _hex_pal(["2c4a26", "3d6530", "52803c", "6f9c4a", "93bb62"])
	for i in 5:
		_disc(cv, Vector2(rng.randf_range(-9, 9), -h + rng.randf_range(-3, 1)), rng.randf_range(0.7, 1.2), moss[rng.randi_range(1, 3)])
	cv.outline(Color("1e1c18"))
	_shadow(cv, Vector2(1.0, 0.4), 11.0, 3.4)


static func _reliquary(cv: Cv, rng: RandomNumberGenerator, open: bool) -> void:
	var stone := _ruin_stone()
	_blob(cv, Vector2(0, -2.0), 8.0, 3.6, stone) # pedestal
	var gold := _hex_pal(["5a3a12", "8a5a1a", "c08a2a", "e8b84a", "fff0a0"])
	if open:
		_blob(cv, Vector2(0, -6.0), 5.0, 2.6, _hex_pal(["2a1a0a", "3a2410", "4a2e14", "5a381a", "6a4220"]))
		_stroke(cv, Vector2(-5, -6), Vector2(-6, -13), 1.2, gold[1], gold[2]) # tampa aberta
	else:
		_blob(cv, Vector2(0, -6.5), 5.2, 3.4, gold)
		_disc(cv, Vector2(0, -7.0), 1.3, Color("7fe0ff")) # joia
		_glow(cv, Vector2(0, -7), 9.0, 6.0, Color(1.0, 0.85, 0.4, 0.35))
	cv.outline(Color("1e1408"))
	_shadow(cv, Vector2(1.0, 0.5), 9.0, 3.4)
