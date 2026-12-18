class_name ChatBox
extends CanvasLayer
## Conversa do multijogador: Enter abre a linha de texto; as mensagens
## aparecem no canto e somem depois de um tempo.

const SHOW_TIME := 10.0
const MAX_LINES := 6

var _lines: Array[Dictionary] = [] ## {text, t}
var _edit := LineEdit.new()
var _log := Label.new()


func _ready() -> void:
	layer = 15
	_log.position = Vector2(16, 0)
	_log.add_theme_color_override("font_color", Color("f2e8d5"))
	_log.add_theme_color_override("font_outline_color", Color.BLACK)
	_log.add_theme_constant_override("outline_size", 4)
	_log.add_theme_font_size_override("font_size", 14)
	add_child(_log)
	_edit.theme = UiStyle.theme()
	_edit.placeholder_text = "Mensagem (Enter envia, Esc cancela)"
	_edit.custom_minimum_size = Vector2(420, 32)
	_edit.visible = false
	_edit.max_length = 120
	_edit.text_submitted.connect(_on_submit)
	add_child(_edit)
	Net.chat_received.connect(_on_chat)
	Net.peer_joined.connect(func(_id: int) -> void: _add("· alguém entrou no jogo"))


func _process(delta: float) -> void:
	var vh := get_viewport().get_visible_rect().size.y
	_edit.position = Vector2(16, vh - 150)
	for l in _lines:
		l["t"] += delta
	_lines = _lines.filter(func(l: Dictionary) -> bool: return l["t"] < SHOW_TIME or _edit.visible)
	var txt := ""
	for l in _lines:
		txt += l["text"] + "\n"
	_log.text = txt
	_log.position = Vector2(16, vh - 160 - _log.get_minimum_size().y)


func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not Net.active:
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER] and not _edit.visible and not Game.ui_blocking:
		_edit.visible = true
		_edit.text = ""
		_edit.grab_focus()
		Game.ui_blocking = true
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if _edit.visible and k and k.pressed and k.keycode == KEY_ESCAPE:
		_close()
		get_viewport().set_input_as_handled()


func _on_submit(text: String) -> void:
	Net.send_chat(text)
	_close()


func _close() -> void:
	_edit.visible = false
	_edit.release_focus()
	Game.ui_blocking = false


func _on_chat(who: String, text: String) -> void:
	_add("%s: %s" % [who, text])
	Sfx.play("ui", -8.0)


func _add(text: String) -> void:
	_lines.append({"text": text, "t": 0.0})
	while _lines.size() > MAX_LINES:
		_lines.pop_front()
