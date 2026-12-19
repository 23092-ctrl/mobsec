extends CharacterBody2D
## Player driven by the keyboard (arrows) or by touch (tap the screen).

@export var speed := 420.0

var _target: Vector2


func _ready() -> void:
	_target = global_position


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed:
		_target = event.position


func _physics_process(_delta: float) -> void:
	var direction := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if direction != Vector2.ZERO:
		_target = global_position
		velocity = direction * speed
	else:
		var to_target := _target - global_position
		velocity = to_target.limit_length(speed) if to_target.length() > 4.0 else Vector2.ZERO
	move_and_slide()
