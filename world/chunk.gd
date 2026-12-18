class_name Chunk
extends RefCounted
## Um pedaço de 32x32 tiles do mundo, guardado só como DADOS (sem Nodes).
## Cada camada é um PackedByteArray com 1 byte por tile, indexado por y*32+x.

const SIZE := 32

var coord: Vector2i ## coordenada do chunk (não do tile)
var ground := PackedByteArray() ## Defs.Ground
var ore := PackedByteArray() ## Defs.Ore
var biome := PackedByteArray() ## Defs.Biome
var feature := PackedByteArray() ## Defs.Feature (árvores, pedras...)


func _init(chunk_coord: Vector2i) -> void:
	coord = chunk_coord
	ground.resize(SIZE * SIZE)
	ore.resize(SIZE * SIZE)
	biome.resize(SIZE * SIZE)
	feature.resize(SIZE * SIZE)


static func index(local: Vector2i) -> int:
	return local.y * SIZE + local.x


## Tile global do canto superior esquerdo deste chunk.
func origin_tile() -> Vector2i:
	return coord * SIZE


## Converte tile global em coordenada local (0..31) dentro do chunk.
func to_local_tile(tile: Vector2i) -> Vector2i:
	return tile - origin_tile()
