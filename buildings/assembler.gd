class_name Assembler
extends Building
## Montadora 2x2: faz SOZINHA uma receita da bancada (escolhida com E).
##  - ingredientes: só os que CHEGAM nela (esteira ou braço);
##  - pronto: sai por esteira encostada, ou direto numa máquina encostada que
##    aceite (torre recebe munição). Uma esteira até o acampamento guarda lá.
##    Sem saída, fica guardado nela (até OUT_MAX) e ela para.
## Com energia de gerador, 60% mais rápida. Receita que precisa de pesquisa
## só funciona depois de pesquisada.

const CRAFT_TICKS := 100 ## 5 s por receita (20 ticks/s)
const OUT_MAX := 40

var recipe := -1 ## índice em Defs.RECIPES (-1 = nenhuma)
var input := {} ## Defs.Item -> quantidade guardada para a receita
var out := {} ## prontos esperando sair
var progress := 0.0
var crafting := false
var _pairs: Array = []


func _init() -> void:
	type = Defs.Building.MONTADORA
	size = 2


func is_working() -> bool:
	return crafting


func recipe_info() -> Dictionary:
	return Defs.RECIPES[recipe] if recipe >= 0 and recipe < Defs.RECIPES.size() else {}


func set_recipe(i: int) -> void:
	if i == recipe:
		return
	recipe = i
	crafting = false
	progress = 0.0
	# o que sobrou da receita antiga volta para o acampamento
	if Game.sim:
		for item in input:
			Game.sim.store(item, input[item])
	input.clear()


func _total(d: Dictionary) -> int:
	var n := 0
	for k in d:
		n += d[k]
	return n


## Aceita só ingredientes da receita (até 2 receitas de folga).
func accept_item(_sim: Simulation, item: int, _from_tile: Vector2i) -> bool:
	var r := recipe_info()
	if r.is_empty() or not r["cost"].has(item):
		return false
	if input.get(item, 0) >= r["cost"][item] * 2:
		return false
	input[item] = input.get(item, 0) + 1
	return true


func _has_all(cost: Dictionary) -> bool:
	for item in cost:
		if input.get(item, 0) < cost[item]:
			return false
	return true


func tick(sim: Simulation) -> void:
	if _pairs.is_empty():
		_pairs = neighbors()
	var r := recipe_info()
	if not r.is_empty() and Defs.has_tech(r.get("tech", "")):
		if not crafting and _total(out) < OUT_MAX:
			if _has_all(r["cost"]):
				for item in r["cost"]:
					input[item] -= r["cost"][item]
					if input[item] <= 0:
						input.erase(item)
				crafting = true
				progress = 0.0
		if crafting:
			progress += 1.6 if is_powered(sim) else 1.0
			if progress >= CRAFT_TICKS:
				crafting = false
				out[r["out"]] = out.get(r["out"], 0) + int(r["n"])
	# Entrega: esteira ou máquina encostada.
	for item in out.keys():
		if out[item] <= 0:
			out.erase(item)
			continue
		if push_out(sim, item, _pairs):
			out[item] -= 1
		break


func take_item(_sim: Simulation) -> int:
	for item in out:
		if out[item] > 0:
			out[item] -= 1
			return item
	return Defs.Item.NONE


func save_data() -> Dictionary:
	return {"recipe": recipe, "input": input, "out": out, "progress": progress, "crafting": crafting}


func load_data(d: Dictionary) -> void:
	recipe = int(d.get("recipe", -1))
	input = d.get("input", {})
	out = d.get("out", {})
	progress = d.get("progress", 0.0)
	crafting = d.get("crafting", false)


## Ingredientes que ainda faltam para a próxima receita (para a dica na tela).
func missing() -> Array:
	var r := recipe_info()
	var list := []
	if r.is_empty():
		return list
	for item in r["cost"]:
		if input.get(item, 0) < r["cost"][item]:
			list.append(item)
	return list
