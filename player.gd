extends CharacterBody3D

const WalkSpeed := 3.0
const SprintSpeed := 6.0
const WindedSpeed := 1.8
const DrainSpeedPerSecond := 22.0
const MouseSensitivity := 0.0025
const RecoverySpeedPerSecond := 14.0

var breath := 100.0
var winded := false
#have to start with onready so it loads on entering scene
@onready var head: Node3D = $Head

func _ready() -> void:
	#can try 0.5 BUT CHANGE IF TOO FLOATY
	floor_snap_length = 0.5
	#Try no incline for now
	floor_constant_speed = true
	#I kept getting stuck on the inside wall without this bit of code
	wall_min_slide_angle = 0.0

func _unhandled_input(event: InputEvent) -> void:
	#locking mouse to game as in browser
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * MouseSensitivity)
		head.rotation.x = clamp(head.rotation.x - event.relative.y * MouseSensitivity, -1.4, 1.4)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	var speed := WalkSpeed

	if Input.is_physical_key_pressed(KEY_W): input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_A): input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_S): input.y += 1.0
	if Input.is_physical_key_pressed(KEY_D): input.x += 1.0

	var dir := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	#I might add running backwards as well so can look at monster but not now
	var sprinting := input.y < 0.0 and not winded and Input.is_physical_key_pressed(KEY_SHIFT)

	if sprinting:
		breath -= DrainSpeedPerSecond * delta
		if breath <= 0.0:
			breath = 0.0
			winded = true
	else:
		breath = min(breath + RecoverySpeedPerSecond * delta, 100.0)
		#setup the annoying block to recovery breath
		if winded and breath >= 35.0:
			winded = false

	if winded:
		speed = WindedSpeed
	elif sprinting:
		speed = SprintSpeed
	if input.y > 0.0:
		#throttle moving back
		speed *= 0.5

	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
