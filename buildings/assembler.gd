class_name Assembler
extends Building
## Montadora 2x2: faz SOZINHA uma receita da bancada (escolhida com E).
##  - ingredientes: chegam por esteira/braço OU são puxados do acampamento
##    (o que faltar);
##  - pronto: sai por esteira encostada (ou direto numa torre encostada);
##    sem ninguém para receber, vai para o estoque do acampamento.
## Com energia de gerador, 60% mais rápida. Receita que precisa de pesquisa
## só funciona depois de pesquisada.

const CRAFT_TICKS := 100 ## 5 s por receita (20 ticks/s)
const OUT_MAX := 40
const PULL_EVERY := 10 ## ticks entre tentativas de puxar do acampamento

var recipe := -1 ## índice em Defs.RECIPES (-1 = nenhuma)
var input := {} ## Defs.Item -> quantidade guardada para a receita
var out := {} ## prontos esperando sair
var progress := 0.0
var crafting := false
var _pairs: Array = []
var _pull_t := 0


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
			_pull_t -= 1
			if _pull_t <= 0 and not _has_all(r["cost"]):
				_pull_t = PULL_EVERY
				_pull_from_base(sim, r["cost"])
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
	# Entrega: esteira/torre encostada; sem ninguém, vai para o acampamento.
	for item in out.keys():
		if out[item] <= 0:
			out.erase(item)
			continue
		if push_out(sim, item, _pairs):
			out[item] -= 1
		elif sim.store(item, 1) == 1:
			out[item] -= 1
		break


## Puxa do acampamento o que falta para uma receita.
func _pull_from_base(sim: Simulation, cost: Dictionary) -> void:
	var moved := false
	for item in cost:
		var need: int = cost[item] - input.get(item, 0)
		var have: int = sim.storage.get(item, 0)
		var n := mini(need, have)
		if n > 0:
			sim.storage[item] -= n
			input[item] = input.get(item, 0) + n
			moved = true
	if moved:
		sim.storage_changed.emit()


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
