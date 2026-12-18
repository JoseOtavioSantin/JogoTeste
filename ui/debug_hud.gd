class_name DebugHud
extends CanvasLayer
## Painel de depuração no canto da tela: seed, FPS, chunks carregados
## e informações do tile sob o mouse.

var chunks: ChunkManager
var fog: Fog
var label := Label.new()


func _ready() -> void:
	label.position = Vector2(12, 110) # abaixo do status do jogador
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 4)
	add_child(label)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var cam_tile := Game.world_to_tile(cam.global_position) if cam else Vector2i.ZERO
	var mouse_tile := Game.world_to_tile(chunks.get_global_mouse_position())

	var info := "?"
	if fog.layer.visible and not fog.is_revealed(mouse_tile):
		info = "(névoa)"
	elif chunks.get_ground(mouse_tile) >= 0:
		info = "%s | %s | minério: %s | objeto: %s" % [
			Defs.BIOME_NAMES[chunks.get_biome(mouse_tile)],
			Defs.ground_name(chunks.get_ground(mouse_tile)),
			Defs.ore_name(chunks.get_ore(mouse_tile)),
			Defs.feature_name(chunks.get_feature(mouse_tile)),
		]

	label.text = "\n".join([
		"Seed: %d   FPS: %d" % [Game.world_seed, Engine.get_frames_per_second()],
		"Câmera: tile %s  chunk %s" % [cam_tile, Game.tile_to_chunk(cam_tile)],
		"Chunks carregados: %d   Chunks revelados: %d" % [chunks.loaded.size(), Game.revealed.size()],
		"Mouse: tile %s  %s" % [mouse_tile, info],
		"",
		"WASD andar | Segurar clique numa jazida: minerar | Roda zoom | I/Tab inventário | 1-8 barra",
		"F1 esconder | F2 câmera livre (setas) | F3 chunks | F4 névoa | F6 nova seed | F7 revelar área | F9 modo criativo",
	])
