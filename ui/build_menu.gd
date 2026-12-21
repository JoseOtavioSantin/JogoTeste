class_name BuildMenu
extends CanvasLayer
## Tela de construção (tecla P), no estilo do inventário: um botão por
## construção, com desenho, nome e custo (vermelho quando falta no acampamento).
## Escolher fecha a tela e deixa a construção "na mão" (BuildTool).
## Com uma construção na mão aparece uma dica pequena em cima da barra rápida.

signal toggled(open: bool)

var tool: BuildTool

var _buttons: Array[BuildButton] = []
var _root := Control.new()
var _hint_panel := PanelContainer.new()
var _hint := Label.new()


func _ready() -> void:
	layer = 10
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Fundo escurecido; clicar fora do painel fecha.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			set_open(false))
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(16))
	center.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)

	var title := Label.new()
	title.text = "Construir"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	outer.add_child(title)
	var sub := Label.new()
	sub.text = "Os materiais saem do acampamento."
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	outer.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	outer.add_child(grid)
	for type in Defs.BUILD_MENU_ORDER:
		var b := BuildButton.new()
		b.type = type
		b.pressed_type.connect(_choose)
		grid.add_child(b)
		_buttons.append(b)

	var foot := Label.new()
	foot.text = "Clique para escolher  ·  T: pesquisa  ·  P / Esc: fechar"
	foot.add_theme_font_size_override("font_size", 12)
	foot.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(foot)
	_root.visible = false

	# Dica enquanto constrói (fora da tela, em cima da barra rápida).
	var hint_root := Control.new()
	hint_root.theme = UiStyle.theme()
	hint_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hint_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint_root)
	_hint_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint_panel.position.y -= 78
	_hint_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_root.add_child(_hint_panel)
	_hint.add_theme_font_size_override("font_size", 13)
	_hint_panel.add_child(_hint)

	tool.selection_changed.connect(_on_selection)
	tool.hint_changed.connect(_on_mode_hint)
	Game.sim.storage_changed.connect(_refresh)
	_on_selection(tool.selected)


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open == _root.visible:
		return
	_root.visible = open
	Game.ui_blocking = open
	toggled.emit(open)


## Escolheu no menu: fica com a construção na mão e fecha a tela.
func _choose(type: int) -> void:
	if not Defs.building_unlocked(type):
		var tech: String = Defs.BUILDING_INFO[type]["tech"]
		Game.notify("Pesquise \"%s\" primeiro (tecla T)." % Defs.TECHS[tech]["name"], Color("e0a050"))
		Sfx.play("ui_back")
		return
	Sfx.play("ui")
	if tool.selected != type:
		tool.select(type)
	set_open(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("construir"):
		if not _root.visible and Game.ui_blocking:
			return # outra tela (inventário, mapa) está aberta
		set_open(not _root.visible)
		get_viewport().set_input_as_handled()
	elif _root.visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()


func _on_selection(type: int) -> void:
	for b in _buttons:
		b.selected = b.type == type
		b.queue_redraw()
	_hint_panel.visible = type != Defs.Building.NONE
	if type != Defs.Building.NONE:
		var extra := "  ·  Shift+clique: esteira até aqui" if type == Defs.Building.ESTEIRA else ""
		_hint.text = "%s  ·  Clique: construir (arraste)%s  ·  R: girar  ·  Ctrl+Z: desfazer  ·  Esc: cancelar" % [Defs.building_name(type), extra]
		_hint_panel.reset_size()


func _refresh() -> void:
	for b in _buttons:
		b.queue_redraw()


## Botão desenhado à mão: miniatura + nome + custo.
class BuildButton extends Control:
	signal pressed_type(type: int)
	var type := 0
	var selected := false
	var _hover := false
	var _thumb := Control.new()

	func _init() -> void:
		custom_minimum_size = Vector2(214, 54)
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void: _set_hover(true))
		mouse_exited.connect(func() -> void: _set_hover(false))

	func _ready() -> void:
		tooltip_text = Defs.BUILDING_INFO[type]["desc"]
		# A miniatura com imagem fica num filho com filtro suave (a arte tem
		# "detalhe"); o resto do botão (ícones de custo) continua pixel duro.
		_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_thumb.size = Vector2(56, custom_minimum_size.y)
		_thumb.draw.connect(_draw_thumb)
		add_child(_thumb)

	func _process(_delta: float) -> void:
		if _hover or selected:
			queue_redraw() # anima a miniatura
			_thumb.queue_redraw()

	func _set_hover(on: bool) -> void:
		_hover = on
		queue_redraw()
		_thumb.queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		var mb := event as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			pressed_type.emit(type)
			accept_event()

	func _draw_thumb() -> void:
		var info: Dictionary = Defs.BUILDING_INFO[type]
		var t := BuildingRenderer.sim_time(Game.sim)
		var sh := BuildingRenderer.sheet(type)
		if sh:
			# Imagem: cabe numa caixa de ~48x48, com o pé embaixo.
			var k := float(sh.detail)
			var sc := minf(48.0 / (sh.frame_h / k), 50.0 / (sh.frame_w / k))
			var n: int = info["size"]
			_thumb.draw_set_transform(Vector2(28, _thumb.size.y - 3), 0.0, Vector2(sc, sc))
			BuildingRenderer.draw_sheet(_thumb, sh, int(t * BuildingRenderer.ANIM_FPS) if _hover or selected else 0,
				-BuildingRenderer.iso(Vector2(n, n) * 0.5), n)
		else:
			var sc := 1.3 if info["size"] == 1 else 0.6
			_thumb.draw_set_transform(Vector2(28, 30), 0.0, Vector2(sc, sc))
			BuildingRenderer.draw_type(_thumb, type, Vector2(0, info["size"] * 3.0), 0, t)
		_thumb.draw_set_transform(Vector2.ZERO)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UiStyle.SLOT_BG)
		var border := UiStyle.SLOT_SELECTED if selected else (UiStyle.SLOT_HOVER if _hover else UiStyle.SLOT_BORDER)
		draw_rect(r.grow(-1), border, false, 3.0 if selected else 2.0)
		var info: Dictionary = Defs.BUILDING_INFO[type]
		UiStyle.draw_text(self, Vector2(58, 20), info["name"], 15, UiStyle.TEXT)
		if not Defs.building_unlocked(type):
			draw_rect(r, Color(0, 0, 0, 0.55))
			UiStyle.draw_text(self, Vector2(58, 41), "Pesquisa: " + Defs.TECHS[info["tech"]]["name"], 12, Color("e0a050"))
			return
		# Custo: ícone + número (vermelho se o núcleo não tem)
		var x := 58.0
		for item in info["cost"]:
			var need: int = info["cost"][item]
			var have: int = Game.sim.storage.get(item, 0)
			draw_texture_rect(UiStyle.item_icon(item), Rect2(x, 28, 16, 16), false)
			var col := UiStyle.TEXT if (have >= need or Game.creative) else Color("ff7a6a")
			UiStyle.draw_text(self, Vector2(x + 18, 41), str(need), 12, col)
			x += 50.0


## Dica dos modos copiar/colar da ferramenta ("" = volta ao normal).
func _on_mode_hint(text: String) -> void:
	if text == "":
		_on_selection(tool.selected)
		return
	_hint.text = text
	_hint_panel.visible = true
	_hint_panel.reset_size()
