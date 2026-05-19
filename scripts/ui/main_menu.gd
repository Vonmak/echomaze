extends Control

@onready var play_btn:      Button     = $VBox/PlayButton
@onready var seed_input:    LineEdit   = $VBox/SeedInput
@onready var high_label:    Label      = $VBox/HighScoreLabel
@onready var version_label: Label      = $VersionLabel
@onready var anim:          AnimationPlayer = $AnimationPlayer

const GAME_SCENE = "res://scenes/game.tscn"
const VERSION    = "v0.1.0"


func _ready() -> void:
	version_label.text  = VERSION
	high_label.text     = "BEST  %06d" % GameManager.high_score
	play_btn.grab_focus()
	if anim.has_animation("intro"):
		anim.play("intro")


func _on_play_pressed() -> void:
	var seed_text = seed_input.text.strip_edges()
	var seed = -1
	if seed_text.length() > 0:
		seed = seed_text.hex_to_int() if seed_text.is_valid_hex_number() \
			else seed_text.hash()
	GameManager.start_new_game(seed)
	get_tree().change_scene_to_file(GAME_SCENE)


func _on_reset_data_pressed() -> void:
	PlayerAnalyzer.reset()
	high_label.text = "BEST  000000"


func _on_quit_pressed() -> void:
	get_tree().quit()
