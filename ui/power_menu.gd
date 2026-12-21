class_name PowerMenu
extends CanvasLayer
## Tela de poderes das armas (tecla K), estilo Albion:
##
##  ┌ Poderes ─────────────────────────────────────────────────┐
##  │ [Espada] [Arco] [Cajado de fogo] ...  (armas que você tem) │
##  │  Em uso:  (1) Clique esq.  (2) Clique dir./Q  (3) R       │
##  │  Escolha: cartões com todos os poderes daquela arma        │
##  └──────────────────────────────────────────────────────────┘
##
## Clique num dos 3 espaços e depois num poder para colocá-lo ali
## (se ele já estava em outro espaço, os dois trocam).
## A escolha fica salva no PlayerState ("powers") e vale para todas as
## armas do mesmo tipo (ex.: Cajado e Cajado de fogo).

signal toggled(open: bool)

var state: PlayerState

var _root := Control.new()
var _tabs := HBoxContainer.new()
var _slots_row := HBoxContainer.new()
var _cards := GridContainer.new()
var _title := Label.new()
var _empty := Label.new()
var _weapon := Defs.Item.NONE ## arma mostrada (o item, para os números)
var _slot := 0 ## espaço escolhido para trocar


func _ready() -> void:
	layer = 10
	visible = false
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed:
			set_open(false))
	_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(16))
	panel.custom_minimum_size = Vector2(760, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	panel.add_child(col)

	_title.text = "Poderes das armas"
	_title.add_theme_font_size_override("font_size", 22)
	_title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	col.add_child(_title)

	_tabs.add_theme_constant_override("separation", 6)
	col.add_child(_tabs)

	var used := Label.new()
	used.text = "Em uso (clique num espaço e depois no poder que quer pôr nele):"
	used.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	col.add_child(used)
	_slots_row.add_theme_constant_override("separation", 14)
	col.add_child(_slots_row)

	var sep := HSeparator.new()
	col.add_child(sep)

	_cards.columns = 2
	_cards.add_theme_constant_override("h_separation", 10)
	_cards.add_theme_constant_override("v_separation", 8)
	col.add_child(_cards)

	_empty.text = "Você não tem nenhuma arma. Fabrique ou pegue uma para escolher os poderes."
	_empty.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	col.add_child(_empty)

	var hint := Label.new()
	hint.text = "K ou Esc fecha  ·  A escolha vale para todas as armas do mesmo tipo"
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	col.add_child(hint)

	state.powers_changed.connect(_rebuild)


func is_open() -> bool:
	return visible


func set_open(open: bool) -> void:
	if open == visible:
		return
	visible = open
	Game.ui_blocking = open
	if open:
		_slot = 0
		var held := state.slot_item[state.selected_slot]
		_weapon = held if Defs.is_weapon(held) else Defs.Item.NONE
		_rebuild()
	toggled.emit(open)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("poderes"):
		if not visible and Game.ui_blocking:
			return
		set_open(not visible)
		get_viewport().set_input_as_handled()
	elif visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		set_open(false)
		get_viewport().set_input_as_handled()


## Armas que o jogador tem (uma por tipo, a mais forte), a da mão primeiro.
func owned_weapons() -> Array[int]:
	var best := {}
	var items: Array = state.slot_item.duplicate()
	for s in state.equipment:
		items.append(state.equipment[s])
	for it in items:
		if not Defs.is_weapon(it):
			continue
		var base := Defs.weapon_base(it)
		var pw: float = Defs.ITEM_INFO.get(it, {}).get("power", 1.0)
		if not best.has(base) or pw > Defs.ITEM_INFO.get(best[base], {}).get("power", 1.0):
			best[base] = it
	var held := state.slot_item[state.selected_slot]
	var out: Array[int] = []
	if Defs.is_weapon(held):
		best[Defs.weapon_base(held)] = held
		out.append(held)
	for base in best:
		if not out.has(best[base]):
			out.append(best[base])
	return out


func _rebuild() -> void:
	if not visible:
		return
	for n in _tabs.get_children() + _slots_row.get_children() + _cards.get_children():
		n.queue_free()
	var weapons := owned_weapons()
	if _weapon == Defs.Item.NONE or not weapons.has(_weapon):
		_weapon = weapons[0] if not weapons.is_empty() else Defs.Item.NONE
	_empty.visible = _weapon == Defs.Item.NONE
	if _weapon == Defs.Item.NONE:
		return
	# Abas: uma por arma.
	for it in weapons:
		var b := Button.new()
		b.text = Defs.ITEM_INFO[it]["name"]
		b.icon = UiStyle.item_icon(it)
		b.expand_icon = false
		b.toggle_mode = true
		b.button_pressed = it == _weapon
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(func() -> void:
			_weapon = it
			_slot = 0
			_rebuild())
		_tabs.add_child(b)
	# Os 3 espaços em uso.
	var loadout := state.power_loadout(_weapon)
	for i in 3:
		var info := Defs.power_info(_weapon, loadout[i])
		var box := Button.new()
		box.toggle_mode = true
		box.button_pressed = i == _slot
		box.focus_mode = Control.FOCUS_NONE
		box.custom_minimum_size = Vector2(230, 64)
		box.pressed.connect(func() -> void:
			_slot = i
			_rebuild())
		var row := HBoxContainer.new()
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 8
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(row)
		var ic := PowerIcon.new(info, 48)
		ic.selected = i == _slot
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var txt := VBoxContainer.new()
		txt.alignment = BoxContainer.ALIGNMENT_CENTER
		txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(txt)
		var k := Label.new()
		k.text = Defs.POWER_KEYS[i]
		k.add_theme_font_size_override("font_size", 12)
		k.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED if i == _slot else UiStyle.TEXT_DIM)
		txt.add_child(k)
		var nm := Label.new()
		nm.text = info.get("name", "?")
		nm.add_theme_font_size_override("font_size", 15)
		txt.add_child(nm)
		_slots_row.add_child(box)
	# Todos os poderes da arma.
	for id in Defs.power_pool(_weapon):
		_cards.add_child(_card(id, loadout))


func _card(id: String, loadout: Array) -> Control:
	var info := Defs.power_info(_weapon, id)
	var in_slot: int = loadout.find(id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(360, 86)
	b.tooltip_text = "Pôr em: " + Defs.POWER_KEYS[_slot]
	b.pressed.connect(func() -> void:
		state.set_power(_weapon, _slot, id)
		Sfx.play("ui", -6.0)
		if _slot < 2:
			_slot += 1 # já deixa o próximo espaço pronto
		_rebuild())
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var ic := PowerIcon.new(info, 52)
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.selected = in_slot >= 0
	row.add_child(ic)
	var col := VBoxContainer.new()
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var nm := Label.new()
	nm.text = info["name"] + ("   [em uso: %d]" % (in_slot + 1) if in_slot >= 0 else "")
	nm.add_theme_font_size_override("font_size", 15)
	nm.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED if in_slot >= 0 else UiStyle.TEXT)
	col.add_child(nm)
	var desc := Label.new()
	desc.text = info["desc"]
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size.x = 270
	desc.add_theme_font_size_override("font_size", 12)
	col.add_child(desc)
	var stats := Label.new()
	stats.text = stats_text(info)
	stats.add_theme_font_size_override("font_size", 11)
	stats.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	col.add_child(stats)
	return b


## "Dano 36 · Recarga 6s · Mana 22" (o que o poder tiver).
static func stats_text(info: Dictionary) -> String:
	var parts: Array[String] = []
	if info.has("damage"):
		parts.append("Dano %d" % info["damage"])
	if info.has("dps"):
		parts.append("Queima %d/s" % info["dps"])
	if info.has("cooldown"):
		parts.append("Recarga %ss" % str(snappedf(info["cooldown"], 0.01)))
	if info.get("mana", 0) > 0:
		parts.append("Mana %d" % info["mana"])
	return "  ·  ".join(parts)
