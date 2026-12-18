class_name DungeonView
extends CanvasLayer
## Masmorras na tela e a interação com elas:
##  - no mapa normal: desenha cada entrada (nó dentro do Y-sort, como o
##    acampamento) depois que a área foi descoberta; perto dela aparece
##    "E: entrar", e o E abre o painel (nome, nível, botão Entrar);
##  - lá dentro: escada de saída (perto de onde se chega), portal no fundo da
##    sala do chefe, baús e o chefe. Perto da escada/portal, "E: sair".
## O interior em si (chão, paredes) vem do WorldGen: ver DungeonSites e
## DungeonLayouts.

const RANGE := 70 ## tiles em volta do jogador onde as entradas existem
const REFRESH := 0.5 ## segundos entre as buscas por entradas
const REACH := 4.6 ## distância (do centro) para poder entrar
const SPRITE := "res://assets/structures/masmorra_entrada"
const BOSS_DIR := "res://assets/bosses/"
const BANNER_TIME := 3.5 ## segundos do nome da masmorra na tela ao entrar

var state: PlayerState
var world_root: Node2D ## o nó com Y-sort

var _views: Dictionary = {} ## id -> Entrance
var _timer := 0.0
var _near: Dictionary = {}
var _hint_panel := PanelContainer.new()
var _hint := Label.new()
var _dialog := Control.new()
var _d_title := Label.new()
var _d_level := Label.new()
var _d_boss := Label.new()
var _dialog_data: Dictionary = {}

## Masmorra em que o jogador está agora (nós de dentro dela).
var _inside_id := ""
var _inside_nodes: Array[Node] = []
var _exits: Array[Vector2] = [] ## escada e portal (tiles do mundo)
var _near_exit := false
var _dungeon: Dictionary = {}
var _portal: Marker
var _boss: Boss
var _chests: Array = [] ## Marker de cada baú
var _near_chest := -1
var _boss_check := 0.0
var _banner := Label.new()
var _banner_time := 0.0


func _ready() -> void:
	layer = 10
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Aviso "E: entrar" em cima da barra rápida.
	_hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_panel.position.y -= 78
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_panel.visible = false
	_hint.add_theme_font_size_override("font_size", 14)
	_hint_panel.add_child(_hint)
	root.add_child(_hint_panel)

	# Nome da masmorra ao entrar (some sozinho).
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.position.y = 90
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.add_theme_font_size_override("font_size", 30)
	_banner.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.visible = false
	root.add_child(_banner)

	# Painel da masmorra.
	_dialog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dialog.visible = false
	root.add_child(_dialog)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			_close())
	_dialog.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dialog.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(18))
	panel.custom_minimum_size = Vector2(420, 0)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_d_title.add_theme_font_size_override("font_size", 24)
	_d_title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(_d_title)
	box.add_child(_d_level)
	_d_boss.add_theme_font_size_override("font_size", 14)
	box.add_child(_d_boss)
	var desc := Label.new()
	desc.text = "Um percurso fixo cheio de salas e baús.\nNo fim, o chefe guarda o portal de volta."
	desc.add_theme_font_size_override("font_size", 13)
	box.add_child(desc)
	var soon := Label.new()
	soon.text = "Em breve: inimigos pelo caminho, luta com o chefe e baús abrindo."
	soon.add_theme_font_size_override("font_size", 12)
	soon.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(soon)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_END
	buttons.add_theme_constant_override("separation", 8)
	box.add_child(buttons)
	var close := Button.new()
	close.text = "Fechar"
	close.pressed.connect(_close)
	buttons.add_child(close)
	var enter := Button.new()
	enter.text = "Entrar (E)"
	enter.pressed.connect(_enter)
	buttons.add_child(enter)


func _process(delta: float) -> void:
	if state.dungeon_id != _inside_id:
		_set_inside(state.dungeon_id)
	if _banner_time > 0.0:
		_banner_time -= delta
		_banner.modulate.a = clampf(_banner_time / 0.8, 0.0, 1.0)
		_banner.visible = _banner_time > 0.0

	if _inside_id != "":
		_update_inside(delta)
		return

	_near_exit = false
	_timer -= delta
	if _timer <= 0.0:
		_timer = REFRESH
		_refresh_views()
	_near = Game.dungeons.nearest(state.grid_pos, REACH)
	if not _near.is_empty() and not Game.is_revealed(Vector2i(Vector2(_near["center"]).round())):
		_near = {}
	_hint_panel.visible = not _near.is_empty() and not Game.ui_blocking
	if _hint_panel.visible:
		_hint.text = "E: entrar  ·  %s (Nv. %d)" % [_near["name"], _near["level"]]
		_hint_panel.reset_size()


func _refresh_views() -> void:
	var p := Vector2i(state.grid_pos.round())
	var keep := {}
	for d in Game.dungeons.in_rect(p - Vector2i(RANGE, RANGE), p + Vector2i(RANGE, RANGE)):
		keep[d["id"]] = true
		if not _views.has(d["id"]):
			var v := Entrance.new()
			v.data = d
			v.name = "Masmorra_" + d["id"]
			world_root.add_child(v)
			_views[d["id"]] = v
	for id in _views.keys():
		if not keep.has(id):
			_views[id].queue_free()
			_views.erase(id)


func _unhandled_input(event: InputEvent) -> void:
	if _dialog.visible:
		if event.is_action_pressed("interagir"):
			_enter()
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			_close()
			get_viewport().set_input_as_handled()
		return
	if Game.ui_blocking or not event.is_action_pressed("interagir"):
		return
	if _near_chest >= 0:
		if Game.submit_command(Commands.open_chest(_inside_id, _near_chest)):
			Sfx.play("chest")
			Game.notify("Baú aberto!", Color("f0c860"))
		get_viewport().set_input_as_handled()
	elif _near_exit:
		Game.submit_command(Commands.leave_dungeon())
		get_viewport().set_input_as_handled()
	elif not _near.is_empty():
		_open(_near)
		get_viewport().set_input_as_handled()


func _open(d: Dictionary) -> void:
	_dialog_data = d
	_d_title.text = d["name"]
	var lvl: int = d["level"]
	var need := CommandProcessor.required_level(d)
	_d_level.text = "Nível da masmorra: %d   ·   Precisa: nível %d   (você: %d)" % [lvl, need, state.level]
	_d_level.add_theme_color_override("font_color", Color("e06a50") if state.level < need else Color("8fd06a"))
	if DungeonState.boss_dead(d["id"]):
		_d_boss.text = "Chefe: %s  (derrotado; volta em alguns minutos)" % d["boss_name"]
		_show_dialog()
		return
	_d_boss.text = "Chefe: %s" % d["boss_name"]
	_show_dialog()


func _show_dialog() -> void:
	_dialog.visible = true
	Game.ui_blocking = true


func _enter() -> void:
	var d := _dialog_data
	_close()
	if not d.is_empty():
		if state.level < CommandProcessor.required_level(d) and not Game.creative:
			Game.notify("Você precisa do nível %d para entrar aqui." % CommandProcessor.required_level(d), Color("e06a50"))
			Sfx.play("ui_back")
		elif Game.submit_command(Commands.enter_dungeon(d["id"])):
			Sfx.play("portal")


func _close() -> void:
	_dialog.visible = false
	Game.ui_blocking = false


func is_open() -> bool:
	return _dialog.visible


## Entrou/saiu de uma masmorra: cria (ou apaga) a escada, o portal, os baús e o chefe.
func _set_inside(id: String) -> void:
	for n in _inside_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_inside_nodes.clear()
	_exits.clear()
	_chests.clear()
	_portal = null
	_boss = null
	_dungeon = {}
	_inside_id = id
	if id == "":
		return
	var d := Game.dungeons.by_id(id)
	if d.is_empty():
		return
	_dungeon = d
	var lay := DungeonLayouts.get_layout(d["theme"])
	var info := DungeonLayouts.theme_info(d["theme"])
	var glow: Color = info["glow"]

	var stairs := Marker.new()
	stairs.kind = Marker.STAIRS
	stairs.tile = DungeonSites.to_world(d, lay.stairs)
	stairs.glow = Color(1.0, 0.95, 0.8)
	_add_inside(stairs)
	_exits.append(Vector2(stairs.tile))

	var portal := Marker.new()
	portal.kind = Marker.PORTAL
	portal.tile = DungeonSites.to_world(d, lay.portal)
	portal.glow = glow
	_add_inside(portal)
	_portal = portal

	for c in lay.chests:
		var chest := Marker.new()
		chest.kind = Marker.CHEST
		chest.tile = DungeonSites.to_world(d, c)
		chest.glow = Color(1.0, 0.85, 0.45)
		_add_inside(chest)
		_chests.append(chest)

	_spawn_boss()


	_banner.text = "%s  ·  Nv. %d" % [d["name"], d["level"]]
	_banner.visible = true
	_banner_time = BANNER_TIME


func _add_inside(n: Node) -> void:
	world_root.add_child(n)
	_inside_nodes.append(n)


## A entrada desenhada no mundo.
class Entrance extends Node2D:
	var data: Dictionary
	var _sheet: CharacterSheet
	var _fade := 0.0

	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if ResourceLoader.exists(SPRITE + ".png"):
			_sheet = CharacterSheet.get_cached(SPRITE)
		position = Game.grid_to_world(data["center"])
		modulate.a = 0.0

	func _process(delta: float) -> void:
		var o: Vector2i = data["origin"]
		var seen := Game.chunks.reveal_all
		if not seen:
			for t in [o, o + Vector2i(DungeonSites.SIZE - 1, DungeonSites.SIZE - 1), Vector2i(Vector2(data["center"]).round())]:
				if Game.is_revealed(t):
					seen = true
					break
		_fade = move_toward(_fade, 1.0 if seen else 0.0, delta * 2.0)
		modulate.a = _fade
		visible = _fade > 0.0

	func _draw() -> void:
		if _sheet:
			# Mesmo jeito do acampamento: nó no centro da área, base em losango.
			BuildingRenderer.draw_sheet(self, _sheet, 0, Vector2.ZERO, DungeonSites.SIZE)
			return
		# Sem arte: um arco de pedra simples.
		var c := Vector2(0, -6)
		draw_colored_polygon(PackedVector2Array([c + Vector2(-30, 8), c + Vector2(0, -8), c + Vector2(30, 8), c + Vector2(0, 24)]), Color("6b665c"))
		draw_rect(Rect2(c + Vector2(-14, -24), Vector2(28, 30)), Color("8a8478"))
		draw_rect(Rect2(c + Vector2(-8, -16), Vector2(16, 22)), Color("141018"))


## Escada de saída, portal do chefe ou baú (desenhados em código, com luz).
class Marker extends Node2D:
	enum { STAIRS, PORTAL, CHEST }
	var kind := STAIRS
	var tile := Vector2i.ZERO
	var glow := Color.WHITE
	var active := true ## portal: só abre depois do chefe
	var opened := false ## baú já aberto
	var _light := PointLight2D.new()
	var _t := 0.0

	func _ready() -> void:
		position = Game.tile_to_world(tile)
		_light.texture = CaveView._radial_texture(128)
		_light.color = glow
		_light.energy = 0.9 if kind != CHEST else 0.5
		_light.texture_scale = 1.6 if kind == PORTAL else 1.0
		_light.position = Vector2(0, -10)
		add_child(_light)

	func _process(delta: float) -> void:
		_t += delta
		# Só aparece depois de descoberto (não entrega onde ficam os baús).
		visible = Game.chunks.reveal_all or Game.is_revealed(tile)
		if kind == PORTAL:
			_light.energy = (0.85 + sin(_t * 2.4) * 0.2) if active else 0.15
			queue_redraw()
		elif kind == CHEST:
			_light.energy = 0.15 if opened else 0.5
			queue_redraw()

	func _draw() -> void:
		match kind:
			STAIRS: _draw_stairs()
			PORTAL: _draw_portal()
			CHEST: _draw_chest()

	## Degraus de pedra subindo (para cima-esquerda na tela), com a luz de fora.
	func _draw_stairs() -> void:
		for i in 5:
			var y := -float(i) * 4.0
			var x := -float(i) * 2.0
			var w := 15.0 - i * 1.0
			var top := PackedVector2Array([Vector2(x - w, y), Vector2(x, y - w * 0.5), Vector2(x + w, y), Vector2(x, y + w * 0.5)])
			var front := PackedVector2Array([Vector2(x - w, y), Vector2(x, y + w * 0.5), Vector2(x + w, y), Vector2(x + w, y + 4), Vector2(x, y + w * 0.5 + 4), Vector2(x - w, y + 4)])
			draw_colored_polygon(front, Color("3a3640").lerp(Color("24212a"), i * 0.1))
			draw_colored_polygon(top, Color("5e5964").lerp(Color("8a8478"), i * 0.15))
		# luz do dia lá em cima
		draw_circle(Vector2(-10, -24), 6.0, Color(1.0, 0.95, 0.8, 0.35))

	## Arco com redemoinho de luz (cor do tema).
	func _draw_portal() -> void:
		var c := Vector2(0, -16)
		draw_colored_polygon(_ellipse(c, 13, 18), Color("2a2630"))
		if not active:
			# fechado: arco apagado, só umas faíscas
			draw_colored_polygon(_ellipse(c, 10, 15), Color("141018"))
			draw_arc(c, 8.0, _t, _t + 0.6, 6, Color(glow, 0.35), 1.0)
			return
		draw_colored_polygon(_ellipse(c, 10, 15), Color(glow, 0.55))
		for k in 3:
			var r := 9.0 - k * 2.8
			var a0 := _t * (1.5 + k * 0.7)
			draw_arc(c, r, a0, a0 + PI * 1.3, 16, Color(glow.lightened(0.4), 0.9), 1.4)
		draw_colored_polygon(_ellipse(Vector2(0, 0), 15, 5), Color(glow, 0.25))

	## Baú fechado (abrir vem na próxima etapa).
	func _draw_chest() -> void:
		draw_colored_polygon(_ellipse(Vector2(1, 1), 10, 4), Color(0, 0, 0, 0.35))
		if opened:
			draw_rect(Rect2(-8, -10, 16, 10), Color("4a2e18"))
			draw_rect(Rect2(-7, -9, 14, 3), Color("1a0e06"))
			draw_colored_polygon(PackedVector2Array([Vector2(-8, -10), Vector2(8, -10), Vector2(9, -19), Vector2(-7, -19)]), Color("6a4224"))
			draw_rect(Rect2(-8, -10, 16, 10), Color("2a1808"), false, 1.0)
			return
		draw_rect(Rect2(-8, -10, 16, 10), Color("6a4224"))
		draw_rect(Rect2(-8, -15, 16, 6), Color("8a5a30"))
		draw_rect(Rect2(-8, -10.5, 16, 1.5), Color("d8b050"))
		draw_rect(Rect2(-1.5, -12, 3, 4), Color("f0d070"))
		draw_rect(Rect2(-8, -15, 16, 15), Color("2a1808"), false, 1.0)

	static func _ellipse(c: Vector2, rx: float, ry: float) -> PackedVector2Array:
		var pts := PackedVector2Array()
		for i in 20:
			var a := TAU * i / 20.0
			pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
		return pts




## Dentro da masmorra: baús perto, saídas, chefe (renasce) e portal.
func _update_inside(delta: float) -> void:
	_near = {}
	var boss_dead := DungeonState.boss_dead(_inside_id)
	if _portal:
		_portal.active = boss_dead
	# Chefe renasceu (passou o tempo) e eu não estou com um: cria de novo.
	_boss_check -= delta
	if _boss_check <= 0.0:
		_boss_check = 1.0
		if not boss_dead and (_boss == null or not is_instance_valid(_boss) or _boss.is_dead()):
			if Net.is_client():
				_boss = _find_boss(_inside_id) # o chefe vem do host
			else:
				_spawn_boss()
	_near_exit = false
	for e in _exits:
		if state.grid_pos.distance_to(e) <= CommandProcessor.EXIT_REACH:
			_near_exit = true
	if boss_dead and _portal and state.grid_pos.distance_to(Vector2(_portal.tile)) <= CommandProcessor.EXIT_REACH:
		_near_exit = true
	_near_chest = -1
	for i in _chests.size():
		var c: Marker = _chests[i]
		c.opened = DungeonState.chest_opened(_inside_id, i)
		if not c.opened and state.grid_pos.distance_to(Vector2(c.tile)) <= 2.0:
			_near_chest = i
	_hint_panel.visible = (_near_exit or _near_chest >= 0) and not Game.ui_blocking
	if _hint_panel.visible:
		_hint.text = "E: abrir o baú" if _near_chest >= 0 else ("E: portal de volta" if boss_dead and _portal and state.grid_pos.distance_to(Vector2(_portal.tile)) <= CommandProcessor.EXIT_REACH else "E: sair da masmorra")
		_hint_panel.reset_size()


func _spawn_boss() -> void:
	if _dungeon.is_empty() or DungeonState.boss_dead(_dungeon["id"]):
		return
	var existing := _find_boss(_dungeon["id"]) # o host pode já ter criado (amigo lá dentro)
	if existing:
		_boss = existing
		return
	var lay := DungeonLayouts.get_layout(_dungeon["theme"])
	var info := DungeonLayouts.theme_info(_dungeon["theme"])
	_boss = Boss.new()
	_boss.setup_boss(_dungeon, info, DungeonSites.to_world(_dungeon, lay.boss))
	_add_inside(_boss)


## Chefe que está lutando agora (para a barra de vida do HUD).
func active_boss() -> Boss:
	if _boss and is_instance_valid(_boss) and _boss.awake and not _boss.is_dead():
		return _boss
	return null


func _find_boss(id: String) -> Boss:
	for n in get_tree().get_nodes_in_group("bosses"):
		var b := n as Boss
		if b and not b.is_dead() and b.dungeon.get("id", "") == id:
			return b
	return null
