extends RefCounted
## Construção: esteira traçada até um ponto (desviando), desfazer e copiar/colar.


func _free_area(game, defs, center: Vector2i, n: int) -> Vector2i:
	for r in range(0, 40):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var o := center + Vector2i(dx, dy)
				var ok := true
				for y in n:
					for x in n:
						if game.sim.can_place(defs.Building.ESTEIRA, o + Vector2i(x, y)) != "":
							ok = false
							break
					if not ok:
						break
				if ok:
					return o
	return Vector2i(1 << 30, 0)


func test_caminho_desfazer_copiar(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(4242)
	var main: Node = load("res://main.tscn").instantiate()
	t.root.add_child(main)
	await t.frames(60)
	game.creative = true # sem custo e sem limite de alcance
	game.chunks.reveal_all = true
	var cmds = load("res://network/commands.gd")
	var tool = main.build_tool
	var p = game.local_player()
	var o: Vector2i = _free_area(game, defs, Vector2i(p.grid_pos.round()) + Vector2i(8, 8), 12)
	t.check(o.x != 1 << 30, "sem área livre para o teste")
	if o.x == 1 << 30:
		main.queue_free()
		return

	# --- caminho: de A até B, com um baú no meio da reta ---
	var a := o + Vector2i(1, 5)
	var b := o + Vector2i(10, 5)
	t.check(game.submit_command(cmds.build(defs.Building.ESTEIRA, a, 0)), "não pôs a esteira inicial")
	t.check(game.submit_command(cmds.build(defs.Building.BAU, o + Vector2i(5, 5), 0)), "não pôs o baú")
	tool.select(defs.Building.ESTEIRA)
	tool._route_from = a
	tool.mouse_override = game.grid_to_world(Vector2(b))
	tool._place_route()
	await t.frames(2)
	# segue as esteiras a partir de A: tem que chegar em B
	var cur := a
	var steps := 0
	while cur != b and steps < 60:
		var c = game.sim.building_at(cur)
		if c == null or c.type != defs.Building.ESTEIRA:
			break
		cur += defs.DIRS[c.rot]
		steps += 1
	t.check(cur == b, "o caminho não chegou ao destino (parou em %s)" % cur)
	t.check(steps > 9, "o caminho atravessou o baú (%d passos)" % steps)
	var count := 0
	for bl in game.sim.buildings.values():
		if bl.type == defs.Building.ESTEIRA:
			count += 1
	t.check(count == steps + 1, "esteiras a mais/menos: %d para %d passos" % [count, steps])

	# --- desfazer: tira o caminho inteiro de uma vez ---
	await t.frames(2)
	tool._undo()
	await t.frames(2)
	var left := 0
	for bl in game.sim.buildings.values():
		if bl.type == defs.Building.ESTEIRA:
			left += 1
	t.check(left == 1, "desfazer deixou %d esteiras (esperava só a inicial)" % left)
	t.check(game.sim.building_at(a) != null and game.sim.building_at(a).rot == 0, "a esteira inicial não voltou à direção")

	# --- copiar/colar: esteira + filtro com item escolhido ---
	tool.select(defs.Building.NONE)
	var f := o + Vector2i(2, 1)
	game.submit_command(cmds.build(defs.Building.ESTEIRA, o + Vector2i(1, 1), 0))
	game.submit_command(cmds.build(defs.Building.FILTRO, f, 0))
	game.sim.building_at(f).filter = defs.Item.CARVAO
	tool._set_mode(tool.Mode.COPY)
	tool._copy_start = o + Vector2i(1, 1)
	tool.mouse_override = game.grid_to_world(Vector2(o + Vector2i(2, 1)))
	tool._finish_copy()
	t.check(tool._blueprint.size() == 2, "copiou %d construções (esperava 2)" % tool._blueprint.size())
	t.check(tool._mode == tool.Mode.PASTE, "não entrou no modo colar")
	var dst := o + Vector2i(5, 9)
	tool.mouse_override = game.grid_to_world(Vector2(dst))
	var anchor: Vector2i = tool._paste_anchor()
	tool._paste()
	await t.frames(2)
	var pf = game.sim.building_at(anchor + Vector2i(1, 0))
	t.check(game.sim.building_at(anchor) != null and game.sim.building_at(anchor).type == defs.Building.ESTEIRA, "não colou a esteira")
	t.check(pf != null and pf.type == defs.Building.FILTRO, "não colou o filtro")
	t.check(pf != null and pf.filter == defs.Item.CARVAO, "o filtro colado perdeu o item")
	# girar a cópia: lado a lado em x vira em y
	tool._rotate_blueprint()
	var offs := []
	for e in tool._blueprint:
		offs.append(e["off"])
	t.check(offs.has(Vector2i(0, 0)) and offs.has(Vector2i(0, 1)), "girar a cópia deu %s" % [offs])
	tool._set_mode(tool.Mode.NORMAL)
	# clique da rodinha numa esteira: pega esteira com a mesma direção
	var conv := o + Vector2i(1, 1)
	game.sim.building_at(conv).rot = 2
	tool.mouse_override = game.grid_to_world(Vector2(conv))
	var mid := InputEventMouseButton.new()
	mid.button_index = MOUSE_BUTTON_MIDDLE
	mid.pressed = true
	tool._unhandled_input(mid)
	t.check(tool.selected == defs.Building.ESTEIRA and tool.rot == 2, "rodinha não pegou a esteira (%d, rot %d)" % [tool.selected, tool.rot])
	tool.select(defs.Building.NONE)
	t.check(not game.build_tool_active, "a ferramenta ficou ativa depois de sair do colar")
	game.creative = false
	main.queue_free()
	await t.frames(2)
