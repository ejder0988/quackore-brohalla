extends Camera2D

@export var pan_speed: float = 300.0
@export var max_up_offset: float = -200.0   # Yukarı çıkabileceği maksimum sınır (eksi değer yukarıdır)
@export var max_down_offset: float = 200.0  # Aşağı inebileceği maksimum sınır

func _process(delta: float) -> void:
	var vertical_input: float = 0.0
	
	# Project Settings -> Input Map kısmından bu aksiyonları tanımlayabilirsiniz
	if Input.is_action_pressed("camera_up"):
		vertical_input -= 1.0
	if Input.is_action_pressed("camera_down"):
		vertical_input += 1.0
	
	# Kameranın dikey konumunu (offset.y) güncelle ve sınırla
	if vertical_input != 0.0:
		offset.y += vertical_input * pan_speed * delta
		offset.y = clamp(offset.y, max_up_offset, max_down_offset)


@export var zoom_speed: float = 0.1
@export var min_zoom: float = 0.5  # En uzak (yukarıda)
@export var max_zoom: float = 2.0  # En yakın (aşağıda)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom += Vector2(zoom_speed, zoom_speed)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom -= Vector2(zoom_speed, zoom_speed)
		
		# Zoom değerini sınırlar içinde tut
		zoom = zoom.clamp(Vector2(min_zoom, min_zoom), Vector2(max_zoom, max_zoom))
