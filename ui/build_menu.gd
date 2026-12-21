class_name BuildMenu
extends CanvasLayer
## Tela de construção (tecla P).
##
##   - Abas por categoria (Esteiras, Mineração, Produção, Base).
##   - Um botão por construção: desenho, nome, custo (vermelho quando falta no
##     acampamento) e um selo com quantas dá para fazer com o que tem.
##   - Painel da direita: a construção passada no mouse, grande e animada, com
##     descrição, tamanho, custo (tem/precisa) e quantas dá para fazer.
##   - "Recentes": as últimas escolhidas, para pegar rápido.
## Escolher fecha a tela e deixa a construção "na mão" (BuildTool).
## Com uma construção na mão aparece uma dica pequena em cima da barra rápida.

signal toggled(open: bool)

const RECENT_MAX := 6
## Abas: nome e construções (o que não estiver em nenhuma vai para a última).
const CATEGORIES := [
	["Esteiras", [Defs.Building.ESTEIRA, Defs.Building.ESTEIRA_RAPIDA, Defs.Building.DIVISOR,
		Defs.Building.FILTRO, Defs.Building.TUNEL, Defs.Building.BRACO]],
	["Mineração", [Defs.Building.BROCA, Defs.Building.BROCA_2, Defs.Building.BROCA_3]],
	["Produção", [Defs.Building.FORNALHA, Defs.Building.BANCADA, Defs.Building.GERADOR, Defs.Building.BAU]],
	["Base", [Defs.Building.TORRE, Defs.Building.TELEPORTE]],
]

var tool: BuildTool

var _buttons: Array[BuildButton] = []
var _root := Control.new()
var _hint_panel := PanelContainer.new()
var _hint := Label.new()
var _tab := 0
var _tab_buttons: Array[Button] = []
var _grid := GridContainer.new()
var _recent: Array[int] = []
var _recent_box := HBoxContainer.new()
var _recent_row := HBoxContainer.new()
var _detail_type: int = Defs.Building.NONE

# Painel de detalhes
var _d_preview := BigPreview.new()
var _d_name := Label.new()
var _d_info := Label.new()
var _d_desc := Label.new()
var _d_costs := VBoxContainer.new()
var _d_count := Label.new()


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

	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := Label.new()
	title.text = "Construir"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var sub := Label.new()
	sub.text = "Os materiais saem do acampamento."
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	sub.size_flags_vertical = Control.SIZE_SHRINK_END
	head.add_child(sub)

	# Abas
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	outer.add_child(tabs)
	for i in CATEGORIES.size():
		var tb := Button.new()
		tb.text = CATEGORIES[i][0]
		tb.toggle_mode = true
		tb.custom_minimum_size = Vector2(120, 32)
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(_set_tab.bind(i))
		tabs.add_child(tb)
		_tab_buttons.append(tb)

	# Recentes
	_recent_box.add_theme_constant_override("separation", 8)
	var rl := Label.new()
	rl.text = "Recentes:"
	rl.add_theme_font_size_override("font_size", 12)
	rl.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_recent_box.add_child(rl)
	_recent_row.add_theme_constant_override("separation", 6)
	_recent_box.add_child(_recent_row)
	outer.add_child(_recent_box)

	# Corpo: botões à esquerda, detalhes à direita
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	outer.add_child(body)
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 10)
	_grid.add_theme_constant_override("v_separation", 10)
	var grid_holder := Control.new() # altura fixa: trocar de aba não faz o painel pular
	grid_holder.custom_minimum_size = Vector2(2 * 240 + 10, 3 * 64 + 2 * 10)
	grid_holder.add_child(_grid)
	body.add_child(grid_holder)
	body.add_child(_detail_panel())

	var foot := Label.new()
	foot.text = "Clique: escolher  ·  no mapa: clique da rodinha numa construção pega uma igual  ·  T: pesquisa  ·  P / Esc: fechar"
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
	_set_tab(0)
	_on_selection(tool.selected)


func _detail_panel() -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.15, 0.13, 0.19, 0.97)
	sb.border_color = UiStyle.SLOT_BORDER
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(300, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	p.add_child(box)
	_d_preview.custom_minimum_size = Vector2(276, 120)
	box.add_child(_d_preview)
	_d_name.add_theme_font_size_override("font_size", 18)
	_d_name.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(_d_name)
	_d_info.add_theme_font_size_override("font_size", 11)
	_d_info.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(_d_info)
	_d_desc.add_theme_font_size_override("font_size", 12)
	_d_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_d_desc.custom_minimum_size = Vector2(276, 0)
	box.add_child(_d_desc)
	_d_costs.add_theme_constant_override("separation", 2)
	box.add_child(_d_costs)
	_d_count.add_theme_font_size_override("font_size", 13)
	box.add_child(_d_count)
	return p


func is_open() -> bool:
	return _root.visible


func set_open(open: bool) -> void:
	if open == _root.visible:
		return
	_root.visible = open
	Game.ui_blocking = open
	if open:
		# abre na aba da construção que está na mão
		var cat := _category_of(tool.selected) if tool.selected != Defs.Building.NONE else _tab
		_set_tab(cat)
		_show_detail(tool.selected if tool.selected != Defs.Building.NONE else _detail_type)
		_rebuild_recent()
	toggled.emit(open)


func _category_of(type: int) -> int:
	for i in CATEGORIES.size():
		if type in CATEGORIES[i][1]:
			return i
	return CATEGORIES.size() - 1


func _set_tab(i: int) -> void:
	_tab = i
	for j in _tab_buttons.size():
		_tab_buttons[j].button_pressed = j == i
	for c in _grid.get_children():
		c.queue_free()
	_buttons.clear()
	var types: Array = []
	for type in Defs.BUILD_MENU_ORDER:
		if _category_of(type) == i:
			types.append(type)
	for type in types:
		var b := BuildButton.new()
		b.type = type
		b.selected = type == tool.selected
		b.pressed_type.connect(_choose)
		b.hovered_type.connect(_show_detail)
		_grid.add_child(b)
		_buttons.append(b)
	if not types.is_empty() and (_detail_type == Defs.Building.NONE or _category_of(_detail_type) != i):
		_show_detail(types[0])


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
	if type != Defs.Building.NONE:
		_recent.erase(type)
		_recent.push_front(type)
		if _recent.size() > RECENT_MAX:
			_recent.resize(RECENT_MAX)
	_hint_panel.visible = type != Defs.Building.NONE
	if type != Defs.Building.NONE:
		var extra := "  ·  Shift+clique: esteira até aqui" if type == Defs.Building.ESTEIRA else ""
		_hint.text = "%s  ·  Clique: construir (arraste)%s  ·  R: girar  ·  Ctrl+Z: desfazer  ·  Esc: cancelar" % [Defs.building_name(type), extra]
		_hint_panel.reset_size()


func _rebuild_recent() -> void:
	for c in _recent_row.get_children():
		c.queue_free()
	_recent_box.visible = not _recent.is_empty()
	for type in _recent:
		var b := BuildButton.new()
		b.type = type
		b.compact = true
		b.selected = type == tool.selected
		b.pressed_type.connect(_choose)
		b.hovered_type.connect(_show_detail)
		_recent_row.add_child(b)


## Quantas dá para construir com o que tem no acampamento (999 = sem limite).
static func affordable(type: int) -> int:
	if Game.creative:
		return 999
	var n := 999
	var cost: Dictionary = Defs.BUILDING_INFO[type]["cost"]
	for item in cost:
		n = mini(n, int(Game.sim.storage.get(item, 0)) / int(cost[item]))
	return n


func _show_detail(type: int) -> void:
	if type == Defs.Building.NONE or not Defs.BUILDING_INFO.has(type):
		return
	_detail_type = type
	var info: Dictionary = Defs.BUILDING_INFO[type]
	_d_preview.type = type
	_d_preview.queue_redraw()
	_d_name.text = info["name"]
	var n: int = info["size"]
	_d_info.text = "Tamanho %dx%d%s" % [n, n, "  ·  gira com R" if info.get("rotates", false) else ""]
	_d_desc.text = info.get("desc", "")
	_refresh_detail()


func _refresh_detail() -> void:
	if _detail_type == Defs.Building.NONE:
		return
	var info: Dictionary = Defs.BUILDING_INFO[_detail_type]
	for c in _d_costs.get_children():
		c.queue_free()
	for item in info["cost"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var ic := TextureRect.new()
		ic.texture = UiStyle.item_icon(item)
		ic.custom_minimum_size = Vector2(22, 22)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		row.add_child(ic)
		var need: int = info["cost"][item]
		var have: int = Game.sim.storage.get(item, 0)
		var l := Label.new()
		l.text = "%s:  %d  (tem %d)" % [Defs.item_name(item), need, have]
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", UiStyle.TEXT if (have >= need or Game.creative) else Color("ff7a6a"))
		row.add_child(l)
		_d_costs.add_child(row)
	if not Defs.building_unlocked(_detail_type):
		_d_count.text = "Precisa pesquisar \"%s\" (tecla T)" % Defs.TECHS[info["tech"]]["name"]
		_d_count.add_theme_color_override("font_color", Color("e0a050"))
	else:
		var k := affordable(_detail_type)
		_d_count.text = "Dá para construir: %s" % ("muitas" if k >= 999 else str(k))
		_d_count.add_theme_color_override("font_color", Color("8fd06a") if k > 0 else Color("ff7a6a"))


func _refresh() -> void:
	if not _root.visible:
		return
	for b in _buttons:
		b.queue_redraw()
	_refresh_detail()


## Dica dos modos copiar/colar da ferramenta ("" = volta ao normal).
func _on_mode_hint(text: String) -> void:
	if text == "":
		_on_selection(tool.selected)
		return
	_hint.text = text
	_hint_panel.visible = true
	_hint_panel.reset_size()


## Botão desenhado à mão: miniatura + nome + custo + selo de quantas dá.
## "compact": só a miniatura (linha de recentes).
class BuildButton extends Control:
	signal pressed_type(type: int)
	signal hovered_type(type: int)
	var type := 0
	var selected := false
	var compact := false
	var _hover := false
	var _thumb := Control.new()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func() -> void:
			_set_hover(true)
			hovered_type.emit(type))
		mouse_exited.connect(func() -> void: _set_hover(false))

	func _ready() -> void:
		custom_minimum_size = Vector2(48, 48) if compact else Vector2(240, 64)
		tooltip_text = Defs.BUILDING_INFO[type]["name"] if compact else ""
		# A miniatura com imagem fica num filho com filtro suave (a arte tem
		# "detalhe"); o resto do botão (ícones de custo) continua pixel duro.
		_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_thumb.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_thumb.size = Vector2(48, 48) if compact else Vector2(64, 64)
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
		var box := 40.0 if compact else 54.0
		BigPreview.draw_building(_thumb, type, Vector2(_thumb.size.x * 0.5, _thumb.size.y - 4), box, _hover or selected)

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, UiStyle.SLOT_BG)
		var border := UiStyle.SLOT_SELECTED if selected else (UiStyle.SLOT_HOVER if _hover else UiStyle.SLOT_BORDER)
		draw_rect(r.grow(-1), border, false, 3.0 if selected else 2.0)
		var info: Dictionary = Defs.BUILDING_INFO[type]
		var locked := not Defs.building_unlocked(type)
		if compact:
			if locked:
				draw_rect(r, Color(0, 0, 0, 0.55))
			return
		UiStyle.draw_text(self, Vector2(68, 22), info["name"], 15, UiStyle.TEXT)
		if locked:
			draw_rect(r, Color(0, 0, 0, 0.55))
			UiStyle.draw_text(self, Vector2(68, 47), "Pesquisa: " + Defs.TECHS[info["tech"]]["name"], 12, Color("e0a050"))
			return
		# Custo: ícone + número (vermelho se o acampamento não tem)
		var x := 68.0
		for item in info["cost"]:
			var need: int = info["cost"][item]
			var have: int = Game.sim.storage.get(item, 0)
			draw_texture_rect(UiStyle.item_icon(item), Rect2(x, 33, 18, 18), false)
			var col := UiStyle.TEXT if (have >= need or Game.creative) else Color("ff7a6a")
			UiStyle.draw_text(self, Vector2(x + 20, 47), str(need), 12, col)
			x += 50.0
		# Selo: quantas dá para fazer
		var k := BuildMenu.affordable(type)
		var txt := "∞" if k >= 999 else "x%d" % k
		var badge := Rect2(size.x - 44, 6, 38, 18)
		draw_rect(badge, Color("2f5a33") if k > 0 else Color("5a2f2f"))
		UiStyle.draw_text(self, badge.position + Vector2(19, 13), txt, 11, UiStyle.TEXT, true)


## Desenho grande e animado da construção (painel de detalhes).
class BigPreview extends Control:
	var type := 0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

	func _process(_delta: float) -> void:
		if is_visible_in_tree():
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.25))
		if type != 0:
			BigPreview.draw_building(self, type, Vector2(size.x * 0.5, size.y - 10), size.y - 18, true)

	## Desenha a construção cabendo numa caixa de "box" pixels, com o pé em "foot".
	static func draw_building(ci: CanvasItem, t: int, foot: Vector2, box: float, animate: bool) -> void:
		var info: Dictionary = Defs.BUILDING_INFO[t]
		var n: int = info["size"]
		var time := BuildingRenderer.sim_time(Game.sim)
		var sh := BuildingRenderer.sheet(t)
		if sh:
			var k := float(sh.detail)
			var sc := minf(box / (sh.frame_h / k), box * 1.1 / (sh.frame_w / k))
			ci.draw_set_transform(foot, 0.0, Vector2(sc, sc))
			BuildingRenderer.draw_sheet(ci, sh, int(time * BuildingRenderer.ANIM_FPS) if animate else 0,
				-BuildingRenderer.iso(Vector2(n, n) * 0.5), n)
		else:
			var sc := box / (34.0 * n + 6.0)
			ci.draw_set_transform(foot - Vector2(0, box * 0.45), 0.0, Vector2(sc, sc))
			BuildingRenderer.draw_type(ci, t, Vector2(0, n * 3.0), 0, time if animate else 0.0)
		ci.draw_set_transform(Vector2.ZERO)
