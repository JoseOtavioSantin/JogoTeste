class_name Splitter
extends Building
## Divisor 1x1: cada item que chega vai, revezando, para a frente, a
## esquerda e a direita (pula a saída que estiver travada).

var held := Defs.Item.NONE
var _turn := 0


func _init() -> void:
	type = Defs.Building.DIVISOR
	size = 1


func accept_item(_sim: Simulation, item: int, from_tile: Vector2i) -> bool:
	if held != Defs.Item.NONE or from_tile == origin + Defs.DIRS[rot]:
		return false
	held = item
	return true


func tick(sim: Simulation) -> void:
	if held == Defs.Item.NONE:
		return
	var outs := [rot, (rot + 1) % 4, (rot + 3) % 4]
	for k in 3:
		var d: int = outs[(_turn + k) % 3]
		var b := sim.building_at(origin + Defs.DIRS[d])
		if b and b.accept_item(sim, held, origin):
			held = Defs.Item.NONE
			_turn = (_turn + k + 1) % 3
			return


func save_data() -> Dictionary:
	return {"held": held, "turn": _turn}


func load_data(d: Dictionary) -> void:
	held = d.get("held", Defs.Item.NONE)
	_turn = d.get("turn", 0)
