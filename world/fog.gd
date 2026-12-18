class_name Fog
extends Node2D
## Névoa de guerra. O estado (o que já foi revelado) mora em Game.revealed,
## por chunk, e sobrevive ao descarregamento. Aqui só desenhamos a névoa
## por cima dos chunks carregados e revelamos tiles em volta dos focos.

## Raio de visão em tiles.
@export var sight_radius := 11

var layer := TileMapLayer.new()
var _chunks: ChunkManager
var _last_focus_tiles: Array[Vector2i] = []


func setup(tileset: TileSet, chunks: ChunkManager) -> void:
	_chunks = chunks
	layer.name = "Nevoa"
	TileArt.setup_layer(layer, tileset)
	add_child(layer)
	chunks.chunk_loaded.connect(_on_chunk_loaded)
	chunks.chunk_unloaded.connect(_on_chunk_unloaded)


func _process(_delta: float) -> void:
	# Só recalcula quando algum foco muda de tile (barato).
	var tiles: Array[Vector2i] = []
	for p in _chunks.focus_points:
		tiles.append(Game.world_to_tile(p))
	if tiles == _last_focus_tiles:
		return
	_last_focus_tiles = tiles
	for t in tiles:
		reveal_circle(t, sight_radius)


func reveal_circle(center: Vector2i, radius: int) -> void:
	var r2 := radius * radius
	for dy in range(-radius, radius + 1):
		for dx in range(-radius, radius + 1):
			if dx * dx + dy * dy <= r2:
				reveal_tile(center + Vector2i(dx, dy))


func reveal_tile(tile: Vector2i) -> void:
	var cc := Game.tile_to_chunk(tile)
	var arr: PackedByteArray = Game.revealed.get(cc, PackedByteArray())
	if arr.is_empty():
		arr.resize(Chunk.SIZE * Chunk.SIZE)
	var i := Chunk.index(tile - cc * Chunk.SIZE)
	if arr[i] == 1:
		return
	arr[i] = 1
	Game.revealed[cc] = arr # PackedByteArray é cópia por valor: regrava no dicionário
	if _chunks.loaded.has(cc):
		layer.erase_cell(tile)
		_chunks.on_tile_revealed(tile) # agora a árvore/montanha deste tile aparece


func is_revealed(tile: Vector2i) -> bool:
	return Game.is_revealed(tile)


func _on_chunk_loaded(coord: Vector2i) -> void:
	var arr: PackedByteArray = Game.revealed.get(coord, PackedByteArray())
	var origin := coord * Chunk.SIZE
	for i in Chunk.SIZE * Chunk.SIZE:
		if arr.is_empty() or arr[i] == 0:
			layer.set_cell(origin + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE), 0, Vector2i(0, TileArt.ROW_FOG))


func _on_chunk_unloaded(coord: Vector2i) -> void:
	var origin := coord * Chunk.SIZE
	for i in Chunk.SIZE * Chunk.SIZE:
		layer.erase_cell(origin + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE))
