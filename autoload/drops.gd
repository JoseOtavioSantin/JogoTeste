extends Node
## Itens no chão (autoload "Drops"): o que os bichos deixam, o tesouro dos
## chefes e a mochila de quem morreu. Os dados ficam em Game.world_state
## ("drops"), então vão para o save. Passar por cima pega (comando "pickup").
##   kind "loot": some depois de LOOT_LIFE segundos de jogo
##   kind "bag":  mochila do jogador que morreu; nunca some

const LOOT_LIFE := 600.0
const PICK_RADIUS := 0.9 ## tiles

## Onde os desenhos entram (o nó com Y-sort do mundo). main.gd define.
var root: Node2D
var _nodes := {} # id -> DropNode
var _pick_cd := 0.0


func data() -> Dictionary:
	if not Game.world_state.has("drops"):
		Game.world_state["drops"] = {}
	return Game.world_state["drops"]


## Põe itens no chão. items = {Defs.Item: quantidade}. Devolve o id.
func spawn(pos: Vector2, items: Dictionary, kind := "loot") -> int:
	if Net.is_client():
		# Quem cria itens no chão é o host (ele manda para todos). A sacola
		# de quando o cliente morre é pedida a ele.
		if kind == "bag":
			Net.request_drop(pos, items, kind)
		return -1
	var d := data()
	var id := int(Game.world_state.get("next_drop", 1))
	Game.world_state["next_drop"] = id + 1
	d[id] = {"pos": pos, "items": items.duplicate(), "time": Game.play_time, "kind": kind}
	if Net.is_host:
		Net.send_drop(id, d[id])
	return id


func remove(id: int) -> void:
	data().erase(id)


func _process(delta: float) -> void:
	if root == null or not is_instance_valid(root):
		_nodes.clear()
		return
	var d := data()
	# Loot velho some.
	for id in d.keys():
		if d[id]["kind"] == "loot" and Game.play_time - float(d[id]["time"]) > LOOT_LIFE:
			d.erase(id)
	# Desenhos acompanham os dados.
	for id in _nodes.keys():
		if not d.has(id):
			_nodes[id].queue_free()
			_nodes.erase(id)
	for id in d:
		if not _nodes.has(id):
			var n := DropNode.new()
			n.drop_id = id
			n.info = d[id]
			root.add_child(n)
			_nodes[id] = n
	# Jogador local passando por cima: pede para pegar.
	_pick_cd = maxf(_pick_cd - delta, 0.0)
	var me := Game.local_player()
	if me == null or _pick_cd > 0.0:
		return
	for id in d:
		if me.grid_pos.distance_to(d[id]["pos"]) <= PICK_RADIUS:
			if Game.submit_command(Commands.pickup(id)):
				Sfx.play("pickup")
			_pick_cd = 0.25
			break


## Desenho de um item no chão: ícones balançando com brilho (loot) ou uma
## mochila marrom com um marcador (bag).
class DropNode extends Node2D:
	var drop_id := 0
	var info: Dictionary
	var _t := randf() * 10.0

	func _ready() -> void:
		position = Game.grid_to_world(info["pos"])
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _process(delta: float) -> void:
		_t += delta
		var seen := Game.chunks != null and (Game.chunks.reveal_all or Game.is_revealed(Vector2i(info["pos"].round())))
		visible = seen
		queue_redraw()

	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(1, 0.5))
		draw_circle(Vector2.ZERO, 5.0, Color(0, 0, 0, 0.3))
		draw_set_transform(Vector2.ZERO)
		var bob := sin(_t * 3.0) * 1.5
		if info["kind"] == "bag":
			var c := Vector2(0, -6 + bob)
			draw_circle(c, 6.0, Color("5a3a22"))
			draw_circle(c + Vector2(0, -1), 5.0, Color("8a5a34"))
			draw_rect(Rect2(c + Vector2(-3, -8), Vector2(6, 3)), Color("6a4428"))
			draw_circle(c + Vector2(-2, -2), 1.4, Color("b8865a"))
			# marcador para achar de longe
			var p := Vector2(0, -22 + sin(_t * 4.0) * 2.0)
			draw_colored_polygon(PackedVector2Array([p, p + Vector2(-4, -6), p + Vector2(4, -6)]), Color("f0c860"))
			return
		var items: Dictionary = info["items"]
		var k := 0
		for item in items:
			if k >= 3:
				break
			var tex := UiStyle.item_icon(item)
			var off := Vector2((k - (mini(items.size(), 3) - 1) / 2.0) * 7.0, -9 + bob + k * 0.5)
			var glow := Color(Defs.ITEM_INFO.get(item, {}).get("color", Color.WHITE), 0.25 + sin(_t * 5.0) * 0.1)
			draw_circle(off + Vector2(0, 2), 7.0, glow)
			if tex:
				draw_texture_rect(tex, Rect2(off - Vector2(6, 6), Vector2(12, 12)), false)
			k += 1
