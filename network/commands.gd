class_name Commands
extends RefCounted
## Comandos que os jogadores enviam. Um comando é um Dictionary pequeno e
## serializável (vai direto por RPC na Etapa 6), por exemplo:
##   {"t": "mine", "tile": Vector2i(7, -5)}
## O jogador NUNCA altera o mundo direto: ele cria um comando e entrega para
## Game.submit_command(). Hoje isso aplica na hora; na Etapa 6, o cliente
## manda o comando para o host, que valida, aplica e avisa todo mundo.

const MINE := "mine" ## tirar 1 item de uma jazida (mineração manual)


static func mine(tile: Vector2i, held := 0) -> Dictionary:
	return {"t": MINE, "tile": tile, "held": held}

const HARVEST := "harvest" ## quebrar árvore/rocha (dá madeira/pedra)
static func harvest(tile: Vector2i, held := 0) -> Dictionary:
	return {"t": HARVEST, "tile": tile, "held": held}

const UPGRADE_CORE := "upgrade_core" ## melhorar o acampamento (mais estoque e vida)
static func upgrade_core() -> Dictionary:
	return {"t": UPGRADE_CORE}

const MOVE_SLOT := "move_slot" ## arrastar item de um slot do inventário para outro


## from/to: índices de slot (0..31 inventário, 100+ equipamento; ver PlayerState).
static func move_slot(from: int, to: int) -> Dictionary:
	return {"t": MOVE_SLOT, "from": from, "to": to}

const BUILD := "build" ## construir (custo sai do núcleo)
const REMOVE := "remove" ## desmontar (devolve o custo ao núcleo)
const ROTATE := "rotate" ## girar uma esteira já construída
const DEPOSIT := "deposit" ## guardar os itens do inventário no núcleo mais perto


## tile = origem (canto de menor x/y) da construção; rot = 0..3 (Defs.DIRS).
static func build(type: int, tile: Vector2i, rot: int) -> Dictionary:
	return {"t": BUILD, "type": type, "tile": tile, "rot": rot}


static func remove(tile: Vector2i) -> Dictionary:
	return {"t": REMOVE, "tile": tile}


static func rotate(tile: Vector2i, rot: int) -> Dictionary:
	return {"t": ROTATE, "tile": tile, "rot": rot}


static func deposit() -> Dictionary:
	return {"t": DEPOSIT}

const ENTER_DUNGEON := "enter_dungeon" ## descer pela entrada de masmorra mais perto
const LEAVE_DUNGEON := "leave_dungeon" ## subir pela escada (ou portal) da masmorra


static func enter_dungeon(id: String) -> Dictionary:
	return {"t": ENTER_DUNGEON, "id": id}


static func leave_dungeon() -> Dictionary:
	return {"t": LEAVE_DUNGEON}

const PICKUP := "pickup" ## pegar itens do chão (Drops)
const USE_ITEM := "use_item" ## usar o item da mão (poção, saco de dormir)
const OPEN_CHEST := "open_chest" ## abrir um baú de masmorra


static func pickup(id: int) -> Dictionary:
	return {"t": PICKUP, "id": id}


static func use_item(slot: int) -> Dictionary:
	return {"t": USE_ITEM, "slot": slot}


static func open_chest(dungeon_id: String, index: int) -> Dictionary:
	return {"t": OPEN_CHEST, "id": dungeon_id, "index": index}

const CRAFT := "craft" ## fazer uma receita da bancada
const TAKE_CHEST := "take_chest" ## pegar tudo de um baú construído
const CHEST_PUT := "chest_put" ## guardar um espaço da mochila no baú
const CHEST_TAKE := "chest_take" ## pegar um tipo de item do baú
const SET_RECIPE := "set_recipe" ## escolher a receita de uma montadora
const SET_FILTER := "set_filter" ## escolher o item de um filtro
const RESEARCH := "research" ## pesquisar uma tecnologia


static func craft(recipe: int) -> Dictionary:
	return {"t": CRAFT, "recipe": recipe}


static func take_chest(tile: Vector2i) -> Dictionary:
	return {"t": TAKE_CHEST, "tile": tile}


static func set_recipe(tile: Vector2i, recipe: int) -> Dictionary:
	return {"t": SET_RECIPE, "tile": tile, "recipe": recipe}


static func chest_put(tile: Vector2i, slot: int) -> Dictionary:
	return {"t": CHEST_PUT, "tile": tile, "slot": slot}


static func chest_take(tile: Vector2i, item: int) -> Dictionary:
	return {"t": CHEST_TAKE, "tile": tile, "item": item}


static func set_filter(tile: Vector2i, item: int) -> Dictionary:
	return {"t": SET_FILTER, "tile": tile, "item": item}


static func research(tech: String) -> Dictionary:
	return {"t": RESEARCH, "tech": tech}

const OPEN_RELIC := "open_relic" ## abrir o relicário de uma ruína
const TRADE := "trade" ## trocar com o mascate
const TELEPORT := "teleport" ## viajar entre pedras de teleporte


static func open_relic(tile: Vector2i) -> Dictionary:
	return {"t": OPEN_RELIC, "tile": tile}


static func trade(index: int) -> Dictionary:
	return {"t": TRADE, "index": index}


static func teleport(from_tile: Vector2i, to_tile: Vector2i) -> Dictionary:
	return {"t": TELEPORT, "from": from_tile, "to": to_tile}
