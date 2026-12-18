class_name InventoryMenu
extends CanvasLayer
## Menu de inventário (abre e fecha com I ou Tab; Esc também fecha).
##
##  ┌ Inventário ─────────────────────────────────────────────┐
##  │ Personagem          │ Mochila (8 x 3)                   │
##  │  [retrato grande]   │ [][][][][][][][]                  │
##  │  Nome  Nv.          │ [][][][][][][][]                  │
##  │  Vida / XP          │ [][][][][][][][]                  │
##  │  Equipamento        │ Barra rápida                      │
##  │  [Arma][Arm.][Ac.]  │ [1][2][3][4][5][6][7][8]          │
##  └ dicas ──────────────────────────────────────────────────┘
##
## Com o menu aberto o jogador fica parado e não minera (Game.ui_blocking).
## O mundo NÃO pausa: no multiplayer os outros continuam jogando.

signal toggled(open: bool)

var state: PlayerState

var _root := Control.new()
var _stats := Label.new()
var _name := Label.new()


func _ready() -> void:
	layer = 10
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	# Fundo escurecido; clicar fora do painel fecha o menu.
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(_on_dim_input)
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
	title.text = "Inventário"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	outer.add_child(title)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	outer.add_child(cols)

	# --- Coluna do personagem ---
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	cols.add_child(left)
	left.add_child(_section("Personagem"))
	var portrait := CharacterPortrait.new(4.0, false)
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	left.add_child(portrait)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(_name)
	_stats.add_theme_font_size_override("font_size", 13)
	left.add_child(_stats)
	left.add_child(_section("Equipamento"))
	var equip := HBoxContainer.new()
	equip.add_theme_constant_override("separation", 6)
	left.add_child(equip)
	for i in Defs.EQUIP_SLOTS.size():
		var slot := ItemSlot.new(state, PlayerState.EQUIP_BASE + i)
		slot.placeholder = Defs.EQUIP_SLOT_SHORT[Defs.EQUIP_SLOTS[i]]
		slot.placeholder_tip = "%s (vazio)" % Defs.EQUIP_SLOT_NAMES[Defs.EQUIP_SLOTS[i]]
		equip.add_child(slot)

	cols.add_child(VSeparator.new())

	# --- Coluna dos itens ---
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	cols.add_child(right)
	right.add_child(_section("Mochila"))
	right.add_child(_grid(PlayerState.HOTBAR_SIZE, PlayerState.INV_SIZE, false))
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	right.add_child(gap)
	right.add_child(_section("Barra rápida"))
	right.add_child(_grid(0, PlayerState.HOTBAR_SIZE, true))

	var hint := Label.new()
	hint.text = "Arraste para mover  ·  Shift + clique: mover rápido  ·  I / Tab / Esc: fechar"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(hint)

	state.stats_changed.connect(_refresh)
	state.inventory_changed.connect(_refresh)
	_refresh()
	visible = false


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	l.add_theme_font_size_override("font_size", 13)
	return l


func _grid(from: int, to: int, hotkeys: bool) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 8
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	for i in range(from, to):
		var slot := ItemSlot.new(state, i)
		if hotkeys:
			slot.hotkey = i + 1
		g.add_child(slot)
	return g


func _refresh() -> void:
	_name.text = "%s  ·  Nível %d" % [state.display_name, state.level]
	var used := 0
	for i in PlayerState.INV_SIZE:
		if state.slot_item[i] != Defs.Item.NONE:
			used += 1
	_stats.text = "Vida  %d / %d\nXP     %d / %d\nEspaço  %d / %d slots" % [
		state.hp, state.max_hp, state.xp, state.xp_to_next_level(), used, PlayerState.INV_SIZE]


func is_open() -> bool:
	return visible


func set_open(open: bool) -> void:
	if open == visible:
		return
	visible = open
	Game.ui_blocking = open
	toggled.emit(open)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("inventario"):
		if not visible and Game.ui_blocking:
			return # outra tela (construção, mapa) está aberta
		set_open(not visible)
		get_viewport().set_input_as_handled()
	elif visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()


func _on_dim_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		set_open(false)
