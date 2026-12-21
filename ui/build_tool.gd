class_name BuildTool
extends Node2D
## Ferramenta de construção (fica no World, desenha a prévia no mapa).
##
##   - Escolha algo no menu de construção => prévia verde/vermelha no mouse.
##   - Clique esquerdo constrói; SEGURANDO e arrastando faz uma linha de
##     esteiras que já viram na direção do arrasto.
##   - Shift + clique (com esteira): traça sozinho o caminho de esteiras da
##     última esteira até o ponto clicado, desviando do que estiver no meio.
##     Clicando numa máquina, a última esteira entra nela.
##   - R gira (com nada escolhido, R gira a esteira embaixo do mouse).
##   - Clique direito: com algo escolhido, cancela; sem nada, remove
##     (segurando e arrastando remove várias).
##   - Ctrl+Z desfaz (construir, remover, girar; um arrasto inteiro de uma vez).
##   - Ctrl+C: arraste um retângulo para copiar as construções; depois clique
##     para colar (R gira a cópia). Ctrl+V cola de novo a última cópia.
##   - Clique da rodinha numa construção: pega a mesma (tipo e direção).
##   - Esc cancela.
## Tudo vira comando (Commands.build/remove/rotate); quem decide é o host.

signal selection_changed(type: int)
signal hint_changed(text: String) ## dica de teclas dos modos copiar/colar ("" = nenhuma)

const MSG_TIME := 1.4
const HISTORY_MAX := 40 ## quantos passos dá para desfazer
const ROUTE_MARGIN := 14 ## quanto o caminho pode sair do retângulo entre os pontos
const ROUTE_MAX_NODES := 6000

enum Mode { NORMAL, COPY, PASTE }

var player: Player
var selected: int = Defs.Building.NONE
var rot := 0

var _placing := false
var _removing := false
var _last_origin := Vector2i.ZERO
var _has_last := false
var _msg := ""
var _msg_time := 0.0
var _msg_pos := Vector2.ZERO
## Só para testes automáticos: se definido, substitui a posição do mouse
## (o cursor real do sistema não interfere no teste).
var mouse_override: Variant = null

# Desfazer: lista de grupos; cada grupo é uma lista de ações
# {"k": "build"|"rem"|"rot", "type", "o", "rot", "from", "filter"}.
var _history: Array = []
var _group: Array = []

# Copiar/colar.
var _mode := Mode.NORMAL
var _copy_start := Vector2i.ZERO
var _copy_dragging := false
var _blueprint: Array = [] # [{type, off: Vector2i, rot, filter}]

# Esteira até um ponto.
var _route_from := Vector2i.MAX # última esteira posta (início do próximo caminho)
var _route_key := Vector4i.ZERO
var _route: Array[Vector2i] = [] # tiles do caminho (sem o início)
var _route_into := false # o último tile do caminho é uma máquina (não constrói nele)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # prévia usa a arte com "detalhe"


func select(type: int) -> void:
	if type == selected:
		type = Defs.Building.NONE # clicar de novo no mesmo botão desmarca
	selected = type
	_placing = false
	_set_mode(Mode.NORMAL)
	Game.build_tool_active = type != Defs.Building.NONE
	selection_changed.emit(selected)


func _set_mode(m: Mode) -> void:
	_mode = m
	_copy_dragging = false
	Game.build_tool_active = m != Mode.NORMAL or selected != Defs.Building.NONE
	match m:
		Mode.COPY:
			hint_changed.emit("Copiar  ·  Arraste um retângulo sobre as construções  ·  Esc: cancelar")
		Mode.PASTE:
			hint_changed.emit("Colar (%d construções)  ·  Clique: colar  ·  R: girar  ·  Esc: cancelar" % _blueprint.size())
		_:
			hint_changed.emit("")


func _size() -> int:
	return Defs.BUILDING_INFO[selected]["size"] if selected != Defs.Building.NONE else 1


## Origem (canto) da construção para que ela fique centrada no mouse.
func _hover_origin() -> Vector2i:
	var g := Game.world_to_grid(_mouse_world())
	var half := (_size() - 1) / 2.0
	return Vector2i(floori(g.x - half + 0.5), floori(g.y - half + 0.5))


func _hover_tile() -> Vector2i:
	return Game.world_to_tile(_mouse_world())


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_blocking:
		return
	var key := event as InputEventKey
	if key and key.pressed and not key.echo:
		if key.ctrl_pressed:
			match key.physical_keycode:
				KEY_Z:
					_undo()
					get_viewport().set_input_as_handled()
					return
				KEY_C:
					if selected != Defs.Building.NONE:
						select(Defs.Building.NONE)
					_set_mode(Mode.COPY)
					get_viewport().set_input_as_handled()
					return
				KEY_V:
					if _blueprint.is_empty():
						_show_msg("Nada copiado ainda (Ctrl+C)", _hover_tile())
					else:
						if selected != Defs.Building.NONE:
							select(Defs.Building.NONE)
						_set_mode(Mode.PASTE)
					get_viewport().set_input_as_handled()
					return
		match key.keycode:
			KEY_R:
				if _mode == Mode.PASTE:
					_rotate_blueprint()
				elif selected != Defs.Building.NONE:
					rot = (rot + 1) % 4
				elif not (player and player.combat and player.combat.weapon_in_hand()): # com arma, R é o 3º poder
					var b := Game.sim.building_at(_hover_tile())
					if b and Defs.BUILDING_INFO[b.type]["rotates"]:
						var from: int = b.rot
						var to := (from + 1) % 4
						if Game.submit_command(Commands.rotate(b.origin, to)):
							_record({"k": "rot", "o": b.origin, "from": from, "rot": to})
						Sfx.play("ui", -8.0)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if _mode != Mode.NORMAL:
					_set_mode(Mode.NORMAL)
					get_viewport().set_input_as_handled()
				elif selected != Defs.Building.NONE:
					select(Defs.Building.NONE)
					get_viewport().set_input_as_handled()
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	# Clique da rodinha numa construção: pega a mesma (tipo e direção) para construir.
	if mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
		var b := Game.sim.building_at(_hover_tile())
		if b and not (b is Core) and Defs.BUILDING_INFO[b.type].get("menu", false):
			if not Defs.building_unlocked(b.type):
				_show_msg("Precisa pesquisar antes", _hover_tile())
			else:
				if selected != b.type:
					select(b.type)
				else:
					_set_mode(Mode.NORMAL)
				rot = b.rot
				Sfx.play("ui", -6.0)
			get_viewport().set_input_as_handled()
		return
	if _mode != Mode.NORMAL:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if _mode == Mode.COPY:
				if mb.pressed:
					_copy_start = _hover_tile()
					_copy_dragging = true
				elif _copy_dragging:
					_finish_copy()
			elif mb.pressed:
				_paste()
			get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_set_mode(Mode.NORMAL)
			get_viewport().set_input_as_handled()
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and selected != Defs.Building.NONE:
		if mb.pressed and mb.shift_pressed and selected == Defs.Building.ESTEIRA:
			_place_route()
			_placing = false
			get_viewport().set_input_as_handled()
			return
		_placing = mb.pressed
		_has_last = false
		if mb.pressed:
			_try_place(_hover_origin())
		get_viewport().set_input_as_handled()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		if mb.pressed and selected != Defs.Building.NONE:
			select(Defs.Building.NONE)
		else:
			if mb.pressed and Game.sim.building_at(_hover_tile()) == null:
				return # nada para remover: o clique direito fica para o especial da arma
			_removing = mb.pressed
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_msg_time -= delta
	if Game.ui_blocking:
		_placing = false
		_removing = false
		_copy_dragging = false
	if _placing and _has_last:
		var target := _hover_origin()
		# Anda do último ponto até o mouse, um passo por vez (linha reta,
		# mesmo que o mouse tenha pulado vários tiles num quadro).
		# Construções grandes andam de "size" em "size" (lado a lado).
		var s := _size()
		for guard in 64:
			var diff := target - _last_origin
			if absi(diff.x) < s and absi(diff.y) < s:
				break
			var step := Vector2i(signi(diff.x), 0) if absi(diff.x) >= absi(diff.y) else Vector2i(0, signi(diff.y))
			_try_place(_last_origin + step * s)
	if _removing:
		var b := Game.sim.building_at(_hover_tile())
		if b and not (b is Core):
			var act := {"k": "rem", "type": b.type, "o": b.origin, "rot": b.rot}
			if b is ItemFilter:
				act["filter"] = b.filter
			if Game.submit_command(Commands.remove(b.origin)):
				_record(act)
				Sfx.play("remove", -4.0)
	# Um arrasto inteiro (construir ou remover) vira um passo só do desfazer.
	if not _placing and not _removing and not _group.is_empty():
		_history.append(_group)
		_group = []
		if _history.size() > HISTORY_MAX:
			_history.pop_front()
	queue_redraw()


func _try_place(origin: Vector2i) -> void:
	# Arrastando esteira: a anterior e a nova apontam na direção do arrasto.
	if _has_last and selected == Defs.Building.ESTEIRA:
		var d := Defs.DIRS.find(origin - _last_origin)
		if d >= 0:
			var prev := Game.sim.building_at(_last_origin)
			if prev is Conveyor and prev.rot != d:
				var from: int = prev.rot
				if Game.submit_command(Commands.rotate(_last_origin, d)):
					_record({"k": "rot", "o": _last_origin, "from": from, "rot": d})
			rot = d
	_last_origin = origin
	_has_last = true
	if Game.sim.building_at(origin) != null and selected == Defs.Building.ESTEIRA:
		if Game.sim.building_at(origin) is Conveyor:
			_route_from = origin
		return # arrastando por cima de esteira que já existe: só segue
	var why := _why_not(origin)
	if why != "":
		_show_msg(why, origin)
		return
	var upgrade := Game.sim.upgrade_target(selected, origin) != null
	if Game.submit_command(Commands.build(selected, origin, rot)):
		Sfx.play("build", -6.0, randf_range(0.95, 1.05))
		if not upgrade: # evoluir broca não dá para desfazer (a menor já foi gasta)
			_record({"k": "build", "type": selected, "o": origin, "rot": rot})
		if selected == Defs.Building.ESTEIRA:
			_route_from = origin


## Mesmo teste do host, feito antes para mostrar o motivo na tela.
func _why_not(origin: Vector2i, type := -1) -> String:
	if type < 0:
		type = selected
	var info: Dictionary = Defs.BUILDING_INFO[type]
	var n: int = info["size"]
	var center := Vector2(origin) + Vector2(n - 1, n - 1) / 2.0
	if not Game.creative and player.state.grid_pos.distance_to(center) > CommandProcessor.BUILD_REACH:
		return "Longe demais"
	var why := Game.sim.can_place(type, origin)
	if why != "":
		return why
	if not Game.sim.has_items(info["cost"]):
		return "Faltam recursos no núcleo"
	return ""


func _show_msg(text: String, origin: Vector2i) -> void:
	_msg = text
	_msg_time = MSG_TIME
	_msg_pos = Game.grid_to_world(Vector2(origin)) + Vector2(0, -28)


# --- Desfazer ------------------------------------------------------------------

func _record(action: Dictionary) -> void:
	_group.append(action)


func _undo() -> void:
	if not _group.is_empty():
		_history.append(_group)
		_group = []
	if _history.is_empty():
		_show_msg("Nada para desfazer", _hover_tile())
		return
	var group: Array = _history.pop_back()
	var failed := 0
	for i in range(group.size() - 1, -1, -1):
		var a: Dictionary = group[i]
		var o: Vector2i = a["o"]
		var b := Game.sim.building_at(o)
		match a["k"]:
			"build":
				if b and b.origin == o and b.type == a["type"]:
					if not Game.submit_command(Commands.remove(o)):
						failed += 1
			"rem":
				if b == null:
					if Game.submit_command(Commands.build(a["type"], o, a["rot"])):
						if a.has("filter"):
							Game.submit_command(Commands.set_filter(o, a["filter"]))
					else:
						failed += 1
				else:
					failed += 1
			"rot":
				if b and b.origin == o and b.rot == a["rot"]:
					if not Game.submit_command(Commands.rotate(o, a["from"])):
						failed += 1
	Sfx.play("remove", -6.0)
	_show_msg("Desfeito" if failed == 0 else "Desfeito em parte (%d não deu)" % failed, _hover_tile())


# --- Copiar / colar ------------------------------------------------------------

func _finish_copy() -> void:
	_copy_dragging = false
	var a := _copy_start
	var b := _hover_tile()
	var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	_blueprint.clear()
	for bld: Building in Game.sim.buildings.values():
		if bld is Core:
			continue
		var o: Vector2i = bld.origin
		var far: Vector2i = o + Vector2i(bld.size - 1, bld.size - 1)
		if o.x < lo.x or o.y < lo.y or far.x > hi.x or far.y > hi.y:
			continue # só o que cabe inteiro no retângulo
		var e := {"type": bld.type, "off": o - lo, "rot": bld.rot, "size": bld.size}
		if bld is ItemFilter:
			e["filter"] = bld.filter
		_blueprint.append(e)
	if _blueprint.is_empty():
		_show_msg("Nada para copiar aí", b)
		_set_mode(Mode.NORMAL)
		return
	_set_mode(Mode.PASTE)


## Gira a cópia 90° (as posições e a direção de cada construção).
func _rotate_blueprint() -> void:
	var lo := Vector2i(1 << 30, 1 << 30)
	for e: Dictionary in _blueprint:
		var off: Vector2i = e["off"]
		var n: int = e["size"]
		# (x, y) -> (-y, x): o canto de menor coordenada passa a ser o de y maior
		e["off"] = Vector2i(-(off.y + n - 1), off.x)
		if Defs.BUILDING_INFO[e["type"]]["rotates"]:
			e["rot"] = (int(e["rot"]) + 1) % 4
		lo = Vector2i(mini(lo.x, e["off"].x), mini(lo.y, e["off"].y))
	for e: Dictionary in _blueprint:
		e["off"] = e["off"] - lo
	Sfx.play("ui", -8.0)


func _paste_anchor() -> Vector2i:
	var ext := Vector2i.ZERO
	for e: Dictionary in _blueprint:
		ext = Vector2i(maxi(ext.x, e["off"].x + e["size"]), maxi(ext.y, e["off"].y + e["size"]))
	return _hover_tile() - ext / 2


func _paste() -> void:
	var anchor := _paste_anchor()
	var placed := 0
	var reason := ""
	for e: Dictionary in _blueprint:
		var o: Vector2i = anchor + e["off"]
		var why := _why_not(o, e["type"])
		if why == "" and Game.submit_command(Commands.build(e["type"], o, e["rot"])):
			placed += 1
			_record({"k": "build", "type": e["type"], "o": o, "rot": e["rot"]})
			if e.has("filter"):
				Game.submit_command(Commands.set_filter(o, e["filter"]))
		elif reason == "":
			reason = why
	if placed > 0:
		Sfx.play("build", -4.0)
	if placed < _blueprint.size():
		_show_msg("Colou %d de %d%s" % [placed, _blueprint.size(), (": " + reason) if reason != "" else ""], _hover_tile())


# --- Esteira até um ponto --------------------------------------------------------

## Caminho de esteiras da última esteira até o tile do mouse (vazio se não der).
func _update_route() -> void:
	var target := _hover_tile()
	var from := _route_from
	var key := Vector4i(from.x, from.y, target.x, target.y)
	if key == _route_key and not _route.is_empty():
		return
	_route_key = key
	_route.clear()
	_route_into = false
	if from == Vector2i.MAX or not (Game.sim.building_at(from) is Conveyor) or target == from:
		return
	var tb := Game.sim.building_at(target)
	_route_into = tb != null and not (tb is Conveyor)
	if tb is Conveyor:
		return
	_route = _find_route(from, target)


## Dijkstra com custo extra para curvas (prefere linhas retas), em tiles livres.
func _find_route(from: Vector2i, target: Vector2i) -> Array[Vector2i]:
	var lo := Vector2i(mini(from.x, target.x), mini(from.y, target.y)) - Vector2i(ROUTE_MARGIN, ROUTE_MARGIN)
	var hi := Vector2i(maxi(from.x, target.x), maxi(from.y, target.y)) + Vector2i(ROUTE_MARGIN, ROUTE_MARGIN)
	var free_cache := {}
	var dist := {} # Vector3i(x, y, dir) -> custo
	var prev := {}
	var buckets: Array = [[Vector3i(from.x, from.y, -1)]]
	dist[Vector3i(from.x, from.y, -1)] = 0
	var cost := 0
	var visited := 0
	var goal := Vector3i(0, 0, -2)
	while cost < buckets.size() and visited < ROUTE_MAX_NODES:
		var bucket: Array = buckets[cost]
		while not bucket.is_empty():
			var s: Vector3i = bucket.pop_back()
			if dist.get(s, 1 << 30) < cost:
				continue
			visited += 1
			var t := Vector2i(s.x, s.y)
			if t == target:
				goal = s
				break
			for d in 4:
				var n: Vector2i = t + Defs.DIRS[d]
				if n.x < lo.x or n.y < lo.y or n.x > hi.x or n.y > hi.y:
					continue
				if n != target:
					if not free_cache.has(n):
						free_cache[n] = Game.sim.can_place(Defs.Building.ESTEIRA, n) == ""
					if not free_cache[n]:
						continue
				var c := cost + 2 + (1 if (s.z >= 0 and s.z != d) else 0)
				var ns := Vector3i(n.x, n.y, d)
				if c < dist.get(ns, 1 << 30):
					dist[ns] = c
					prev[ns] = s
					while buckets.size() <= c:
						buckets.append([])
					buckets[c].append(ns)
		if goal.z != -2:
			break
		cost += 1
	var path: Array[Vector2i] = []
	if goal.z == -2:
		return path
	var cur := goal
	while cur.z != -1:
		path.push_front(Vector2i(cur.x, cur.y))
		cur = prev[cur]
	return path


func _place_route() -> void:
	_update_route()
	if _route.is_empty():
		if _route_from == Vector2i.MAX or not (Game.sim.building_at(_route_from) is Conveyor):
			_show_msg("Ponha uma esteira primeiro: o caminho sai da última", _hover_tile())
		else:
			_show_msg("Não achei caminho até aí", _hover_tile())
		return
	var tiles: Array[Vector2i] = [_route_from]
	tiles.append_array(_route)
	var last := tiles.size() - (2 if _route_into else 1)
	var placed := 0
	var reason := ""
	for i in range(0, last + 1):
		var t := tiles[i]
		var d := Defs.DIRS.find(tiles[i + 1] - t) if i + 1 < tiles.size() else Defs.DIRS.find(t - tiles[i - 1])
		if i == 0: # a esteira de onde sai: vira para o caminho
			var b := Game.sim.building_at(t)
			if b is Conveyor and b.rot != d:
				var from: int = b.rot
				if Game.submit_command(Commands.rotate(t, d)):
					_record({"k": "rot", "o": t, "from": from, "rot": d})
			continue
		var why := _why_not(t, Defs.Building.ESTEIRA)
		if why != "" or not Game.submit_command(Commands.build(Defs.Building.ESTEIRA, t, d)):
			reason = why if why != "" else "Não deu"
			break
		_record({"k": "build", "type": Defs.Building.ESTEIRA, "o": t, "rot": d})
		_route_from = t
		placed += 1
	if placed > 0:
		Sfx.play("build", -4.0)
	if reason != "":
		_show_msg("Parou: " + reason, tiles[mini(placed + 1, tiles.size() - 1)])
	_route_key = Vector4i.ZERO


# --- Desenho -----------------------------------------------------------------

func _draw() -> void:
	var t := BuildingRenderer.sim_time(Game.sim)
	if _mode == Mode.COPY:
		var a := _copy_start if _copy_dragging else _hover_tile()
		var b := _hover_tile()
		var lo := Vector2(mini(a.x, b.x), mini(a.y, b.y))
		var hi := Vector2(maxi(a.x, b.x), maxi(a.y, b.y))
		_rect(lo - Vector2(0.5, 0.5), hi + Vector2(0.5, 0.5), Color(0.55, 0.8, 1.0, 0.95))
	elif _mode == Mode.PASTE and not Game.ui_blocking:
		var anchor := _paste_anchor()
		for e: Dictionary in _blueprint:
			var o: Vector2i = anchor + e["off"]
			var n: int = e["size"]
			var c := Game.grid_to_world(Vector2(o) + Vector2(n - 1, n - 1) / 2.0)
			var ok := _why_not(o, e["type"]) == ""
			BuildingRenderer.draw_type(self, e["type"], c, e["rot"], t,
				Color(0.6, 0.85, 1.0, 0.6) if ok else Color(1.0, 0.45, 0.45, 0.55))
	elif selected != Defs.Building.NONE and not Game.ui_blocking:
		if selected == Defs.Building.ESTEIRA and Input.is_key_pressed(KEY_SHIFT):
			_draw_route(t)
		else:
			var origin := _hover_origin()
			var n := _size()
			var c := Game.grid_to_world(Vector2(origin) + Vector2(n - 1, n - 1) / 2.0)
			var ok := _why_not(origin) == ""
			var tint := Color(0.6, 1.0, 0.6, 0.65) if ok else Color(1.0, 0.45, 0.45, 0.6)
			_footprint(c, n, Color(0.5, 1, 0.5, 0.9) if ok else Color(1, 0.35, 0.35, 0.9))
			BuildingRenderer.draw_type(self, selected, c, rot, t, tint)
			if selected == Defs.Building.ESTEIRA:
				_arrow(c, rot, tint)
			elif Defs.is_drill(selected):
				_drill_info(origin, c)
	elif _removing or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		var b := Game.sim.building_at(_hover_tile())
		if b:
			_footprint(Game.grid_to_world(b.grid_center()), b.size, Color(1, 0.3, 0.3, 0.9))
	if _msg_time > 0.0:
		var a := clampf(_msg_time / 0.4, 0.0, 1.0)
		UiStyle.draw_text(self, _msg_pos, _msg, 10, Color(1, 0.6, 0.55, a), true)


## Prévia do caminho de esteiras (Shift segurado).
func _draw_route(t: float) -> void:
	_update_route()
	var mouse_c := Game.grid_to_world(Vector2(_hover_tile()))
	if _route.is_empty():
		var why := "Shift + clique: esteira da última até aqui"
		if _route_from == Vector2i.MAX or not (Game.sim.building_at(_route_from) is Conveyor):
			why = "Ponha uma esteira primeiro"
		elif _route_key != Vector4i.ZERO:
			why = "Sem caminho até aqui"
		_footprint(mouse_c, 1, Color(1, 0.35, 0.35, 0.9))
		UiStyle.draw_text(self, mouse_c + Vector2(0, -22), why, 10, Color(1, 0.75, 0.6), true)
		return
	var tiles: Array[Vector2i] = [_route_from]
	tiles.append_array(_route)
	var last := tiles.size() - (2 if _route_into else 1)
	var total := 0
	for i in range(1, last + 1):
		var p := tiles[i]
		var d := Defs.DIRS.find(tiles[i + 1] - p) if i + 1 < tiles.size() else Defs.DIRS.find(p - tiles[i - 1])
		var c := Game.grid_to_world(Vector2(p))
		var ok := _why_not(p, Defs.Building.ESTEIRA) == ""
		var tint := Color(0.6, 1.0, 0.6, 0.6) if ok else Color(1.0, 0.45, 0.45, 0.55)
		BuildingRenderer.draw_type(self, Defs.Building.ESTEIRA, c, d, t, tint)
		_arrow(c, d, tint)
		total += 1
	UiStyle.draw_text(self, mouse_c + Vector2(0, -22), "%d esteiras" % total, 10, UiStyle.TEXT, true)


## Contorno de um retângulo de tiles (cantos em coordenadas de grade).
func _rect(lo: Vector2, hi: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	for g in [lo, Vector2(hi.x, lo.y), hi, Vector2(lo.x, hi.y), lo]:
		pts.append(Game.grid_to_world(g))
	draw_polyline(pts, col, 1.5)


## Contorno do quadrado ocupado (n x n tiles) centrado em c.
func _footprint(c: Vector2, n: int, col: Color) -> void:
	var e := n * 0.5
	var pts := PackedVector2Array()
	for g in [Vector2(-e, -e), Vector2(e, -e), Vector2(e, e), Vector2(-e, e), Vector2(-e, -e)]:
		pts.append(c + BuildingRenderer.iso(g))
	draw_polyline(pts, col, 1.0)


## Seta mostrando para onde a esteira vai levar.
func _arrow(c: Vector2, r: int, col: Color) -> void:
	var d := Vector2(Defs.DIRS[r])
	var p := Vector2(-d.y, d.x)
	var tip := c + BuildingRenderer.iso(d * 0.95)
	draw_line(c + BuildingRenderer.iso(d * 0.45), tip, col, 2.0)
	draw_polyline(PackedVector2Array([
		tip + BuildingRenderer.iso(-d * 0.25 + p * 0.2), tip, tip + BuildingRenderer.iso(-d * 0.25 - p * 0.2)]), col, 2.0)


## Mostra o que a broca vai extrair e a velocidade.
func _drill_info(origin: Vector2i, c: Vector2) -> void:
	var o := Game.sim.ore_under(origin, 2)
	if o.y == 0:
		return
	var interval := Drill.interval_for(selected, o.x, o.y)
	var per_s := float(Simulation.TICK_RATE) / interval
	var text := "%s  ×%d  →  %.1f/s" % [Defs.ORE_INFO[o.x]["name"], o.y, per_s]
	if Game.sim.upgrade_target(selected, origin):
		text = "Evoluir  ·  " + text
	UiStyle.draw_text(self, c + Vector2(0, -34), text, 10, UiStyle.TEXT, true)


func _mouse_world() -> Vector2:
	return mouse_override if mouse_override != null else get_global_mouse_position()
