class_name GameCamera
extends Camera2D
## Câmera que segue um alvo (o jogador local) com suavização.
## Roda do mouse dá zoom (limitado para não mostrar além dos chunks carregados).

@export var min_zoom := 1.0
@export var max_zoom := 4.0

var target: Node2D


func _ready() -> void:
	zoom = Vector2(2.5, 2.5)
	position_smoothing_enabled = true
	position_smoothing_speed = 8.0
	if target:
		global_position = _target_pos()
		reset_smoothing()


func _process(_delta: float) -> void:
	if target:
		var p := _target_pos()
		var jump := global_position.distance_to(p) > 600.0
		global_position = p
		if jump:
			reset_smoothing() # teleporte (masmorra, renascer): pula, não desliza


## Segue onde o alvo APARECE (o jogador em cima da montanha fica mais alto).
func _target_pos() -> Vector2:
	if target.has_method("visual_position"):
		return target.visual_position()
	return target.global_position


func _unhandled_input(event: InputEvent) -> void:
	if not is_current():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = (zoom * 1.12).clampf(min_zoom, max_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = (zoom / 1.12).clampf(min_zoom, max_zoom)
