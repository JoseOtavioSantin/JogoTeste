class_name FreeCamera
extends Camera2D
## Câmera livre de DEPURAÇÃO (liga/desliga com F2): voa pelo mapa sem o boneco.
## Enquanto ela está ativa, o mundo também carrega em volta dela.
## Setas movem (WASD continua movendo o boneco), roda dá zoom, Shift acelera.

@export var speed := 600.0
@export var min_zoom := 0.5
@export var max_zoom := 4.0


func _ready() -> void:
	zoom = Vector2(2, 2)


func _process(delta: float) -> void:
	if not is_current():
		return
	var dir := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_LEFT): dir.x -= 1
	if Input.is_physical_key_pressed(KEY_RIGHT): dir.x += 1
	if Input.is_physical_key_pressed(KEY_UP): dir.y -= 1
	if Input.is_physical_key_pressed(KEY_DOWN): dir.y += 1
	var mult := 4.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	# Divide pelo zoom para a velocidade na tela ficar constante.
	position += dir.normalized() * speed * mult * delta / zoom.x


func _unhandled_input(event: InputEvent) -> void:
	if not is_current():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom = (zoom * 1.15).clampf(min_zoom, max_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom = (zoom / 1.15).clampf(min_zoom, max_zoom)
