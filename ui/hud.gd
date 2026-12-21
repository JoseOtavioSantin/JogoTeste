class_name Hud
extends CanvasLayer
## HUD do jogador local:
##   - canto superior esquerdo: retrato, nome, nível, barras de vida e XP;
##   - canto superior direito: minimapa em losango + coordenadas e bioma;
##   - embaixo no centro: barra rápida (teclas 1..8) e nome do item escolhido;
##   - à direita: avisos de coleta ("+3 Minério de cobre").
## Só LÊ o PlayerState; o que muda o inventário passa por comandos.

const TOAST_TIME := 2.5 ## segundos que um aviso de coleta fica na tela

var state: PlayerState
## Para a barra de poderes (recarga de cada um).
var player: Player

var _status: StatusBox
var _hotbar_panel := PanelContainer.new()
var _selected_label := Label.new()
var _selected_timer := 0.0
var _toasts := VBoxContainer.new()
var _coords := Label.new()
## Defs.Item -> {"label": Label, "count": int, "time": float}
var _toast_rows: Dictionary = {}
var _storage_row := HBoxContainer.new()
var _prompt := Label.new()
var _notices := VBoxContainer.new()
var _save_tag := Label.new()
var _power_row := HBoxContainer.new()
var _power_icons: Array[PowerIcon] = []


func _ready() -> void:
	var root := Control.new()
	root.theme = UiStyle.theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# --- Status (canto superior esquerdo) ---
	var status_panel := PanelContainer.new()
	status_panel.position = Vector2(12, 12)
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(status_panel)
	_status = StatusBox.new()
	_status.state = state
	status_panel.add_child(_status)

	# --- Minimapa (canto superior direito) ---
	var map_panel := PanelContainer.new()
	map_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	map_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	map_panel.position = Vector2(-12, 12)
	map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(map_panel)
	var map_box := VBoxContainer.new()
	map_panel.add_child(map_box)
	var minimap := Minimap.new()
	minimap.state = state
	map_box.add_child(minimap)
	_coords.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_coords.add_theme_font_size_override("font_size", 13)
	map_box.add_child(_coords)

	# --- Barra rápida (embaixo, no centro) ---
	var bottom := VBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.position.y = -12
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(bottom)
	_selected_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.add_child(_selected_label)
	# Poderes da arma na mão (clique esq., clique dir./Q, R).
	_power_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_power_row.add_theme_constant_override("separation", 30)
	_power_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(_power_row)
	for i in 3:
		var pi := PowerIcon.new({}, 40)
		pi.key_text = ["Esq.", "Dir. / Q", "R"][i]
		_power_row.add_child(pi)
		_power_icons.append(pi)
	var gap := Control.new()
	gap.custom_minimum_size.y = 14
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(gap)
	_power_row.set_meta("gap", gap)
	_hotbar_panel.add_theme_stylebox_override("panel", UiStyle.panel_box(6))
	bottom.add_child(_hotbar_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_hotbar_panel.add_child(row)
	for i in PlayerState.HOTBAR_SIZE:
		var slot := ItemSlot.new(state, i)
		slot.hotkey = i + 1
		row.add_child(slot)

	# --- Avisos de coleta (direita, meio da tela) ---
	_toasts.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_toasts.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_toasts.position.x = -16
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	root.add_child(_toasts)

	# --- Estoque do núcleo (no alto, no centro) ---
	var store_panel := PanelContainer.new()
	store_panel.add_theme_stylebox_override("panel", UiStyle.panel_box(6))
	store_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	store_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	store_panel.position.y = 12
	store_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(store_panel)
	_storage_row.add_theme_constant_override("separation", 10)
	store_panel.add_child(_storage_row)
	Game.sim.storage_changed.connect(_refresh_storage)
	Game.sim.storage_overflow.connect(_on_storage_overflow)
	Game.creative_changed.connect(_refresh_storage)
	_refresh_storage()

	# --- Aviso de interação ("E: guardar no núcleo"), acima da barra rápida ---
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	bottom.add_child(_prompt)
	bottom.move_child(_prompt, 0)
	state.items_deposited.connect(_on_items_deposited)

	# --- Avisos grandes (meio da tela, um pouco acima) ---
	_notices.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_notices.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_notices.position.y = 150
	_notices.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_notices)
	Game.notice.connect(_on_notice)
	# "Salvo" discreto no canto de baixo à direita
	_save_tag.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_save_tag.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_save_tag.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_save_tag.position = Vector2(-16, -16)
	_save_tag.modulate.a = 0.0
	_save_tag.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	root.add_child(_save_tag)
	Game.saved.connect(func(slot: int) -> void:
		_save_tag.text = "Jogo salvo (espaço %d)" % slot
		_save_tag.modulate.a = 3.0)

	state.stats_changed.connect(_status.queue_redraw)
	state.inventory_changed.connect(_on_inventory_changed)
	state.item_added.connect(_on_item_added)
	_on_inventory_changed()
	_selected_timer = 0.0


## O menu de inventário tem a própria barra rápida: esconde a da HUD.
func set_inventory_open(open: bool) -> void:
	_hotbar_panel.visible = not open
	_selected_label.visible = not open


func _unhandled_input(event: InputEvent) -> void:
	if Game.ui_blocking:
		return
	if event.is_action_pressed("interagir") and _near_core_with_items():
		if Game.submit_command(Commands.deposit()):
			Sfx.play("coin")
		get_viewport().set_input_as_handled()
		return
	for i in PlayerState.HOTBAR_SIZE:
		if event.is_action_pressed("barra_%d" % (i + 1)):
			state.select_slot(i)
			get_viewport().set_input_as_handled()
			return


func _on_inventory_changed() -> void:
	# Mostra o nome do item na mão por um tempinho quando a seleção muda.
	var it := state.get_slot(state.selected_slot).x
	var text := Defs.item_name(it) if it != Defs.Item.NONE else ""
	if text != _selected_label.text:
		_selected_label.text = text
		_selected_timer = 2.0
	_status.queue_redraw()


func _on_item_added(item: int, count: int) -> void:
	# Junta coletas seguidas do mesmo item numa linha só ("+3" em vez de 3 linhas).
	var row := _toast_row(item, item)
	row["count"] += count
	row["label"].text = "+%d %s" % [row["count"], Defs.item_name(item)]


## Aviso com texto pronto (ex.: itens guardados no núcleo).
func _toast(item: int, text: String) -> void:
	var row := _toast_row("dep%d" % item, item)
	row["label"].text = text


## Linha de aviso (cria se não existe) com o ícone do item; renova o tempo.
func _toast_row(key: Variant, item: int) -> Dictionary:
	var row: Dictionary = _toast_rows.get(key, {})
	if row.is_empty():
		var box := HBoxContainer.new()
		box.alignment = BoxContainer.ALIGNMENT_END
		var icon := TextureRect.new()
		icon.texture = UiStyle.item_icon(item)
		icon.custom_minimum_size = Vector2(24, 24)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		var l := Label.new()
		box.add_child(l)
		box.add_child(icon)
		_toasts.add_child(box)
		row = {"box": box, "label": l, "count": 0, "time": 0.0}
		_toast_rows[key] = row
	row["time"] = TOAST_TIME
	row["box"].modulate.a = 1.0
	return row


func _process(delta: float) -> void:
	_update_powers()
	for item in _toast_rows.keys():
		var row: Dictionary = _toast_rows[item]
		row["time"] -= delta
		row["box"].modulate.a = clampf(row["time"] / 0.6, 0.0, 1.0) # some no fim
		if row["time"] <= 0.0:
			row["box"].queue_free()
			_toast_rows.erase(item)
	_selected_timer -= delta
	_selected_label.modulate.a = clampf(_selected_timer / 0.5, 0.0, 1.0)
	_save_tag.modulate.a = maxf(0.0, _save_tag.modulate.a - delta)
	# Coordenadas e bioma embaixo do minimapa.
	var t := Vector2i(state.grid_pos.round())
	var biome := "?"
	if Game.chunks and Game.chunks.get_ground(t) >= 0:
		biome = Defs.BIOME_NAMES[Game.chunks.get_biome(t)]
	_coords.text = "%d, %d  ·  %s" % [t.x, t.y, biome]
	_prompt.text = "[E]  Guardar itens no acampamento" if _near_core_with_items() and not Game.ui_blocking else ""


## Bloco de status desenhado à mão: retrato + nome/nível + barras.
class StatusBox extends Control:
	var state: PlayerState
	var _portrait := CharacterPortrait.new(2.0, true)

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_portrait)
		custom_minimum_size = Vector2(_portrait.custom_minimum_size.x + 200, maxf(_portrait.custom_minimum_size.y, 68))

	func _draw() -> void:
		var x := _portrait.custom_minimum_size.x + 10
		var w := size.x - x
		UiStyle.draw_text(self, Vector2(x, 15), state.display_name, 16, UiStyle.TEXT)
		var lv := "Nv. %d" % state.level
		var font := ThemeDB.fallback_font
		UiStyle.draw_text(self, Vector2(size.x - font.get_string_size(lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x, 15), lv, 14, UiStyle.SLOT_SELECTED)
		UiStyle.draw_bar(self, Rect2(x, 23, w, 15), state.hp, state.max_hp, UiStyle.HP_COLOR, "%d / %d" % [state.hp, state.max_hp])
		UiStyle.draw_bar(self, Rect2(x, 42, w, 11), state.mana, state.max_mana, UiStyle.MANA_COLOR, "%d / %d" % [int(state.mana), state.max_mana])
		UiStyle.draw_bar(self, Rect2(x, 56, w, 11), state.xp, state.xp_to_next_level(), UiStyle.XP_COLOR, "XP %d / %d" % [state.xp, state.xp_to_next_level()])


# --- Materiais guardados no acampamento -----------------------------------------

func _refresh_storage() -> void:
	for c in _storage_row.get_children():
		c.queue_free()
	if Game.creative:
		var tag := Label.new()
		tag.text = "MODO CRIATIVO (F9)"
		tag.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
		_storage_row.add_child(tag)
	for item in Defs.ITEM_INFO:
		var n: int = Game.sim.storage.get(item, 0)
		if n <= 0:
			continue
		var icon := TextureRect.new()
		icon.texture = UiStyle.item_icon(item)
		icon.custom_minimum_size = Vector2(22, 22)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.tooltip_text = Defs.item_name(item)
		_storage_row.add_child(icon)
		var l := Label.new()
		l.text = str(n)
		if not Game.creative and n >= Defs.core_cap():
			l.text += " (cheio)"
			l.add_theme_color_override("font_color", Color("ff9a5a"))
		l.tooltip_text = "%s: %d de %d (melhore o acampamento na pesquisa, tecla T)" % [Defs.item_name(item), n, Defs.core_cap()]
		l.mouse_filter = Control.MOUSE_FILTER_PASS
		_storage_row.add_child(l)


## Perto do núcleo e com algo na mochila? Mostra o aviso e aceita o E.
func _near_core_with_items() -> bool:
	var core := Game.sim.nearest_core(state.grid_pos)
	if core == null:
		return false
	var reach := CommandProcessor.DEPOSIT_REACH + core.size / 2.0
	if state.grid_pos.distance_to(core.grid_center()) > reach:
		return false
	for i in PlayerState.INV_SIZE:
		if state.slot_item[i] != Defs.Item.NONE and Defs.item_stack(state.slot_item[i]) > 1:
			return true
	return false


## Item -> quando (ms) avisamos por último que o estoque dele está cheio.
var _overflow_warned: Dictionary[int, int] = {}
const OVERFLOW_WARN_MS := 60000


## Esteira trouxe um item com o estoque dele cheio: avisa, no máximo 1x por minuto.
func _on_storage_overflow(item: int) -> void:
	var now := Time.get_ticks_msec()
	if now - _overflow_warned.get(item, -OVERFLOW_WARN_MS) < OVERFLOW_WARN_MS:
		return
	_overflow_warned[item] = now
	Game.notify("Estoque de %s cheio: o que chega pelas esteiras se perde (melhore o acampamento na tecla T)" % Defs.item_name(item).to_lower(), Color("ff9a5a"))


func _on_items_deposited(items: Dictionary) -> void:
	for item in items:
		_toast(item, "%d %s → núcleo" % [items[item], Defs.item_name(item)])


func _on_notice(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 24)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	_notices.add_child(l)
	var tw := l.create_tween()
	tw.tween_interval(2.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)


## Barra de poderes: só aparece com arma na mão.
func _update_powers() -> void:
	var w := Defs.Item.NONE
	if player and player.combat:
		w = player.combat.weapon()
	var show := w != Defs.Item.NONE and _hotbar_panel.visible
	_power_row.visible = show
	(_power_row.get_meta("gap") as Control).visible = show
	if not show:
		return
	var loadout := state.power_loadout(w)
	for i in 3:
		var ic := _power_icons[i]
		var info := Defs.power_info(w, loadout[i])
		if info.get("id", "") != ic.info.get("id", "") or info.get("element", "") != ic.info.get("element", ""):
			ic.set_info(info)
		var cd := player.combat.cooldown_frac(i)
		var mana: float = info.get("mana", 0)
		ic.dim = mana > 0 and state.mana < mana
		if absf(cd - ic.cooldown) > 0.001 or cd > 0.0 or ic.dim:
			ic.cooldown = cd
			ic.queue_redraw()
