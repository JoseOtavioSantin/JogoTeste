class_name WorldMap
extends CanvasLayer
## Mapa do mundo (tecla M): tudo o que já foi explorado, na mesma orientação
## isométrica do jogo. Roda do mouse: zoom; arrastar: mover; M / Esc: fechar.
##
## As cores vêm dos chunks carregados ou, para os que já saíram da memória,
## do gerador do mundo (mesma seed => mesmo mapa) com as mudanças dos
## jogadores (Game.changes) por cima. Esses chunks gerados ficam guardados
## aqui, para abrir o mapa de novo ser rápido.

signal toggled(open: bool)

var state: PlayerState

var _root := Control.new()
var _view := MapView.new()
var _info := Label.new()


func _ready() -> void:
	layer = 10
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(14))
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 60
	panel.offset_top = 40
	panel.offset_right = -60
	panel.offset_bottom = -40
	_root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	var head := HBoxContainer.new()
	box.add_child(head)
	var title := Label.new()
	title.text = "Mapa"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	head.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(spacer)
	_info.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	head.add_child(_info)

	_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view.hovered.connect(_on_hover)
	box.add_child(_view)

	var foot := Label.new()
	foot.text = "Roda: zoom  ·  Arrastar: mover  ·  Botão direito: pôr/tirar marca  ·  Espaço: centralizar  ·  M / Esc: fechar"
	foot.add_theme_font_size_override("font_size", 12)
	foot.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(foot)
	_root.visible = false


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open == _root.visible:
		return
	if open:
		_view.state = state
		_view.rebuild()
		_view.pan = state.grid_pos
		_view.fit_zoom()
		_on_hover(Vector2i(state.grid_pos.round()))
	_root.visible = open
	Game.ui_blocking = open
	toggled.emit(open)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("mapa"):
		if not _root.visible and Game.ui_blocking:
			return # outra tela está aberta
		set_open(not _root.visible)
		get_viewport().set_input_as_handled()
	elif _root.visible and event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			set_open(false)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE:
			_view.pan = state.grid_pos
			_view.queue_redraw()
			get_viewport().set_input_as_handled()


func _on_hover(tile: Vector2i) -> void:
	var text := "%d, %d" % [tile.x, tile.y]
	if Game.is_revealed(tile):
		text += "  ·  " + Defs.BIOME_NAMES.get(Game.world_gen.biome_at(tile.x, tile.y), "")
	_info.text = text


## A área do mapa: imagem com um pixel por tile, desenhada em losango.
class MapView extends Control:
	signal hovered(tile: Vector2i)

	const MIN_ZOOM := 1.5
	const MAX_ZOOM := 18.0
	const UNSEEN := Color(0.05, 0.05, 0.07)

	var state: PlayerState
	var zoom := 4.0 ## meia largura do losango de um tile, em pixels de tela
	var pan := Vector2.ZERO ## tile (com fração) no centro da tela
	var _tex: ImageTexture
	var _origin := Vector2i.ZERO ## tile do pixel (0,0) da imagem
	var extent := Vector2i.ZERO ## tamanho (em tiles) da área com algo descoberto
	var step := 1 ## tiles por pixel da imagem (1, ou mais num mundo enorme)
	const MAX_TEX := 8192 ## lado máximo da imagem do mapa
	var _generated: Dictionary[Vector2i, Chunk] = {} ## chunks fora da memória
	var _dragging := false

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	## Monta a imagem de todos os chunks com algo descoberto (só do andar onde
	## o jogador está: o mundo OU o andar das masmorras, que fica em y >= 30000;
	## misturar os dois dava uma imagem gigante que a placa de vídeo recusa).
	func rebuild() -> void:
		var in_dungeon := state != null and state.dungeon_id != ""
		var coords: Array[Vector2i] = []
		for cc: Vector2i in Game.revealed:
			if (cc.y * Chunk.SIZE >= DungeonSites.PLANE_Y) == in_dungeon:
				coords.append(cc)
		if coords.is_empty():
			_tex = null
			return
		var lo := coords[0]
		var hi := coords[0]
		for cc in coords:
			lo = Vector2i(mini(lo.x, cc.x), mini(lo.y, cc.y))
			hi = Vector2i(maxi(hi.x, cc.x), maxi(hi.y, cc.y))
		_origin = lo * Chunk.SIZE
		extent = (hi - lo + Vector2i.ONE) * Chunk.SIZE
		# Trava de tamanho: mundo explorado enorme vira 1 pixel a cada "step" tiles.
		step = maxi(1, ceili(float(maxi(extent.x, extent.y)) / MAX_TEX))
		var img := Image.create_empty(ceili(float(extent.x) / step), ceili(float(extent.y) / step), false, Image.FORMAT_RGBA8)
		for cc in coords:
			var seen: PackedByteArray = Game.revealed[cc]
			var c := _chunk(cc)
			var base := cc * Chunk.SIZE - _origin
			for i in Chunk.SIZE * Chunk.SIZE:
				if seen[i] == 0:
					continue
				var p := base + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE)
				if step > 1 and (p.x % step != 0 or p.y % step != 0):
					continue
				img.set_pixelv(p / step, _color(c, i, cc * Chunk.SIZE + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE)))
		_tex = ImageTexture.create_from_image(img)
		queue_redraw()

	## Zoom para o que já foi descoberto caber na tela (sem ficar minúsculo
	## no começo, quando só a base foi explorada).
	func fit_zoom() -> void:
		var area := size if size.x > 10.0 else get_viewport_rect().size - Vector2(140, 160)
		# Distância (em "unidades de zoom") do centro até o canto mais longe do
		# que foi descoberto, na horizontal e na vertical da tela.
		var need := Vector2(1, 1)
		for k in 4:
			var corner := Vector2(_origin) + Vector2(extent.x * (k % 2), extent.y * (k / 2)) - pan
			need.x = maxf(need.x, absf(corner.x - corner.y))
			need.y = maxf(need.y, absf(corner.x + corner.y) * 0.5)
		zoom = clampf(minf(area.x * 0.47 / need.x, area.y * 0.47 / need.y), MIN_ZOOM, MAX_ZOOM)
		queue_redraw()


	## Dados do chunk: o carregado, ou um gerado de novo (e guardado).
	func _chunk(cc: Vector2i) -> Chunk:
		var loaded: Chunk = Game.chunks.loaded.get(cc)
		if loaded:
			_generated.erase(cc) # pode ter mudado; gera de novo se sair da memória
			return loaded
		if not _generated.has(cc):
			var c := Game.world_gen.generate_chunk(cc)
			var o := cc * Chunk.SIZE
			for i in Chunk.SIZE * Chunk.SIZE:
				var t := o + Vector2i(i % Chunk.SIZE, i / Chunk.SIZE)
				if Game.changes.has(t):
					var ch: Dictionary = Game.changes[t]
					c.ground[i] = ch["ground"]
					c.ore[i] = ch["ore"]
					c.feature[i] = ch.get("feature", Defs.Feature.NONE)
			_generated[cc] = c
		return _generated[cc]

	func _color(c: Chunk, i: int, t: Vector2i) -> Color:
		if Game.sim and Game.sim.cells.has(t):
			return Color("8a8478") if Game.sim.building_at(t) is Conveyor else Color("d8b060")
		var ore := c.ore[i]
		if ore > Defs.Ore.NONE:
			return (Defs.ITEM_INFO[Defs.ORE_INFO[ore]["item"]]["color"] as Color).lightened(0.15)
		var info: Dictionary = Defs.GROUND_INFO[c.ground[i]]
		var col: Color = info["color"]
		col = col.lightened(info["height"] * 0.06)
		if info.get("snow", false):
			col = Color("dfe6ee")
		if Defs.is_feature_solid(c.feature[i]):
			col = col.darkened(0.35) # árvores e pedras
		return col

	# --- Desenho ---------------------------------------------------------------

	func _axes() -> Array[Vector2]:
		return [Vector2(zoom, zoom / 2.0), Vector2(-zoom, zoom / 2.0)]

	func grid_to_screen(g: Vector2) -> Vector2:
		var a := _axes()
		var d := g - pan
		return size / 2.0 + a[0] * d.x + a[1] * d.y

	func screen_to_grid(p: Vector2) -> Vector2:
		var d := p - size / 2.0
		var u := d.x / zoom
		var v := 2.0 * d.y / zoom
		return pan + Vector2((u + v) / 2.0, (v - u) / 2.0)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), UNSEEN)
		if _tex:
			# O pixel (u, v) da imagem é o tile _origin + (u, v); o centro do
			# tile fica no meio do pixel (+0.5).
			var a := _axes()
			var o := grid_to_screen(Vector2(_origin) - Vector2(0.5, 0.5))
			draw_set_transform_matrix(Transform2D(a[0] * step, a[1] * step, o))
			draw_texture(_tex, Vector2.ZERO)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		# Acampamento(s)
		if Game.sim:
			for b in Game.sim.buildings.values():
				if b.type == Defs.Building.NUCLEO:
					var p := grid_to_screen(Vector2(b.grid_center()))
					_marker(p, Color("e8a040"))
					UiStyle.draw_text(self, p + Vector2(10, 5), "Acampamento", 13, UiStyle.TEXT)
		# Masmorras descobertas
		if _tex:
			var tex_size := Vector2i(_tex.get_width(), _tex.get_height())
			for d in Game.dungeons.in_rect(_origin, _origin + tex_size):
				if Game.is_revealed(Vector2i(Vector2(d["center"]).round())):
					var p := grid_to_screen(d["center"])
					_marker(p, Color("9a7ad8"))
					UiStyle.draw_text(self, p + Vector2(10, 5), "%s (Nv. %d)" % [d["name"], d["level"]], 13, UiStyle.TEXT)
		# Ruínas descobertas, pedras de teleporte, sacola de quem morreu e marcas.
		if _tex:
			var tex_size := Vector2i(_tex.get_width(), _tex.get_height())
			var c0 := Vector2i(floori(float(_origin.x) / WorldGen.RUIN_CELL), floori(float(_origin.y) / WorldGen.RUIN_CELL))
			var c1 := Vector2i(floori(float(_origin.x + tex_size.x) / WorldGen.RUIN_CELL), floori(float(_origin.y + tex_size.y) / WorldGen.RUIN_CELL))
			for cy in range(c0.y, c1.y + 1):
				for cx in range(c0.x, c1.x + 1):
					var rc: Vector2i = Game.world_gen.ruin_center(cx, cy)
					if rc != Vector2i.MAX and Game.is_revealed(rc):
						var p := grid_to_screen(Vector2(rc))
						var opened: bool = Game.changes.has(rc) and Game.changes[rc].get("feature", 0) == Defs.Feature.RELICARIO_ABERTO
						_marker(p, Color("8a8476") if opened else Color("e8c860"))
						if zoom >= 3.0:
							UiStyle.draw_text(self, p + Vector2(10, 5), "Ruínas" + (" (saqueadas)" if opened else ""), 12, UiStyle.TEXT_DIM if opened else UiStyle.TEXT)
		if Game.sim:
			for b in Game.sim.buildings.values():
				if b.type == Defs.Building.TELEPORTE:
					var p := grid_to_screen(b.grid_center())
					_marker(p, Color("c98cff"))
					UiStyle.draw_text(self, p + Vector2(10, 5), "Teleporte", 12, UiStyle.TEXT)
		var tp := grid_to_screen(Trader.spot())
		draw_circle(tp, 4.0, Color("3a6a8a"))
		var drops: Dictionary = Game.world_state.get("drops", {})
		for id in drops:
			if drops[id]["kind"] == "bag" and Game.dungeons.dungeon_at(Vector2i(Vector2(drops[id]["pos"]).round())).is_empty():
				var p := grid_to_screen(drops[id]["pos"])
				_marker(p, Color("e05a4a"))
				UiStyle.draw_text(self, p + Vector2(10, 5), "Sua sacola", 12, Color("ff9a8a"))
		for pin: Vector2 in Game.world_state.get("pins", []):
			var p := grid_to_screen(pin)
			draw_line(p, p + Vector2(0, -16), Color.BLACK, 3.0)
			draw_line(p, p + Vector2(0, -16), Color("e8e0d0"), 1.5)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -16), p + Vector2(10, -12), p + Vector2(0, -8)]), Color("e05a4a"))
		# Jogador
		if state:
			var p := grid_to_screen(state.grid_pos)
			draw_circle(p, 6.0, Color.BLACK)
			draw_circle(p, 4.5, UiStyle.SLOT_SELECTED)

	func _marker(p: Vector2, col: Color) -> void:
		var pts := PackedVector2Array([p + Vector2(0, -7), p + Vector2(7, 0), p + Vector2(0, 7), p + Vector2(-7, 0)])
		draw_colored_polygon(pts, Color.BLACK)
		var inner := PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)])
		draw_colored_polygon(inner, col)

	# --- Mouse -----------------------------------------------------------------

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb and mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			# zoom mantendo o ponto embaixo do mouse no lugar
			var before := screen_to_grid(mb.position)
			zoom = clampf(zoom * (1.2 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.2), MIN_ZOOM, MAX_ZOOM)
			pan += before - screen_to_grid(mb.position)
			queue_redraw()
			accept_event()
		elif mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			# Marca no mapa: clique direito põe; perto de uma marca, tira.
			var g := screen_to_grid(mb.position)
			var pins: Array = Game.world_state.get("pins", [])
			var removed := false
			for i in range(pins.size() - 1, -1, -1):
				if grid_to_screen(pins[i]).distance_to(mb.position) < 12.0:
					pins.remove_at(i)
					removed = true
			if not removed:
				pins.append(g)
			Game.world_state["pins"] = pins
			Sfx.play("ui")
			queue_redraw()
			accept_event()
		elif mb and mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			accept_event()
		var mm := event as InputEventMouseMotion
		if mm:
			if _dragging:
				pan += screen_to_grid(Vector2.ZERO) - screen_to_grid(mm.relative)
				queue_redraw()
			hovered.emit(Vector2i(screen_to_grid(mm.position).round()))
