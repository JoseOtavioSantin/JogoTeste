extends RefCounted
## Coleta e ferramentas: picareta por nível de minério, machado corta árvore,
## estoque do acampamento com limite e melhoria, armas fortes por elemento.


func test_estoque_tem_limite_e_melhora(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(55)
	var sim = game.sim
	var cap: int = defs.core_cap()
	t.check(cap == 300, "limite do nível 1 deveria ser 300, é %d" % cap)
	sim.storage.clear()
	var fit: int = sim.store(defs.Item.CARVAO, 500)
	t.check(fit == 300 and sim.storage[defs.Item.CARVAO] == 300, "guardou além do limite: %d" % sim.storage.get(defs.Item.CARVAO, 0))
	t.check(sim.store(defs.Item.CARVAO, 1) == 0, "acampamento cheio aceitou mais")
	# Melhoria: paga do estoque e sobe o limite.
	sim.storage[defs.Item.MADEIRA] = 60
	sim.storage[defs.Item.PEDRA] = 60
	var cmds = load("res://network/commands.gd")
	t.check(game.submit_command(cmds.upgrade_core()), "não melhorou o acampamento")
	t.check(defs.core_level() == 2 and defs.core_cap() == 800, "nível/limite não subiram")
	t.check(sim.storage.get(defs.Item.MADEIRA, 0) == 0, "não cobrou a melhoria")
	t.check(not game.submit_command(cmds.upgrade_core()), "melhorou sem ter recursos")


func test_elementos(t) -> void:
	var defs: Node = t.defs
	t.check(defs.damage_vs(defs.Item.CAJADO_FOGO, "madeira") >= 1.5, "fogo não é forte contra madeira")
	t.check(defs.damage_vs(defs.Item.CAJADO_GELO, "fogo") >= 1.5, "gelo não é forte contra fogo")
	t.check(defs.damage_vs(defs.Item.ESPADA_SAGRADA, "osso") >= 1.5, "sagrado não é forte contra osso")
	t.check(defs.damage_vs(defs.Item.CLAVA, "pedra") >= 1.5, "impacto não é forte contra pedra")
	t.check(defs.damage_vs(defs.Item.CAJADO_FOGO, "fogo") < 1.0, "fogo não é fraco contra fogo")
	t.check(defs.damage_vs(defs.Item.ESPADA, "") == 1.0, "sem material mudou o dano")
	t.check(defs.strong_against(defs.Item.CAJADO_FOGO).has("madeira"), "dica do cajado de fogo sem madeira")


func test_picareta_e_machado(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(777)
	var main: Node = load("res://main.tscn").instantiate()
	t.root.add_child(main)
	await t.frames(60)
	var cp = load("res://simulation/command_processor.gd")
	var cmds = load("res://network/commands.gd")
	var p = game.local_player()
	t.check(p.count_of(defs.Item.PICARETA_1) == 1, "kit inicial sem picareta")
	var c := Vector2i(p.grid_pos.round())
	var tree := Vector2i(9999, 0)
	var ores := {}
	for y in range(-25, 26):
		for x in range(-25, 26):
			var tt := c + Vector2i(x, y)
			if game.chunks.get_feature(tt) == defs.Feature.ARVORE and Vector2(tt - c).length() < Vector2(tree - c).length():
				tree = tt
			var o: int = game.chunks.get_ore(tt)
			if o > 0 and not ores.has(o):
				ores[o] = tt
	t.check(tree.x != 9999, "nenhuma árvore perto do começo")
	t.check(not cp.work_target(tree, defs.Item.PICARETA_1)["ok"], "picareta cortou árvore")
	t.check(cp.work_target(tree, defs.Item.MACHADO)["ok"], "machado não corta árvore")
	p.grid_pos = Vector2(tree) + Vector2(1.0, 0.0)
	t.check(game.submit_command(cmds.harvest(tree, defs.Item.MACHADO)), "corte recusado")
	t.check(p.count_of(defs.Item.MADEIRA) >= 4, "não deu madeira")
	t.check(game.chunks.get_feature(tree) == defs.Feature.NONE, "a árvore não sumiu")
	for o in ores:
		var tile: Vector2i = ores[o]
		t.check(not cp.work_target(tile, defs.Item.NONE)["ok"], "minerou %s sem picareta" % defs.ore_name(o))
		var need: int = defs.ORE_INFO[o]["tier"]
		var pick: int = [0, defs.Item.PICARETA_1, defs.Item.PICARETA_2, defs.Item.PICARETA_3, defs.Item.PICARETA_4][need]
		t.check(cp.work_target(tile, pick)["ok"], "picareta nível %d não minera %s" % [need, defs.ore_name(o)])
	main.queue_free()
	await t.frames(2)
