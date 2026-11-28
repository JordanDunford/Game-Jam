extends Node3D

const StairSteps := 10
const Depth := 0.4
const Height := 0.2
const Width := 2.0
const LengthOfFlight := StairSteps * Depth
const HeightOfFlight := StairSteps * Height
const Sides := LengthOfFlight + Width
const FirstSegment := -11
#wanting it as a loop in a square
const Directions := [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]
const Corners := [Vector3(0, 0, 0), Vector3(Sides, 0, 0), Vector3(Sides, 0, Sides), Vector3(0, 0, Sides)]
const FaceImage := preload("res://creature_face.png")
const FaceSeconds := 1.0
const FaceShake := 3.0
const IntroSeconds := 3.5
const IntroBehind := 0.8
const Door := preload("res://door.gd")

@onready var player: CharacterBody3D = $Player
@onready var breath_bar: ProgressBar = $HUD/BreathBar
@onready var floor_label: Label = $HUD/FloorLabel
@onready var caught_screen: ColorRect = $HUD/CaughtScreen
@onready var caught_label: Label = $HUD/CaughtScreen/CaughtLabel

static var best_floor := 0
static var seen_intro := false
var floor_reached := 0
var is_caught := false
var caught_sound := AudioStreamPlayer.new()
var segments: Array[Node3D] = []
var next_index := FirstSegment
var grey := ShaderMaterial.new()
var next_door := 6
var title: Control
var sway: Tween
var facing_stairs := Vector2.ZERO
var ambience := AudioStreamPlayer.new()

func _ready() -> void:
	#made a bit darker
	grey.shader = preload("res://concrete.gdshader")
	grey.set_shader_parameter("concrete", _make_concrete())
	Engine.time_scale = 1.0

	ambience.stream = preload("res://sounds/ambience.wav")
	ambience.volume_db = -10.0

	add_child(ambience)
	ambience.play()
	_add_screen_filter()
	_add_mist()
	_make_ground_floor()
	_update_stairs()

	$Creature.caught.connect(_on_caught)
	
	if not seen_intro:
		_show_title()
	
	#remove stam bar for now while breaths are audio and puffy
	breath_bar.hide()

func _process(_delta: float) -> void:
	_update_stairs()
	breath_bar.value = player.breath
	floor_reached = maxi(floor_reached, floori(player.global_position.y / HeightOfFlight))
	floor_label.text = "Floor %d" % floor_reached

func _update_stairs() -> void:
	var height := player.global_position.y
	
	#will dial it in but for now keeping a few floors built above, bin the ones way below
	while next_index * HeightOfFlight < height + 24.0:
		_spawn_segment(next_index)
		next_index += 1
		
	while segments.size() > 0 and segments[0].position.y < height - 24.0:
		segments.pop_front().queue_free()

#make landings
func _spawn_segment(i: int) -> void:
	var direction: Vector3 = Directions[posmod(i, 4)]
	var next_direction: Vector3 = Directions[posmod(i + 1, 4)]
	var segment := Node3D.new()
	
	segment.position = Corners[posmod(i, 4)] + Vector3.UP * (i * HeightOfFlight)
	add_child(segment)
	segments.append(segment)

	_add_box(segment, Vector3(Width, 0.2, Width), Vector3(0, -0.1, 0))

	#make stairs
	var start := direction * (Width / 2.0)
	
	for s in StairSteps:
		var step := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		
		mesh.size = Vector3(Depth, Height, Depth) + next_direction.abs() * (Width - Depth)
		mesh.material = grey
		step.mesh = mesh
		step.position = start + direction * ((s + 0.5) * Depth) + Vector3.UP * ((s + 0.5) * Height)
		segment.add_child(step)

	#smooth walking so dont hop on stairs
	var slope := direction * LengthOfFlight + Vector3.UP * HeightOfFlight
	var x_axis := slope.normalized()
	var z_axis := direction.cross(Vector3.UP)
	var y_axis := z_axis.cross(x_axis)
	
	_add_box(segment, Vector3(slope.length(), 0.2, Width),
	 start + slope / 2.0 - y_axis * 0.1,
	 Basis(x_axis, y_axis, z_axis),
	 false)

	var wall_height := HeightOfFlight + 6.0
	var wall_y := wall_height / 2.0 - 0.5
	var up := Vector3.UP * wall_height
	
	#make outside wall
	_add_box(segment, up + direction.abs() * (LengthOfFlight + Width) + next_direction.abs() * 0.2,
		direction * (LengthOfFlight / 2.0) - next_direction * (Width / 2.0 + 0.1) + Vector3.UP * wall_y)
		
	#make wall behind the landing
	_add_box(segment, up + next_direction.abs() * (Width + 0.4) + direction.abs() * 0.2,
		-direction * (Width / 2.0 + 0.1) + Vector3.UP * wall_y)
		
	#make wall for stair shaft so peeps can look down but not fall down MAYBE REVERT IF FEEL LIKE IT
	_add_box(segment, up + direction.abs() * LengthOfFlight + next_direction.abs() * 0.2,
		start + direction * (LengthOfFlight / 2.0) + next_direction * (Width / 2.0 + 0.1) + Vector3.UP * wall_y,
		Basis.IDENTITY, false, true)
	
	#chuck the doors in
	if i >= next_door:
		next_door = i + randi_range(6, 8)
		var door := Door.new()
		segment.add_child(door)
		door.position = start
		door.build(self, direction, next_direction)


func _add_box(parent: Node3D,
 size: Vector3, pos: Vector3,
 box_basis := Basis.IDENTITY,
 show := true, see_through := false) -> void:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	
	if see_through:
		body.collision_layer = 2
	
	body.transform = Transform3D(box_basis, pos)
	
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	
	if show:
		var meshInstance := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = grey
		meshInstance.mesh = mesh
		body.add_child(meshInstance)
		
	parent.add_child(body)

func _make_ground_floor() -> void:
	var size := Sides + Width
	var middle := Vector3(Sides / 2.0, FirstSegment * HeightOfFlight, Sides / 2.0)
	var wall_height := HeightOfFlight * 3.0
	
	_add_box(self, Vector3(size + 0.8, 0.2, size + 0.8), middle + Vector3(0, -0.11, 0))

	for d: Vector3 in Directions:
		_add_box(self, Vector3.UP * wall_height + d.abs() * 0.2 + d.cross(Vector3.UP).abs() * (size + 0.8),
			middle + d * (size / 2.0 + 0.3) + Vector3.UP * (wall_height / 2.0))

#where a point is on the actual staircase. 0 is the spawn landing, 1 is the next landing
func spot_on_stairs(progress: float) -> Vector3:
	var i := floori(progress)
	var along := (progress - i) * Sides
	var direction: Vector3 = Directions[posmod(i, 4)]
	var climb := clampf((along - Width / 2.0) / LengthOfFlight, 0.0, 1.0)
	return Corners[posmod(i, 4)] + direction * along + Vector3.UP * ((i + climb) * HeightOfFlight)

func _on_caught() -> void:
	is_caught = true
	Engine.time_scale = 1.0
	best_floor = maxi(best_floor, floor_reached)
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	player.panting.stop()
	$Creature.voice.stop()
	$Creature.shriek.stop()
	caught_sound.stream = preload("res://sounds/creature_shriek.wav")
	caught_sound.volume_db = 6.0
	caught_sound.pitch_scale = 0.85
	add_child(caught_sound)
	caught_sound.play()

	await _flash_face()
	caught_label.text = "It got you\n\nFloor %d\nBest %d\n\nPress R to go again" % [floor_reached, best_floor]
	caught_screen.show()

func _unhandled_input(event: InputEvent) -> void:
	if title and event is InputEventMouseButton and event.pressed:
		_start_game()
		return
	if caught_screen.visible and event is InputEventKey and event.pressed and event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()

#grainy concrete so I dont need an image file
func _make_concrete() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_RGB8)
	var blotches := FastNoiseLite.new()
	blotches.seed = 7
	blotches.frequency = 0.06
	var rng := RandomNumberGenerator.new()
	rng.seed = 7

	for y in 64:
		for x in 64:
			var shade := 0.42 + blotches.get_noise_2d(x, y) * 0.12 + rng.randf() * 0.1
			#darker line round the edge so it reads as slabs
			if x == 0 or y == 0:
				shade *= 0.6
			image.set_pixel(x, y, Color(shade, shade, shade))

	return ImageTexture.create_from_image(image)

func _add_screen_filter() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = preload("res://screen.gdshader")
	rect.material = look
	layer.add_child(rect)
	add_child(layer)

#slow drifting wisps round the player so the fog looks like it is moving
func _add_mist() -> void:
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var wisp := GradientTexture2D.new()
	wisp.gradient = fade
	wisp.fill = GradientTexture2D.FILL_RADIAL
	wisp.fill_from = Vector2(0.5, 0.5)
	wisp.fill_to = Vector2(1.0, 0.5)
	wisp.width = 32
	wisp.height = 32

	var look := StandardMaterial3D.new()
	look.albedo_texture = wisp
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST

	var quad := QuadMesh.new()
	quad.size = Vector2(4.0, 4.0)
	quad.material = look

	var come_and_go := Gradient.new()
	come_and_go.set_color(0, Color(1, 1, 1, 0))
	come_and_go.set_color(1, Color(1, 1, 1, 0))
	come_and_go.add_point(0.5, Color(1, 1, 1, 1))

	#Try this for little specks
	var mist := CPUParticles3D.new()
	mist.mesh = quad
	mist.amount = 30
	mist.lifetime = 7.0
	mist.preprocess = 7.0
	mist.local_coords = false
	mist.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	mist.emission_box_extents = Vector3(6.0, 3.0, 6.0)
	mist.spread = 180.0
	mist.gravity = Vector3.ZERO
	mist.initial_velocity_min = 0.15
	mist.initial_velocity_max = 0.45
	mist.color = Color(0.8, 0.82, 0.86, 0.16)
	mist.color_ramp = come_and_go
	player.add_child(mist)

#jumpscare ending
func _flash_face() -> void:
	var dark := ColorRect.new()
	dark.color = Color.BLACK
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	$HUD.add_child(dark)

	var face := TextureRect.new()
	face.texture = FaceImage
	face.set_anchors_preset(Control.PRESET_FULL_RECT)
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	dark.add_child(face)

	face.pivot_offset = get_viewport().get_visible_rect().size / 2.0
	face.scale = Vector2(0.3, 0.3)
	var slam := create_tween()
	slam.tween_property(face, "scale", Vector2(0.94, 0.94), 0.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	var left := FaceSeconds
	while left > 0.0:
		face.position = Vector2(randf_range(-FaceShake, FaceShake), randf_range(-FaceShake, FaceShake))
		await get_tree().process_frame
		left -= get_process_delta_time()
	dark.queue_free()

#do it on first run only
func _play_intro() -> void:
	seen_intro = true
	var creature := $Creature
	var facing_stairs: Vector2 = player.look_target

	player.set_physics_process(false)
	creature.progress = -IntroBehind
	creature.global_position = spot_on_stairs(creature.progress)
	creature.stand()

	var to_it: Vector3 = creature.global_position + Vector3.UP * 1.8 - player.head.global_position
	var at_creature := Vector2(atan2(-to_it.x, -to_it.z), atan2(to_it.y, Vector2(to_it.x, to_it.z).length()))
	#go the short way round
	at_creature.x = facing_stairs.x + wrapf(at_creature.x - facing_stairs.x, -PI, PI)

	var pan := create_tween()
	pan.tween_interval(0.6)
	pan.tween_property(player, "look_target", at_creature, 1.6).set_trans(Tween.TRANS_SINE)
	pan.tween_interval(IntroSeconds - 2.2)
	await pan.finished

	creature.drop()
	var back := create_tween()
	back.tween_property(player, "look_target", facing_stairs, 0.5).set_trans(Tween.TRANS_SINE)
	await back.finished
	player.set_physics_process(true)

func _show_title() -> void:
	#yeah can't be moving while on title screen, did that already
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	#also good idea to stop the creature, again, did that already
	$Creature.hunting = false
	$Creature.hide()
	floor_label.hide()

	#look around animation
	facing_stairs = player.look_target
	player.look_target = facing_stairs + Vector2(-0.18, 0.12)
	sway = create_tween().set_loops()
	sway.tween_property(player, "look_target", facing_stairs + Vector2(0.18, 0.12), 6.0).set_trans(Tween.TRANS_SINE)
	sway.tween_property(player, "look_target", facing_stairs + Vector2(-0.18, 0.12), 6.0).set_trans(Tween.TRANS_SINE)

	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	$HUD.add_child(title)

	#yeah I can do word art, name stairs, letters going up stairs
	var middle := get_viewport().get_visible_rect().size / 2.0
	var word := "STAIRS"
	for i in word.length():
		var letter := Label.new()
		letter.text = word[i]
		letter.add_theme_font_size_override("font_size", 48)
		letter.position = Vector2(middle.x - 112 + i * 38, middle.y - 22 - i * 12)
		title.add_child(letter)

	#the controls as little key caps with what they do next to them (I stole this after finding it online)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 16)
	for pair in [["WASD", "move"], ["Mouse", "look"], ["Shift", "sprint"]]:
		var both := HBoxContainer.new()
		both.add_theme_constant_override("separation", 5)
		var cap := Label.new()
		cap.text = pair[0]
		var edge := StyleBoxFlat.new()
		edge.bg_color = Color(0.1, 0.12, 0.14, 0.75)
		edge.border_color = Color(0.91, 0.93, 0.94)
		edge.set_border_width_all(1)
		edge.content_margin_left = 5
		edge.content_margin_right = 5
		cap.add_theme_stylebox_override("normal", edge)
		both.add_child(cap)
		var does := Label.new()
		does.text = pair[1]
		both.add_child(does)
		controls.add_child(both)
	title.add_child(controls)
	controls.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	controls.position.y -= 38

	var start := Label.new()
	start.text = "Click to start"
	start.set_anchors_preset(Control.PRESET_FULL_RECT)
	start.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	start.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	start.offset_bottom = -12
	title.add_child(start)
	var blink := start.create_tween().set_loops()
	blink.tween_property(start, "modulate:a", 0.25, 0.7)
	blink.tween_property(start, "modulate:a", 1.0, 0.7)


func _start_game() -> void:
	title.queue_free()
	title = null
	sway.kill()
	player.look_target = facing_stairs
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.set_process_unhandled_input(true)
	floor_label.show()
	$Creature.show()
	#browsers seems to only let sounds play when clicked in so calling these manually
	player.panting.play()
	$Creature.voice.play()
	ambience.play()
	_play_intro()
