extends RefCounted
## Mundo: os biomas distantes aparecem, ruínas têm relicário, o mascate troca.


func test_biomas_distantes_existem(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(2024)
	var gen = game.world_gen
	var seen := {}
	for y in range(-1200, 1200, 24):
		for x in range(-1200, 1200, 24):
			seen[gen.biome_at(x, y)] = true
	for b in [defs.Biome.DESERTO, defs.Biome.FLORESTA, defs.Biome.TUNDRA]:
		t.check(seen.has(b), "bioma %s não apareceu" % defs.BIOME_NAMES[b])
	t.check(gen.biome_at(0, 0) == defs.Biome.PLANALTO, "pouso não é planalto")


func test_ruina_tem_relicario(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	game.start_world(2024)
	var gen = game.world_gen
	var found := Vector2i.MAX
	for cy in range(-6, 6):
		for cx in range(-6, 6):
			var c: Vector2i = gen.ruin_center(cx, cy)
			if c != Vector2i.MAX:
				found = c
				break
		if found != Vector2i.MAX:
			break
	t.check(found != Vector2i.MAX, "nenhuma ruína")
	if found == Vector2i.MAX:
		return
	var b: int = gen.biome_at(found.x, found.y)
	var g: int = gen.ground_at(found.x, found.y, b)
	t.check(gen.feature_at(found.x, found.y, b, g, gen.ore_at(found.x, found.y, b, g)) == defs.Feature.RELICARIO, "centro sem relicário")
	t.check(not defs.is_solid(g), "relicário em cima de parede")


func test_mascate_troca(t) -> void:
	var game: Node = t.game
	var defs: Node = t.defs
	var C = load("res://network/commands.gd")
	var T = load("res://entities/trader.gd")
	game.start_world(7)
	var st = game.get_or_create_player(1)
	st.grid_pos = T.spot()
	var today: Array = defs.trades_today()
	t.check(today.size() == defs.TRADES_PER_DAY, "número de trocas errado")
	var i: int = today[0]
	var r: Dictionary = defs.TRADE_POOL[i]
	for item in r["cost"]:
		game.sim.store(item, r["cost"][item])
	t.check(game.submit_command(C.trade(i)), "troca recusada")
	t.check(st.count_of(r["out"]) >= r["n"] or r["n"] > defs.item_stack(r["out"]), "não recebeu o item")
	game.play_time += game.DAY_LENGTH
	var tomorrow: Array = defs.trades_today()
	t.check(tomorrow != today, "trocas não mudaram no outro dia")
