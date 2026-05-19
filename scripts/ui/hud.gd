class_name HUD
extends CanvasLayer

@onready var score_label:   Label    = $TopBar/ScoreLabel
@onready var lives_display: HBoxContainer = $TopBar/LivesDisplay
@onready var level_label:   Label    = $TopBar/LevelLabel
@onready var seed_label:    Label    = $BottomBar/SeedLabel
@onready var tension_bar:   ProgressBar = $TensionBar
@onready var message_label: Label    = $MessageLabel
@onready var pause_panel:   Panel    = $PausePanel
@onready var anim:          AnimationPlayer = $AnimationPlayer

const HEART_FULL  = "♥"
const HEART_EMPTY = "♡"
const MAX_LIVES   = 3


func _ready() -> void:
	GameManager.score_updated.connect(_on_score)
	GameManager.player_died.connect(_on_lives_changed)
	GameManager.level_started.connect(_on_level_started)
	GameManager.state_changed.connect(_on_state_changed)
	AdaptationEngine.tension_changed.connect(_on_tension)
	pause_panel.visible = false
	message_label.visible = false
	_refresh()


func _refresh() -> void:
	_on_score(GameManager.score)
	_on_lives_changed(GameManager.lives)
	_on_level_started(GameManager.current_level)
	seed_label.text = "SEED: " + GameManager.get_seed_string()


func _on_score(new_score: int) -> void:
	score_label.text = "SCORE  %06d" % new_score


func _on_lives_changed(lives: int) -> void:
	var text = ""
	for i in range(MAX_LIVES):
		text += HEART_FULL if i < lives else HEART_EMPTY
	lives_display.get_child(0).text = text if lives_display.get_child_count() > 0 else ""


func _on_level_started(level: int) -> void:
	level_label.text = "LEVEL %02d" % level
	seed_label.text  = "SEED: " + GameManager.get_seed_string()
	flash_message("LEVEL %d" % level, 1.5)


func _on_tension(t: float) -> void:
	tension_bar.value = t * 100.0
	# Redden the bar as tension rises
	var style = tension_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if style:
		style.bg_color = Color(t, 0.2, 0.2 + (1.0 - t) * 0.6)


func _on_state_changed(state: int) -> void:
	pause_panel.visible = state == GameManager.State.PAUSED


func flash_message(text: String, duration: float = 2.0) -> void:
	message_label.text    = text
	message_label.visible = true
	message_label.modulate = Color.WHITE
	if anim.has_animation("message_fade"):
		anim.play("message_fade")
	await get_tree().create_timer(duration).timeout
	message_label.visible = false


func _on_resume_button_pressed() -> void:
	GameManager.pause_game()


func _on_menu_button_pressed() -> void:
	GameManager.return_to_menu()
