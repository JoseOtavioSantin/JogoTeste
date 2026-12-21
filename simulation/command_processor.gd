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
		Commands.HARVEST:
			return _harvest(cmd, peer_id)
		Commands.UPGRADE_CORE:
			return _upgrade_core(cmd, peer_id)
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
		Commands.PICKUP:
			return _pickup(cmd, peer_id)
		Commands.USE_ITEM:
			return _use_item(cmd, peer_id)
		Commands.OPEN_CHEST:
			return _open_chest(cmd, peer_id)
		Commands.CRAFT:
			return _craft(cmd, peer_id)
		Commands.TAKE_CHEST:
			return _take_chest(cmd, peer_id)
		Commands.CHEST_PUT:
			return _chest_put(cmd, peer_id)
		Commands.CHEST_TAKE:
			return _chest_take(cmd, peer_id)
		Commands.SET_RECIPE:
			return _set_recipe(cmd, peer_id)
		Commands.SET_FILTER:
			return _set_filter(cmd, peer_id)
		Commands.RESEARCH:
			return _research(cmd)
		Commands.OPEN_RELIC:
			return _open_relic(cmd, peer_id)
		Commands.TRADE:
			return _trade(cmd, peer_id)
		Commands.TELEPORT:
			return _teleport(cmd, peer_id)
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
	var work := work_target(tile, _held(cmd, player))
	if work.get("kind", "") != "ore" or not work["ok"]:
		return false
	var info: Dictionary = Defs.ORE_INFO[ore]
	# Mochila cheia: não minera (o minério continua na jazida).
	if not player.can_add(info["item"]):
		return false
	# Respeitou o tempo de mineração?
	var now := Time.get_ticks_msec()
	var min_ms := int(float(work["time"]) * 1000.0 * MINE_TIME_TOLERANCE)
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
	if player.level < required_level(d) and not Game.creative:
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
		var near_portal := player.grid_pos.distance_to(Vector2(DungeonSites.to_world(d, lay.portal))) <= EXIT_REACH and DungeonState.boss_dead(d["id"])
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
	if not Defs.building_unlocked(type):
		return false # falta pesquisar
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
	if b is StorageChest: # o que estava no baú vai para o acampamento
		for item in b.items:
			Game.sim.store(item, b.items[item])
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
	Game.sim.layout_version += 1 # esteiras guardam quem está na frente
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
		# Armas, ferramentas e armaduras (não empilham) ficam com o jogador.
		if it != Defs.Item.NONE and Defs.item_stack(it) > 1:
			moved[it] = moved.get(it, 0) + player.slot_count[i]
	if moved.is_empty():
		return false
	var full := false
	for it in moved.keys():
		var fit := Game.sim.store(it, moved[it])
		if fit < moved[it]:
			full = true
		if fit > 0:
			player.remove_item(it, fit)
			moved[it] = fit
		else:
			moved.erase(it)
	if full and peer_id == Game.local_peer_id:
		Game.notify("Estoque do acampamento cheio! Melhore o acampamento (tecla T).", Color("ffb05a"))
	if moved.is_empty():
		return false
	player.items_deposited.emit(moved)
	return true


const PICK_REACH := 1.6


## Pega o que couber de um monte de itens do chão.
func _pickup(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var drops: Dictionary = Drops.data()
	var id := int(cmd.get("id", -1))
	if player == null or not drops.has(id):
		return false
	var d: Dictionary = drops[id]
	if player.grid_pos.distance_to(d["pos"]) > PICK_REACH or player.dungeon_id != _dungeon_of(d["pos"]):
		return false
	var items: Dictionary = d["items"]
	var took := false
	for item in items.keys():
		var left := player.add_item(item, items[item])
		if left < items[item]:
			took = true
		if left == 0:
			items.erase(item)
		else:
			items[item] = left
	if items.is_empty():
		Drops.remove(id)
	return took


## Masmorra onde fica um ponto ("" = mapa normal).
func _dungeon_of(pos: Vector2) -> String:
	var d := Game.dungeons.dungeon_at(Vector2i(pos.round()))
	return d.get("id", "")


## Usa o item do slot: poções curam; o saco de dormir vira a nova "casa".
func _use_item(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var slot := int(cmd.get("slot", -1))
	if player == null or slot < 0 or slot >= PlayerState.INV_SIZE:
		return false
	var item := player.slot_item[slot]
	var info: Dictionary = Defs.ITEM_INFO.get(item, {})
	if info.has("use"):
		var u: Dictionary = info["use"]
		if u.has("hp") and player.hp >= player.max_hp and not u.has("mana"):
			return false
		if u.has("mana") and player.mana >= player.max_mana and not u.has("hp"):
			return false
		player.hp = mini(player.hp + int(u.get("hp", 0)), player.max_hp)
		player.mana = minf(player.mana + float(u.get("mana", 0)), player.max_mana)
		player.slot_count[slot] -= 1
		if player.slot_count[slot] <= 0:
			player.slot_item[slot] = Defs.Item.NONE
			player.slot_count[slot] = 0
		player.inventory_changed.emit()
		player.stats_changed.emit()
		return true
	if item == Defs.Item.CAMA:
		if player.dungeon_id != "":
			return false # não dá para morar na masmorra
		var t := Vector2i(player.grid_pos.round())
		player.home_tile = t
		Game.world_state["beds"] = Game.world_state.get("beds", {})
		Game.world_state["beds"][player.peer_id] = t
		return true
	return false


## Abre um baú da masmorra (uma vez por "rodada": volta quando o chefe renasce).
func _open_chest(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var d := Game.dungeons.by_id(str(cmd.get("id", "")))
	var index := int(cmd.get("index", -1))
	if player == null or d.is_empty() or player.dungeon_id != d["id"]:
		return false
	var lay := DungeonLayouts.get_layout(d["theme"])
	if index < 0 or index >= lay.chests.size():
		return false
	var pos := Vector2(DungeonSites.to_world(d, lay.chests[index]))
	if player.grid_pos.distance_to(pos) > 2.2:
		return false
	if DungeonState.chest_opened(d["id"], index):
		return false
	DungeonState.mark_chest(d["id"], index)
	Drops.spawn(pos + Vector2(0.8, 0.8), Loot.chest(d["level"], d["theme"], hash([Game.world_seed, d["id"], index, Game.play_time])))
	return true


## Nível do jogador para poder entrar numa masmorra (XP libera as áreas).
static func required_level(d: Dictionary) -> int:
	return 1 + (int(d["level"]) - 1) * 2


const STATION_REACH := 3.5 ## distância da bancada/baú para usar


## Construção de um tipo perto do jogador (a mais perto), ou null.
func _near_building(player: PlayerState, type: int, reach := STATION_REACH) -> Building:
	var best: Building = null
	var best_d := reach
	for b: Building in Game.sim.buildings.values():
		if b.type == type:
			var d: float = player.grid_pos.distance_to(b.grid_center()) - b.size * 0.5
			if d <= best_d:
				best_d = d
				best = b
	return best


## Quanto o jogador tem de um item (mochila + acampamento).
static func available(player: PlayerState, item: int) -> int:
	return player.count_of(item) + Game.sim.storage.get(item, 0)


static func can_craft(player: PlayerState, recipe: Dictionary) -> bool:
	if not Defs.has_tech(recipe.get("tech", "")):
		return false
	if Game.creative:
		return true
	for item in recipe["cost"]:
		if available(player, item) < recipe["cost"][item]:
			return false
	return true


## Bancada: gasta da mochila primeiro, o resto do acampamento.
func _craft(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var i := int(cmd.get("recipe", -1))
	if player == null or i < 0 or i >= Defs.RECIPES.size():
		return false
	if _near_building(player, Defs.Building.BANCADA) == null:
		return false
	var r: Dictionary = Defs.RECIPES[i]
	if not can_craft(player, r):
		return false
	# Precisa caber na mochila.
	if not player.can_add(r["out"]):
		return false
	if not Game.creative:
		for item in r["cost"]:
			var need: int = r["cost"][item]
			var from_bag := mini(need, player.count_of(item))
			if from_bag > 0:
				player.remove_item(item, from_bag)
			if need - from_bag > 0:
				Game.sim.storage[item] -= need - from_bag
		Game.sim.storage_changed.emit()
	var left := player.add_item(r["out"], r["n"])
	if left > 0:
		Drops.spawn(player.grid_pos, {r["out"]: left})
	return true


func _take_chest(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var b := Game.sim.building_at(cmd.get("tile", Vector2i.ZERO)) if Game.sim else null
	if player == null or not (b is StorageChest):
		return false
	if player.grid_pos.distance_to(b.grid_center()) > STATION_REACH:
		return false
	var took := false
	for item in b.items.keys():
		var left := player.add_item(item, b.items[item])
		if left < b.items[item]:
			took = true
		if left == 0:
			b.items.erase(item)
		else:
			b.items[item] = left
	return took


## Baú perto do jogador nesse tile, ou null.
func _chest_for(cmd: Dictionary, player: PlayerState) -> StorageChest:
	var b := Game.sim.building_at(cmd.get("tile", Vector2i.ZERO)) if Game.sim else null
	if player == null or not (b is StorageChest):
		return null
	if player.grid_pos.distance_to(b.grid_center()) > STATION_REACH:
		return null
	return b


## Guarda o espaço "slot" da mochila (a pilha toda, o que couber) no baú.
func _chest_put(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var chest := _chest_for(cmd, player)
	var slot := int(cmd.get("slot", -1))
	if chest == null or slot < 0 or slot >= PlayerState.INV_SIZE:
		return false
	var item := player.slot_item[slot]
	if item == Defs.Item.NONE:
		return false
	var n := chest.put(item, player.slot_count[slot])
	if n <= 0:
		return false
	player.slot_count[slot] -= n
	if player.slot_count[slot] <= 0:
		player.slot_item[slot] = Defs.Item.NONE
		player.slot_count[slot] = 0
	player.inventory_changed.emit()
	return true


## Pega do baú todos os itens de um tipo (o que couber na mochila).
func _chest_take(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var chest := _chest_for(cmd, player)
	var item := int(cmd.get("item", Defs.Item.NONE))
	if chest == null or not chest.items.has(item):
		return false
	var have: int = chest.items[item]
	var left := player.add_item(item, have)
	if left == have:
		return false
	if left == 0:
		chest.items.erase(item)
	else:
		chest.items[item] = left
	return true


## Montadora: escolhe a receita (-1 = parar).
func _set_recipe(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var b := Game.sim.building_at(cmd.get("tile", Vector2i.ZERO)) if Game.sim else null
	if player == null or not (b is Assembler):
		return false
	if player.grid_pos.distance_to(b.grid_center()) > STATION_REACH + 1.0:
		return false
	var i := int(cmd.get("recipe", -1))
	if i < -1 or i >= Defs.RECIPES.size():
		return false
	b.set_recipe(i)
	return true


func _set_filter(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var b := Game.sim.building_at(cmd.get("tile", Vector2i.ZERO)) if Game.sim else null
	if player == null or not (b is ItemFilter):
		return false
	if not _in_build_reach(player, b.grid_center()): # alcance de construir (colar uma cópia também escolhe o item)
		return false
	b.filter = int(cmd.get("item", Defs.Item.NONE))
	return true


## Pesquisa: gasta do acampamento. Precisa das anteriores.
func _research(cmd: Dictionary) -> bool:
	var tech := str(cmd.get("tech", ""))
	if not Defs.TECHS.has(tech):
		return false
	var done: Dictionary = Game.world_state.get("research", {})
	if done.has(tech):
		return false
	for need in Defs.TECHS[tech]["needs"]:
		if not done.has(need) and not Game.creative:
			return false
	if not Game.sim.take_items(Defs.TECHS[tech]["cost"]):
		return false
	done[tech] = true
	Game.world_state["research"] = done
	return true


## Relicário de ruína: abre uma vez (fica aberto no mapa) e solta tesouro
## que melhora com a distância do acampamento.
func _open_relic(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var tile: Vector2i = cmd.get("tile", Vector2i.ZERO)
	if player == null or Game.chunks == null:
		return false
	if Game.chunks.get_feature(tile) != Defs.Feature.RELICARIO:
		return false
	if player.grid_pos.distance_to(Vector2(tile)) > STATION_REACH:
		return false
	Game.set_tile_change(tile, Game.chunks.get_ground(tile), Game.chunks.get_ore(tile), Defs.Feature.RELICARIO_ABERTO)
	var lvl := clampi(1 + int(Vector2(tile).length() / 220.0), 1, 6)
	var loot := Loot.chest(lvl + 1, 0, hash([Game.world_seed, tile]))
	loot[Defs.Item.ESSENCIA] = loot.get(Defs.Item.ESSENCIA, 0) + 5
	Drops.spawn(Vector2(tile) + Vector2(1, 1), loot)
	return true


## Mascate: troca do dia (custo da mochila + acampamento, como a bancada).
func _trade(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var i := int(cmd.get("index", -1))
	if player == null or not (i in Defs.trades_today()):
		return false
	if player.grid_pos.distance_to(Trader.spot()) > STATION_REACH + 1.0:
		return false
	var r: Dictionary = Defs.TRADE_POOL[i]
	if not can_craft(player, r) or not player.can_add(r["out"]):
		return false
	if not Game.creative:
		for item in r["cost"]:
			var need: int = r["cost"][item]
			var from_bag := mini(need, player.count_of(item))
			if from_bag > 0:
				player.remove_item(item, from_bag)
			if need - from_bag > 0:
				Game.sim.storage[item] -= need - from_bag
		Game.sim.storage_changed.emit()
	var left := player.add_item(r["out"], r["n"])
	if left > 0:
		Drops.spawn(player.grid_pos, {r["out"]: left})
	return true


## Pedra de teleporte -> outra pedra de teleporte.
func _teleport(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	if player == null or Game.sim == null or player.dungeon_id != "":
		return false
	var a := Game.sim.building_at(cmd.get("from", Vector2i.ZERO))
	var b := Game.sim.building_at(cmd.get("to", Vector2i.ZERO))
	if a == null or b == null or a == b or a.type != Defs.Building.TELEPORTE or b.type != Defs.Building.TELEPORTE:
		return false
	if player.grid_pos.distance_to(a.grid_center()) > STATION_REACH:
		return false
	player.grid_pos = b.grid_center() + Vector2(1.6, 1.6)
	player.height_level = 0
	return true


# --- Coleta (árvores, rochas) e ferramentas -----------------------------------

const PICK_NAMES := {1: "uma picareta", 2: "uma picareta de ferro", 3: "uma picareta de aço", 4: "uma picareta viva"}


## Item que o jogador diz ter na mão (confere se ele tem mesmo).
static func _held(cmd: Dictionary, player: PlayerState) -> int:
	var held := int(cmd.get("held", player.slot_item[player.selected_slot]))
	# A mochila dos amigos fica no PC deles (o host não a conhece): confia neles.
	if player == Game.local_player() and held != Defs.Item.NONE and player.count_of(held) <= 0:
		return Defs.Item.NONE
	return held


## O que dá para fazer neste tile com o item na mão:
##   {} = nada; {"kind": "ore"/"feature", "ok": bool, "time": s, "why": texto}
static func work_target(tile: Vector2i, held: int) -> Dictionary:
	if Game.chunks == null:
		return {}
	var tier := Defs.pick_tier(held)
	var speed: float = float(Defs.ITEM_INFO[held].get("speed", 1.0)) if tier > 0 else 1.0
	var ore := Game.chunks.get_ore(tile)
	if ore > Defs.Ore.NONE:
		var oi: Dictionary = Defs.ORE_INFO[ore]
		var need := int(oi.get("tier", 1))
		if tier < need and not Game.creative:
			return {"kind": "ore", "ok": false, "why": "Precisa de %s na mão" % PICK_NAMES.get(need, "uma picareta melhor")}
		return {"kind": "ore", "ok": true, "time": float(oi["hardness"]) / speed}
	var f := Game.chunks.get_feature(tile)
	if Defs.HARVEST.has(f) and Game.chunks.get_biome(tile) != Defs.Biome.MASMORRA:
		var h: Dictionary = Defs.HARVEST[f]
		if not Defs.tool_ok(held, h["tool"]) and not Game.creative:
			return {"kind": "feature", "ok": false, "why": "Precisa de %s na mão" % ("um machado" if h["tool"] == "machado" else "uma picareta")}
		var sp := speed if h["tool"] == "picareta" else 1.0
		return {"kind": "feature", "ok": true, "time": float(h["time"]) / sp}
	return {}


func _harvest(cmd: Dictionary, peer_id: int) -> bool:
	var player: PlayerState = Game.players.get(peer_id)
	var tile: Vector2i = cmd.get("tile", Vector2i.ZERO)
	if player == null or Game.chunks == null:
		return false
	if player.grid_pos.distance_to(Vector2(tile)) > MINE_REACH + 0.5:
		return false
	var work := work_target(tile, _held(cmd, player))
	if work.get("kind", "") != "feature" or not work["ok"]:
		return false
	var h: Dictionary = Defs.HARVEST[Game.chunks.get_feature(tile)]
	if not player.can_add(h["item"]):
		return false
	var now := Time.get_ticks_msec()
	if now - _last_mine_ms.get(peer_id, -100000) < int(float(work["time"]) * 1000.0 * MINE_TIME_TOLERANCE):
		return false
	_last_mine_ms[peer_id] = now
	player.add_item(h["item"], int(h["n"]))
	Game.set_tile_change(tile, Game.chunks.get_ground(tile), Game.chunks.get_ore(tile), Defs.Feature.NONE)
	return true


## Melhora o acampamento: gasta do estoque, sobe o nível (mais estoque e vida).
func _upgrade_core(_cmd: Dictionary, _peer_id: int) -> bool:
	if Game.sim == null:
		return false
	var lvl := Defs.core_level()
	if lvl >= Defs.CORE_LEVELS.size():
		return false
	var cost: Dictionary = Defs.CORE_LEVELS[lvl]["cost"]
	if not Game.sim.take_items(cost):
		return false
	Game.world_state["core_level"] = lvl + 1
	Game.world_state["core_hp"] = Defs.core_max_hp()
	Game.sim.storage_changed.emit()
	return true
