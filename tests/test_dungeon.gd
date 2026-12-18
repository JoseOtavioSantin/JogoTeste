extends RefCounted
## Masmorra parte 2: monstros com nível, chefe que luta e morre, baú abre,
## itens no chão são pegos, morte deixa a sacola.


func _setup(t) -> Node:
	var game: Node = t.game
	game.start_world(777)
	var main: Node = load("res://main.tscn").instantiate()
	t.root.add_child(main)
	await t.frames(5)
	return main


func test_chefe_luta_e_derruba_tesouro(t) -> void:
	var game: Node = t.game
	var main: Node = await _setup(t)
	var st = game.local_player()
	var d: Dictionary = game.dungeons.nearest(st.grid_pos, 100000.0)
	t.check(not d.is_empty(), "nenhuma masmorra perto")
	if d.is_empty():
		main.queue_free()
		return
	game.creative = true # entra sem o nível mínimo
	st.grid_pos = Vector2(d["center"])
	t.check(game.submit_command(load("res://network/commands.gd").enter_dungeon(d["id"])), "não entrou")
	await t.frames(5)
	var DS = load("res://world/dungeon_state.gd")
	var Layouts = load("res://world/dungeon_layouts.gd")
	var Sites = load("res://world/dungeon_sites.gd")
	var lay = Layouts.get_layout(d["theme"])
	var boss = main.dungeon_view._boss
	t.check(boss != null and is_instance_valid(boss), "chefe não foi criado")
	if boss == null:
		main.queue_free()
		return
	# Chega perto: acorda.
	st.grid_pos = boss.grid_pos + Vector2(2, 0)
	main.player._update_position()
	await t.frames(10)
	t.check(boss.awake, "chefe não acordou")
	t.check(main.dungeon_view.active_boss() == boss, "barra do chefe não acha o chefe")
	# Leva golpes até morrer (com o jogador invencível no criativo não importa).
	var guard := 0
	while not boss.is_dead() and guard < 400:
		boss.take_hit(60, st.grid_pos, 0.0, st)
		st.hp = st.max_hp
		await t.frames(1)
		guard += 1
	t.check(boss.is_dead(), "chefe não morreu")
	t.check(DS.boss_dead(d["id"]), "morte do chefe não ficou anotada")
	var drops: Dictionary = game.world_state.get("drops", {})
	t.check(not drops.is_empty(), "chefe não deixou tesouro")
	# Pega o tesouro passando por cima.
	var id = drops.keys()[0]
	st.grid_pos = drops[id]["pos"]
	var before: int = _total(st)
	await t.frames(30)
	t.check(_total(st) > before, "tesouro não foi pego")
	# Baú.
	var chest_pos := Vector2(Sites.to_world(d, lay.chests[0]))
	st.grid_pos = chest_pos + Vector2(1, 0)
	t.check(game.submit_command(load("res://network/commands.gd").open_chest(d["id"], 0)), "baú não abriu")
	t.check(not game.submit_command(load("res://network/commands.gd").open_chest(d["id"], 0)), "baú abriu duas vezes")
	# Portal liberado.
	st.grid_pos = Vector2(Sites.to_world(d, lay.portal))
	t.check(game.submit_command(load("res://network/commands.gd").leave_dungeon()), "portal não levou para fora")
	t.check(st.dungeon_id == "", "continuou na masmorra")
	game.creative = false
	main.queue_free()
	await t.frames(2)


func test_morte_deixa_sacola(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	var main: Node = await _setup(t)
	var st = game.local_player()
	st.add_item(defs.Item.MINERIO_FERRO, 20)
	var at: Vector2 = st.grid_pos + Vector2(3, 3)
	st.grid_pos = at
	main.player.combat._invuln = 0.0
	main.player.combat.hurt(99999, at)
	t.check(st.count_of(defs.Item.MINERIO_FERRO) == 0, "item ficou na mochila")
	var bag := false
	for id in game.world_state.get("drops", {}):
		var dr: Dictionary = game.world_state["drops"][id]
		if dr["kind"] == "bag" and dr["items"].get(defs.Item.MINERIO_FERRO, 0) >= 20:
			bag = true
	t.check(bag, "sacola não ficou no chão")
	t.check(st.hp == st.max_hp, "não voltou com a vida cheia")
	main.queue_free()
	await t.frames(2)


func test_monstros_de_masmorra_tem_nivel(t) -> void:
	var defs: Node = t.defs
	var C = load("res://entities/creature.gd")
	var c = C.new()
	c.setup(defs.Creature.ESQUELETO, Vector2i.ZERO, 1, 4)
	t.check(c.max_hp > defs.CREATURE_INFO[defs.Creature.ESQUELETO]["hp"], "nível não aumentou a vida")
	t.check(c._dmg(10) > 10, "nível não aumentou o dano")
	c.free()


func _total(st) -> int:
	var n := 0
	for i in st.slot_count.size():
		n += st.slot_count[i]
	return n
