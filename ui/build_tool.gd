class_name BuildTool
extends Node2D
## Ferramenta de construção (fica no World, desenha a prévia no mapa).
##
##   - Escolha algo no menu de construção => prévia verde/vermelha no mouse.
##   - Clique esquerdo constrói; SEGURANDO e arrastando faz uma linha de
##     esteiras que já viram na direção do arrasto.
##   - R gira (com nada escolhido, R gira a esteira embaixo do mouse).
##   - Clique direito: com algo escolhido, cancela; sem nada, remove
##     (segurando e arrastando remove várias).
##   - Esc cancela.
## Tudo vira comando (Commands.build/remove/rotate); quem decide é o host.

signal selection_changed(type: int)

const MSG_TIME := 1.4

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


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS # prévia usa a arte com "detalhe"


func select(type: int) -> void:
	if type == selected:
		type = Defs.Building.NONE # clicar de novo no mesmo botão desmarca
	selected = type
	Game.build_tool_active = type != Defs.Building.NONE
	_placing = false
	selection_changed.emit(selected)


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
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				if selected != Defs.Building.NONE:
					rot = (rot + 1) % 4
				else:
					var b := Game.sim.building_at(_hover_tile())
					if b and Defs.BUILDING_INFO[b.type]["rotates"]:
						Game.submit_command(Commands.rotate(b.origin, (b.rot + 1) % 4))
						Sfx.play("ui", -8.0)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE:
				if selected != Defs.Building.NONE:
					select(Defs.Building.NONE)
					get_viewport().set_input_as_handled()
	var mb := event as InputEventMouseButton
	if mb == null:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT and selected != Defs.Building.NONE:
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
			if Game.submit_command(Commands.remove(b.origin)):
				Sfx.play("remove", -4.0)
	queue_redraw()


func _try_place(origin: Vector2i) -> void:
	# Arrastando esteira: a anterior e a nova apontam na direção do arrasto.
	if _has_last and selected == Defs.Building.ESTEIRA:
		var d := Defs.DIRS.find(origin - _last_origin)
		if d >= 0:
			var prev := Game.sim.building_at(_last_origin)
			if prev is Conveyor and prev.rot != d:
				Game.submit_command(Commands.rotate(_last_origin, d))
			rot = d
	_last_origin = origin
	_has_last = true
	if Game.sim.building_at(origin) != null and selected == Defs.Building.ESTEIRA:
		return # arrastando por cima de esteira que já existe: só segue
	var why := _why_not(origin)
	if why != "":
		_show_msg(why, origin)
		return
	if Game.submit_command(Commands.build(selected, origin, rot)):
		Sfx.play("build", -6.0, randf_range(0.95, 1.05))


## Mesmo teste do host, feito antes para mostrar o motivo na tela.
func _why_not(origin: Vector2i) -> String:
	var info: Dictionary = Defs.BUILDING_INFO[selected]
	var n: int = info["size"]
	var center := Vector2(origin) + Vector2(n - 1, n - 1) / 2.0
	if not Game.creative and player.state.grid_pos.distance_to(center) > CommandProcessor.BUILD_REACH:
		return "Longe demais"
	var why := Game.sim.can_place(selected, origin)
	if why != "":
		return why
	if not Game.sim.has_items(info["cost"]):
		return "Faltam recursos no núcleo"
	return ""


func _show_msg(text: String, origin: Vector2i) -> void:
	_msg = text
	_msg_time = MSG_TIME
	_msg_pos = Game.grid_to_world(Vector2(origin)) + Vector2(0, -28)


func _draw() -> void:
	var t := BuildingRenderer.sim_time(Game.sim)
	if selected != Defs.Building.NONE and not Game.ui_blocking:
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
