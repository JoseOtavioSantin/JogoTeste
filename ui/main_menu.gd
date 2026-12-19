extends Control
## Menu inicial: continuar o último mundo, começar um novo (escolhendo o slot,
## o nome do explorador e a seed), carregar, opções e sair.

const GAME_SCENE := "res://main.tscn"
const BACKDROPS := ["res://Personagem/Massmorra3.jpeg", "res://Personagem/Massmorra1.jpeg", "res://Personagem/Massmorra6.jpeg"]

var _main_box := VBoxContainer.new()
var _center := CenterContainer.new()
var _bg := TextureRect.new()
var _panel: Control = null
var _t := 0.0


func _ready() -> void:
	theme = UiStyle.theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Music.set_mood("menu")

	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(black)
	_bg.texture = load(BACKDROPS[randi() % BACKDROPS.size()])
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.modulate = Color(0.45, 0.42, 0.5)
	add_child(_bg)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.04, 0.08, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_center)
	_build_main()

	var ver := Label.new()
	ver.text = "Expedição · versão %d" % Updater.local_version
	ver.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	ver.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	ver.position = Vector2(14, -30)
	add_child(ver)


func _process(delta: float) -> void:
	# Fundo andando devagar (efeito "câmera").
	_t += delta
	_bg.scale = Vector2.ONE * (1.08 + sin(_t * 0.05) * 0.03)
	_bg.pivot_offset = size / 2.0
	_bg.position = Vector2(sin(_t * 0.07) * 20.0, cos(_t * 0.05) * 12.0)


func _build_main() -> void:
	_main_box.add_theme_constant_override("separation", 12)
	_center.add_child(_main_box)

	var title := Label.new()
	title.text = "EXPEDIÇÃO"
	title.add_theme_font_size_override("font_size", 72)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	title.add_theme_color_override("font_outline_color", Color("2a1a08"))
	title.add_theme_constant_override("outline_size", 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main_box.add_child(title)
	var sub := Label.new()
	sub.text = "minere · construa · explore · enfrente as masmorras"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", UiStyle.TEXT)
	_main_box.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	_main_box.add_child(gap)

	var latest := SaveGame.latest_slot()
	if latest >= 0:
		var h := SaveGame.info(latest)
		_button("Continuar  (%s · Nv. %d)" % [h.get("name", "Explorador"), h.get("level", 1)], func() -> void: _load(latest))
	_button("Novo jogo", func() -> void: _show_slots(true))
	_button("Carregar", func() -> void: _show_slots(false))
	_button("Entrar no jogo de um amigo", _show_join)
	_button("Opções", _show_options)
	_button("Sair", func() -> void: get_tree().quit())
	_add_update_button()


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 46)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(func() -> void:
		Sfx.play("ui")
		cb.call())
	_main_box.add_child(b)
	return b


func _open_panel(p: Control) -> void:
	_close_panel()
	_main_box.visible = false
	_panel = p
	_center.add_child(p)


func _close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	_main_box.visible = true


func _show_options() -> void:
	var o := OptionsPanel.new()
	o.closed.connect(_close_panel)
	_open_panel(o)


## Lista dos 3 slots. new_game: escolher onde começar; senão: carregar/apagar.
func _show_slots(new_game: bool) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(18))
	panel.custom_minimum_size = Vector2(520, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Novo jogo: escolha um espaço" if new_game else "Carregar mundo"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(title)
	for s in range(1, SaveGame.SLOTS + 1):
		var h := SaveGame.info(s)
		var row := HBoxContainer.new()
		var b := Button.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 54)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if h.is_empty():
			b.text = "  Espaço %d  —  vazio" % s
			b.disabled = not new_game
		else:
			var date := Time.get_datetime_string_from_unix_time(int(h.get("time", 0)) + _tz_bias(), true)
			b.text = "  Espaço %d  —  %s · Nv. %d · %s jogados · %s" % [s, h.get("name", "?"), h.get("level", 1), _fmt_time(float(h.get("play_time", 0.0))), date]
		var slot := s
		b.pressed.connect(func() -> void:
			Sfx.play("ui")
			if new_game:
				if h.is_empty():
					_show_new_game(slot)
				else:
					_confirm("Apagar o mundo do espaço %d e começar outro?" % slot, func() -> void: _show_new_game(slot))
			else:
				_load(slot))
		row.add_child(b)
		if not h.is_empty() and not new_game:
			var del := Button.new()
			del.text = "Apagar"
			del.pressed.connect(func() -> void:
				_confirm("Apagar de vez o mundo do espaço %d?" % slot, func() -> void:
					SaveGame.delete(slot)
					_show_slots(false)))
			row.add_child(del)
		box.add_child(row)
	var back := Button.new()
	back.text = "Voltar"
	back.pressed.connect(func() -> void:
		Sfx.play("ui_back")
		_close_panel())
	box.add_child(back)
	_open_panel(panel)


func _show_new_game(slot: int) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(18))
	panel.custom_minimum_size = Vector2(440, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Nova expedição (espaço %d)" % slot
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(title)
	var name_l := Label.new()
	name_l.text = "Nome do explorador"
	box.add_child(name_l)
	var name_e := LineEdit.new()
	name_e.text = "Explorador"
	name_e.max_length = 16
	box.add_child(name_e)
	var picker := CharacterPicker.new()
	box.add_child(picker)
	var seed_l := Label.new()
	seed_l.text = "Seed do mundo (vazio = sorteada)"
	box.add_child(seed_l)
	var seed_e := LineEdit.new()
	seed_e.placeholder_text = "ex.: 1234"
	box.add_child(seed_e)
	var creative := CheckButton.new()
	creative.text = "Modo criativo (tudo liberado)"
	box.add_child(creative)
	var go := Button.new()
	go.text = "Começar"
	go.custom_minimum_size = Vector2(0, 44)
	go.pressed.connect(func() -> void:
		Sfx.play("ui")
		var txt := seed_e.text.strip_edges()
		var seed_value := randi()
		if txt != "":
			seed_value = txt.to_int() if txt.is_valid_int() else hash(txt)
		Game.start_world(seed_value)
		Game.creative = creative.button_pressed
		var p := Game.get_or_create_player(Game.local_peer_id)
		p.display_name = name_e.text.strip_edges() if name_e.text.strip_edges() != "" else "Explorador"
		p.sex = picker.sex
		p.color = picker.color()
		Game.save_slot = slot
		SaveGame.save(slot)
		_enter_game())
	box.add_child(go)
	var back := Button.new()
	back.text = "Voltar"
	back.pressed.connect(func() -> void: _show_slots(true))
	box.add_child(back)
	_open_panel(panel)
	name_e.grab_focus()


func _confirm(text: String, yes: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = text
	d.ok_button_text = "Sim"
	d.cancel_button_text = "Não"
	d.theme = UiStyle.theme()
	add_child(d)
	d.confirmed.connect(func() -> void:
		yes.call()
		d.queue_free())
	d.canceled.connect(d.queue_free)
	d.popup_centered()


func _load(slot: int) -> void:
	if SaveGame.load_slot(slot):
		_enter_game()


func _enter_game() -> void:
	# Tela de "carregando" enquanto o mundo é montado (leva um instante).
	_main_box.visible = false
	if _panel:
		_panel.visible = false
	var l := Label.new()
	l.text = "Carregando o mundo..."
	l.add_theme_font_size_override("font_size", 32)
	l.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	_center.add_child(l)
	await get_tree().process_frame
	await get_tree().process_frame
	get_tree().change_scene_to_file(GAME_SCENE)


static func _fmt_time(sec: float) -> String:
	var m := int(sec / 60.0)
	return "%dh%02d" % [m / 60, m % 60] if m >= 60 else "%d min" % m


static func _tz_bias() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60


## Entrar no mundo de outra pessoa pelo IP (ela abre o jogo para a rede no menu Esc).
func _show_join() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiStyle.panel_box(18))
	panel.custom_minimum_size = Vector2(460, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Entrar no jogo de um amigo"
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", UiStyle.SLOT_SELECTED)
	box.add_child(title)
	var help := Label.new()
	help.text = "O amigo abre o mundo dele e, no menu (Esc), escolhe\n\"Abrir para a rede\". Digite aqui o IP que aparecer para ele."
	help.add_theme_color_override("font_color", UiStyle.TEXT_DIM)
	box.add_child(help)
	var name_e := LineEdit.new()
	name_e.placeholder_text = "Seu nome"
	name_e.text = str(Settings.get_value("nome_rede"))
	name_e.max_length = 16
	box.add_child(name_e)
	var picker := CharacterPicker.new()
	box.add_child(picker)
	var ip_e := LineEdit.new()
	ip_e.placeholder_text = "IP, ex.: 192.168.0.10"
	ip_e.text = str(Settings.get_value("ultimo_ip"))
	box.add_child(ip_e)
	var status := Label.new()
	status.add_theme_color_override("font_color", UiStyle.TEXT)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD
	box.add_child(status)
	var on_status := func(t: String) -> void:
		if is_instance_valid(status):
			status.text = t
	Net.status_changed.connect(on_status)
	panel.tree_exiting.connect(func() -> void: Net.status_changed.disconnect(on_status))
	var go := Button.new()
	go.text = "Conectar"
	go.custom_minimum_size = Vector2(0, 44)
	go.pressed.connect(func() -> void:
		Sfx.play("ui")
		var ip := ip_e.text.strip_edges()
		if ip == "":
			ip = "127.0.0.1"
		Settings.set_value("nome_rede", name_e.text.strip_edges())
		Settings.set_value("ultimo_ip", ip)
		Net.my_name = name_e.text.strip_edges() if name_e.text.strip_edges() != "" else "Explorador"
		Net.my_sex = picker.sex
		Net.my_color = picker.color()
		var err := Net.join(ip)
		if err != "":
			status.text = err)
	box.add_child(go)
	var back := Button.new()
	back.text = "Voltar"
	back.pressed.connect(func() -> void:
		Net.leave()
		_close_panel())
	box.add_child(back)
	_open_panel(panel)
	ip_e.grab_focus()


## Atualização: confere no GitHub e, se tiver versão nova, mostra o botão.
func _add_update_button() -> void:
	var upd := _button("", func() -> void: pass)
	upd.visible = false
	upd.add_theme_color_override("font_color", Color("8fe06a"))
	_main_box.move_child(upd, 3) # logo depois do título
	var status := Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_color_override("font_color", UiStyle.TEXT)
	status.visible = false
	_main_box.add_child(status)
	_main_box.move_child(status, 4)
	for c in upd.pressed.get_connections():
		upd.pressed.disconnect(c["callable"])
	upd.pressed.connect(func() -> void:
		Sfx.play("ui")
		upd.disabled = true
		Updater.update())
	var on_progress := func(t: String) -> void:
		if is_instance_valid(status):
			status.visible = true
			status.text = t
			if not Updater.busy:
				upd.disabled = false
	var on_checked := func(_v: int) -> void:
		if is_instance_valid(upd) and Updater.has_update():
			upd.text = "⬇  Atualizar (versão %d → %d)" % [Updater.local_version, Updater.remote_version]
			upd.visible = true
	Updater.progress.connect(on_progress)
	Updater.checked.connect(on_checked)
	# O menu some ao entrar no jogo: desliga os avisos (senão chamam algo já apagado).
	tree_exiting.connect(func() -> void:
		Updater.progress.disconnect(on_progress)
		Updater.checked.disconnect(on_checked))
	Updater.check()
