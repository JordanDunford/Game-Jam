extends CharacterBody3D

const WalkSpeed := 3.0
const SprintSpeed := 6.0
const WindedSpeed := 1.8
const DrainSpeedPerSecond := 22.0
const MouseSensitivity := 0.00125
const RecoverySpeedPerSecond := 14.0
const RushSpeedBoost := 1.3
const RushSeconds := 2.5
const RushCooldown := 10.0
const RushBreath := 25.0
const SeeDistance := 9.0
const PantingSound := preload("res://sounds/panting.wav")
const GaspSound := preload("res://sounds/gasp.wav")
const FootstepSound := preload("res://sounds/footstep.wav")
const StepLength := 1.35
const LookSmoothing := 30.0
const MaxMouseJump := 400.0
const BreatheEveryCalm := 3.2
const BreatheEverySpent := 0.6
const PuffsPerBreath := 3

var breath := 100.0
var winded := false
var rush_left := 0.0
var rush_cooldown := 0.0
var seeing_creature := false
var panting := AudioStreamPlayer.new()
var gasp := AudioStreamPlayer.new()
var footstep := AudioStreamPlayer.new()
var step_progress := 0.0
var sensitivity := MouseSensitivity
var look_target := Vector2.ZERO
var cloud_image := GradientTexture2D.new()
var next_breath := 1.0
var puffs_left := 0
var next_puff := 0.0
var frozen := false
#have to start with onready so it loads on entering scene
@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var creature: Node3D = get_parent().get_node("Creature")

func _ready() -> void:
	#can try 0.5 BUT CHANGE IF TOO FLOATY
	floor_snap_length = 0.5

	#Try no incline for now
	floor_constant_speed = true

	#I kept getting stuck on the inside wall without this bit of code
	wall_min_slide_angle = 0.0
	collision_mask = 3
	look_target = Vector2(rotation.y, head.rotation.x)

	#stanky breath clouds
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))

	cloud_image.gradient = fade
	cloud_image.fill = GradientTexture2D.FILL_RADIAL
	cloud_image.fill_from = Vector2(0.5, 0.5)
	cloud_image.fill_to = Vector2(1.0, 0.5)
	cloud_image.width = 32
	cloud_image.height = 32

	if OS.has_feature("web"):
		sensitivity *= 0.75
	panting.stream = PantingSound
	panting.volume_db = -40.0
	add_child(panting)
	panting.play()
	gasp.stream = GaspSound
	add_child(gasp)
	footstep.stream = FootstepSound
	footstep.volume_db = -8.0
	add_child(footstep)

func _unhandled_input(event: InputEvent) -> void:
	#locking mouse to game as in browser
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var move: Vector2 = event.screen_relative
		#browser is sending one huge movement randomly so need to stop it
		if move.length() > MaxMouseJump:
			return
		look_target.x -= move.x * sensitivity
		look_target.y = clamp(look_target.y - move.y * sensitivity, -1.4, 1.4)
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	#ease toward where the user wants to look so it doesnt jump
	var blend := 1.0 - exp(-LookSmoothing * delta)

	rotation.y = lerp_angle(rotation.y, look_target.x, blend)
	head.rotation.x = lerpf(head.rotation.x, look_target.y, blend)

	#pant heavy if you been running
	next_breath -= delta
	if next_breath <= 0.0:
		next_breath = lerpf(BreatheEverySpent, BreatheEveryCalm, breath / 100.0)
		puffs_left = PuffsPerBreath
	next_puff -= delta
	if puffs_left > 0 and next_puff <= 0.0:
		puffs_left -= 1
		next_puff = 0.08
		_puff()

func _physics_process(delta: float) -> void:
	var input := Vector2.ZERO
	var speed := WalkSpeed

	if Input.is_physical_key_pressed(KEY_W): input.y -= 1.0
	if Input.is_physical_key_pressed(KEY_A): input.x -= 1.0
	if Input.is_physical_key_pressed(KEY_S): input.y += 1.0
	if Input.is_physical_key_pressed(KEY_D): input.x += 1.0
	
	#stop player moving if at door
	if frozen:
		input = Vector2.ZERO

	rush_left = max(rush_left - delta, 0.0)
	rush_cooldown = max(rush_cooldown - delta, 0.0)
	seeing_creature = can_see_creature()
	if rush_cooldown <= 0.0 and seeing_creature:
		rush_left = RushSeconds
		rush_cooldown = RushCooldown
		breath = min(breath + RushBreath, 100.0)
		gasp.play()
		winded = false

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
	if rush_left > 0.0:
		speed *= RushSpeedBoost
	camera.fov = lerpf(camera.fov, 88.0 if rush_left > 0.0 else 75.0, delta * 8.0)

	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if not is_on_floor():
		velocity += get_gravity() * delta
	move_and_slide()
	
	panting.volume_db = lerpf(-4.0, -40.0, breath / 100.0)
	if is_on_floor():
		step_progress += Vector2(velocity.x, velocity.z).length() * delta
		if step_progress >= StepLength:
			step_progress = 0.0
			footstep.pitch_scale = randf_range(0.85, 1.1)
			footstep.play()
	
func can_see_creature() -> bool:
	var eye := camera.global_position
	var target := creature.global_position + Vector3.UP * 0.9
	var toTarget := target - eye
	
	if toTarget.length() > SeeDistance:
		return false
		
	if (-camera.global_basis.z).dot(toTarget.normalized()) < 0.75:
		return false
		
	var query := PhysicsRayQueryParameters3D.create(eye, target, 1)
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

#no smoking just stank breath
func _puff() -> void:
	var spent := 1.0 - breath / 100.0
	var cloud := Sprite3D.new()
	cloud.texture = cloud_image
	cloud.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	cloud.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	cloud.pixel_size = 0.004
	cloud.modulate = Color(0.95, 0.96, 1.0, lerpf(0.25, 0.5, spent))
	get_parent().add_child(cloud)

	var mouth := head.global_position + head.global_basis * Vector3(randf_range(-0.05, 0.05), -0.2, -0.45)
	cloud.global_position = mouth
	var drift := -head.global_basis.z * randf_range(0.5, 0.9) + Vector3.UP * 0.2
	var life := 1.3

	var fade_out := create_tween().set_parallel()
	fade_out.tween_property(cloud, "global_position", mouth + drift, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	fade_out.tween_property(cloud, "pixel_size", lerpf(0.014, 0.024, spent), life)
	fade_out.tween_property(cloud, "modulate:a", 0.0, life)
	fade_out.chain().tween_callback(cloud.queue_free)
