extends RefCounted
## Máquinas: fornalha derrete, divisor reparte, filtro separa, túnel passa,
## braço move, gerador dá energia, pesquisa libera, bancada faz.


func _sim(t):
	t.game.start_world(55)
	var S = load("res://simulation/simulation.gd")
	return t.game.sim


func _run(sim, ticks: int) -> void:
	for i in ticks:
		sim.tick()


func _place(sim, type: int, at: Vector2i, rot := 0):
	# sem checar terreno (o teste não carrega o mapa); longe do acampamento
	var b = sim.place(type, at + Vector2i(100, 100), rot)
	if b is StorageChest:
		b.accept_all = true # o baú de verdade não recebe de esteira; aqui serve de destino
	return b


func test_fornalha_faz_barras(t) -> void:
	var defs: Node = t.defs
	var sim = _sim(t)
	var f = _place(sim, defs.Building.FORNALHA, Vector2i(0, 0))
	var chest = _place(sim, defs.Building.BAU, Vector2i(2, 0), 0) # encostado: recebe as barras
	for i in 5:
		f.accept_item(sim, defs.Item.MINERIO_FERRO, Vector2i(99, 100))
		f.accept_item(sim, defs.Item.CARVAO, Vector2i(99, 100))
	_run(sim, 60 * 5 + 20)
	t.check(chest.items.get(defs.Item.BARRA_FERRO, 0) == 5, "esperava 5 barras no baú, tem %s" % chest.items)


func test_divisor_reparte(t) -> void:
	var defs: Node = t.defs
	var sim = _sim(t)
	var sp = _place(sim, defs.Building.DIVISOR, Vector2i(0, 0), 0)
	var a = _place(sim, defs.Building.BAU, Vector2i(1, 0), 0)
	var b = _place(sim, defs.Building.BAU, Vector2i(0, 1), 1)
	var c = _place(sim, defs.Building.BAU, Vector2i(0, -1), 3)
	for i in 9:
		t.check(sp.accept_item(sim, defs.Item.CARVAO, Vector2i(99, 100)), "divisor recusou")
		_run(sim, 1)
	t.check(a.total() == 3 and b.total() == 3 and c.total() == 3, "não repartiu igual: %d %d %d" % [a.total(), b.total(), c.total()])


func test_filtro_e_braco_e_tunel(t) -> void:
	var defs: Node = t.defs
	var sim = _sim(t)
	var fl = _place(sim, defs.Building.FILTRO, Vector2i(0, 0), 0)
	fl.filter = defs.Item.CARVAO
	var front = _place(sim, defs.Building.BAU, Vector2i(1, 0), 0)
	var side = _place(sim, defs.Building.BAU, Vector2i(0, 1), 1)
	fl.accept_item(sim, defs.Item.CARVAO, Vector2i(99, 100))
	_run(sim, 1)
	fl.accept_item(sim, defs.Item.MINERIO_FERRO, Vector2i(99, 100))
	_run(sim, 1)
	t.check(front.items.get(defs.Item.CARVAO, 0) == 1, "carvão não seguiu em frente")
	t.check(side.items.get(defs.Item.MINERIO_FERRO, 0) == 1, "ferro não saiu pelo lado")
	# Braço: do baú da frente (1,0) para um baú em (3,0).
	var arm = _place(sim, defs.Building.BRACO, Vector2i(2, 0), 0)
	var dst = _place(sim, defs.Building.BAU, Vector2i(3, 0), 0)
	_run(sim, 40)
	t.check(dst.items.get(defs.Item.CARVAO, 0) == 1, "braço não moveu o item")
	# Túnel: entrada (10,0) -> saída (14,0) -> baú (15,0).
	var tin = _place(sim, defs.Building.TUNEL, Vector2i(10, 0), 0)
	_place(sim, defs.Building.TUNEL, Vector2i(14, 0), 0)
	var end = _place(sim, defs.Building.BAU, Vector2i(15, 0), 0)
	t.check(tin.accept_item(sim, defs.Item.OSSO, Vector2i(109, 100)), "túnel recusou")
	_run(sim, 40)
	t.check(end.items.get(defs.Item.OSSO, 0) == 1, "item não atravessou o túnel")


func test_gerador_energia(t) -> void:
	var defs: Node = t.defs
	var sim = _sim(t)
	var g = _place(sim, defs.Building.GERADOR, Vector2i(0, 0))
	g.accept_item(sim, defs.Item.CARVAO, Vector2i(99, 100))
	_run(sim, 25)
	t.check(sim.is_powered(Vector2(105, 105)), "sem energia perto do gerador")
	t.check(not sim.is_powered(Vector2(140, 140)), "energia longe demais")


func test_pesquisa_e_bancada(t) -> void:
	var defs: Node = t.defs
	var game: Node = t.game
	var C = load("res://network/commands.gd")
	game.start_world(56)
	var st = game.get_or_create_player(1)
	t.check(not defs.has_tech("fundicao"), "começou pesquisado")
	game.sim.store(defs.Item.MINERIO_FERRO, 40)
	game.sim.store(defs.Item.CARVAO, 20)
	t.check(game.submit_command(C.research("fundicao")), "pesquisa falhou")
	t.check(defs.has_tech("fundicao") and defs.building_unlocked(defs.Building.FORNALHA), "fornalha não liberou")
	t.check(not game.submit_command(C.research("automacao")), "pulou a ordem da pesquisa")
	# Bancada perto do jogador.
	game.sim.place(defs.Building.BANCADA, Vector2i(int(st.grid_pos.x) + 1, int(st.grid_pos.y)), 0)
	st.add_item(defs.Item.OSSO, 4)
	game.sim.storage[defs.Item.MINERIO_COBRE] = 10
	var cama := -1
	for i in defs.RECIPES.size():
		if defs.RECIPES[i]["out"] == defs.Item.CAMA:
			cama = i
	t.check(game.submit_command(C.craft(cama)), "bancada não fez")
	t.check(st.count_of(defs.Item.CAMA) == 1 and st.count_of(defs.Item.OSSO) == 0, "custo/produto errado")
	t.check(game.sim.storage.get(defs.Item.MINERIO_COBRE, 0) == 0, "não gastou do acampamento")


## Baú é depósito: guarda da mochila, devolve para a mochila, não pega da esteira.
func test_bau_deposito(t) -> void:
	var defs: Node = t.defs
	var game: Node = t.game
	game.start_world(56)
	var cmds = load("res://network/commands.gd")
	var st = game.get_or_create_player(1)
	var o := Vector2i(st.grid_pos.round()) + Vector2i(2, 0)
	var chest = game.sim.place(defs.Building.BAU, o, 0)
	t.check(chest != null, "não pôs o baú")
	if chest == null:
		return
	t.check(not chest.accept_item(game.sim, defs.Item.CARVAO, o + Vector2i(-1, 0)), "baú aceitou item de esteira")
	st.add_item(defs.Item.MINERIO_FERRO, 30)
	var slot := -1
	for i in st.slot_item.size():
		if st.slot_item[i] == defs.Item.MINERIO_FERRO:
			slot = i
	var before := 30
	t.check(game.submit_command(cmds.chest_put(o, slot)), "não guardou")
	t.check(chest.items.get(defs.Item.MINERIO_FERRO, 0) == 30, "baú não tem os 30 minérios: %s" % chest.items)
	t.check(st.slot_item[slot] == defs.Item.NONE, "o espaço da mochila não esvaziou")
	t.check(game.submit_command(cmds.chest_take(o, defs.Item.MINERIO_FERRO)), "não pegou")
	t.check(chest.items.is_empty(), "baú não esvaziou")
	var have := 0
	for i in st.slot_item.size():
		if st.slot_item[i] == defs.Item.MINERIO_FERRO:
			have += st.slot_count[i]
	t.check(have == before, "voltaram %d de %d" % [have, before])



## Montadora: só usa o que CHEGA nela (não mexe no acampamento) e entrega o
## pronto na máquina encostada (aqui, munição direto na torre).
func test_montadora_usa_o_que_chega(t) -> void:
	var defs: Node = t.defs
	var game: Node = t.game
	var sim = _sim(t)
	var old_research = game.world_state.get("research", null)
	game.world_state["research"] = {"defesa": true}
	var m = _place(sim, defs.Building.MONTADORA, Vector2i(0, 0))
	var tw = _place(sim, defs.Building.TORRE, Vector2i(2, 0))
	t.check(m != null and tw != null, "não pôs montadora/torre")
	if m == null or tw == null:
		return
	var idx := -1
	for i in defs.RECIPES.size():
		if defs.RECIPES[i]["out"] == defs.Item.MUNICAO:
			idx = i
	m.set_recipe(idx)
	sim.storage[defs.Item.BARRA_FERRO] = 50
	sim.storage[defs.Item.CARVAO] = 50
	sim.storage[defs.Item.MUNICAO] = 0
	_run(sim, 150)
	t.check(tw.ammo == 0, "montadora fez munição sem receber nada (%d)" % tw.ammo)
	t.check(sim.storage[defs.Item.BARRA_FERRO] == 50 and sim.storage[defs.Item.CARVAO] == 50, "montadora pegou do acampamento")
	t.check(m.missing().size() == 2, "dica de faltando errada: %s" % [m.missing()])
	# Agora chegam os ingredientes (como de uma esteira).
	t.check(m.accept_item(sim, defs.Item.BARRA_FERRO, Vector2i(-1, 0)), "não aceitou a barra")
	t.check(m.accept_item(sim, defs.Item.CARVAO, Vector2i(-1, 0)), "não aceitou o carvão")
	t.check(not m.accept_item(sim, defs.Item.OSSO, Vector2i(-1, 0)), "aceitou item fora da receita")
	_run(sim, 150)
	t.check(tw.ammo == 20, "a munição não foi para a torre encostada: %d" % tw.ammo)
	t.check(sim.storage.get(defs.Item.MUNICAO, 0) == 0, "munição foi parar no acampamento")
	if old_research == null:
		game.world_state.erase("research")
	else:
		game.world_state["research"] = old_research
