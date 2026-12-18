class_name ItemSlot
extends Control
## Um quadradinho de inventário (barra rápida, mochila ou equipamento).
## Mostra o item do slot "index" do PlayerState e permite:
##   - arrastar e soltar em outro slot (move, junta pilhas ou troca);
##   - Shift + clique: manda rápido entre barra rápida e mochila;
##   - passar o mouse: dica com nome, quantidade e descrição.
## Nunca mexe no inventário direto: pede Commands.move_slot ao host.

const SIZE := 44.0

var state: PlayerState
var index := 0
## Número mostrado no canto (teclas 1..8 da barra rápida); 0 = nenhum.
var hotkey := 0
## Texto mostrado quando o slot está vazio (ex.: "Arma" no equipamento).
var placeholder := ""
## Dica (tooltip) do slot vazio.
var placeholder_tip := ""

var _hover := false


func _init(p_state: PlayerState, p_index: int) -> void:
	state = p_state
	index = p_index
	custom_minimum_size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _ready() -> void:
	state.inventory_changed.connect(_refresh)
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	_refresh()


func _set_hover(on: bool) -> void:
	_hover = on
	queue_redraw()


func _refresh() -> void:
	var s := state.get_slot(index)
	if s.x == Defs.Item.NONE:
		tooltip_text = placeholder_tip
	else:
		var info: Dictionary = Defs.ITEM_INFO[s.x]
		var stats := Defs.item_stats_text(s.x)
		tooltip_text = "%s  (%d/%d)\n%s%s" % [info["name"], s.y, Defs.item_stack(s.x), info.get("desc", ""), ("\n\n" + stats) if stats != "" else ""]
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r, UiStyle.SLOT_BG)
	draw_rect(Rect2(2, 2, size.x - 4, 3), Color(0, 0, 0, 0.25)) # sombra interna em cima
	var selected := index == state.selected_slot and hotkey > 0
	var border := UiStyle.SLOT_SELECTED if selected else (UiStyle.SLOT_HOVER if _hover else UiStyle.SLOT_BORDER)
	draw_rect(r.grow(-1), border, false, 3.0 if selected else 2.0)

	var s := state.get_slot(index)
	if s.x != Defs.Item.NONE:
		var icon := UiStyle.item_icon(s.x)
		draw_texture_rect(icon, Rect2((size - Vector2(32, 32)) / 2.0, Vector2(32, 32)), false)
		if s.y > 1:
			var t := str(s.y)
			var font := ThemeDB.fallback_font
			var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			UiStyle.draw_text(self, Vector2(size.x - w - 4, size.y - 5), t, 13, UiStyle.TEXT)
	elif placeholder != "":
		UiStyle.draw_text(self, Vector2(size.x / 2.0, size.y / 2.0 + 4), placeholder, 10, UiStyle.TEXT_DIM, true)
	if hotkey > 0:
		UiStyle.draw_text(self, Vector2(4, 13), str(hotkey), 11, UiStyle.SLOT_SELECTED if selected else UiStyle.TEXT_DIM)


# --- Arrastar e soltar (sistema nativo do Godot) -------------------------------

func _get_drag_data(_at: Vector2) -> Variant:
	var s := state.get_slot(index)
	if s.x == Defs.Item.NONE:
		return null
	var preview := TextureRect.new()
	preview.texture = UiStyle.item_icon(s.x)
	preview.size = Vector2(32, 32)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var holder := Control.new() # centraliza o ícone no mouse
	holder.add_child(preview)
	preview.position = -preview.size / 2.0
	set_drag_preview(holder)
	return {"slot": index}


func _can_drop_data(_at: Vector2, data: Variant) -> bool:
	if not (data is Dictionary and data.has("slot")):
		return false
	var from: int = data["slot"]
	return from != index and state.accepts(index, state.get_slot(from).x) and state.accepts(from, state.get_slot(index).x)


func _drop_data(_at: Vector2, data: Variant) -> void:
	Game.submit_command(Commands.move_slot(data["slot"], index))


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed:
		var to := state.quick_move_target(index)
		if to >= 0:
			Game.submit_command(Commands.move_slot(index, to))
		accept_event()
