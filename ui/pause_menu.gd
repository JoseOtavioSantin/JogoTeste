class_name PauseMenu
extends CanvasLayer
## Pausa (Esc): continuar, salvar, opções, voltar ao menu ou sair.
## O mundo para (get_tree().paused); esta tela continua funcionando.

const MENU_SCENE := "res://ui/main_menu.tscn"

var _root := Control.new()
var _box := VBoxContainer.new()
var _center := CenterContainer.new()
var _options: OptionsPanel = null
var _status := Label.new()


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_root.theme = UiStyle.theme()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_center)

	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(20))
	_center.add_child(panel)
	_box.add_theme_constant_override("separation", 10)
	panel.add_child(_box)
	var title := Label.new()
	title.text = "Pausa"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	_box.add_child(title)
	_button("Continuar", func() -> void: set_open(false))
	_button("Salvar", _save)
	_button("Opções", _show_options)
	_button("Aparência do personagem", _toggle_look)
	_button("Abrir para a rede (multijogador)", func() -> void:
		if Net.is_client():
			_status.text = "Você está no mundo de outra pessoa."
			return
		if Net.is_host:
			_status.text = "Já aberto: %s  (porta %d)" % [Net.local_ips(), Net.PORT]
			return
		var err := Net.host()
		_status.text = err if err != "" else "Aberto! Amigos entram com o IP %s" % Net.local_ips()
		get_tree().paused = false)
	_button("Salvar e voltar ao menu", func() -> void:
		_save()
		Net.leave()
		get_tree().paused = false
		Music.set_mood("")
		get_tree().change_scene_to_file(MENU_SCENE))
	_button("Salvar e sair do jogo", func() -> void:
		_save()
		get_tree().quit())
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	_box.add_child(_status)


func _button(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 42)
	b.pressed.connect(func() -> void:
		Sfx.play("ui")
		cb.call())
	_box.add_child(b)


func toggle() -> void:
	set_open(not visible)


func set_open(open: bool) -> void:
	visible = open
	get_tree().paused = open and not Net.active # na rede o mundo não para
	Game.ui_blocking = open
	if _options:
		_options.queue_free()
		_options = null
		_center.get_child(0).visible = true
	if open:
		var slot := Game.save_slot
		_status.text = "Mundo salvo no espaço %d · salva sozinho a cada 5 min" % slot if slot >= 0 else "Este mundo ainda não tem espaço de save"
		if Net.active:
			_status.text += "\nRede: %d amigo(s) conectado(s)" % Net.peer_count() + ("  ·  IP %s" % Net.local_ips() if Net.is_host else "")


func _save() -> void:
	if Net.is_client():
		_status.text = "O mundo é do host: ele é quem salva."
		return
	var slot := Game.save_slot
	if slot < 0: # aberto direto (teste): usa o primeiro espaço livre
		slot = SaveGame.SLOTS
		for s in range(1, SaveGame.SLOTS + 1):
			if not SaveGame.exists(s):
				slot = s
				break
	if SaveGame.save(slot):
		_status.text = "Salvo no espaço %d!" % slot
		Sfx.play("save")


func _show_options() -> void:
	_center.get_child(0).visible = false
	_options = OptionsPanel.new()
	_options.closed.connect(func() -> void:
		_options.queue_free()
		_options = null
		_center.get_child(0).visible = true)
	_center.add_child(_options)


func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		if _options:
			_options.closed.emit()
		else:
			set_open(false)
		get_viewport().set_input_as_handled()


var _look: CharacterPicker = null


## Mostra/esconde a troca de aparência (sexo e cor da roupa) dentro da pausa.
func _toggle_look() -> void:
	if _look:
		_look.queue_free()
		_look = null
		return
	var me := Game.local_player()
	if me == null:
		return
	_look = CharacterPicker.new(me.sex, me.color)
	_look.changed.connect(func(sex: String, col: Color) -> void:
		me.sex = sex
		me.color = col)
	_box.add_child(_look)
	_box.move_child(_look, 4) # logo depois do botão
