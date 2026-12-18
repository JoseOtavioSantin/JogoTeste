class_name Generator
extends Building
## Gerador a carvão 2x2: cada carvão queima BURN_TICKS; enquanto queima, dá
## energia num raio RADIUS (brocas e fornalhas 60% mais rápidas).

const RADIUS := 10.0
const BURN_TICKS := 400 ## 20 s por carvão
const FUEL_MAX := 20

var fuel := 0
var burn := 0


func _init() -> void:
	type = Defs.Building.GERADOR
	size = 2


func is_working() -> bool:
	return burn > 0


func accept_item(_sim: Simulation, item: int, _from_tile: Vector2i) -> bool:
	if item == Defs.Item.CARVAO and fuel < FUEL_MAX:
		fuel += 1
		return true
	return false


func tick(_sim: Simulation) -> void:
	if burn > 0:
		burn -= 1
	elif fuel > 0:
		fuel -= 1
		burn = BURN_TICKS


func save_data() -> Dictionary:
	return {"fuel": fuel, "burn": burn}


func load_data(d: Dictionary) -> void:
	fuel = d.get("fuel", 0)
	burn = d.get("burn", 0)
