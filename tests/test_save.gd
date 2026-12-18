extends RefCounted
## Salvar e carregar: o mundo volta igual.

const SLOT := 3


func test_salva_e_carrega(t) -> void:
	var SG = load("res://autoload/save_game.gd")
	var game: Node = t.game
	var defs: Node = t.defs
	var backup := ""
	if SG.exists(SLOT): # não estraga um save de verdade do jogador
		backup = SG.path(SLOT) + ".bak_teste"
		DirAccess.copy_absolute(ProjectSettings.globalize_path(SG.path(SLOT)), ProjectSettings.globalize_path(backup))
	game.start_world(4242)
	var p = game.get_or_create_player(1)
	p.display_name = "Teste"
	p.grid_pos = Vector2(12.5, -3.25)
	p.level = 4
	p.add_item(defs.Item.MINERIO_FERRO, 17)
	game.sim.store(defs.Item.CARVAO, 33)
	game.sim.place(defs.Building.ESTEIRA, Vector2i(5, 9), 2)
	game.changes[Vector2i(7, 7)] = {"ground": 1, "ore": 0, "feature": 0}
	game.ore_mined[Vector2i(8, 8)] = 5
	var arr := PackedByteArray()
	arr.resize(32 * 32)
	arr[3] = 1
	game.revealed[Vector2i(1, 1)] = arr
	game.world_state["teste"] = {"x": 1}
	game.play_time = 123.0
	var n_build: int = game.sim.buildings.size()
	t.check(SG.save(SLOT), "save() devolveu false")
	t.check(SG.info(SLOT).get("seed") == 4242, "cabeçalho sem a seed")

	game.start_world(1) # outro mundo, para ter certeza que o load substitui tudo
	t.check(SG.load_slot(SLOT), "load_slot() devolveu false")
	var q = game.local_player()
	t.check(game.world_seed == 4242, "seed não voltou")
	t.check(q.display_name == "Teste", "nome não voltou")
	t.check(q.grid_pos.is_equal_approx(Vector2(12.5, -3.25)), "posição não voltou: %s" % q.grid_pos)
	t.check(q.level == 4, "nível não voltou")
	t.check(q.count_of(defs.Item.MINERIO_FERRO) == 17, "inventário não voltou")
	t.check(q.placed, "jogador carregado deveria ficar onde estava")
	t.check(game.sim.storage.get(defs.Item.CARVAO, 0) == 33, "estoque não voltou")
	t.check(game.sim.buildings.size() == n_build, "construções: %d != %d" % [game.sim.buildings.size(), n_build])
	var b = game.sim.building_at(Vector2i(5, 9))
	t.check(b != null and b.rot == 2, "esteira não voltou com a direção")
	t.check(game.changes.has(Vector2i(7, 7)), "alteração no mapa não voltou")
	t.check(game.ore_mined.get(Vector2i(8, 8), 0) == 5, "minério tirado não voltou")
	t.check(game.is_revealed(Vector2i(35, 32)), "névoa revelada não voltou")
	t.check(game.world_state.get("teste", {}).get("x") == 1, "world_state não voltou")
	t.check(is_equal_approx(game.play_time, 123.0), "tempo de jogo não voltou")
	t.check(game.save_slot == SLOT, "slot não ficou marcado")

	SG.delete(SLOT)
	if backup != "":
		DirAccess.rename_absolute(ProjectSettings.globalize_path(backup), ProjectSettings.globalize_path(SG.path(SLOT)))
	game.start_world(1)
