class_name ChunkManager
extends Node2D
## Carrega e descarrega chunks em volta dos "pontos de foco" (os jogadores).
## Os dados dos chunks ficam em "loaded"; o desenho usa duas TileMapLayer:
##   - ground_layer: chão plano + minério (embaixo de tudo, sem ordenação)
##   - object_layer: paredes/montanhas e objetos (árvores, pedras...), dentro
##     de "y_root" com Y-sort: o que está mais à frente na tela cobre o de trás.
##     Na Etapa 2 o personagem também entra em y_root, para passar atrás das árvores.
## Objetos só são desenhados em tiles já revelados (a névoa não "vaza" formas).
## Não existe nenhum Node por tile.

signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)

## Raio de carregamento em chunks (3 => área de 7x7 chunks = 224x224 tiles).
@export var load_radius := 3
## Limite de chunks gerados por frame, para não travar quando o jogador corre.
@export var max_gen_per_frame := 1 ## um por quadro: evita soluços em PC fraco

## Posições (em pixels) que mantêm o mundo carregado. Na etapa 6, uma por jogador.
var focus_points: Array[Vector2] = []

var loaded: Dictionary[Vector2i, Chunk] = {}

var ground_layer := TileMapLayer.new()
var y_root := Node2D.new() ## nó com Y-sort para objetos altos (e entidades)
var object_layer := TileMapLayer.new()
## Teto das cavernas (some quando o jogador entra: ver CaveView).
var roof_layer := TileMapLayer.new()
## Breu sobre o lado de fora quando se está dentro da caverna (CaveView).
var void_layer := TileMapLayer.new()

## Transições entre terrenos e sombra ao pé das paredes (TerrainBlend).
var blend_layers: Array[TileMapLayer] = []
var shade_layer := TileMapLayer.new()

## Debug (F4): desenha objetos mesmo sob a névoa.
var reveal_all := false


func setup(tileset: TileSet, blend_tileset: TileSet = null) -> void:
	ground_layer.name = "Chao"
	TileArt.setup_layer(ground_layer, tileset) # arte em alta resolução: escala 1/K
	add_child(ground_layer)

	# Transições entre terrenos (2 invasores por tile) e sombra das paredes:
	# logo acima do chão, embaixo de esteiras e de tudo o mais.
	if blend_tileset:
		for i in 2:
			var l := TileMapLayer.new()
			l.name = "Transicao%d" % (i + 1)
			TileArt.setup_layer(l, blend_tileset)
			add_child(l)
			blend_layers.append(l)
		shade_layer.name = "SombraParedes"
		TileArt.setup_layer(shade_layer, blend_tileset)
		add_child(shade_layer)

	y_root.name = "YSort"
	y_root.y_sort_enabled = true
	y_root.z_index = 2 # acima do chão (0) e da névoa (1)
	add_child(y_root)

	object_layer.name = "Objetos"
	TileArt.setup_layer(object_layer, tileset)
	object_layer.y_sort_enabled = true
	y_root.add_child(object_layer)

	roof_layer.name = "TetoCaverna"
	TileArt.setup_layer(roof_layer, tileset)
	roof_layer.y_sort_enabled = true
	y_root.add_child(roof_layer) # depois dos objetos: no empate, o teto cobre

	void_layer.name = "BreuDeFora"
	TileArt.setup_layer(void_layer, tileset)
	void_layer.y_sort_enabled = true
	void_layer.visible = false
	y_root.add_child(void_layer)

	Game.tile_changed.connect(_on_tile_changed)


func _process(_delta: float) -> void:
	if focus_points.is_empty():
		return
	var focus_chunks: Array[Vector2i] = []
	for p in focus_points:
		focus_chunks.append(Game.tile_to_chunk(Game.world_to_tile(p)))

	# 1) Descobre quais chunks faltam, do mais próximo para o mais distante.
	var missing: Array[Vector2i] = []
	for fc in focus_chunks:
		for dy in range(-load_radius, load_radius + 1):
			for dx in range(-load_radius, load_radius + 1):
				var c := fc + Vector2i(dx, dy)
				if not loaded.has(c) and not missing.has(c):
					missing.append(c)
	var main_focus := focus_chunks[0]
	missing.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_squared_to(main_focus) < b.distance_squared_to(main_focus))
	for i in mini(missing.size(), max_gen_per_frame):
		_load_chunk(missing[i])

	# 2) Descarrega o que ficou longe de TODOS os focos.
	#    (+1 de folga para não ficar carregando/descarregando na borda)
	for c in loaded.keys():
		var keep := false
		for fc in focus_chunks:
			if maxi(absi(c.x - fc.x), absi(c.y - fc.y)) <= load_radius + 1:
				keep = true
				break
		if not keep:
			_unload_chunk(c)


func _load_chunk(coord: Vector2i) -> void:
	var c := Game.world_gen.generate_chunk(coord)
	# Reaplica as alterações feitas pelos jogadores neste chunk.
	var origin := c.origin_tile()
	if not Game.changes.is_empty():
		for i in Chunk.SIZE * Chunk.SIZE:
			var tile := origin + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE)
			if Game.changes.has(tile):
				_apply_change(c, i, Game.changes[tile])
	loaded[coord] = c
	for i in Chunk.SIZE * Chunk.SIZE:
		_draw_tile(c, i)
	# A borda dos chunks vizinhos já carregados agora conhece este: refaz as
	# transições dela (e a deste chunk olhou para os vizinhos ao desenhar).
	if not blend_layers.is_empty():
		var o := coord * Chunk.SIZE
		for k in range(-1, Chunk.SIZE + 1):
			for t: Vector2i in [o + Vector2i(k, -1), o + Vector2i(k, Chunk.SIZE), o + Vector2i(-1, k), o + Vector2i(Chunk.SIZE, k)]:
				if loaded.has(Game.tile_to_chunk(t)):
					_draw_blend(t)
	chunk_loaded.emit(coord)


func _unload_chunk(coord: Vector2i) -> void:
	var origin := coord * Chunk.SIZE
	for ly in Chunk.SIZE:
		for lx in Chunk.SIZE:
			var t := origin + Vector2i(lx, ly)
			ground_layer.erase_cell(t)
			object_layer.erase_cell(t)
			roof_layer.erase_cell(t)
			for l in blend_layers:
				l.erase_cell(t)
			shade_layer.erase_cell(t)
	loaded.erase(coord)
	chunk_unloaded.emit(coord)


func _apply_change(c: Chunk, i: int, ch: Dictionary) -> void:
	c.ground[i] = ch["ground"]
	c.ore[i] = ch["ore"]
	c.feature[i] = ch.get("feature", Defs.Feature.NONE)


func _draw_tile(c: Chunk, i: int) -> void:
	var tile := c.origin_tile() + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE)
	ground_layer.set_cell(tile, TileArt.SRC_FLAT, TileArt.ground_coords(c.ground[i], c.ore[i], tile))
	_draw_object(c, i, tile)
	if not blend_layers.is_empty():
		_draw_blend(tile)


## Transições e sombra de um tile, olhando os 8 vizinhos (os de chunks não
## carregados contam como iguais a ele; a borda é refeita quando carregam).
func _draw_blend(tile: Vector2i) -> void:
	var g := get_ground(tile)
	for l in blend_layers:
		l.erase_cell(tile)
	shade_layer.erase_cell(tile)
	if g < 0 or Defs.GROUND_INFO[g]["solid"] or Defs.GROUND_INFO[g].has("style"):
		return
	var my_p := TerrainBlend.priority(g)
	var no_blend := my_p < 0 or get_ore(tile) > 0 # minério fica legível
	var invaders: Dictionary[int, Vector2i] = {} # terreno -> (lados, cantos)
	var walls := Vector2i.ZERO
	for k in 8:
		var off: Vector2i = TerrainBlend.EDGE_OFFSETS[k] if k < 4 else TerrainBlend.CORNER_OFFSETS[k - 4]
		var ng := get_ground(tile + off)
		if ng < 0:
			continue
		var bit := 1 << (k % 4)
		var info: Dictionary = Defs.GROUND_INFO[ng]
		if info["height"] > 0 and info["solid"] and not info.has("style"):
			walls += Vector2i(bit, 0) if k < 4 else Vector2i(0, bit)
			continue
		if no_blend:
			continue
		var p := TerrainBlend.priority(ng)
		if p > my_p:
			var m: Vector2i = invaders.get(p, Vector2i.ZERO)
			invaders[p] = m + (Vector2i(bit, 0) if k < 4 else Vector2i(0, bit))
	if walls != Vector2i.ZERO:
		var key := TerrainBlend.clean_key(walls.x, walls.y)
		shade_layer.set_cell(tile, 0, TerrainBlend.coords(TerrainBlend.SHADE_ROW, key, tile))
	if invaders.is_empty():
		return
	var order := invaders.keys()
	order.sort()
	order = order.slice(maxi(0, order.size() - blend_layers.size())) # os 2 mais fortes
	for j in order.size():
		var m: Vector2i = invaders[order[j]]
		var key := TerrainBlend.clean_key(m.x, m.y)
		if key != 0:
			blend_layers[j].set_cell(tile, 0, TerrainBlend.coords(order[j], key, tile))


## Desenha a parede/objeto do tile, se ele estiver revelado.
func _draw_object(c: Chunk, i: int, tile: Vector2i) -> void:
	if not (reveal_all or Game.is_revealed(tile)):
		object_layer.erase_cell(tile)
		roof_layer.erase_cell(tile)
		return
	if _roofed(c, i):
		roof_layer.set_cell(tile, TileArt.SRC_TALL, TileArt.roof_coords(tile))
	else:
		roof_layer.erase_cell(tile)
	var g := c.ground[i]
	if Defs.GROUND_INFO.has(g) and Defs.GROUND_INFO[g]["height"] > 0:
		object_layer.set_cell(tile, TileArt.SRC_TALL, TileArt.block_coords(g, tile))
	elif c.feature[i] != Defs.Feature.NONE and not (Game.dungeons and Game.dungeons.is_blocked(tile)):
		object_layer.set_cell(tile, TileArt.SRC_TALL, TileArt.feature_coords(c.feature[i], tile))
	else:
		object_layer.erase_cell(tile)


## Chamado pela névoa quando um tile é descoberto.
func on_tile_revealed(tile: Vector2i) -> void:
	var c := get_chunk_of(tile)
	if c != null:
		_draw_object(c, Chunk.index(c.to_local_tile(tile)), tile)


## Debug: mostra/esconde objetos sob a névoa (redesenha os chunks carregados).
func set_reveal_all(value: bool) -> void:
	reveal_all = value
	for c in loaded.values():
		for i in Chunk.SIZE * Chunk.SIZE:
			_draw_object(c, i, c.origin_tile() + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE))


func _on_tile_changed(tile: Vector2i) -> void:
	var c: Chunk = loaded.get(Game.tile_to_chunk(tile))
	if c == null:
		return # chunk não carregado: a mudança será aplicada quando ele carregar
	var i := Chunk.index(c.to_local_tile(tile))
	_apply_change(c, i, Game.changes[tile])
	_draw_tile(c, i)
	if not blend_layers.is_empty(): # vizinhos podem ganhar/perder transição
		for k in 8:
			var off: Vector2i = TerrainBlend.EDGE_OFFSETS[k] if k < 4 else TerrainBlend.CORNER_OFFSETS[k - 4]
			if loaded.has(Game.tile_to_chunk(tile + off)):
				_draw_blend(tile + off)


# --- Consultas usadas pelo resto do jogo ------------------------------------

func get_chunk_of(tile: Vector2i) -> Chunk:
	return loaded.get(Game.tile_to_chunk(tile))


## Retorna -1 se o chunk não estiver carregado.
func get_ground(tile: Vector2i) -> int:
	var c := get_chunk_of(tile)
	return -1 if c == null else c.ground[Chunk.index(c.to_local_tile(tile))]


func get_ore(tile: Vector2i) -> int:
	var c := get_chunk_of(tile)
	return -1 if c == null else c.ore[Chunk.index(c.to_local_tile(tile))]


func get_feature(tile: Vector2i) -> int:
	var c := get_chunk_of(tile)
	return -1 if c == null else c.feature[Chunk.index(c.to_local_tile(tile))]


func get_biome(tile: Vector2i) -> int:
	var c := get_chunk_of(tile)
	return -1 if c == null else c.biome[Chunk.index(c.to_local_tile(tile))]


## Altura em que se pisa neste tile (0 = chão, 1..4 = em cima da montanha)
## ou -1 se não dá para pisar. Chunk não carregado conta como bloqueado.
func get_walk_level(tile: Vector2i) -> int:
	var c := get_chunk_of(tile)
	if c == null:
		return -1
	var i := Chunk.index(c.to_local_tile(tile))
	# Brocas e núcleos bloqueiam a passagem (esteiras não).
	if Game.sim and Game.sim.is_solid_at(tile):
		return -1
	if Game.dungeons and Game.dungeons.is_blocked(tile):
		return -1 # entrada de masmorra
	return Defs.walk_level(c.ground[i], c.feature[i])


## Chão de caverna dentro do bioma Cavernas: tem teto por cima.
func _roofed(c: Chunk, i: int) -> bool:
	return c.ground[i] == Defs.Ground.CAVERNA_CHAO and c.biome[i] == Defs.Biome.CAVERNAS


func is_roofed(tile: Vector2i) -> bool:
	var c := get_chunk_of(tile)
	return c != null and _roofed(c, Chunk.index(c.to_local_tile(tile)))


## Dá para pisar neste tile (em qualquer altura)?
func is_walkable(tile: Vector2i) -> bool:
	return get_walk_level(tile) >= 0


## Como get_walk_level, mas árvore não fecha o tile: só o tronco bloqueia
## (veja trunk_hit). Para andar (jogador e bichos) e para os tiros.
func get_move_level(tile: Vector2i) -> int:
	var lvl := get_walk_level(tile)
	if lvl >= 0:
		return lvl
	var c := get_chunk_of(tile)
	if c == null:
		return -1
	var i := Chunk.index(c.to_local_tile(tile))
	if Defs.trunk_radius(c.feature[i]) <= 0.0:
		return -1
	if (Game.sim and Game.sim.is_solid_at(tile)) or (Game.dungeons and Game.dungeons.is_blocked(tile)):
		return -1
	return Defs.walk_level(c.ground[i], Defs.Feature.NONE)


## Um círculo de raio r no ponto p (em tiles) bate num tronco de árvore?
func trunk_hit(p: Vector2, r: float) -> bool:
	var base := Vector2i(floori(p.x + 0.5), floori(p.y + 0.5))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var t := base + Vector2i(dx, dy)
			var tr := Defs.trunk_radius(get_feature(t))
			if tr > 0.0 and p.distance_to(Vector2(t)) < tr + r:
				return true
	return false
