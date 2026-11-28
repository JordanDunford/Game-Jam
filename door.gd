extends StaticBody3D

const SlamSound := preload("res://sounds/door_slam.wav")
const RattleSound := preload("res://sounds/door_rattle.wav")
const StrainSound := preload("res://sounds/door_strain.wav")
const TickSound := preload("res://sounds/key_tick.wav")
const SlowTime := 0.5
const ReachDistance := 1.5
const DoorHeight := 2.4
const Keys := {KEY_W: "W", KEY_A: "A", KEY_S: "S", KEY_D: "D"}

var main: Node3D
var player: CharacterBody3D
var leaf := Node3D.new()
var shape := CollisionShape3D.new()
var swing := 1.0
var wanted: Array[int] = []
var done := 0
var trying := false
var opened := false
var prompt: VBoxContainer
var boxes: HBoxContainer


#along = stairs are heading, across = width of them
func build(game: Node3D, along: Vector3, across: Vector3) -> void:
	main = game
	player = main.player
	var width: float = main.Width
	var size := across.abs() * width + along.abs() * 0.15 + Vector3.UP * DoorHeight

	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = DoorHeight / 2.0
	add_child(shape)

	var dark: ShaderMaterial = main.grey.duplicate()
	dark.set_shader_parameter("tint", Color(0.16, 0.2, 0.22))
	var pale: ShaderMaterial = main.grey.duplicate()
	pale.set_shader_parameter("tint", Color(0.55, 0.56, 0.58))

	#hinge
	leaf.position = -across * (width / 2.0)
	add_child(leaf)
	leaf.add_child(_slab(size, across * (width / 2.0) + Vector3.UP * (DoorHeight / 2.0), dark))
	#visual push bar
	leaf.add_child(_slab(across.abs() * (width * 0.8) + along.abs() * 0.06 + Vector3.UP * 0.08,
		across * (width / 2.0) - along * 0.1 + Vector3.UP * 1.05, pale))

	#door decal bits to add texture
	var black: ShaderMaterial = main.grey.duplicate()
	black.set_shader_parameter("tint", Color(0.04, 0.05, 0.06))
	leaf.add_child(_slab(across.abs() * 0.5 + along.abs() * 0.17 + Vector3.UP * 0.6,
		across * (width / 2.0) + Vector3.UP * 1.85, pale))
	leaf.add_child(_slab(across.abs() * 0.38 + along.abs() * 0.19 + Vector3.UP * 0.48,
		across * (width / 2.0) + Vector3.UP * 1.85, black))
	leaf.add_child(_slab(across.abs() * width + along.abs() * 0.17 + Vector3.UP * 0.22,
		across * (width / 2.0) + Vector3.UP * 0.11, pale))

	var number := Label3D.new()
	number.text = "%02d" % floori(get_parent().position.y / main.HeightOfFlight)
	number.font_size = 96
	number.pixel_size = 0.004
	number.outline_size = 0
	number.modulate = Color(0.75, 0.74, 0.68)
	number.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	number.position = across * (width / 2.0) - along * 0.09 + Vector3.UP * 1.38
	number.rotation.y = atan2(-along.x, -along.z)
	leaf.add_child(number)

	#do I still need to have wall above?
	add_child(_slab(across.abs() * width + along.abs() * 0.15 + Vector3.UP * 3.0,
		Vector3.UP * (DoorHeight + 1.5), main.grey))

	#needed to make it open away from player
	swing = signf(Vector3.UP.cross(across).dot(along))


func _slab(size: Vector3, at: Vector3, look: Material) -> MeshInstance3D:
	var slab := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = look
	slab.mesh = mesh
	slab.position = at
	return slab


func _process(_delta: float) -> void:
	if opened:
		return
	if main.is_caught:
		if trying:
			_let_go()
		return
	if not trying and global_position.distance_to(player.global_position) < ReachDistance:
		_start()


func _start() -> void:
	trying = true
	done = 0
	player.frozen = true
	Engine.time_scale = SlowTime
	_sound(StrainSound)

	#increase inputs if higher floor
	var length := clampi(3 + main.floor_reached / 20, 3, 5)
	wanted.clear()
	for i in length:
		wanted.append(Keys.keys().pick_random())

	prompt = VBoxContainer.new()
	var word := Label.new()
	word.text = "Jammed"
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_child(word)
	boxes = HBoxContainer.new()
	boxes.alignment = BoxContainer.ALIGNMENT_CENTER
	boxes.add_theme_constant_override("separation", 4)
	prompt.add_child(boxes)

	for key in wanted:
		var box := Label.new()
		box.text = Keys[key]
		box.custom_minimum_size = Vector2(22, 22)
		box.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		boxes.add_child(box)

	main.get_node("HUD").add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.position.y -= 14
	_show_progress()


func _unhandled_input(event: InputEvent) -> void:
	if not trying or not event is InputEventKey:
		return
	if not event.pressed or event.echo or not Keys.has(event.physical_keycode):
		return

	if event.physical_keycode == wanted[done]:
		done += 1
		#mouth make tick sound
		_sound(TickSound, -4.0, 1.0 + done * 0.12)
		if done == wanted.size():
			_open()
			return
	else:
		#if wrong reset
		done = 0
		#now mouth do door locked noise
		_sound(RattleSound)
		prompt.modulate = Color(1, 0.3, 0.3)
		create_tween().tween_property(prompt, "modulate", Color.WHITE, 0.12)

		#bit of door flair
		var rattle := create_tween()
		rattle.tween_property(leaf, "rotation:y", 0.05 * swing, 0.03)
		rattle.tween_property(leaf, "rotation:y", 0.0, 0.03)
	_show_progress()


func _show_progress() -> void:
	for i in boxes.get_child_count():
		var box: Label = boxes.get_child(i)
		var look := StyleBoxFlat.new()
		look.set_border_width_all(1)
		look.bg_color = Color(0.1, 0.12, 0.14, 0.8)
		var ink := Color(0.55, 0.58, 0.62)
		if i < done:
			ink = Color(0.53, 0.72, 0.61)
		elif i == done:
			ink = Color(0.1, 0.12, 0.14)
			look.bg_color = Color(0.91, 0.93, 0.94)
		look.border_color = Color(0.91, 0.93, 0.94) if i == done else ink
		box.add_theme_stylebox_override("normal", look)
		box.add_theme_color_override("font_color", ink)


func _open() -> void:
	opened = true
	_sound(SlamSound, 3.0)
	_let_go()
	shape.set_deferred("disabled", true)
	create_tween().tween_property(leaf, "rotation:y", 1.9 * swing, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _let_go() -> void:
	trying = false
	player.frozen = false
	Engine.time_scale = 1.0
	if prompt:
		prompt.queue_free()
		prompt = null

#clean sound playing
func _sound(what: AudioStream, volume := 0.0, pitch := 1.0) -> void:
	var speaker := AudioStreamPlayer.new()
	speaker.stream = what
	speaker.volume_db = volume
	speaker.pitch_scale = pitch
	add_child(speaker)
	speaker.play()
	speaker.finished.connect(speaker.queue_free)
