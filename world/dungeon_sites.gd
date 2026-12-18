class_name DungeonSites
extends RefCounted
## Onde ficam as entradas de masmorra. Tudo vem da seed: o mundo é dividido
## em regiões de CELL x CELL tiles e cada região tem (no máximo) uma entrada,
## num lugar sorteado com a seed. Sem guardar nada: qualquer computador com a
## mesma seed acha as mesmas masmorras.
##
## A entrada ocupa SIZE x SIZE tiles de chão plano (sem árvore, pedra, minério
## nem água em volta) e bloqueia a passagem, como uma construção.
##
## Cada masmorra tem um nível recomendado, que cresce com a distância do
## acampamento, e o nível escolhe qual das 6 plantas ela usa (tema).

const CELL := 150 ## tamanho da região (tiles) com uma masmorra
const SIZE := 4 ## a entrada ocupa 4x4 tiles
const MARGIN := 1 ## borda livre em volta (tiles)
const SAFE_RADIUS := 45.0 ## nenhuma masmorra perto do acampamento
const TRIES := 40
const LEVEL_STEP := 110.0 ## a cada tantos tiles do acampamento, +1 nível
## Só existem masmorras até MAX_CELL regiões do acampamento (= 6000 tiles):
## cada uma precisa de um lugar próprio no "andar de baixo".
const MAX_CELL := 40

# --- Interiores ("andar de baixo") -------------------------------------------
# Os interiores ficam no mesmo mundo, muito ao sul (y >= PLANE_Y): lá o
# WorldGen não gera terreno normal, e sim a planta da masmorra (bioma
# MASMORRA). Assim colisão, névoa, desenho e luz funcionam como em todo lugar.
# A masmorra da região (cx, cy) fica em PLANE_ORIGIN + (cx, cy) * SLOT.
const PLANE_Y := 30000 ## daqui para baixo é o andar das masmorras
const SLOT := 200 ## espaço de cada interior (a planta tem DungeonLayouts.SIZE)
const PLANE_ORIGIN := Vector2i(0, PLANE_Y + (MAX_CELL + 2) * SLOT)
const SLOT_PAD := (SLOT - DungeonLayouts.SIZE) / 2 ## planta no meio do espaço

var _gen: WorldGen
var _seed: int
var _cells: Dictionary = {} ## Vector2i (região) -> Dictionary (vazio = não tem)


func _init(gen: WorldGen, seed_value: int) -> void:
	_gen = gen
	_seed = seed_value


## A masmorra da região (ou {} se essa região não tem).
## Campos: id, origin (Vector2i, canto da entrada), center (Vector2),
## biome, name, level.
func in_cell(cell: Vector2i) -> Dictionary:
	if not _cells.has(cell):
		_cells[cell] = _find(cell)
	return _cells[cell]


## Masmorras com algum tile dentro do retângulo [from, to] (tiles).
func in_rect(from: Vector2i, to: Vector2i) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var c0 := Vector2i(floori(float(from.x - SIZE) / CELL), floori(float(from.y - SIZE) / CELL))
	var c1 := Vector2i(floori(float(to.x) / CELL), floori(float(to.y) / CELL))
	for cy in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var d := in_cell(Vector2i(cx, cy))
			if d.is_empty():
				continue
			var o: Vector2i = d["origin"]
			if o.x + SIZE > from.x and o.x <= to.x and o.y + SIZE > from.y and o.y <= to.y:
				out.append(d)
	return out


## A entrada ocupa este tile?
func is_blocked(tile: Vector2i) -> bool:
	var d := in_cell(Vector2i(floori(float(tile.x) / CELL), floori(float(tile.y) / CELL)))
	if d.is_empty():
		return false
	var o: Vector2i = d["origin"]
	return tile.x >= o.x and tile.y >= o.y and tile.x < o.x + SIZE and tile.y < o.y + SIZE


## A masmorra mais perto do ponto (dentro de max_dist tiles do centro), ou {}.
func nearest(p: Vector2, max_dist: float) -> Dictionary:
	var best := {}
	var best_d := max_dist
	var r := int(ceil(max_dist)) + SIZE
	for d in in_rect(Vector2i(p) - Vector2i(r, r), Vector2i(p) + Vector2i(r, r)):
		var dist := p.distance_to(d["center"])
		if dist <= best_d:
			best = d
			best_d = dist
	return best


## Masmorra pelo id ("cx_cy"), ou {}.
func by_id(id: String) -> Dictionary:
	var parts := id.split("_")
	if parts.size() != 2:
		return {}
	return in_cell(Vector2i(parts[0].to_int(), parts[1].to_int()))


## Canto (tile) da planta da masmorra desta região, no andar de baixo.
static func interior_origin(cell: Vector2i) -> Vector2i:
	return PLANE_ORIGIN + cell * SLOT + Vector2i(SLOT_PAD, SLOT_PAD)


## Tile da planta -> tile do mundo, e o contrário.
static func to_world(d: Dictionary, local: Vector2i) -> Vector2i:
	return interior_origin(d["cell"]) + local


## Terreno e enfeite de um tile do andar de baixo: [ground, feature].
## Fora das plantas é breu.
func interior_at(x: int, y: int) -> PackedInt32Array:
	var rel := Vector2i(x, y) - PLANE_ORIGIN
	var cell := Vector2i(floori(float(rel.x) / SLOT), floori(float(rel.y) / SLOT))
	var out := PackedInt32Array([Defs.Ground.DG_VAZIO, Defs.Feature.NONE])
	if absi(cell.x) > MAX_CELL or absi(cell.y) > MAX_CELL:
		return out
	var d := in_cell(cell)
	if d.is_empty():
		return out
	var local := rel - cell * SLOT - Vector2i(SLOT_PAD, SLOT_PAD)
	var lay := DungeonLayouts.get_layout(d["theme"])
	out[0] = lay.ground_at(local)
	out[1] = lay.feature_at(local)
	return out


## Em que masmorra fica este tile do andar de baixo ({} = nenhuma).
func dungeon_at(tile: Vector2i) -> Dictionary:
	if tile.y < PLANE_Y:
		return {}
	var rel := tile - PLANE_ORIGIN
	var cell := Vector2i(floori(float(rel.x) / SLOT), floori(float(rel.y) / SLOT))
	if absi(cell.x) > MAX_CELL or absi(cell.y) > MAX_CELL:
		return {}
	return in_cell(cell)


func _find(cell: Vector2i) -> Dictionary:
	if absi(cell.x) > MAX_CELL or absi(cell.y) > MAX_CELL:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, cell.x, cell.y, "masmorra"])
	var lo := MARGIN + 4
	var hi := CELL - SIZE - MARGIN - 4
	for _t in TRIES:
		var o := cell * CELL + Vector2i(rng.randi_range(lo, hi), rng.randi_range(lo, hi))
		var center := Vector2(o) + Vector2(SIZE - 1, SIZE - 1) / 2.0
		if center.distance_to(Vector2(Game.CORE_ORIGIN)) < SAFE_RADIUS:
			continue
		var biome := _area_ok(o)
		if biome < 0:
			continue
		# Quanto mais longe do acampamento, mais difícil: o nível escolhe a
		# planta (1 = Cripta ... 6+ = Castelo).
		var level := 1 + int(center.distance_to(Vector2.ZERO) / LEVEL_STEP)
		var theme := clampi(level - 1, 0, DungeonLayouts.count() - 1)
		var info := DungeonLayouts.theme_info(theme)
		return {
			"id": "%d_%d" % [cell.x, cell.y],
			"cell": cell,
			"origin": o,
			"center": center,
			"biome": biome,
			"theme": theme,
			"name": info["name"],
			"boss_name": info["boss_name"],
			"level": level,
		}
	return {}


## A área (com a borda) é chão plano onde dá para pisar, sem teto de caverna,
## e embaixo da entrada não tem minério nem água? Devolve o bioma, ou -1 se não serve.
func _area_ok(o: Vector2i) -> int:
	var biome := -1
	for y in range(o.y - MARGIN, o.y + SIZE + MARGIN):
		for x in range(o.x - MARGIN, o.x + SIZE + MARGIN):
			var b := _gen.biome_at(x, y)
			if b == Defs.Biome.CAVERNAS:
				return -1 # dentro da caverna (com teto) não cabe a entrada
			var g := _gen.ground_at(x, y, b)
			var ore := _gen.ore_at(x, y, b, g)
			var feat := _gen.feature_at(x, y, b, g, ore)
			# Borda: só precisa dar para pisar (chão plano, sem árvore/pedra).
			if Defs.walk_level(g, feat) != 0:
				return -1
			# Embaixo da entrada: terreno firme e sem minério (enfeites somem).
			var inside := x >= o.x and y >= o.y and x < o.x + SIZE and y < o.y + SIZE
			if inside and (not Defs.GROUND_INFO[g]["buildable"] or ore != Defs.Ore.NONE):
				return -1
			if biome < 0:
				biome = b
	return biome
