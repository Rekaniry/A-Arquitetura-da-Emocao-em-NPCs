extends Node

var target_npcs: Array = []
var is_logging: bool = false
var file_path: String = ""
var log_buffer: Dictionary = {}

# Variável de controle para o intervalo de amostragem (3 vezes por minuto = a cada 20 segundos)
var log_timer: float = 0.0
const LOG_INTERVAL: float = 100.0 # 20.0 OU 100.0 Segundos simulados entre cada coleta

func _ready():
	if GlobalSettings.no_render_training:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
	Engine.physics_ticks_per_second = 240
	Engine.max_physics_steps_per_frame = 1_000_000
	Engine.max_fps = 0
	OS.low_processor_usage_mode = false
	OS.low_processor_usage_mode_sleep_usec = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	
	await get_tree().create_timer(0.2).timeout
	_setup_all_npcs()

func reset_collector():
	is_logging = false
	log_timer = 0.0
	log_buffer.clear()
	target_npcs.clear()
	_setup_all_npcs()

func _setup_all_npcs():
	target_npcs = get_tree().get_nodes_in_group("npcs")
	log_buffer.clear()
	for npc in target_npcs:
		if is_instance_valid(npc) and "dna" in npc:
			log_buffer[npc.dna.id] = []
	print(">>>> [DATA COLLECTOR] Monitorando ", target_npcs.size(), " NPCs (Run ", GlobalSettings.batch_run_index, ").")

func _physics_process(delta: float):
	var day = GlobalSettings.current_day
	
	# Inicia a coleta rigorosamente no Dia 5 e encerra ao atingir o Dia 10
	if day >= 1 and day < 100 and not is_logging: # 5 | 10 | 10 OU 1 | 100 | 100
		is_logging = true
		log_timer = 0.0 # Reseta o timer ao iniciar
		print(">>>> [DATA COLLECTOR]: Coleta iniciada (Dia ", day, ")...")
	elif day >= 100 and is_logging: 
		_save_buffer_to_csv()
	
	# Coleta dados baseada no intervalo de tempo escalado do jogo
	if is_logging:
		var scaled_delta = delta * GlobalSettings.training_speed_multiplier
		log_timer += scaled_delta
		
		if log_timer >= LOG_INTERVAL:
			log_timer -= LOG_INTERVAL # Mantém o excedente para precisão temporal
			_capture_data_to_buffer()

func _capture_data_to_buffer():
	for npc in target_npcs:
		if is_instance_valid(npc):
			var aff_str = ""
			for j in range(GlobalSettings.npc_count):
				var val = 0.0 if j == npc.dna.id else npc.affinities.get(j, 0.0)
				aff_str += ",%.3f" % val
			
			var line = "%d,%d,%d,%d,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f,%s,%s,%d,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.1f%s\n" % [
				npc.dna.id,
				GlobalSettings.current_day,
				GlobalSettings.current_hour,
				GlobalSettings.current_minute,
				npc.current_DA,
				npc.current_5HT,
				npc.current_NA,
				npc.vitality,
				npc.needs.hunger,
				npc.needs.energy,
				npc.needs.social,
				npc.needs.safety,
				npc.emotion_plutchik,
				npc.current_dominant_drive,
				1 if npc.is_dead else 0,
				npc.dna.Mod_Openness,
				npc.dna.Mod_Conscientiousness,
				npc.dna.Mod_Extraversion,
				npc.dna.Mod_Agreeableness,
				npc.dna.Mod_Neuroticism,
				npc.dna.Mod_UAI,
				npc.dna.Mod_COL,
				npc.dna.get("m_sex", 1.0),
				aff_str
			]
			log_buffer[npc.dna.id].append(line)

func _save_buffer_to_csv():
	is_logging = false
	var run_id = GlobalSettings.batch_run_index
	file_path = "user://TOTAL_LOG_RUN_%d.csv" % [run_id]
	
	var file = FileAccess.open(file_path, FileAccess.WRITE)
	if file:
		var aff_headers = ""
		for j in range(GlobalSettings.npc_count):
			aff_headers += ",Aff_%d" % j
		
		file.store_string("sep=,\n")
		file.store_string("NPC_ID,Day,Hour,Minute,DA,5HT,NA,VIT,Hunger,Energy,Social,Safety,Emotion,Drive,Is_Dead,DNA_O,DNA_C,DNA_E,DNA_A,DNA_N,DNA_UAI,DNA_COL,DNA_Sex%s\n" % aff_headers)
		
		var ids = log_buffer.keys()
		ids.sort()
		
		for id in ids:
			for line in log_buffer[id]:
				file.store_string(line)
		
		file.close()
		log_buffer.clear()
		print(">>>> [DATA COLLECTOR]: Gravação do Run ", run_id, " finalizada com sucesso em: ", file_path)
