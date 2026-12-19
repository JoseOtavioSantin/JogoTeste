class_name CharacterPicker
extends HBoxContainer
## Escolha da aparência: retrato + explorador/exploradora + cor da roupa.
## Usado na criação do mundo, ao entrar no jogo de um amigo e na pausa
## ("Aparência"). Lembra a última escolha (Settings "sexo"/"cor_roupa").

signal changed(sex: String, color: Color)

var sex := "m"
var color_index := 0
var _portrait: CharacterPortrait


func _init(p_sex := "", p_color := Color(-1, -1, -1)) -> void:
	sex = p_sex if p_sex != "" else str(Settings.get_value("sexo"))
	color_index = clampi(int(Settings.get_value("cor_roupa")), 0, CharacterSheet.OUTFIT_COLORS.size() - 1)
	if p_color.r >= 0.0:
		for i in CharacterSheet.OUTFIT_COLORS.size():
			if CharacterSheet.OUTFIT_COLORS[i].is_equal_approx(p_color):
				color_index = i
	add_theme_constant_override("separation", 14)
	_portrait = CharacterPortrait.new(2.6, false)
	_portrait.sex = sex
	_portrait.outfit = color()
	add_child(_portrait)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(col)
	var sl := Label.new()
	sl.text = "Personagem"
	col.add_child(sl)
	var sexes := HBoxContainer.new()
	col.add_child(sexes)
	var sg := ButtonGroup.new()
	for opt: Array in [["m", "Explorador"], ["f", "Exploradora"]]:
		var b := Button.new()
		b.text = opt[1]
		b.toggle_mode = true
		b.button_group = sg
		b.button_pressed = opt[0] == sex
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var code: String = opt[0]
		b.pressed.connect(func() -> void:
			Sfx.play("ui")
			sex = code
			_update())
		sexes.add_child(b)
	var cl := Label.new()
	cl.text = "Cor da roupa"
	col.add_child(cl)
	var colors := HFlowContainer.new()
	colors.add_theme_constant_override("h_separation", 4)
	colors.add_theme_constant_override("v_separation", 4)
	col.add_child(colors)
	var cg := ButtonGroup.new()
	for i in CharacterSheet.OUTFIT_COLORS.size():
		var c: Color = CharacterSheet.OUTFIT_COLORS[i]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = cg
		b.button_pressed = i == color_index
		b.custom_minimum_size = Vector2(28, 28)
		b.tooltip_text = "Original" if i == 0 else ""
		for st: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = c if st != "hover" else c.lightened(0.15)
			sb.set_corner_radius_all(4)
			var on := st == "pressed" or st == "hover_pressed"
			sb.set_border_width_all(3 if on else 1)
			sb.border_color = Color.WHITE if on else Color(0, 0, 0, 0.6)
			if st == "focus":
				sb.draw_center = false
				sb.border_color = Color(1, 1, 1, 0.0)
			b.add_theme_stylebox_override(st, sb)
		var idx := i
		b.pressed.connect(func() -> void:
			Sfx.play("ui")
			color_index = idx
			_update())
		colors.add_child(b)


func color() -> Color:
	return CharacterSheet.OUTFIT_COLORS[color_index]


func _update() -> void:
	_portrait.sex = sex
	_portrait.outfit = color()
	Settings.set_value("sexo", sex)
	Settings.set_value("cor_roupa", color_index)
	changed.emit(sex, color())
