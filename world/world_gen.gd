class_name WorldGen
extends RefCounted
## Gerador procedural do mundo.
## REGRA DE OURO: tudo aqui depende APENAS de (seed, x, y). Nada de randi() solto,
## nada de estado que muda com o tempo. Assim, o host e os clientes geram
## exatamente o mesmo mapa sem trocar nada pela rede além da seed.
##
## Camadas de ruído usadas:
##   bioma     -> Planalto / Cavernas / Pântano (manchas enormes)
##   elevação  -> montanhas no Planalto (rochedo -> montanha -> pico nevado)
##   túnel     -> cavernas sinuosas (bioma Cavernas e dentro das montanhas)
##   floresta  -> onde há grama e bosques densos
##   detalhe   -> variação do chão e lagoas do pântano
##   minérios  -> um ruído por minério
## Objetos pequenos (árvore aqui ou ali) usam um "dado" por tile: _rand(x, y).

const SPAWN_SAFE_RADIUS := 12.0 ## raio (tiles) sem paredes/água no ponto de pouso
const SPAWN_CLEAR_RADIUS := 7.0 ## raio sem árvores/rochas grandes
const TRADER_SPOT := Vector2(8.0, -4.0) ## onde fica o mascate (sem árvores em volta)
const SPAWN_BIOME_RADIUS := 48.0 ## até aqui é sempre Planalto
const SPAWN_BLEND := 64.0 ## distância de transição para os outros biomas
const MOUNTAIN_FREE_RADIUS := 30.0 ## sem montanhas grandes perto do pouso
const CAVE_BORDER := -0.16 ## entre -0.12 e isto: paredão na borda das cavernas

## Jazidas garantidas perto do pouso, para o começo nunca ficar sem minério.
## [deslocamento em tiles, raio, minério]
const SPAWN_DEPOSITS := [
	[Vector2i(7, -5), 2.6, Defs.Ore.FERRO],
	[Vector2i(-8, 4), 2.6, Defs.Ore.COBRE],
	[Vector2i(2, 9), 2.2, Defs.Ore.CARVAO],
]

var world_seed: int
var _biome_noise := FastNoiseLite.new()
var _detail_noise := FastNoiseLite.new()
var _rock_noise := FastNoiseLite.new()
var _tunnel_noise := FastNoiseLite.new()
var _chamber_noise := FastNoiseLite.new()
var _elev_noise := FastNoiseLite.new()
var _forest_noise := FastNoiseLite.new()
var _climate_noise := FastNoiseLite.new() ## quente (deserto) x frio (tundra)
const CLIMATE_RADIUS := 140.0 ## biomas distantes só depois daqui
const CLIMATE_BLEND := 120.0
const RUIN_CELL := 80 ## uma ruína possível por quadrado destes
const RUIN_MIN_DIST := 70.0
var _ore_noise: Dictionary[int, FastNoiseLite] = {}


func _init(seed_value: int) -> void:
	world_seed = seed_value
	_setup(_biome_noise, 1, 0.006, 3)
	_setup(_detail_noise, 2, 0.08, 2)
	_setup(_rock_noise, 3, 0.07, 2)
	_setup(_tunnel_noise, 4, 0.035, 2)
	_setup(_chamber_noise, 5, 0.03, 2)
	_setup(_elev_noise, 6, 0.012, 4)
	_setup(_forest_noise, 7, 0.02, 3)
	_setup(_climate_noise, 8, 0.0035, 2)
	var k := 10
	for ore_id in Defs.ORE_ORDER:
		var n := FastNoiseLite.new()
		_setup(n, k, Defs.ORE_INFO[ore_id]["freq"], 1)
		_ore_noise[ore_id] = n
		k += 1


## Biomas grandes (mundos criados a partir da versão 19): manchas bem maiores
## de cada bioma. Mundos antigos ficam com o tamanho antigo (o terreno é
## refeito pela semente; mudar o tamanho mexeria no que já foi construído).
var big_biomes := false


func set_big_biomes(on: bool) -> void:
	big_biomes = on
	if on:
		_setup(_biome_noise, 1, 0.0032, 2)
		_setup(_forest_noise, 7, 0.009, 2)
		_setup(_climate_noise, 8, 0.002, 2)
	else:
		_setup(_biome_noise, 1, 0.006, 3)
		_setup(_forest_noise, 7, 0.02, 3)
		_setup(_climate_noise, 8, 0.0035, 2)


## Cada ruído recebe uma seed diferente derivada da seed do mundo.
func _setup(n: FastNoiseLite, salt: int, freq: float, octaves: int) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = hash([world_seed, salt]) & 0x7fffffff
	n.frequency = freq
	if octaves <= 1:
		n.fractal_type = FastNoiseLite.FRACTAL_NONE
	else:
		n.fractal_type = FastNoiseLite.FRACTAL_FBM
		n.fractal_octaves = octaves


## "Dado" determinístico por tile: número entre 0 e 1 que só depende de (seed, x, y, salt).
func _rand(x: int, y: int, salt: int) -> float:
	return float(hash(Vector4i(x, y, world_seed, salt)) & 0xffff) / 65535.0


## Valor do ruído de bioma (< -0.12 = Cavernas, > 0.12 = Pântano).
func biome_value(x: int, y: int) -> float:
	var dist := Vector2(x, y).length()
	# Perto do pouso o valor é "puxado" para 0 (= Planalto) e vai liberando aos poucos.
	var weight := clampf((dist - SPAWN_BIOME_RADIUS) / SPAWN_BLEND, 0.0, 1.0)
	return _biome_noise.get_noise_2d(x, y) * weight


## Bioma de um tile global.
func biome_at(x: int, y: int) -> int:
	if y >= DungeonSites.PLANE_Y:
		return Defs.Biome.MASMORRA # andar das masmorras
	var v := biome_value(x, y)
	if v < -0.12:
		return Defs.Biome.CAVERNAS
	if v > 0.12:
		return Defs.Biome.PANTANO
	# Longe do pouso o planalto vira deserto (quente), tundra (frio) ou
	# floresta antiga (clima ameno e mata densa).
	var c := climate_at(x, y)
	if c > 0.2:
		return Defs.Biome.DESERTO
	if c < -0.2:
		return Defs.Biome.TUNDRA
	if absf(c) < 0.16 and c != 0.0 and _forest_noise.get_noise_2d(x, y) > 0.1:
		return Defs.Biome.FLORESTA
	return Defs.Biome.PLANALTO


## Clima (-1 frio .. 1 quente); 0 perto do pouso.
func climate_at(x: int, y: int) -> float:
	var w := clampf((Vector2(x, y).length() - CLIMATE_RADIUS) / CLIMATE_BLEND, 0.0, 1.0)
	return _climate_noise.get_noise_2d(x, y) * 1.6 * w


## Elevação do Planalto (0 perto do pouso, para nunca nascer dentro de uma montanha).
func elevation_at(x: int, y: int) -> float:
	var dist := Vector2(x, y).length()
	var weight := clampf((dist - MOUNTAIN_FREE_RADIUS) / 40.0, 0.0, 1.0)
	return _elev_noise.get_noise_2d(x, y) * weight


## Túneis sinuosos: |ruído| perto de 0 forma "rios" finos e contínuos.
func _is_tunnel(x: int, y: int, width: float) -> bool:
	return absf(_tunnel_noise.get_noise_2d(x, y)) < width


## Terreno (chão/parede) de um tile, dado o bioma.
func ground_at(x: int, y: int, b: int) -> int:
	# Chão limpo nas ruínas (nada de parede no meio do círculo).
	if b != Defs.Biome.CAVERNAS and ruin_near(x, y) != Vector2i.MAX:
		match b:
			Defs.Biome.DESERTO: return Defs.Ground.AREIA
			Defs.Biome.TUNDRA: return Defs.Ground.NEVE
			Defs.Biome.FLORESTA: return Defs.Ground.FLORESTA_CHAO
			Defs.Biome.PANTANO: return Defs.Ground.PANTANO_LAMA
			_: return Defs.Ground.PLANALTO_TERRA
	match b:
		Defs.Biome.CAVERNAS:
			# Túneis + salões abertos; o resto é parede.
			# Na borda do bioma há um paredão contínuo: só os túneis o atravessam
			# (são as entradas da caverna, que tem teto por dentro).
			if biome_value(x, y) > CAVE_BORDER:
				return Defs.Ground.CAVERNA_CHAO if _is_tunnel(x, y, 0.09) else Defs.Ground.CAVERNA_PAREDE
			var chamber := _chamber_noise.get_noise_2d(x, y) > 0.28
			return Defs.Ground.CAVERNA_CHAO if (_is_tunnel(x, y, 0.14) or chamber) else Defs.Ground.CAVERNA_PAREDE
		Defs.Biome.PANTANO:
			if _detail_noise.get_noise_2d(x, y) < -0.3:
				return Defs.Ground.PANTANO_AGUA
			return Defs.Ground.PANTANO_LAMA
		Defs.Biome.DESERTO:
			if _rock_noise.get_noise_2d(x, y) > 0.42:
				return Defs.Ground.ARENITO # mesas de arenito
			return Defs.Ground.AREIA
		Defs.Biome.TUNDRA:
			if _rock_noise.get_noise_2d(x, y) > 0.5:
				return Defs.Ground.ROCHA_GELADA
			if _detail_noise.get_noise_2d(x, y) < -0.38:
				return Defs.Ground.GELO # lago congelado
			return Defs.Ground.NEVE
		Defs.Biome.FLORESTA:
			return Defs.Ground.FLORESTA_CHAO
		_:
			# Montanhas em degraus: rochedo (borda) -> montanha -> pico nevado.
			var e := elevation_at(x, y)
			if e > 0.3:
				# Túneis cortam as montanhas: viram cavernas com chão escuro.
				if _is_tunnel(x, y, 0.07):
					return Defs.Ground.CAVERNA_CHAO
				if e > 0.54:
					return Defs.Ground.PICO_NEVADO
				if e > 0.46:
					return Defs.Ground.MONTANHA_ALTA
				if e > 0.38:
					return Defs.Ground.MONTANHA
				return Defs.Ground.PLANALTO_PAREDE
			# Rochedos soltos pelo planalto (pequenos afloramentos).
			var near_spawn := Vector2(x, y).length() < SPAWN_SAFE_RADIUS
			if not near_spawn and _rock_noise.get_noise_2d(x, y) > 0.55:
				return Defs.Ground.PLANALTO_PAREDE
			# Chão: grama onde há "floresta", terra ou rocha no resto.
			# (coordenadas entortadas por um ruído: manchas de contorno mais solto)
			var wx := float(x) + _tunnel_noise.get_noise_2d(x * 3.1, y * 3.1) * 3.0
			var wy := float(y) + _chamber_noise.get_noise_2d(x * 3.1, y * 3.1) * 3.0
			if _forest_noise.get_noise_2d(wx, wy) > 0.02:
				return Defs.Ground.PLANALTO_GRAMA
			if _detail_noise.get_noise_2d(wx, wy) > 0.2:
				return Defs.Ground.PLANALTO_TERRA
			return Defs.Ground.PLANALTO_ROCHA


## Minério de um tile (0 = nenhum). Só aparece em chão construível.
func ore_at(x: int, y: int, b: int, g: int) -> int:
	if Defs.is_solid(g) or g == Defs.Ground.PANTANO_AGUA:
		return Defs.Ore.NONE
	if ruin_near(x, y) != Vector2i.MAX:
		return Defs.Ore.NONE
	# Jazidas fixas do pouso.
	for dep in SPAWN_DEPOSITS:
		if Vector2(Vector2i(x, y) - dep[0]).length() <= dep[1]:
			return dep[2]
	if Vector2(x, y).length() < SPAWN_SAFE_RADIUS:
		return Defs.Ore.NONE
	# Túnel dentro de montanha conta como caverna (pode ter cristal!).
	if g == Defs.Ground.CAVERNA_CHAO:
		b = Defs.Biome.CAVERNAS
	for ore_id in Defs.ORE_ORDER:
		var info: Dictionary = Defs.ORE_INFO[ore_id]
		if not (b in info["biomes"]):
			continue
		if _ore_noise[ore_id].get_noise_2d(x, y) > info["threshold"]:
			return ore_id
	return Defs.Ore.NONE


## Objeto natural do tile (árvore, rocha...). Nunca em parede nem em cima de minério.
func feature_at(x: int, y: int, b: int, g: int, o: int) -> int:
	if Defs.is_solid(g) or o != Defs.Ore.NONE:
		return Defs.Feature.NONE
	var r := _rand(x, y, 1)
	var dist := Vector2(x, y).length()
	var clear := dist < SPAWN_CLEAR_RADIUS # pouso livre de obstáculos
	if Vector2(x, y).distance_to(TRADER_SPOT) < 3.0:
		return Defs.Feature.NONE

	if g == Defs.Ground.PANTANO_AGUA:
		return Defs.Feature.JUNCO if r < 0.1 else Defs.Feature.NONE

	# Ruínas (antes de tudo: o desenho delas não pode ter buraco).
	if ruin_near(x, y) != Vector2i.MAX:
		var ruin := ruin_feature(x, y)
		if ruin != Defs.Feature.NONE:
			return ruin
		return Defs.Feature.PEDRINHAS if r < 0.06 else Defs.Feature.NONE
	if g == Defs.Ground.GELO:
		return Defs.Feature.NONE

	if b == Defs.Biome.DESERTO:
		if r < 0.03 and not clear:
			return Defs.Feature.CACTO
		if r < 0.04:
			return Defs.Feature.CRANIO
		if r < 0.08:
			return Defs.Feature.PEDRINHAS
		return Defs.Feature.NONE
	if b == Defs.Biome.TUNDRA:
		if r < 0.09 and not clear:
			return Defs.Feature.PINHEIRO_NEVE
		if r < 0.105:
			return Defs.Feature.PEDRA
		if r < 0.13:
			return Defs.Feature.PEDRINHAS
		return Defs.Feature.NONE
	if b == Defs.Biome.FLORESTA:
		if r < 0.16:
			return Defs.Feature.ARVORE_GRANDE
		if r < 0.3:
			return Defs.Feature.ARVORE
		if r < 0.33:
			return Defs.Feature.TOCO
		if r < 0.42:
			return Defs.Feature.ARBUSTO
		if r < 0.45:
			return Defs.Feature.COGUMELO
		if r < 0.6:
			return Defs.Feature.GRAMA_ALTA
		return Defs.Feature.NONE

	if g == Defs.Ground.CAVERNA_CHAO:
		if r < 0.035 and not clear:
			return Defs.Feature.ESTALAGMITE
		if r < 0.09:
			return Defs.Feature.COGUMELO
		if r < 0.11:
			return Defs.Feature.PEDRINHAS
		return Defs.Feature.NONE

	if b == Defs.Biome.PANTANO:
		var swamp_forest := clampf(_forest_noise.get_noise_2d(x, y) + 0.2, 0.0, 1.0)
		var tree_chance := 0.04 + swamp_forest * 0.3
		if r < tree_chance and not clear:
			return Defs.Feature.ARVORE_PANTANO
		if r < tree_chance + 0.08:
			return Defs.Feature.JUNCO
		if r < tree_chance + 0.1:
			return Defs.Feature.ARBUSTO
		return Defs.Feature.NONE

	# Planalto: bosques densos onde o ruído de floresta é alto.
	var forest := _forest_noise.get_noise_2d(x, y)
	var chance := clampf((forest - 0.05) * 1.4, 0.0, 0.5)
	if r < chance and not clear:
		# Pinheiros perto das montanhas, árvores redondas no resto (com mistura).
		var pine := elevation_at(x, y) > 0.2 or _rand(x, y, 2) < 0.2
		return Defs.Feature.PINHEIRO if pine else Defs.Feature.ARVORE
	r -= chance
	if r < 0.012 and not clear:
		return Defs.Feature.PEDRA
	if r < 0.04:
		return Defs.Feature.PEDRINHAS
	if r < 0.1 and g == Defs.Ground.PLANALTO_GRAMA:
		return Defs.Feature.ARBUSTO
	# Enfeites baixos: capim e flores em manchas (ruído de floresta = mais úmido).
	if g == Defs.Ground.PLANALTO_GRAMA:
		if r < 0.2 + forest * 0.15:
			return Defs.Feature.GRAMA_ALTA
		if r < 0.27 + forest * 0.1 and _rand(x >> 3, y >> 3, 9) < 0.55:
			return Defs.Feature.FLORES # flores aparecem em canteiros, não espalhadas
	elif g == Defs.Ground.PLANALTO_ROCHA and r < 0.08:
		return Defs.Feature.GRAMA_ALTA
	return Defs.Feature.NONE


## Gera um chunk inteiro. Alterações dos jogadores são aplicadas depois,
## pelo ChunkManager, a partir de Game.changes.
func generate_chunk(chunk_coord: Vector2i) -> Chunk:
	var c := Chunk.new(chunk_coord)
	var ox := chunk_coord.x * Chunk.SIZE
	var oy := chunk_coord.y * Chunk.SIZE
	for ly in Chunk.SIZE:
		for lx in Chunk.SIZE:
			var x := ox + lx
			var y := oy + ly
			var i := ly * Chunk.SIZE + lx
			if y >= DungeonSites.PLANE_Y:
				# Andar das masmorras: a planta fixa (vem da seed pelas entradas).
				var cell := Game.dungeons.interior_at(x, y)
				c.biome[i] = Defs.Biome.MASMORRA
				c.ground[i] = cell[0]
				c.ore[i] = Defs.Ore.NONE
				c.feature[i] = cell[1]
				continue
			var b := biome_at(x, y)
			var g := ground_at(x, y, b)
			var o := ore_at(x, y, b, g)
			c.biome[i] = b
			c.ground[i] = g
			c.ore[i] = o
			c.feature[i] = feature_at(x, y, b, g, o)
	return c


# =============================================================================
#  Ruínas: um círculo de pilares e muros com um relicário no meio.
#  Uma por quadrado de RUIN_CELL (se a sorte deixar), longe do pouso.
# =============================================================================

## Centro da ruína do quadrado (cx, cy), ou Vector2i.MAX se não tem.
var _ruin_cache: Dictionary[Vector2i, Vector2i] = {}


func ruin_center(cx: int, cy: int) -> Vector2i:
	var key := Vector2i(cx, cy)
	if not _ruin_cache.has(key):
		_ruin_cache[key] = _ruin_center(cx, cy)
	return _ruin_cache[key]


func _ruin_center(cx: int, cy: int) -> Vector2i:
	var h := hash(Vector3i(cx, cy, world_seed ^ 0x5151))
	if (h & 0xff) > 90: # ~35% dos quadrados
		return Vector2i.MAX
	var c := Vector2i(cx * RUIN_CELL + 12 + ((h >> 8) % (RUIN_CELL - 24)), cy * RUIN_CELL + 12 + ((h >> 16) % (RUIN_CELL - 24)))
	if Vector2(c).length() < RUIN_MIN_DIST:
		return Vector2i.MAX
	# Nada de caverna nem masmorra em volta (a área toda tem que ser aberta).
	for o: Vector2i in [Vector2i.ZERO, Vector2i(-7, -7), Vector2i(7, -7), Vector2i(-7, 7), Vector2i(7, 7), Vector2i(0, -8), Vector2i(0, 8), Vector2i(-8, 0), Vector2i(8, 0)]:
		var b := biome_at(c.x + o.x, c.y + o.y)
		if b == Defs.Biome.CAVERNAS or b == Defs.Biome.MASMORRA:
			return Vector2i.MAX
	return c


## Ruína que toca o tile (centro), ou MAX.
func ruin_near(x: int, y: int) -> Vector2i:
	var c := ruin_center(floori(float(x) / RUIN_CELL), floori(float(y) / RUIN_CELL))
	if c != Vector2i.MAX and absi(x - c.x) <= 6 and absi(y - c.y) <= 6:
		return c
	return Vector2i.MAX


## Peça da ruína neste tile (pilar, muro, relicário) ou NONE.
func ruin_feature(x: int, y: int) -> int:
	var c := ruin_near(x, y)
	if c == Vector2i.MAX:
		return Defs.Feature.NONE
	var d := Vector2i(x, y) - c
	if d == Vector2i.ZERO:
		return Defs.Feature.RELICARIO
	var r := Vector2(d).length()
	if r > 4.3 and r < 5.3:
		var a := Vector2(d).angle()
		var k := int(floor((a + PI) / (TAU / 16.0)))
		if k % 4 == 0:
			return Defs.Feature.RUINA_PILAR
		# muros quebrados (com falhas para entrar)
		if _rand(x, y, 77) < 0.55 and k % 4 != 2:
			return Defs.Feature.RUINA_MURO
	return Defs.Feature.NONE
