extends RefCounted
## Ataque à base: o medidor sobe, a leva nasce e marcha para o acampamento;
## quem chega rouba o estoque. Dia e noite giram.


func test_ataque_rouba_estoque(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(321)
	var main: Node = load("res://main.tscn").instantiate()
	t.root.add_child(main)
	await t.frames(60) # mundo em volta carregado (um chunk por quadro)
	var raids = main.get_node("Ataques")
	game.world_state["despertar"] = 100.0
	await t.frames(3)
	t.check(int(game.world_state.get("raids", 0)) == 1, "medidor cheio não lançou ataque")
	t.check(raids.level() < 5.0, "medidor não zerou")
	var raiders := 0
	for c in t.root.get_tree().get_nodes_in_group("creatures"):
		if c.raid:
			raiders += 1
	t.check(raiders >= 3, "poucos monstros na leva: %d" % raiders)
	# Um deles chega ao acampamento: rouba.
	game.sim.storage[defs.Item.MINERIO_FERRO] = 1000
	game.world_state["core_hp"] = 0.0 # vida do acampamento já acabou: rouba
	var core := Vector2(game.CORE_ORIGIN) + Vector2(2, 2)
	for c in t.root.get_tree().get_nodes_in_group("creatures"):
		if c.raid:
			c.grid_pos = core + Vector2(3, 0)
			break
	await t.frames(3)
	t.check(game.sim.storage[defs.Item.MINERIO_FERRO] < 1000, "não roubou nada")
	main.queue_free()
	await t.frames(2)


func test_dia_e_noite(t) -> void:
	var game: Node = t.game
	game.start_world(1)
	t.check(game.night_amount() == 0.0, "o mundo começou de noite")
	game.play_time = game.DAY_LENGTH * 0.7 # meia-noite
	t.check(game.night_amount() == 1.0, "meia-noite não está escura")
	t.check(game.day_number() == 2, "dia não virou: %d" % game.day_number())
