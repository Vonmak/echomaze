## Autoload singleton — procedural tension-driven audio.
## All music is layered stems that fade in/out as AdaptationEngine.tension rises.
## Sound effects use AudioStreamPlayer nodes pooled here.
extends Node

@onready var _ambient:   AudioStreamPlayer = $Ambient
@onready var _tension1:  AudioStreamPlayer = $Tension1
@onready var _tension2:  AudioStreamPlayer = $Tension2
@onready var _sfx_pool:  Array = []   # populated in _ready from SFX children

const POOL_SIZE = 8
const FADE_SPEED = 2.0   # volume units per second


func _ready() -> void:
	# Build SFX pool from child AudioStreamPlayers named SFX0..SFX7
	for i in range(POOL_SIZE):
		var node_name = "SFX%d" % i
		if has_node(node_name):
			_sfx_pool.append(get_node(node_name))

	AdaptationEngine.tension_changed.connect(_on_tension_changed)


func _process(delta: float) -> void:
	_update_stem_volumes(delta)


var _target_tension_vol: float = -40.0   # dB


func _on_tension_changed(t: float) -> void:
	# Map 0..1 tension to dB range -40..-6
	_target_tension_vol = lerpf(-40.0, -6.0, t)


func _update_stem_volumes(delta: float) -> void:
	if not is_instance_valid(_tension1):
		return
	var step = FADE_SPEED * delta * 20.0   # ~20 dB/sec max
	_tension1.volume_db = move_toward(_tension1.volume_db, _target_tension_vol, step)
	_tension2.volume_db = move_toward(_tension2.volume_db,
		lerpf(-40.0, -12.0, clampf((_target_tension_vol + 40.0) / 34.0 - 0.5, 0.0, 1.0)),
		step)


# ── SFX helpers ──────────────────────────────────────────────────────────────

func play_sfx(stream: AudioStream, volume_db: float = 0.0) -> void:
	var player = _get_free_sfx_player()
	if player == null:
		return
	player.stream    = stream
	player.volume_db = volume_db
	player.play()


func _get_free_sfx_player() -> AudioStreamPlayer:
	for p in _sfx_pool:
		if not p.playing:
			return p
	return null   # all busy


func play_collect() -> void:
	# Pitch-shifted blip — no asset needed, procedural via script pitch override
	var player = _get_free_sfx_player()
	if player and player.stream:
		player.pitch_scale = randf_range(0.9, 1.2)
		player.play()


func play_death() -> void:
	var player = _get_free_sfx_player()
	if player and player.stream:
		player.pitch_scale = 0.7
		player.play()


func play_wall_shift() -> void:
	var player = _get_free_sfx_player()
	if player and player.stream:
		player.pitch_scale = randf_range(0.5, 0.8)
		player.volume_db   = -10.0
		player.play()
