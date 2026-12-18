class_name ItemFilter
extends Building
## Filtro 1x1: o item escolhido (filter) segue em frente; os outros saem
## pelos lados (revezando). Sem filtro escolhido, tudo segue em frente.

var filter := Defs.Item.NONE
var held := Defs.Item.NONE
var _turn := 0


func _init() -> void:
	type = Defs.Building.FILTRO
	size = 1


func accept_item(_sim: Simulation, item: int, from_tile: Vector2i) -> bool:
	if held != Defs.Item.NONE or from_tile == origin + Defs.DIRS[rot]:
		return false
	held = item
	return true


func tick(sim: Simulation) -> void:
	if held == Defs.Item.NONE:
		return
	var outs: Array = [rot] if (filter == Defs.Item.NONE or held == filter) else [(rot + 1) % 4, (rot + 3) % 4]
	for k in outs.size():
		var d: int = outs[(_turn + k) % outs.size()]
		var b := sim.building_at(origin + Defs.DIRS[d])
		if b and b.accept_item(sim, held, origin):
			held = Defs.Item.NONE
			_turn = (_turn + k + 1) % maxi(outs.size(), 1)
			return


func save_data() -> Dictionary:
	return {"filter": filter, "held": held}


func load_data(d: Dictionary) -> void:
	filter = d.get("filter", Defs.Item.NONE)
	held = d.get("held", Defs.Item.NONE)
