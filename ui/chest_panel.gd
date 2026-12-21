class_name ChestPanel
extends CanvasLayer
## Tela do baú (depósito). Abre com E perto de um baú construído.
##  - em cima: o que está guardado (clique = pega aquele item para a mochila);
##  - embaixo: a mochila e a barra rápida (clique = guarda a pilha no baú).
## Tudo passa por comandos (chest_put / chest_take): funciona no multiplayer.

var state: PlayerState
var chest: StorageChest

var _root := Control.new()
var _title := Label.new()
var _chest_grid := GridContainer.new()
var _bag_grid := GridContainer.new()
var _empty := Label.new()
var _refresh_t := 0.0
var _last_sig := ""


func _ready() -> void:
	layer = 12
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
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
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(_title)
	var head := HBoxContainer.new()
	head.add_child(_section("Guardado no baú  (clique para pegar)"))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sp)
	var take_all := Button.new()
	take_all.text = "Pegar tudo"
	take_all.focus_mode = Control.FOCUS_NONE
	take_all.pressed.connect(_take_all)
	head.add_child(take_all)
	box.add_child(head)
	_chest_grid.columns = 8
	_chest_grid.add_theme_constant_override("h_separation", 4)
	_chest_grid.add_theme_constant_override("v_separation", 4)
	box.add_child(_chest_grid)
	_empty.text = "O baú está vazio."
	_empty.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(_empty)
	box.add_child(HSeparator.new())
	box.add_child(_section("Sua mochila e barra rápida  (clique para guardar)"))
	_bag_grid.columns = 8
	_bag_grid.add_theme_constant_override("h_separation", 4)
	_bag_grid.add_theme_constant_override("v_separation", 4)
	box.add_child(_bag_grid)
	var hint := Label.new()
	hint.text = "Clique num item para mover a pilha toda  ·  E / Esc: fechar"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	_root.visible = false


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	l.add_theme_font_size_override("font_size", 13)
	return l


func _on_dim_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		close()


func is_open() -> bool:
	return _root.visible


func open(c: StorageChest) -> void:
	chest = c
	_last_sig = ""
	_root.visible = true
	Game.ui_blocking = true
	Sfx.play("chest")
	_rebuild()


func close() -> void:
	if not _root.visible:
		return
	_root.visible = false
	chest = null
	Game.ui_blocking = false
	Sfx.play("ui_back")


func _process(delta: float) -> void:
	if not _root.visible:
		return
	if chest == null or not is_instance_valid(chest) or Game.sim.building_at(chest.origin) != chest \
			or state.grid_pos.distance_to(chest.grid_center()) > 4.0:
		close() # baú destruído ou o jogador se afastou
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.15
		_rebuild()


func _unhandled_input(event: InputEvent) -> void:
	if not _root.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo \
			and (event.keycode == KEY_ESCAPE or event.is_action("interagir")):
		close()
		get_viewport().set_input_as_handled()


func _take_all() -> void:
	if chest == null:
		return
	for item in chest.items.keys():
		Game.submit_command(Commands.chest_take(chest.origin, item))
	Sfx.play("pickup")


func _take(item: int) -> void:
	if chest and Game.submit_command(Commands.chest_take(chest.origin, item)):
		Sfx.play("pickup")
	else:
		Game.notify("Mochila cheia.", Color("ff7a5a"))


func _put(slot: int) -> void:
	if chest == null or state.slot_item[slot] == Defs.Item.NONE:
		return
	if Game.submit_command(Commands.chest_put(chest.origin, slot)):
		Sfx.play("ui")
	else:
		Game.notify("O baú está cheio.", Color("ff7a5a"))


## Refaz as grades só quando algo mudou (baú ou mochila).
func _rebuild() -> void:
	var sig := str(chest.items) + str(state.slot_item) + str(state.slot_count)
	if sig == _last_sig:
		return
	_last_sig = sig
	_title.text = "Baú  ·  %d / %d itens" % [chest.total(), StorageChest.CAP]
	for c in _chest_grid.get_children():
		c.queue_free()
	for c in _bag_grid.get_children():
		c.queue_free()
	var keys := chest.items.keys()
	keys.sort()
	for item: int in keys:
		var b := _slot(item, chest.items[item])
		b.pressed.connect(_take.bind(item))
		_chest_grid.add_child(b)
	_empty.visible = keys.is_empty()
	# mochila primeiro, depois a barra rápida
	var order: Array = range(PlayerState.HOTBAR_SIZE, PlayerState.INV_SIZE) + range(0, PlayerState.HOTBAR_SIZE)
	for i: int in order:
		var b := _slot(state.slot_item[i], state.slot_count[i])
		b.pressed.connect(_put.bind(i))
		_bag_grid.add_child(b)


func _slot(item: int, n: int) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(48, 48)
	b.focus_mode = Control.FOCUS_NONE
	for st_name: String in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = UiStyle.SLOT_BG
		sb.border_color = UiStyle.SLOT_HOVER if st_name != "normal" else UiStyle.SLOT_BORDER
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(st_name, sb)
	if item == Defs.Item.NONE:
		return b
	b.icon = UiStyle.item_icon(item)
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.tooltip_text = "%s  x%d" % [Defs.item_name(item), n]
	if n > 1:
		var lbl := Label.new()
		lbl.text = str(n)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_outline_color", Color.BLACK)
		lbl.add_theme_constant_override("outline_size", 4)
		lbl.position = Vector2(26, 28)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(lbl)
	return b
