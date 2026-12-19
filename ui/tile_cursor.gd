class_name TileCursor
extends Node2D
## Destaca o tile sob o mouse (verde = dá para minerar, branco = não) e
## mostra a barra de progresso da mineração. Lê o estado do jogador local.

var player: Player


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if player == null or Game.build_tool_active:
		return
	var tile := player.hover_tile
	if not Game.is_revealed(tile) or Game.sim.building_at(tile) != null:
		return
	var col := Color(0.4, 1.0, 0.5, 0.9) if player.can_mine_hover else Color(1, 1, 1, 0.35)
	# Em tile de montanha, o destaque fica no topo do bloco.
	var lvl := maxi(Game.chunks.get_walk_level(tile), 0)
	_diamond_outline(Game.tile_to_world(tile) - Vector2(0, lvl * Defs.LEVEL_HEIGHT), col)
	if player.work_hint != "" and not player.is_mining:
		UiStyle.draw_text(self, Game.tile_to_world(tile) + Vector2(0, -14 - lvl * Defs.LEVEL_HEIGHT), player.work_hint, 9, Color("ffd08a"), true)
	if player.is_mining:
		var c := Game.tile_to_world(player.mining_tile)
		var r := Rect2(c + Vector2(-10, -16), Vector2(20, 3))
		draw_rect(r, Color(0, 0, 0, 0.6))
		draw_rect(Rect2(r.position, Vector2(r.size.x * player.mining_progress, r.size.y)), Color("ffd24a"))


func _diamond_outline(center: Vector2, col: Color) -> void:
	var hw := Defs.TILE_W * 0.5
	var hh := Defs.TILE_H * 0.5
	draw_polyline(PackedVector2Array([
		center + Vector2(0, -hh), center + Vector2(hw, 0),
		center + Vector2(0, hh), center + Vector2(-hw, 0),
		center + Vector2(0, -hh),
	]), col, 1.0)
