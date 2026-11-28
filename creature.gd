extends Node3D

signal caught

const StartBehind := 2.5
const StartSpeed := 3.0
const SpeedUpPerSecond := 0.012
const TopSpeed := 5.2
const MaxBehind := 3.0
const CatchDistance := 1.2

#how far up the staircase it is. 0 is the spawn landing
var progress := -StartBehind
var speed := StartSpeed
var hunting := true
@onready var main: Node3D = get_parent()
@onready var player: CharacterBody3D = main.get_node("Player")

func _ready() -> void:
	global_position = main.spot_on_stairs(progress)

func _physics_process(delta: float) -> void:
		#keep close enough
	var player_progress: float = player.global_position.y / main.HeightOfFlight

	if not hunting:
		return

	speed = min(speed + SpeedUpPerSecond * delta, TopSpeed)
	progress += speed / main.Sides * delta
	progress = max(progress, player_progress - MaxBehind)
	global_position = main.spot_on_stairs(progress)

	if global_position.distance_to(player.global_position) < CatchDistance:
		hunting = false
		caught.emit()
