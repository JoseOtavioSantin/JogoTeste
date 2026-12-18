class_name CommandProcessor
extends RefCounted
## Valida e aplica comandos dos jogadores. Roda SÓ no host (autoritativo).
## Toda regra de "pode ou não pode" fica aqui, nunca no cliente: assim um
## cliente modificado não consegue trapacear.

const MINE_REACH := 4.5 ## alcance da mineração manual, em tiles
## Folga para atraso de rede: o host aceita a mineração um pouco antes do
## tempo exato, porque o pacote pode chegar adiantado em relação ao relógio.
const MINE_TIME_TOLERANCE := 0.8
const BUILD_REACH := 12.0 ## alcance para construir/remover, em tiles
const DEPOSIT_REACH := 4.5 ## distância máxima da borda do núcleo para guardar itens

## peer_id -> momento (ms) da última mineração aceita, contra "spam" de comandos.
var _last_mine_ms: Dictionary[int, int] = {}


func apply(cmd: Dictionary, peer_id: int) -> bool:
	match cmd.get("t", ""):
		Commands.MINE:
			return _mine(cmd, peer_id)
		Commands.MOVE_SLOT:
			return _move_slot(cmd, peer_id)
		Commands.BUILD:
			return _build(cmd, peer_id)
		Commands.REMOVE:
			return _remove(cmd, peer_id)
		Commands.ROTATE:
			return _rotate(cmd, peer_id)
		Commands.DEPOSIT:
			return _deposit(cmd, peer_id)
		Commands.ENTER_DUNGEON:
			return _enter_dungeon(cmd, peer_id)
		Commands.LEAVE_DUNGEON:
			return _leave_dungeon(peer_id)
	push_warning("Comando desconhecido de %d: %s" % [peer_id, cmd])
	return false


func _mine(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var tile: Vector2i = cmd.get("tile", Vector2i.ZERO)
	if player == null or Game.chunks == null:
		return false
	# Está perto o suficiente?
	if player.grid_pos.distance_to(Vector2(tile)) > MINE_REACH + 0.5:
		return false
	var ore := Game.chunks.get_ore(tile)
	if ore <= Defs.Ore.NONE:
		return false
	var info: Dictionary = Defs.ORE_INFO[ore]
	# Mochila cheia: não minera (o minério continua na jazida).
	if not player.can_add(info["item"]):
		return false
	# Respeitou o tempo de mineração?
	var now := Time.get_ticks_msec()
	var min_ms := int(info["hardness"] * 1000.0 * MINE_TIME_TOLERANCE)
	if now - _last_mine_ms.get(peer_id, -100000) < min_ms:
		return false
	_last_mine_ms[peer_id] = now

	player.add_item(info["item"])
	# Esgota a jazida aos poucos.
	var taken: int = Game.ore_mined.get(tile, 0) + 1
	if taken >= info["amount"]:
		Game.ore_mined.erase(tile)
		Game.set_tile_change(tile, Game.chunks.get_ground(tile), Defs.Ore.NONE, Game.chunks.get_feature(tile))
	else:
		Game.ore_mined[tile] = taken
	return true


func _move_slot(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	if player == null:
		return false
	# move_slot já confere índices, tipo de equipamento e tamanho de pilha.
	return player.move_slot(int(cmd.get("from", -1)), int(cmd.get("to", -1)))


const DUNGEON_REACH := 5.0 ## distância do centro da entrada para poder descer
const EXIT_REACH := 2.6 ## distância da escada/portal para poder subir


func _enter_dungeon(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	if player == null or player.dungeon_id != "":
		return false
	var d := Game.dungeons.by_id(str(cmd.get("id", "")))
	if d.is_empty() or player.grid_pos.distance_to(d["center"]) > DUNGEON_REACH:
		return false
	var lay := DungeonLayouts.get_layout(d["theme"])
	player.dungeon_return = player.grid_pos
	player.dungeon_id = d["id"]
	player.grid_pos = Vector2(DungeonSites.to_world(d, lay.spawn))
	player.height_level = 0
	return true


func _leave_dungeon(peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	if player == null or player.dungeon_id == "":
		return false
	var d := Game.dungeons.by_id(player.dungeon_id)
	if not d.is_empty():
		var lay := DungeonLayouts.get_layout(d["theme"])
		var near_stairs := player.grid_pos.distance_to(Vector2(DungeonSites.to_world(d, lay.stairs))) <= EXIT_REACH
		var near_portal := player.grid_pos.distance_to(Vector2(DungeonSites.to_world(d, lay.portal))) <= EXIT_REACH
		if not (near_stairs or near_portal):
			return false
	player.grid_pos = player.dungeon_return
	player.height_level = 0
	player.dungeon_id = ""
	return true


func _in_build_reach(player: PlayerState, center: Vector2) -> bool:
	return Game.creative or player.grid_pos.distance_to(center) <= BUILD_REACH


func _build(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var type := int(cmd.get("type", 0))
	var tile: Vector2i = cmd.get("tile", Vector2i.ZERO)
	if player == null or Game.sim == null or not Defs.BUILDING_INFO.has(type):
		return false
	var info: Dictionary = Defs.BUILDING_INFO[type]
	if not info["menu"]:
		return false # núcleo não se constrói pelo menu
	var n: int = info["size"]
	if not _in_build_reach(player, Vector2(tile) + Vector2(n - 1, n - 1) / 2.0):
		return false
	if Game.sim.can_place(type, tile) != "":
		return false
	var old := Game.sim.upgrade_target(type, tile) # evolução de broca?
	if not Game.sim.take_items(info["cost"]):
		return false
	if old:
		# A broca antiga sai e o custo dela volta ao núcleo.
		Game.sim.remove(old)
		if not Game.creative: # no criativo nada foi gasto, então nada volta
			var old_cost: Dictionary = Defs.BUILDING_INFO[old.type]["cost"]
			for item in old_cost:
				Game.sim.store(item, old_cost[item])
	Game.sim.place(type, tile, int(cmd.get("rot", 0)) % 4)
	return true


func _remove(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var tile: Vector2i = cmd.get("tile", Vector2i.ZERO)
	if player == null or Game.sim == null:
		return false
	var b := Game.sim.building_at(tile)
	if b == null or b is Core: # o núcleo não pode ser desmontado
		return false
	if not _in_build_reach(player, b.grid_center()):
		return false
	Game.sim.remove(b)
	if Game.creative:
		return true # no criativo nada foi gasto, então nada volta
	# Devolve o custo inteiro (sem castigo por errar a posição).
	var cost: Dictionary = Defs.BUILDING_INFO[b.type]["cost"]
	for item in cost:
		Game.sim.store(item, cost[item])
	return true


func _rotate(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var tile: Vector2i = cmd.get("tile", Vector2i.ZERO)
	if player == null or Game.sim == null:
		return false
	var b := Game.sim.building_at(tile)
	if b == null or not Defs.BUILDING_INFO[b.type]["rotates"] or not _in_build_reach(player, b.grid_center()):
		return false
	b.rot = int(cmd.get("rot", 0)) % 4
	return true


## Guarda no núcleo tudo da mochila e da barra rápida (equipamento fica).
func _deposit(_cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	if player == null or Game.sim == null:
		return false
	var core := Game.sim.nearest_core(player.grid_pos)
	if core == null or player.grid_pos.distance_to(core.grid_center()) > DEPOSIT_REACH + core.size / 2.0:
		return false
	var moved := {}
	for i in PlayerState.INV_SIZE:
		var it := player.slot_item[i]
		if it != Defs.Item.NONE:
			moved[it] = moved.get(it, 0) + player.slot_count[i]
	if moved.is_empty():
		return false
	for it in moved:
		player.remove_item(it, moved[it])
		Game.sim.store(it, moved[it])
	player.items_deposited.emit(moved)
	return true
