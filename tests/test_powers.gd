extends RefCounted
## Poderes das armas (tecla K): escolha de 3 por arma, save e cada poder
## realmente machucando um bicho.


func test_escolha_de_poderes(t) -> void:
	var defs: Node = t.defs
	var PS = load("res://entities/player_state.gd")
	var st = PS.new()
	var staff: int = defs.Item.CAJADO_FOGO
	var lo: Array = st.power_loadout(staff)
	t.check(lo == ["ataque", "especial", "meteoro"], "padrão do cajado errado: %s" % [lo])
	st.set_power(staff, 2, "chao_fogo")
	t.check(st.power_loadout(staff)[2] == "chao_fogo", "não trocou o 3º poder")
	# Pôr num espaço um poder que já está em outro: os dois trocam.
	st.set_power(staff, 0, "chao_fogo")
	lo = st.power_loadout(staff)
	t.check(lo[0] == "chao_fogo" and lo[2] == "ataque", "não trocou de lugar: %s" % [lo])
	# Vale para o cajado básico também (mesmo tipo).
	t.check(st.power_loadout(defs.Item.CAJADO)[0] == "chao_fogo", "escolha não vale para o mesmo tipo")
	# Poder de outra arma é recusado.
	st.set_power(staff, 1, "chuva_flechas")
	t.check(st.power_loadout(staff)[1] == "especial", "aceitou poder de outra arma")
	# Save.
	var st2 = PS.new()
	st2.load_data(st.save_data())
	t.check(st2.power_loadout(staff) == st.power_loadout(staff), "poderes não voltaram do save")
	# Números: cajado de fogo é mais forte que o básico; nomes de gelo.
	var m1: Dictionary = defs.power_info(defs.Item.CAJADO, "meteoro")
	var m2: Dictionary = defs.power_info(staff, "meteoro")
	t.check(m2["damage"] > m1["damage"], "nível da arma não aumentou o dano do poder")
	t.check(defs.power_info(defs.Item.CAJADO_GELO, "chao_fogo")["name"] == "Chão congelado", "nome de gelo errado")
	# Todo poder de toda arma tem nome, tipo e recarga.
	for base in defs.WEAPON_POWERS:
		for id in defs.power_pool(base):
			var info: Dictionary = defs.power_info(base, id)
			t.check(info.has("name") and info.has("type") and info.has("cooldown"), "poder incompleto: %s/%s" % [base, id])


func _wait(t, seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await t.frames(1)


func test_todo_poder_machuca(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(777)
	var main: Node = load("res://main.tscn").instantiate()
	t.root.add_child(main)
	await t.frames(60)
	var pl = main.player
	var st = pl.state
	var combat = pl.combat
	game.ui_blocking = true # sem mouse/teclado: o teste comanda
	# Bicho forte bem na frente.
	var C = load("res://entities/creature.gd")
	var c = C.new()
	var spot: Vector2 = st.grid_pos + Vector2(1.4, 0)
	c.setup(defs.Creature.ESQUELETO, Vector2i(spot.round()), 3, 30)
	pl.get_parent().add_child(c)
	await t.frames(2)
	var weapons := [defs.Item.ESPADA, defs.Item.ARCO, defs.Item.CAJADO_FOGO, defs.Item.MACHADO,
		defs.Item.LANCA, defs.Item.ADAGAS, defs.Item.BESTA]
	for w in weapons:
		st.slot_item[st.selected_slot] = w
		st.slot_count[st.selected_slot] = 1
		for id in defs.power_pool(w):
			var info: Dictionary = defs.power_info(w, id)
			if info["type"] == "charge":
				continue # precisa segurar o botão; testado pelo jogo
			# Arruma tudo: bicho parado na frente, vida cheia, mana cheia.
			pl.state.hp = pl.state.max_hp
			st.mana = st.max_mana
			c.grid_pos = st.grid_pos + Vector2(1.4, 0)
			c._knock = Vector2.ZERO
			c.hp = c.max_hp
			c._poison_t = 0.0
			combat._aim = Vector2.RIGHT
			combat.target_override = c.grid_pos
			combat._dash_left = 0.0
			var before: int = c.hp
			combat._use_power(0, w, info)
			await _wait(t, 2.0)
			c.grid_pos = st.grid_pos + Vector2(1.4, 0) # o empurrão não conta
			t.check(c.hp < before, "%s / %s não machucou o bicho" % [defs.ITEM_INFO[w]["name"], info["name"]])
	game.ui_blocking = false
	main.queue_free()
	await t.frames(2)


## Multijogador: o ataque de outro jogador aparece nesta tela (flecha, meteoro)
## mas não tira vida aqui (quem atacou já contou o dano na tela dele).
func test_ataque_do_amigo_so_visual(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(778)
	var main: Node = load("res://main.tscn").instantiate()
	t.root.add_child(main)
	await t.frames(60)
	game.ui_blocking = true
	main._add_remote(2)
	var friend = main._remotes[2]
	friend.state.grid_pos = main.player.state.grid_pos + Vector2(-1, 0)
	await t.frames(2)
	var C = load("res://entities/creature.gd")
	var c = C.new()
	c.setup(defs.Creature.ESQUELETO, Vector2i((friend.state.grid_pos + Vector2(2, 0)).round()), 3, 30)
	main.player.get_parent().add_child(c)
	await t.frames(2)
	c.stun(99.0)
	friend.state.slot_item[friend.state.selected_slot] = defs.Item.MACHADO
	var keep: int = defs.Item.MACHADO
	var before: int = c.hp
	var shots_before := 0
	for n in main.player.get_parent().get_children():
		if n is Projectile:
			shots_before += 1
	friend.combat.replay({"k": "p", "i": 0, "w": defs.Item.ARCO, "id": "ataque", "aim": Vector2.RIGHT, "at": friend.state.grid_pos})
	var shots := 0
	for n in main.player.get_parent().get_children():
		if n is Projectile:
			shots += 1
	t.check(shots > shots_before, "a flecha do amigo não apareceu")
	friend.combat.replay({"k": "p", "i": 2, "w": defs.Item.CAJADO_FOGO, "id": "meteoro", "aim": Vector2.RIGHT, "tg": c.grid_pos, "at": friend.state.grid_pos})
	await _wait(t, 2.0)
	t.check(c.hp == before, "o ataque repetido do amigo tirou vida aqui: %d -> %d" % [before, c.hp])
	t.check(friend.state.slot_item[friend.state.selected_slot] == keep, "a mochila do amigo ficou trocada")
	main._on_remote_moved(2, {"f": Vector2.RIGHT, "m": false, "w": defs.Item.CAJADO})
	t.check(friend.combat.weapon() == defs.Item.CAJADO, "o boneco do amigo não mostra a arma que ele segura")
	game.ui_blocking = false
	main.queue_free()
	await t.frames(2)
