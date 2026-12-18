class_name OptionsPanel
extends PanelContainer
## Tela de opções (usada no menu inicial e na pausa): volumes, tela e efeitos.
## Cada mudança já vale e fica salva (Settings).

signal closed


func _ready() -> void:
	theme = UiStyle.theme()
	add_theme_stylebox_override("panel", UiStyle.panel_box(18))
	custom_minimum_size = Vector2(420, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	add_child(box)

	var title := Label.new()
	title.text = "Opções"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	_slider(box, "Volume geral", "volume_geral")
	_slider(box, "Música", "volume_musica")
	_slider(box, "Efeitos sonoros", "volume_efeitos")
	_check(box, "Tela cheia", "tela_cheia")
	_check(box, "V-Sync", "vsync")
	_check(box, "Tela treme nos golpes", "tremor_tela")
	_check(box, "Números de dano", "numeros_dano")
	_check(box, "Modo leve (PC fraco: sem luzes e partículas)", "modo_leve")

	var keys := Label.new()
	keys.text = "Teclas: WASD andar · clique atacar/minerar · Q especial · Espaço esquivar\nE interagir · I inventário · P construir · M mapa · 1-8 barra · Esc pausa"
	keys.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	keys.add_theme_font_size_override("font_size", 13)
	box.add_child(keys)

	var back := Button.new()
	back.text = "Voltar"
	back.pressed.connect(func() -> void: closed.emit())
	box.add_child(back)


func _slider(box: VBoxContainer, label: String, key: String) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(Settings.get_value(key))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(200, 24)
	var pct := Label.new()
	pct.custom_minimum_size = Vector2(46, 0)
	pct.text = "%d%%" % roundi(s.value * 100)
	s.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % roundi(v * 100)
		Settings.set_value(key, v)
		Sfx.play("ui"))
	row.add_child(s)
	row.add_child(pct)
	box.add_child(row)


func _check(box: VBoxContainer, label: String, key: String) -> void:
	var c := CheckButton.new()
	c.text = label
	c.button_pressed = bool(Settings.get_value(key))
	c.toggled.connect(func(on: bool) -> void:
		Settings.set_value(key, on)
		Sfx.play("ui"))
	box.add_child(c)
