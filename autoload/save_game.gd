class_name SaveGame
extends RefCounted
## Salvar e carregar mundos. Cada slot é um arquivo em user://saves:
##   1º var: cabeçalho (seed, nível, tempo de jogo, data) -> lido pelo menu
##   2º var: o mundo (alterações no mapa, névoa, construções, jogadores...)
## Tudo comprimido (zstd). O que dá para regerar pela seed não é salvo.

const DIR := "user://saves"
const VERSION := 1
const SLOTS := 3


static func path(slot: int) -> String:
	return "%s/mundo_%d.sav" % [DIR, slot]


static func exists(slot: int) -> bool:
	return FileAccess.file_exists(path(slot))


## Cabeçalho do save ({} se não existe ou está corrompido).
static func info(slot: int) -> Dictionary:
	if not exists(slot):
		return {}
	var f := FileAccess.open_compressed(path(slot), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return {}
	var h = f.get_var()
	return h if h is Dictionary else {}


## Slot salvo mais recentemente (-1 = nenhum).
static func latest_slot() -> int:
	var best := -1
	var best_t := -1
	for s in range(1, SLOTS + 1):
		var h := info(s)
		if not h.is_empty() and int(h.get("time", 0)) > best_t:
			best_t = int(h.get("time", 0))
			best = s
	return best


static func save(slot: int) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var me := Game.local_player()
	var header := {
		"version": VERSION, "seed": Game.world_seed, "time": int(Time.get_unix_time_from_system()),
		"play_time": Game.play_time, "level": me.level if me else 1,
		"name": me.display_name if me else "Explorador",
	}
	var players := {}
	for id in Game.players:
		players[id] = Game.players[id].save_data()
	var body := {
		"changes": Game.changes, "revealed": Game.revealed, "ore_mined": Game.ore_mined,
		"sim": Game.sim.save_data(), "players": players, "state": Game.world_state,
		"creative": Game.creative,
	}
	# Escreve num arquivo temporário e troca: um crash no meio não estraga o save.
	var tmp := path(slot) + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		push_error("Não deu para salvar em %s" % tmp)
		return false
	f.store_var(header)
	f.store_var(body)
	f.close()
	var dir := DirAccess.open(DIR)
	if dir.file_exists(path(slot).get_file()):
		dir.remove(path(slot).get_file())
	dir.rename(tmp.get_file(), path(slot).get_file())
	Game.save_slot = slot
	Game.saved.emit(slot)
	return true


## Carrega o slot no Game (a cena do jogo precisa ser aberta depois).
static func load_slot(slot: int) -> bool:
	if not exists(slot):
		return false
	var f := FileAccess.open_compressed(path(slot), FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return false
	var header = f.get_var()
	var body = f.get_var()
	if not (header is Dictionary and body is Dictionary):
		return false
	Game.start_world(int(header["seed"]))
	Game.save_slot = slot
	Game.play_time = float(header.get("play_time", 0.0))
	var ch: Dictionary = body.get("changes", {})
	for t in ch:
		Game.changes[t] = ch[t]
	var rv: Dictionary = body.get("revealed", {})
	for c in rv:
		Game.revealed[c] = rv[c]
	var om: Dictionary = body.get("ore_mined", {})
	for t in om:
		Game.ore_mined[t] = int(om[t])
	Game.sim.load_data(body.get("sim", {}))
	var pl: Dictionary = body.get("players", {})
	for id in pl:
		Game.get_or_create_player(int(id)).load_data(pl[id])
	Game.world_state = body.get("state", {})
	Game.creative = body.get("creative", false)
	return true


static func delete(slot: int) -> void:
	if exists(slot):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path(slot)))
