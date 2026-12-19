extends Node2D

# --- Ciclo de dia e noite ---
var total_cycle_time: float = 1200.0 # 20 minutos
var half_cycle: float = 600.0 # 10 minutos
var current_timer: float = 0.0

# --- Velocidade do tempo (Interface Visual) ---
@onready var clock_label = $CanvasLayer/ClockLabel
@onready var speed_button_left = $CanvasLayer/SpeedButton_Left
@onready var speed_button_right = $CanvasLayer/SpeedButton_Right
@onready var speed_label = $CanvasLayer/SpeedLabel
var speed_steps: Array = [1.0, 3.0, 5.0, 10.0, 20.0]
var current_speed_index: int = 0
@onready var pause_button = $CanvasLayer/PauseButton
var is_paused: bool = false
var saved_time_scale: float = 1.0

# --- Instâncias ---
@export var npc_scene: PackedScene
@export var zone_scene: PackedScene

# --- Controle de Spawn Unificado das 10 Zonas Definitivas ---
var spawn_timer: float = 0.0
var spawn_interval: float = 2.0 # Intervalo unificado entre a criação de zonas

func _ready():
	if GlobalSettings.enable_batch_ablation:
		_apply_batch_flags()
	
	# 1. Verifica se a bateria de testes acabou
	if GlobalSettings.batch_run_index >= GlobalSettings.total_batch_runs:
		print(">>>> [BATCH] Bateria completa de testes finalizada! Fechando o jogo...")
		get_tree().quit()
		return
	
	# 2. Reseta o relógio do jogo para o lote atual
	GlobalSettings.current_day = 1
	GlobalSettings.current_hour = 6
	GlobalSettings.current_minute = 0
	
	# 3. Gera nova população do zero e spawna
	GlobalSettings.generate_population()
	_spawn_initial_npcs()
	if has_node("/root/DataCollector"):
		get_node("/root/DataCollector").reset_collector()
	
	# 4. Configura os botões da UI visual
	speed_button_left.pressed.connect(_on_speed_button_pressed.bind(-1))
	pause_button.pressed.connect(_on_pause_button_pressed)
	speed_button_right.pressed.connect(_on_speed_button_pressed.bind(1))
	_update_speed_ui()

func _apply_batch_flags():
	if not GlobalSettings.no_render_training:
		print(">>>> [VISUAL MODE] Executando com flags padrão do GlobalSettings.")
		return
	
	var idx = GlobalSettings.batch_run_index
	GlobalSettings.enable_Drives = (idx & 1) != 0
	GlobalSettings.enable_OCEAN = (idx & 2) != 0
	GlobalSettings.enable_Hofstede = (idx & 4) != 0
	GlobalSettings.enable_Climate = (idx & 8) != 0
	GlobalSettings.enable_EnvironmentalStress = (idx & 16) != 0
	GlobalSettings.enable_BiologicalSex = (idx & 32) != 0
	GlobalSettings.enable_SocialAffinity = (idx & 64) != 0

func _physics_process(delta: float):
	if Engine.time_scale == 0.0: return
	
	var scaled_delta = delta * GlobalSettings.training_speed_multiplier
	current_timer += scaled_delta
	
	# Spawn unificado de Zonas de Afordância (10 Zonas Definitivas)
	spawn_timer += scaled_delta
	if spawn_timer >= spawn_interval:
		spawn_timer = 0.0
		_spawn_random_zone()
	
	if current_timer >= total_cycle_time:
		current_timer = 0.0
	
	_update_clock_logic()
	
	if GlobalSettings.current_day > 100:
		print(">>>> [BATCH] Execução ", GlobalSettings.batch_run_index, " concluída. Avançando...")
		GlobalSettings.batch_run_index += 1
		get_tree().reload_current_scene()
		return
	
	GlobalSettings.is_night = current_timer > half_cycle
	GlobalSettings.update_dynamic_weather(scaled_delta)
	GlobalSettings.update_climate(current_timer)

# _ready: Spawn inicial da população de NPCs
func _spawn_initial_npcs():
	for dna in GlobalSettings.npc_data_list:
		var npc = npc_scene.instantiate()
		npc.dna = dna 
		npc.position = Vector2(randf_range(100, 1800), randf_range(100, 900))
		$NPCs.add_child(npc)

func _on_speed_button_pressed(direction: int):
	if is_paused: return
	current_speed_index += direction
	current_speed_index = clamp(current_speed_index, 0, speed_steps.size() - 1)
	Engine.time_scale = speed_steps[current_speed_index]
	_update_speed_ui()

func _on_pause_button_pressed():
	is_paused = !is_paused
	if is_paused:
		saved_time_scale = Engine.time_scale
		Engine.time_scale = 0.0
		pause_button.modulate = Color.ORANGE
	else:
		Engine.time_scale = saved_time_scale
		pause_button.modulate = Color.WHITE
	_update_speed_ui()

func _update_speed_ui():
	speed_label.text = " Velocity: " + str(Engine.time_scale) + "x"

func _update_clock_logic():
	var total_sim_minutes = current_timer * 1.2
	var current_sim_minutes = int(total_sim_minutes + 360) % 1440
	
	@warning_ignore("integer_division")
	var hours = int(current_sim_minutes / 60)
	var minutes = int(current_sim_minutes % 60)
	
	if hours < GlobalSettings.current_hour:
		GlobalSettings.current_day += 1
		print("--- INÍCIO DO DIA ", GlobalSettings.current_day, " ---")
	
	GlobalSettings.current_hour = hours
	GlobalSettings.current_minute = minutes
	
	if clock_label:
		clock_label.text = "Dia %d - %02d:%02d" % [GlobalSettings.current_day, hours, minutes]
		if GlobalSettings.is_night: clock_label.modulate = Color.CORNFLOWER_BLUE
		else: clock_label.modulate = Color.YELLOW

# --- Sistema Unificado de Spawn das 10 Zonas Definitivas ---
func _spawn_random_zone():
	var zone = zone_scene.instantiate()
	
	# Pool contendo os 10 tipos de zona (Enum de 0 a 9)
	# Podemos repetir os tipos no pool para dar peso maior às zonas biológicas se desejado
	var zones_pool = [
		0, # NUTRITION
		1, # SAFETY_HAVEN
		2, # FEAR_ALARM
		3, # EXPLORATION
		4, # DEPRIVATION
		5, # REPULSION
		6, # OBSTACLE
		7, # EXPECTATION
		8, # SOCIAL_NEUTRAL
		9  # SLEEP_REST
	]
	
	var chosen_type = zones_pool[randi() % zones_pool.size()]
	zone.zone_type = chosen_type
	zone.position = Vector2(randf_range(90, 1830), randf_range(116, 966))
	$Stimulus_Zones.add_child(zone)
