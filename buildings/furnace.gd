class_name Furnace
extends Building
## Fornalha 2x2: recebe minério e carvão (esteira ou braço), derrete
## (Defs.SMELT) gastando 1 carvão por fornada e solta as barras em esteiras
## encostadas. Com energia de gerador, 60% mais rápida.

const INPUT_MAX := 20
const FUEL_MAX := 20
const OUT_MAX := 20

var input := {} ## Defs.Item -> quantidade esperando
var fuel := 0
var out := {} ## barras prontas
var current := Defs.Item.NONE ## minério derretendo agora
var progress := 0.0
var _pairs: Array = []


func _init() -> void:
	type = Defs.Building.FORNALHA
	size = 2


func is_working() -> bool:
	return current != Defs.Item.NONE


func _total(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += d[k]
	return n


func accept_item(_sim: Simulation, item: int, _from_tile: Vector2i) -> bool:
	if item == Defs.Item.CARVAO:
		if fuel < FUEL_MAX:
			fuel += 1
			return true
		return false
	if Defs.SMELT.has(item) and _total(input) < INPUT_MAX:
		input[item] = input.get(item, 0) + 1
		return true
	return false


func tick(sim: Simulation) -> void:
	if _pairs.is_empty():
		_pairs = neighbors()
	# Começa uma fornada.
	if current == Defs.Item.NONE and fuel > 0 and _total(out) < OUT_MAX:
		for item in Defs.SMELT:
			if input.get(item, 0) > 0:
				input[item] -= 1
				fuel -= 1
				current = item
				progress = 0.0
				break
	if current != Defs.Item.NONE:
		progress += 1.6 if is_powered(sim) else 1.0
		if progress >= Defs.SMELT[current]["ticks"]:
			var bar: int = Defs.SMELT[current]["out"]
			out[bar] = out.get(bar, 0) + 1
			current = Defs.Item.NONE
	# Entrega uma barra por tick.
	for bar in out:
		if out[bar] > 0 and push_out(sim, bar, _pairs):
			out[bar] -= 1
			break


func take_item(_sim: Simulation) -> int:
	for bar in out:
		if out[bar] > 0:
			out[bar] -= 1
			return bar
	return Defs.Item.NONE


func save_data() -> Dictionary:
	return {"input": input, "fuel": fuel, "out": out, "current": current, "progress": progress}


func load_data(d: Dictionary) -> void:
	input = d.get("input", {})
	fuel = d.get("fuel", 0)
	out = d.get("out", {})
	current = d.get("current", Defs.Item.NONE)
	progress = d.get("progress", 0.0)
