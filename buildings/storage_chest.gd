class_name StorageChest
extends Building
## Baú 1x1: guarda até CAP itens (que chegam por esteira ou braço) e solta um
## por tick na frente (seta), se houver algo lá que aceite.
## Perto, com E, o jogador pega tudo (comando "take_chest").

const CAP := 200

var items := {} ## Defs.Item -> quantidade


func _init() -> void:
	type = Defs.Building.BAU
	size = 1


func total() -> int:
	var n := 0
	for k in items:
		n += items[k]
	return n


func accept_item(_sim: Simulation, item: int, from_tile: Vector2i) -> bool:
	if from_tile == origin + Defs.DIRS[rot] or total() >= CAP:
		return false
	items[item] = items.get(item, 0) + 1
	return true


func tick(sim: Simulation) -> void:
	if items.is_empty():
		return
	var b := sim.building_at(origin + Defs.DIRS[rot])
	if b == null or b is StorageChest:
		return
	for item in items:
		if b.accept_item(sim, item, origin):
			_take(item)
			return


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
