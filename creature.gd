extends Node3D

signal caught

const StartBehind := 2.5
const StartSpeed := 3.0
const SpeedUpPerSecond := 0.012
const TopSpeed := 5.2
const MaxBehind := 3.0
const CatchDistance := 1.2
const SeenSpeedBoost := 1.5
const SeenSurgeSeconds := 1.5
const ScuttlesPerSecond := 6.0
const CrawlBody := preload("res://creature.png")
const TallBody := preload("res://creature_tall.png")
const TallEyes := preload("res://creature_tall_eyes.png")
const EyesCalm := preload("res://creature_eyes.png")
const EyesSeen := preload("res://creature_eyes_seen.png")
const CreatureSound := preload("res://sounds/creature.wav")
const ShriekSound := preload("res://sounds/creature_shriek.wav")
const ShriekGapSeconds := 6.0
const DropHeadStart := 2.0

#how far up the staircase it is. 0 is the spawn landing
var progress := -StartBehind
var speed := StartSpeed
var hunting := true
var standing := false
var surge_left := 0.0
var scuttle := 0.0
var eyes_look := StandardMaterial3D.new()
var voice := AudioStreamPlayer3D.new()
var shriek := AudioStreamPlayer3D.new()
var shriek_wait := 0.0
@onready var main: Node3D = get_parent()
@onready var player: CharacterBody3D = main.get_node("Player")
@onready var body: Sprite3D = $Body
@onready var eyes: Sprite3D = $Eyes

func _ready() -> void:
	global_position = main.spot_on_stairs(progress)
	eyes_look.albedo_texture = EyesCalm
	eyes_look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eyes_look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	eyes_look.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	eyes_look.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	eyes_look.disable_fog = true
	eyes.material_override = eyes_look
	voice.stream = CreatureSound
	voice.unit_size = 4.0
	voice.max_distance = 40.0
	voice.position.y = 1.0
	add_child(voice)
	voice.play()
	shriek.stream = ShriekSound
	shriek.unit_size = 10.0
	shriek.position.y = 1.0
	add_child(shriek)

func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	eyes.global_position = global_position + (camera.global_position - global_position).normalized() * 0.05
	if standing:
		return

	var seen := surge_left > 0.0
	scuttle += delta * ScuttlesPerSecond * (2.0 if seen else 1.0)

	var flipped := int(scuttle) % 2 == 1
	body.flip_h = flipped
	eyes.flip_h = flipped
	eyes_look.albedo_texture = EyesSeen if seen else EyesCalm

func _physics_process(delta: float) -> void:
		#keep close enough
	var player_progress: float = player.global_position.y / main.HeightOfFlight

	if not hunting:
		return

	speed = min(speed + SpeedUpPerSecond * delta, TopSpeed)
	
	shriek_wait = max(shriek_wait - delta, 0.0)
	if player.seeing_creature:
		if surge_left <= 0.0 and shriek_wait <= 0.0:
			shriek.play()
			shriek_wait = ShriekGapSeconds
		surge_left = SeenSurgeSeconds
	
	surge_left = max(surge_left - delta, 0.0)
	
	var boost := SeenSpeedBoost if surge_left > 0.0 else 1.0
	
	progress += speed * boost / main.Sides * delta
	progress = max(progress, player_progress - MaxBehind)
	global_position = main.spot_on_stairs(progress)

	if global_position.distance_to(player.global_position) < CatchDistance:
		hunting = false
		caught.emit()

#stood up and still, for the start of the game
func stand() -> void:
	standing = true
	hunting = false
	_use_look(TallBody, TallEyes, 116.0, 0.011)

#down on all its legs and after you
func drop() -> void:
	standing = false
	_use_look(CrawlBody, EyesCalm, 62.0, 0.016)
	shriek.play()
	#give them a moment to turn and run
	await get_tree().create_timer(DropHeadStart).timeout
	hunting = true

func _use_look(body_image: Texture2D, eyes_image: Texture2D, feet: float, size: float) -> void:
	body.texture = body_image
	eyes.texture = eyes_image
	eyes_look.albedo_texture = eyes_image
	body.flip_h = false
	eyes.flip_h = false
	body.offset = Vector2(0, feet)
	eyes.offset = Vector2(0, feet)
	body.pixel_size = size
	eyes.pixel_size = size
