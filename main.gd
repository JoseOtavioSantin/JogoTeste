extends Node2D
## Cena principal. Monta o mundo em código:
##   Main
##   ├─ World
##   │   ├─ ChunkManager (chão + construções planas + YSort com montanhas,
##   │   │                árvores, brocas, núcleo e jogadores)
##   │   ├─ Fog          (névoa)
##   │   ├─ TileCursor   (destaque do tile sob o mouse)
##   │   ├─ BuildTool    (prévia e cliques de construção)
##   │   └─ ChunkDebug   (contornos, F3)
##   ├─ GameCamera      (segue o jogador)
##   ├─ FreeCamera      (depuração, F2)
##   ├─ Hud             (status, minimapa, barra rápida, avisos)
##   ├─ InventoryMenu   (I / Tab)
##   ├─ BuildMenu       (tela de construção, tecla P)
##   ├─ PowerMenu       (poderes das armas, tecla K)
##   ├─ WorldMap        (mapa do que foi explorado, tecla M)
##   └─ DebugHud        (F1)

var chunks := ChunkManager.new()
var fog := Fog.new()
var camera := GameCamera.new()
var free_camera := FreeCamera.new()
var player: Player
var build_tool := BuildTool.new()
var pause_menu := PauseMenu.new()
var dungeon_view: DungeonView
var cave_view: CaveView


func _ready() -> void:
	var tileset := TileArt.build_tileset()

	var world := Node2D.new()
	world.name = "World"
	add_child(world)

	chunks.name = "ChunkManager"
	chunks.setup(tileset, TerrainBlend.build_tileset()) # + transições entre terrenos
	world.add_child(chunks)
	Game.chunks = chunks

	# Construções: esteiras/itens planos neste Node (camada do chão);
	# brocas e núcleos viram Nodes leves dentro do YSort.
	var buildings := BuildingRenderer.new()
	buildings.name = "Construcoes"
	buildings.sim = Game.sim
	buildings.y_root = chunks.y_root
	chunks.add_child(buildings)

	fog.name = "Fog"
	fog.z_index = 1 # acima do chão (0), abaixo dos objetos revelados (2)
	fog.setup(tileset, chunks)
	world.add_child(fog)

	# Jogador local. Nasce na "home" (por enquanto, o ponto de pouso).
	var state := Game.get_or_create_player(Game.local_peer_id)
	if not state.placed: # save carregado: continua onde estava
		state.grid_pos = Vector2(state.home_tile)
	state.placed = true
	player = Player.new()
	player.name = "Player_%d" % state.peer_id
	player.state = state
	chunks.y_root.add_child(player)

	# Multijogador: os outros jogadores conectados.
	if Net.active:
		for id in multiplayer.get_peers():
			_add_remote(id)
	var mob_sync := MobSync.new()
	mob_sync.name = "BichosRede"
	mob_sync.root = chunks.y_root
	add_child(mob_sync)
	var chat := ChatBox.new()
	chat.name = "Conversa"
	add_child(chat)
	Net.peer_joined.connect(_add_remote)
	Net.peer_left.connect(_remove_remote)
	Net.remote_moved.connect(_on_remote_moved)
	Net.remote_power.connect(_on_remote_power)

	# Cavernas: teto que some ao entrar + escuridão com luz em volta do jogador.
	cave_view = CaveView.new()
	cave_view.name = "CaveView"
	cave_view.chunks = chunks
	cave_view.player = player
	cave_view.world = world
	add_child(cave_view)

	# Clima e vida no ar: chuva, neve, folhas, poeira, névoa, vagalumes.
	var ambient := AmbientFX.new()
	ambient.name = "Clima"
	ambient.player = player
	ambient.cave_view = cave_view
	world.add_child(ambient)

	# Bichos espalhados pelo mapa (nascem com os chunks).
	var spawner := CreatureSpawner.new()
	spawner.name = "Bichos"
	spawner.chunks = chunks
	spawner.root = chunks.y_root
	spawner.players.append(state)
	add_child(spawner)

	# Entradas de masmorra (desenho no mundo + "E: entrar").
	dungeon_view = DungeonView.new()
	dungeon_view.name = "Masmorras"
	dungeon_view.state = state
	dungeon_view.world_root = chunks.y_root
	add_child(dungeon_view)
	Drops.root = chunks.y_root
	Game.world_root = chunks.y_root
	var trader := Trader.new()
	trader.name = "Mascate"
	chunks.y_root.add_child(trader)

	var cursor := TileCursor.new()
	cursor.name = "TileCursor"
	cursor.player = player
	cursor.z_index = 3
	world.add_child(cursor)

	build_tool.name = "BuildTool"
	build_tool.player = player
	build_tool.z_index = 4
	world.add_child(build_tool)

	var dbg := ChunkDebug.new()
	dbg.name = "ChunkDebug"
	dbg.chunks = chunks
	dbg.z_index = 5
	world.add_child(dbg)

	camera.name = "GameCamera"
	camera.target = player
	add_child(camera)
	camera.make_current()

	free_camera.name = "FreeCamera"
	add_child(free_camera)

	var hud := Hud.new()
	hud.state = state
	hud.player = player
	add_child(hud)
	var stations := StationPanel.new()
	stations.state = state
	stations.name = "Estacoes"
	add_child(stations)
	var raids := Raids.new()
	raids.name = "Ataques"
	raids.root = chunks.y_root
	raids.state = state
	add_child(raids)
	var status_layer := CanvasLayer.new()
	status_layer.layer = 5
	add_child(status_layer)
	var ws := WorldStatus.new()
	ws.raids = raids
	status_layer.add_child(ws)
	var boss_layer := CanvasLayer.new()
	boss_layer.layer = 9
	add_child(boss_layer)
	var boss_bar := BossBar.new()
	boss_bar.dungeon_view = dungeon_view
	boss_layer.add_child(boss_bar)

	var inventory := InventoryMenu.new()
	inventory.name = "InventoryMenu"
	inventory.state = state
	add_child(inventory)
	inventory.toggled.connect(hud.set_inventory_open)

	var build_menu := BuildMenu.new()
	build_menu.name = "BuildMenu"
	build_menu.tool = build_tool
	add_child(build_menu)

	var power_menu := PowerMenu.new()
	power_menu.name = "Poderes"
	power_menu.state = state
	add_child(power_menu)

	var world_map := WorldMap.new()
	world_map.name = "WorldMap"
	world_map.state = state
	add_child(world_map)

	var debug_hud := DebugHud.new()
	debug_hud.chunks = chunks
	debug_hud.fog = fog
	debug_hud.name = "DebugHud"
	debug_hud.visible = false # F1 mostra
	add_child(debug_hud)

	pause_menu.name = "Pausa"
	add_child(pause_menu)
	# Subiu de nível: aviso e som.
	state.leveled_up.connect(func(lv: int) -> void:
		Game.notify("Nível %d!  Mais vida, mana e dano." % lv, Color("f0d060"))
		Sfx.play("levelup"))


func _process(_delta: float) -> void:
	# O mundo carrega em volta de cada jogador (e da câmera livre, se ativa).
	var points: Array[Vector2] = [player.position]
	if free_camera.is_current():
		points.append(free_camera.global_position)
	# Host: o mundo (e os bichos) também carrega em volta dos amigos.
	if Net.is_host:
		for id in _remotes:
			points.append(Game.grid_to_world(_remotes[id].state.grid_pos))
	chunks.focus_points = points
	# Do alto se vê mais longe: +3 tiles de visão por nível de altura.
	fog.sight_radius = 11 + player.state.height_level * 3
	Music.set_mood(_music_mood())


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.keycode:
		KEY_ESCAPE:
			pause_menu.toggle()
		KEY_F:
			if not Game.ui_blocking:
				_use_selected()
		KEY_F1:
			$DebugHud.visible = not $DebugHud.visible
		KEY_F2:
			if free_camera.is_current():
				camera.make_current()
			else:
				free_camera.global_position = camera.global_position
				free_camera.make_current()
		KEY_F3:
			var dbg := $World/ChunkDebug
			dbg.visible = not dbg.visible
		KEY_F4:
			fog.layer.visible = not fog.layer.visible
			chunks.set_reveal_all(not fog.layer.visible)
		KEY_F6:
			Game.start_world(randi())
			get_tree().reload_current_scene()
		KEY_F9:
			Game.creative = not Game.creative
		KEY_F7:
			# Revela um círculo grande: serve para testar que a névoa
			# revelada continua revelada depois de descarregar e recarregar.
			fog.reveal_circle(Game.world_to_tile(get_viewport().get_camera_2d().global_position), 60)
		KEY_F8:
			_toggle_zoo()


## Teste (F8): traz todos os bichos para perto, andando no lugar e virando
## para as 4 direções, só para ver a arte. F8 de novo tira.
func _toggle_zoo() -> void:
	var old := get_tree().get_nodes_in_group("zoo")
	if not old.is_empty():
		for c in old:
			c.queue_free()
		return
	var types: Array = Defs.CREATURE_INFO.keys()
	var cols := 6
	for i in types.size():
		var c := Creature.new()
		# linhas retas na tela (grade isométrica)
		var off := Vector2((i % cols) * 2.4 - 6.0, (i / cols) * 2.2 - 3.4)
		var g := Vector2(off.x * 0.5 + off.y, -off.x * 0.5 + off.y)
		c.setup(types[i], Vector2i((player.state.grid_pos + g).round()), i, 1)
		c.showcase = true
		c._walk_time = i * 0.4
		c.add_to_group("zoo")
		player.get_parent().add_child(c)
		c.remove_from_group("creatures") # não conta como inimigo


## Música conforme onde o jogador está.
func _music_mood() -> String:
	var tile := Vector2i((player.state.grid_pos + Vector2(0.5, 0.5)).floor())
	var biome := chunks.get_biome(tile)
	if dungeon_view and dungeon_view.active_boss():
		return "chefe"
	if biome == Defs.Biome.MASMORRA:
		return "masmorra"
	if cave_view.inside:
		return "caverna"
	if Game.night_amount() > 0.5:
		return "noite"
	return "planalto"


## F: usa o item da mão (poção bebe, saco de dormir vira a nova casa).
func _use_selected() -> void:
	var st := player.state
	var item := st.slot_item[st.selected_slot]
	if Game.submit_command(Commands.use_item(st.selected_slot)):
		if item == Defs.Item.CAMA:
			Game.notify("Sua casa agora é aqui: você volta para cá ao desmaiar.", Color("8fd06a"))
			Sfx.play("build")
		else:
			Sfx.play("pickup", 0.0, 0.7)
	elif Defs.ITEM_INFO.get(item, {}).has("use"):
		Sfx.play("ui_back")


# --- Multijogador -------------------------------------------------------------

var _remotes: Dictionary[int, Player] = {}


func _add_remote(id: int) -> void:
	if id == Game.local_peer_id or _remotes.has(id):
		return
	var p := Player.new()
	p.name = "Player_%d" % id
	p.state = Game.get_or_create_player(id)
	p.is_local = false
	chunks.y_root.add_child(p)
	_remotes[id] = p


func _remove_remote(id: int) -> void:
	if _remotes.has(id):
		_remotes[id].queue_free()
		_remotes.erase(id)


func _on_remote_moved(id: int, data: Dictionary) -> void:
	if not _remotes.has(id):
		_add_remote(id)
	var p: Player = _remotes.get(id)
	if p:
		p.set_remote_anim(data["f"], data["m"])
		p.combat.remote_held = int(data.get("w", -1))


## Outro jogador usou um poder: repete o efeito aqui (sem dano).
func _on_remote_power(id: int, data: Dictionary) -> void:
	if not _remotes.has(id):
		_add_remote(id)
	var p: Player = _remotes.get(id)
	if p and p.state.dungeon_id == player.state.dungeon_id:
		p.combat.replay(data)
