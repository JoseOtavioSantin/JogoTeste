class_name TerrainBlend
extends RefCounted
## Transições entre terrenos e sombra ao pé das paredes.
##
## O chão é feito de losangos inteiros, então a troca grama -> terra fica em
## "escadinha". Aqui geramos, por cima do chão, recortes de borda irregular:
## o terreno de prioridade MAIOR (grama, neve...) "invade" um pouco o tile
## vizinho de prioridade menor (terra, rocha...). Cada recorte é a própria
## arte do terreno invasor (do atlas do TileArt) cortada por uma máscara com
## borda ondulada e um contorno levemente mais escuro.
##
## Máscara = quais vizinhos invadem: 4 bits de lado (+x, +y, -x, -y) e 4 de
## canto (só quando os dois lados daquele canto não invadem). São 46
## combinações; cada uma em VARIANTS desenhos de borda diferentes.
##
## A última linha do atlas é a sombra (preto com alfa) ao pé de paredes,
## rochedos e montanhas, com as mesmas máscaras.
##
## Tudo é desenhado uma vez e guardado em user://tile_cache.

const VERSION := 2
const VARIANTS := 2

## Quem tem prioridade maior invade o vizinho de prioridade menor.
const GROUNDS: Array[int] = [
	Defs.Ground.PANTANO_AGUA, Defs.Ground.GELO, Defs.Ground.CAVERNA_CHAO,
	Defs.Ground.PANTANO_LAMA, Defs.Ground.PLANALTO_TERRA, Defs.Ground.PLANALTO_ROCHA,
	Defs.Ground.AREIA, Defs.Ground.FLORESTA_CHAO, Defs.Ground.PLANALTO_GRAMA, Defs.Ground.NEVE,
]
const SHADE_ROW := 10 # = GROUNDS.size()

## Vizinhos: lados (bits 0..3) e cantos (bits 4..7).
const EDGE_OFFSETS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]
const CORNER_OFFSETS: Array[Vector2i] = [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(-1, -1), Vector2i(1, -1)]
## Lados que encostam em cada canto.
const CORNER_EDGES: Array[int] = [0b0011, 0b0110, 0b1100, 0b1001]

## Forma da borda (em unidades do losango: 1 = do centro até o lado).
const DEPTH := 0.42 ## quanto o invasor entra no tile
const WOBBLE := 0.22 ## quanto a borda ondula
const RIM := 0.07 ## largura do contorno escuro
const SHADE_DEPTH := 0.8
const SHADE_ALPHA := 0.5

static var _combos: Array[int] = []
static var _index: Dictionary[int, int] = {}
static var _row: Dictionary[int, int] = {}


static func _init_tables() -> void:
	if not _combos.is_empty():
		return
	for e in 16:
		for c in 16:
			if e == 0 and c == 0:
				continue
			var ok := true
			for i in 4:
				if c & (1 << i) and e & CORNER_EDGES[i]:
					ok = false
			if ok:
				_index[e | (c << 4)] = _combos.size()
				_combos.append(e | (c << 4))
	for i in GROUNDS.size():
		_row[GROUNDS[i]] = i


## Prioridade do terreno (-1 = não participa: paredes, masmorras...).
static func priority(ground: int) -> int:
	_init_tables()
	return _row.get(ground, -1)


## Tira os cantos cobertos por um lado (eles já estão dentro do recorte do lado).
static func clean_key(edges: int, corners: int) -> int:
	for i in 4:
		if edges & CORNER_EDGES[i]:
			corners &= ~(1 << i)
	return edges | (corners << 4)


## Célula do atlas: linha (terreno invasor ou SHADE_ROW) com a máscara key.
static func coords(row: int, key: int, tile: Vector2i) -> Vector2i:
	_init_tables()
	return Vector2i(_index[key] * VARIANTS + TileArt.variant(tile + Vector2i(7, 3), VARIANTS), row)


# --- Desenho do atlas ---------------------------------------------------------

static func build_tileset() -> TileSet:
	_init_tables()
	var cell := TileArt.FLAT_SIZE * TileArt.K
	var cols := _combos.size() * VARIANTS
	var size := TileArt._atlas_size(cell, cols, SHADE_ROW + 1)
	var path := "%s/blend_v%d_a%d_k%d.png" % [TileArt.CACHE_DIR, VERSION, TileArt.ART_VERSION, TileArt.K]
	var img: Image = null
	if FileAccess.file_exists(path):
		img = Image.load_from_file(path)
		if img != null and img.get_size() != size:
			img = null
	if img == null:
		img = Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
		_paint(img, cell)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TileArt.CACHE_DIR))
		img.save_png(path)
	img.convert(Image.FORMAT_RGBA8)
	var cells: Array[Vector2i] = []
	for r in SHADE_ROW + 1:
		for c in cols:
			cells.append(Vector2i(c, r))
	var ts := TileSet.new()
	ts.tile_shape = TileSet.TILE_SHAPE_ISOMETRIC
	ts.tile_layout = TileSet.TILE_LAYOUT_DIAMOND_DOWN
	ts.tile_size = Vector2i(Defs.TILE_W, Defs.TILE_H) * TileArt.K
	ts.add_source(TileArt._make_source(img, cell, cells), 0)
	return ts


static func _paint(img: Image, cell: Vector2i) -> void:
	var flat := TileArt.flat_image
	var dark := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	dark.fill(Color(0.05, 0.04, 0.02, 0.28))
	for ci in _combos.size():
		for v in VARIANTS:
			var col := ci * VARIANTS + v
			var masks := _masks(_combos[ci], v, cell)
			# Uma linha por terreno invasor: a arte dele recortada pela máscara.
			for r in GROUNDS.size():
				if flat == null:
					break
				var src_o := TileArt._cell_origin(Vector2i(GROUNDS[r] * TileArt.GROUND_VARIANTS, TileArt.ROW_GROUND), cell)
				var src := flat.get_region(Rect2i(src_o, cell))
				var out := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
				out.blit_rect_mask(src, masks[0], Rect2i(Vector2i.ZERO, cell), Vector2i.ZERO)
				out.blend_rect_mask(dark, masks[1], Rect2i(Vector2i.ZERO, cell), Vector2i.ZERO)
				img.blit_rect(out, Rect2i(Vector2i.ZERO, cell), TileArt._cell_origin(Vector2i(col, r), cell))
			img.blit_rect(masks[2], Rect2i(Vector2i.ZERO, cell), TileArt._cell_origin(Vector2i(col, SHADE_ROW), cell))


## [recorte, contorno, sombra] de uma combinação (imagens do tamanho da célula).
static func _masks(key: int, v: int, cell: Vector2i) -> Array[Image]:
	var cut := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var rim := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var shade := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var k := float(TileArt.K)
	var cx := cell.x / 2.0
	var cy := cell.y / 2.0
	for hy in cell.y:
		var y := (hy + 0.5 - cy) / k
		for hx in cell.x:
			var x := (hx + 0.5 - cx) / k
			var a := x / 16.0 + y / 8.0 # +1 = lado do vizinho +x
			var b := y / 8.0 - x / 16.0 # +1 = lado do vizinho +y
			if maxf(absf(a), absf(b)) > 1.04:
				continue
			var inside := -1.0 # > 0: dentro do recorte (quanto)
			var sh := 0.0
			for e in 4:
				if not key & (1 << e):
					continue
				var d: float
				var t: float
				match e:
					0:
						d = 1.0 - a
						t = b
					1:
						d = 1.0 - b
						t = a
					2:
						d = 1.0 + a
						t = b
					_:
						d = 1.0 + b
						t = a
				inside = maxf(inside, _depth(t, e, v) - d)
				sh = maxf(sh, 1.0 - d / SHADE_DEPTH)
			for c in 4:
				if not key & (1 << (c + 4)):
					continue
				var corner := Vector2(1.0 if c == 0 or c == 3 else -1.0, 1.0 if c <= 1 else -1.0)
				var d := Vector2(a, b).distance_to(corner)
				inside = maxf(inside, DEPTH * 1.3 + 0.06 * sin(float(c * 3 + v) * 1.7) - d)
				sh = maxf(sh, 1.0 - d / (SHADE_DEPTH * 1.1))
			if inside > 0.0:
				cut.set_pixel(hx, hy, Color.WHITE)
				if inside < RIM:
					rim.set_pixel(hx, hy, Color.WHITE)
			if sh > 0.0:
				shade.set_pixel(hx, hy, Color(0.04, 0.03, 0.06, SHADE_ALPHA * pow(sh, 1.7)))
	return [cut, rim, shade]


## Profundidade do recorte ao longo do lado (t de -1 a 1). Nas pontas é sempre
## DEPTH, para o recorte de um tile emendar com o do tile ao lado.
static func _depth(t: float, edge: int, v: int) -> float:
	var ph := edge * 1.9 + v * 2.6 + 0.7
	var w := sin(t * 2.9 + ph) * 0.6 + sin(t * 7.3 + ph * 1.7) * 0.4
	return DEPTH + WOBBLE * w * (1.0 - t * t)
