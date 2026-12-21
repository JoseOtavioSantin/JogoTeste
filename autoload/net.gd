extends Node
## Multijogador por IP (autoload "Net"), cooperativo, com ENet.
##
## Quem manda no mundo é o HOST (quem abriu o jogo para a rede):
##  - ao entrar, o cliente recebe o mundo inteiro (SaveGame.snapshot) e abre
##    a cena do jogo;
##  - toda ação (Game.submit_command) do cliente é aplicada na hora na tela
##    dele (sem esperar) E mandada ao host, que confere e repassa para os
##    outros; ações do host também são repassadas a todos;
##  - cada um manda a própria posição ~15x por segundo; o host repassa;
##  - de tempos em tempos o host manda o estoque do acampamento, o tempo
##    (dia/noite) e o progresso (pesquisa, masmorras, Despertar).
## Os bichos são de cada tela (cada um enfrenta os seus) — mais simples e
## funciona bem para jogar junto explorando e construindo.

signal status_changed(text: String)
signal peer_joined(peer_id: int)
signal peer_left(peer_id: int)
## Posição/animação de outro jogador chegou.
signal remote_moved(peer_id: int, data: Dictionary)

const PORT := 24680
const MAX_PLAYERS := 4
const POS_RATE := 1.0 / 15.0
const SYNC_RATE := 2.0

var active := false
var is_host := false
var _peer: ENetMultiplayerPeer
var _pos_t := 0.0
var _sync_t := 0.0
var _joining := false
var my_name := "Explorador" ## nome ao entrar no jogo de outra pessoa
var my_sex := "m"
var my_color := Color("e0b050")


func is_client() -> bool:
	return active and not is_host


## Abre o mundo atual para a rede. Devolve "" ou a mensagem de erro.
func host(port := PORT) -> String:
	leave()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_PLAYERS - 1)
	if err != OK:
		_peer = null
		return "Não deu para abrir a porta %d (erro %d)." % [port, err]
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = true
	Game.local_peer_id = 1
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	status_changed.emit("Aberto na rede: %s  (porta %d)" % [local_ips(), port])
	return ""


## Entra no jogo de outra pessoa. O mundo chega depois (_rx_world).
func join(ip: String, port := PORT) -> String:
	leave()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip.strip_edges(), port)
	if err != OK:
		_peer = null
		return "Não deu para conectar (erro %d)." % err
	multiplayer.multiplayer_peer = _peer
	active = true
	is_host = false
	_joining = true
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
		multiplayer.connection_failed.connect(_on_failed)
		multiplayer.server_disconnected.connect(_on_server_gone)
	status_changed.emit("Conectando a %s..." % ip)
	return ""


func leave() -> void:
	if _peer:
		_peer.close()
	_peer = null
	multiplayer.multiplayer_peer = null
	active = false
	is_host = false
	_joining = false
	Game.local_peer_id = 1


## IPs desta máquina na rede local (para mostrar a quem vai entrar).
func local_ips() -> String:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
			if a.begins_with("26."):
				out.append(a + " (Radmin)")
			elif a.begins_with("192.168.") or a.begins_with("10."):
				out.append(a + " (mesma casa)")
			else:
				out.append(a)
	return ", ".join(out) if not out.is_empty() else "127.0.0.1"


func peer_count() -> int:
	return multiplayer.get_peers().size() if active else 0


# =============================================================================
#  Conexão
# =============================================================================

func _on_peer_connected(id: int) -> void:
	if not is_host:
		return
	var st := Game.get_or_create_player(id)
	st.display_name = "Jogador %d" % (Game.players.size())
	if not st.placed:
		st.grid_pos = Vector2(st.home_tile) + Vector2(randf_range(-2, 2), 3)
		st.placed = true
	var bytes := var_to_bytes({"seed": Game.world_seed, "play_time": Game.play_time, "body": SaveGame.snapshot(), "you": id})
	_rx_world.rpc_id(id, bytes.compress(FileAccess.COMPRESSION_ZSTD), bytes.size())
	# Os outros clientes ficam sabendo do novo jogador.
	for p in multiplayer.get_peers():
		if p != id:
			_rx_new_player.rpc_id(p, id, st.save_data())
	Game.notify("%s entrou no jogo." % st.display_name, Color("8fd06a"))
	peer_joined.emit(id)


func _on_peer_disconnected(id: int) -> void:
	var st: PlayerState = Game.players.get(id)
	Game.notify("%s saiu do jogo." % (st.display_name if st else "Jogador"), Color("e0a050"))
	if is_host:
		for p in multiplayer.get_peers():
			_rx_player_left.rpc_id(p, id)
	peer_left.emit(id)


func _on_connected() -> void:
	status_changed.emit("Conectado. Recebendo o mundo...")


func _on_failed() -> void:
	status_changed.emit("Não conectou. Confira o IP e se o outro jogo está aberto na rede.")
	leave()


func _on_server_gone() -> void:
	leave()
	Game.notify("A conexão com o host caiu.", Color("ff7a5a"))
	get_tree().paused = false
	get_tree().change_scene_to_file("res://ui/main_menu.tscn")


@rpc("authority", "call_remote", "reliable")
func _rx_world(data: PackedByteArray, size: int) -> void:
	var d: Dictionary = bytes_to_var(data.decompress(size, FileAccess.COMPRESSION_ZSTD))
	status_changed.emit("Montando o mundo...")
	SaveGame.apply_snapshot(int(d["seed"]), float(d["play_time"]), d["body"])
	Game.local_peer_id = int(d["you"])
	Game.local_player().display_name = my_name
	Game.local_player().sex = my_sex
	Game.local_player().color = my_color
	Game.save_slot = -1 # o mundo é do host: o cliente não salva
	_joining = false
	status_changed.emit("")
	get_tree().change_scene_to_file("res://main.tscn")


@rpc("authority", "call_remote", "reliable")
func _rx_new_player(id: int, data: Dictionary) -> void:
	Game.get_or_create_player(id).load_data(data)
	peer_joined.emit(id)


@rpc("authority", "call_remote", "reliable")
func _rx_player_left(id: int) -> void:
	peer_left.emit(id)


# =============================================================================
#  Ações (comandos)
# =============================================================================

## Chamado por Game.submit_command quando há rede.
func send_command(cmd: Dictionary) -> void:
	# Vai junto onde o jogador estava (as conferências de alcance usam isso).
	var me := Game.local_player()
	var where := {"p": me.grid_pos, "h": me.height_level, "d": me.dungeon_id}
	if is_host:
		for p in multiplayer.get_peers():
			_rx_cmd_echo.rpc_id(p, cmd, 1, where)
	else:
		_rx_cmd.rpc_id(1, cmd, where)


func _place(peer_id: int, where: Dictionary) -> void:
	var st := Game.get_or_create_player(peer_id)
	st.grid_pos = where["p"]
	st.height_level = where["h"]
	st.dungeon_id = where["d"]


@rpc("any_peer", "call_remote", "reliable")
func _rx_cmd(cmd: Dictionary, where: Dictionary) -> void:
	if not is_host:
		return
	var sender := multiplayer.get_remote_sender_id()
	_place(sender, where)
	if Game.apply_command(cmd, sender):
		for p in multiplayer.get_peers():
			if p != sender:
				_rx_cmd_echo.rpc_id(p, cmd, sender, where)


@rpc("authority", "call_remote", "reliable")
func _rx_cmd_echo(cmd: Dictionary, peer_id: int, where: Dictionary) -> void:
	_place(peer_id, where)
	Game.apply_command(cmd, peer_id)


# =============================================================================
#  Posições e sincronia periódica
# =============================================================================

func _process(delta: float) -> void:
	if not active or _joining or Game.chunks == null or not is_instance_valid(Game.chunks):
		return
	var me := Game.local_player()
	if me == null:
		return
	_pos_t -= delta
	if _pos_t <= 0.0:
		_pos_t = POS_RATE
		var data := {"p": me.grid_pos, "h": me.height_level, "d": me.dungeon_id, "hp": me.hp, "mhp": me.max_hp,
			"lv": me.level, "n": me.display_name, "f": Game.get_meta("local_facing", Vector2.DOWN), "m": Game.get_meta("local_moving", false),
			"sx": me.sex, "c": me.color, "w": me.slot_item[me.selected_slot]}
		if is_host:
			for p in multiplayer.get_peers():
				_rx_pos.rpc_id(p, 1, data)
		else:
			_rx_pos.rpc_id(1, Game.local_peer_id, data)
	if is_host:
		_sync_t -= delta
		if _sync_t <= 0.0:
			_sync_t = SYNC_RATE
			var ws := Game.world_state.duplicate()
			ws.erase("drops") # itens no chão são de cada tela
			var payload := {"storage": Game.sim.storage, "time": Game.play_time, "state": ws}
			for p in multiplayer.get_peers():
				_rx_sync.rpc_id(p, payload)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _rx_pos(peer_id: int, data: Dictionary) -> void:
	if is_host:
		peer_id = multiplayer.get_remote_sender_id() # não confia no id que veio
		for p in multiplayer.get_peers():
			if p != peer_id:
				_rx_pos.rpc_id(p, peer_id, data)
	if peer_id == Game.local_peer_id:
		return
	var st := Game.get_or_create_player(peer_id)
	st.grid_pos = data["p"]
	st.height_level = data["h"]
	st.dungeon_id = data["d"]
	st.hp = data["hp"]
	st.max_hp = data["mhp"]
	st.level = data["lv"]
	st.display_name = data["n"]
	st.sex = str(data.get("sx", "m"))
	st.color = data.get("c", st.color)
	remote_moved.emit(peer_id, data)


@rpc("authority", "call_remote", "reliable")
func _rx_sync(payload: Dictionary) -> void:
	if Game.sim == null:
		return
	Game.sim.storage.clear()
	var st: Dictionary = payload["storage"]
	for item in st:
		Game.sim.storage[int(item)] = int(st[item])
	Game.sim.storage_changed.emit()
	if absf(Game.play_time - float(payload["time"])) > 2.0:
		Game.play_time = float(payload["time"])
	var drops = Game.world_state.get("drops", {})
	Game.world_state = payload["state"]
	Game.world_state["drops"] = drops


# =============================================================================
#  Conversa
# =============================================================================

signal chat_received(from_name: String, text: String)


func send_chat(text: String) -> void:
	text = text.strip_edges().left(120)
	if text == "" or not active:
		return
	var me := Game.local_player()
	var who := me.display_name if me else "?"
	chat_received.emit(who, text)
	if is_host:
		for p in multiplayer.get_peers():
			_rx_chat.rpc_id(p, who, text)
	else:
		_rx_chat.rpc_id(1, who, text)


@rpc("any_peer", "call_remote", "reliable")
func _rx_chat(who: String, text: String) -> void:
	chat_received.emit(who, text)
	if is_host:
		var sender := multiplayer.get_remote_sender_id()
		for p in multiplayer.get_peers():
			if p != sender:
				_rx_chat.rpc_id(p, who, text)


# =============================================================================
#  Ataques dos outros jogadores (só o visual: o dano já foi contado por quem
#  atacou). Cada um manda o poder que usou; os outros repetem o efeito.
# =============================================================================

signal remote_power(peer_id: int, data: Dictionary)


func send_power(data: Dictionary) -> void:
	if not active:
		return
	if is_host:
		for p in multiplayer.get_peers():
			_rx_power.rpc_id(p, 1, data)
	else:
		_rx_power.rpc_id(1, Game.local_peer_id, data)


@rpc("any_peer", "call_remote", "reliable")
func _rx_power(peer_id: int, data: Dictionary) -> void:
	if is_host:
		peer_id = multiplayer.get_remote_sender_id() # não confia no id que veio
		for p in multiplayer.get_peers():
			if p != peer_id:
				_rx_power.rpc_id(p, peer_id, data)
	if peer_id != Game.local_peer_id:
		remote_power.emit(peer_id, data)


# =============================================================================
#  Bichos, golpes, dano e itens no chão (o host manda)
# =============================================================================

var mob_sync: Node ## MobSync da cena do jogo


func send_mobs(peer: int, data: Dictionary) -> void:
	_rx_mobs.rpc_id(peer, data)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rx_mobs(data: Dictionary) -> void:
	if mob_sync and is_instance_valid(mob_sync):
		mob_sync.apply(data)


func send_hit(id: String, dmg: int, from: Vector2, knock: float) -> void:
	if is_client() and id != "":
		_rx_hit.rpc_id(1, id, dmg, from, knock)


@rpc("any_peer", "call_remote", "reliable")
func _rx_hit(id: String, dmg: int, from: Vector2, knock: float) -> void:
	if is_host and mob_sync and is_instance_valid(mob_sync):
		mob_sync.host_hit(multiplayer.get_remote_sender_id(), id, clampi(dmg, 0, 5000), from, knock)


func send_status(id: String, kind: String, a: float, b: float) -> void:
	if is_client() and id != "":
		_rx_status.rpc_id(1, id, kind, a, b)


@rpc("any_peer", "call_remote", "reliable")
func _rx_status(id: String, kind: String, a: float, b: float) -> void:
	if is_host and mob_sync and is_instance_valid(mob_sync):
		mob_sync.host_status(id, kind, a, b)


func send_xp(peer: int, xp: int) -> void:
	if peer != Game.local_peer_id:
		_rx_xp.rpc_id(peer, xp)


@rpc("authority", "call_remote", "reliable")
func _rx_xp(xp: int) -> void:
	var me := Game.local_player()
	if me:
		me.add_xp(xp)


## Host: um bicho dele acertou o jogador de outra tela.
func send_hurt(peer: int, amount: int, from: Vector2) -> void:
	_rx_hurt.rpc_id(peer, amount, from)


@rpc("authority", "call_remote", "reliable")
func _rx_hurt(amount: int, from: Vector2) -> void:
	for n in get_tree().get_nodes_in_group("players"):
		var pl := n as Player
		if pl and pl.is_local:
			pl.combat.hurt(amount, from)


## Host: tiros e áreas dos bichos aparecem também nas outras telas (sem dano lá).
func send_projectile(p: Dictionary) -> void:
	for peer in multiplayer.get_peers():
		var st: PlayerState = Game.players.get(peer)
		if st and st.grid_pos.distance_to(p["g"]) < 30.0:
			_rx_projectile.rpc_id(peer, p)


@rpc("authority", "call_remote", "unreliable")
func _rx_projectile(p: Dictionary) -> void:
	if Game.world_root == null or not is_instance_valid(Game.world_root):
		return
	var pr := Projectile.new()
	pr.hostile = true
	pr.grid_pos = p["g"]
	pr.dir = p["d"]
	pr.speed = p["s"]
	pr.max_range = p["r"]
	pr.kind = p["k"]
	pr.color = p["c"]
	pr.area = p["a"]
	pr.bolt = p["b"]
	pr.damage = 0
	Game.world_root.add_child(pr)


func send_hazard(at: Vector2, radius: float, delay: float, color: Color) -> void:
	for peer in multiplayer.get_peers():
		var st: PlayerState = Game.players.get(peer)
		if st and st.grid_pos.distance_to(at) < 30.0:
			_rx_hazard.rpc_id(peer, at, radius, delay, color)


@rpc("authority", "call_remote", "unreliable")
func _rx_hazard(at: Vector2, radius: float, delay: float, color: Color) -> void:
	if Game.world_root and is_instance_valid(Game.world_root):
		Hazard.spawn(Game.world_root, at, radius, delay, 0, color)


## Itens no chão: só o host cria; o cliente pede (a sacola de quando morre).
func send_drop(id: int, entry: Dictionary) -> void:
	for peer in multiplayer.get_peers():
		_rx_drop.rpc_id(peer, id, entry)


@rpc("authority", "call_remote", "reliable")
func _rx_drop(id: int, entry: Dictionary) -> void:
	Drops.data()[id] = entry


func request_drop(pos: Vector2, items: Dictionary, kind: String) -> void:
	_rx_drop_request.rpc_id(1, pos, items, kind)


@rpc("any_peer", "call_remote", "reliable")
func _rx_drop_request(pos: Vector2, items: Dictionary, kind: String) -> void:
	if is_host:
		Drops.spawn(pos, items, kind)
