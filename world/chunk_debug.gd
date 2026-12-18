class_name ChunkDebug
extends Node2D
## Desenho de depuração: contorno de cada chunk carregado (liga/desliga com F3).

var chunks: ChunkManager


func _ready() -> void:
	visible = false
	chunks.chunk_loaded.connect(func(_c: Vector2i) -> void: queue_redraw())
	chunks.chunk_unloaded.connect(func(_c: Vector2i) -> void: queue_redraw())


func _draw() -> void:
	# Em isométrico um chunk vira um losango: ligamos os 4 cantos dele na grade.
	# (cada tile vai de -0.5 a +0.5 em volta do seu centro)
	for coord in chunks.loaded:
		var a := Vector2(coord * Chunk.SIZE) - Vector2(0.5, 0.5)
		var b := a + Vector2(Chunk.SIZE, Chunk.SIZE)
		var pts := PackedVector2Array([
			Game.grid_to_world(a),
			Game.grid_to_world(Vector2(b.x, a.y)),
			Game.grid_to_world(b),
			Game.grid_to_world(Vector2(a.x, b.y)),
			Game.grid_to_world(a),
		])
		draw_polyline(pts, Color(1, 1, 0, 0.5), -1.0)
	# Marca o ponto de pouso (origem do mundo)
	draw_circle(Game.tile_to_world(Vector2i.ZERO), 4.0, Color.RED)
