class_name Inserter
extends Building
## Braço mecânico 1x1: a cada SWING_TICKS pega um item da construção de trás
## e entrega na da frente (seta). Segura o item enquanto a frente não aceita.

const SWING_TICKS := 12

var held := Defs.Item.NONE
var _t := 0


func _init() -> void:
	type = Defs.Building.BRACO
	size = 1


## 0..1 do movimento do braço (para o desenho).
func swing() -> float:
	return float(_t) / SWING_TICKS


func tick(sim: Simulation) -> void:
	if _t > 0:
		_t -= 1
		return
	if held == Defs.Item.NONE:
		var back := sim.building_at(origin - Defs.DIRS[rot])
		if back:
			held = back.take_item(sim)
			if held != Defs.Item.NONE:
				_t = SWING_TICKS
		return
	var front := sim.building_at(origin + Defs.DIRS[rot])
	if front and front.accept_item(sim, held, origin):
		held = Defs.Item.NONE
		_t = SWING_TICKS


func save_data() -> Dictionary:
	return {"held": held}


func load_data(d: Dictionary) -> void:
	held = d.get("held", Defs.Item.NONE)
