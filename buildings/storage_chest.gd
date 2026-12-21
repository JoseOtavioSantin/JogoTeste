class_name StorageChest
extends Building
## Baú 1x1: um DEPÓSITO. Perto, com E, abre a tela do baú (ChestPanel): clique
## num item da mochila para guardar, num item do baú para pegar.
## Não recebe nada de esteira (é só seu); um braço mecânico ainda consegue
## tirar itens dele, se você quiser levar o estoque para uma esteira.

const CAP := 1000 ## itens no total

var items := {} ## Defs.Item -> quantidade
## Só nos testes: o baú vira um "ralo" que recebe das máquinas (no jogo, não).
var accept_all := false


func _init() -> void:
	type = Defs.Building.BAU
	size = 1


func total() -> int:
	var n := 0
	for k in items:
		n += items[k]
	return n


## Esteiras não entregam no baú.
func accept_item(_sim: Simulation, item: int, _from_tile: Vector2i) -> bool:
	return accept_all and put(item, 1) == 1


## Guarda até n itens; devolve quantos couberam.
func put(item: int, n: int) -> int:
	var k := mini(n, CAP - total())
	if k <= 0 or item == Defs.Item.NONE:
		return 0
	items[item] = items.get(item, 0) + k
	return k


func take_item(_sim: Simulation) -> int:
	for item in items:
		_take(item)
		return item
	return Defs.Item.NONE


func _take(item: int) -> void:
	items[item] -= 1
	if items[item] <= 0:
		items.erase(item)


func save_data() -> Dictionary:
	return {"items": items}


func load_data(d: Dictionary) -> void:
	items = d.get("items", {})
