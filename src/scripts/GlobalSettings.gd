extends Node

# Flags de Controle das 7 Camadas Moduladoras
var enable_Drives: bool = true              # C1: Core Drives
var enable_OCEAN: bool = true               # C2: Big Five Personality
var enable_Hofstede: bool = true            # C3: Cultural Dimensions
var enable_Climate: bool = true             # C4: Ambient Climate
var enable_EnvironmentalStress: bool = true # C5: Physical Stressors
var enable_BiologicalSex: bool = true       # C6: Biological Sex
var enable_SocialAffinity: bool = true      # C7: Pairwise Social

# --- Controle de Lote (Batch Running) ---
var no_render_training: bool = true # Se true, desativa a renderização para voar nos testes
var verbose_logs: bool = false              # false para testes rápidos/headless; true para inspecionar eventos de zona
var enable_batch_ablation: bool = false     # false = calibração heurística (7 camadas ligadas); true = ablação fatorial
var enable_sensitivity_sweep: bool = false   # Ativa a varredura OFAT de +-20% (130 runs)
var batch_run_index: int = 0
var total_batch_runs: int = 30

var training_speed_multiplier: float

# --- Parâmetros da Análise de Sensibilidade (Valores Calibrados Base) ---
var sens_h_decay: float = 0.0028
var sens_e_decay: float = 0.0008
var sens_safe_decay: float = 0.005
var sens_soc_decay: float = 0.008
var sens_alpha_cap: float = 0.15
var sens_aff_decay: float = 0.00018

var Beta_NA: float = 0.5
var Beta_DA: float = 0.5
var Beta_5HT: float = 0.5

var Alpha_NA: float = 0.35
var Alpha_DA: float = 0.25
var Alpha_5HT: float = 0.15

var Gamma_NA: float = 0.35
var Gamma_DA: float = 0.25
var Gamma_5HT: float = 0.15

# --- Tempo Global ---
var is_night: bool = false
var current_day: int = 1
var current_hour: int = 6
var current_minute: int = 0
var total_cycle_time: float = 1200.0

# Configurações de população
var npc_count: int = 12
var npc_data_list: Array = []

# Tamanho da janela
var screen_width: float = 1920.0
var screen_height: float = 1080.0
var world_boundary: Rect2 = Rect2(0, 0, screen_width, screen_height)

# --- Modulador 4: Variáveis de Modulação Climática ---
var ambient_temperature: float = 22.5
var luminosity: float = 1.0
var relative_humidity: float = 0.65
var cloud_cover: float = 0.0          # F_nublado [0.0, 0.8]
var climate_delta: float = 0.0        # δ_clima [-5.0, +12.0]
var rain_humidity: float = 0.0        # U_chuva [0.0, 0.35]
# --- Variáveis de Controle Dinâmico do Clima ---
var weather_timer: float = 0.0
var target_cloud_cover: float = 0.0
var target_rain: float = 0.0
var target_climate_delta: float = 0.0

func _ready() -> void:
	randomize()
	if no_render_training: training_speed_multiplier = 500.0
	else: training_speed_multiplier = 50.0

func log_debug(a1: Variant = "", a2: Variant = "", a3: Variant = "", a4: Variant = "", a5: Variant = "", a6: Variant = "", a7: Variant = "", a8: Variant = "", a9: Variant = "", a10: Variant = "") -> void:
	if verbose_logs:
		print(str(a1) + str(a2) + str(a3) + str(a4) + str(a5) + str(a6) + str(a7) + str(a8) + str(a9) + str(a10))

func _apply_sensitivity_profile() -> void:
	# Restaura os valores calibrados base
	sens_h_decay = 0.0028
	sens_e_decay = 0.0008
	sens_safe_decay = 0.005
	sens_soc_decay = 0.008
	sens_alpha_cap = 0.15
	sens_aff_decay = 0.00018
	
	if not enable_sensitivity_sweep:
		return
	
	# 10 seeds por condição (0..9 = Baseline; 10..19 = h_decay -20%; 20..29 = h_decay +20%, etc.)
	@warning_ignore("integer_division")
	var cond_idx: int = int(batch_run_index / 10)
	match cond_idx:
		0: pass # Baseline (b)
		1: sens_h_decay = 0.0028 * 0.8
		2: sens_h_decay = 0.0028 * 1.2
		3: sens_e_decay = 0.0008 * 0.8
		4: sens_e_decay = 0.0008 * 1.2
		5: sens_safe_decay = 0.005 * 0.8
		6: sens_safe_decay = 0.005 * 1.2
		7: sens_soc_decay = 0.008 * 0.8
		8: sens_soc_decay = 0.008 * 1.2
		9: sens_alpha_cap = 0.15 * 0.8
		10: sens_alpha_cap = 0.15 * 1.2
		11: sens_aff_decay = 0.00018 * 0.8
		12: sens_aff_decay = 0.00018 * 1.2

func generate_population():
	_apply_sensitivity_profile()
	
	npc_data_list.clear()
	is_night = false
	weather_timer = 0.0
	cloud_cover = 0.0
	rain_humidity = 0.0
	climate_delta = 0.0
	target_cloud_cover = 0.0
	target_rain = 0.0
	target_climate_delta = 0.0
	
	for i in range(npc_count):
		# Sorteia o sexo biológico: 50% de chance para cada (1.0 neutro ou 1.1 com maior reatividade)
		var sex_factor = 1.0 if randf() < 0.5 else 1.1
		
		var npc_dna = {
			"id": i,
			# Usar range de 0.01 a 1.0 garante que o DNA nunca seja nulo
			"Mod_Openness": randf_range(0.01, 1.0),
			"Mod_Conscientiousness": randf_range(0.01, 1.0),
			"Mod_Extraversion": randf_range(0.01, 1.0),
			"Mod_Agreeableness": randf_range(0.01, 1.0),
			"Mod_Neuroticism": randf_range(0.01, 1.0),
			"Mod_UAI": randf_range(0.01, 1.0),
			"Mod_COL": randf_range(0.01, 1.0),
			"m_sex": sex_factor, # Fator de modulação por sexo biológico
			"hunger_rate_multiplier": randf_range(0.8, 1.2), # Metabolismo +/- 20%
			"sleep_threshold": randf_range(0.15, 0.50) # Ativo vs Preguiçoso
		}
		
		npc_data_list.append(npc_dna)

func update_dynamic_weather(scaled_delta: float):
	weather_timer += scaled_delta
	
	# A cada 30 segundos reais (ou ajuste conforme a velocidade do seu ciclo), sorteamos novas metas climáticas
	if weather_timer >= 30.0:
		weather_timer = 0.0
		# Sorteia novas condições (ex: nuvens de 0.0 a 0.8)
		target_cloud_cover = randf_range(0.0, 0.8)
		# Se houver muitas nuvens, há chance de chuva (U_chuva entre 0.0 e 0.35)
		target_rain = target_cloud_cover * randf_range(0.0, 0.4) if target_cloud_cover > 0.4 else 0.0
		# Variação térmica diária/sazonal (δ_clima entre -3.0 e +6.0)
		target_climate_delta = randf_range(-3.0, 6.0)
	
	# Interpolação suave (lerp) para evitar mudanças bruscas repentinas no ambiente
	cloud_cover = lerp(cloud_cover, target_cloud_cover, scaled_delta * 0.1)
	rain_humidity = lerp(rain_humidity, target_rain, scaled_delta * 0.1)
	climate_delta = lerp(climate_delta, target_climate_delta, scaled_delta * 0.05)

func update_climate(current_timer: float):
	# t_hora contínuo (de 0.0 a 24.0, iniciando às 06:00)
	var t_hora = fmod(6.0 + (current_timer / total_cycle_time) * 24.0, 24.0)
	
	# 1. Luminosidade L(t) - Semiciclo diurno (06:00 às 18:00)
	if t_hora >= 6.0 and t_hora <= 18.0:
		luminosity = sin((PI * (t_hora - 6.0)) / 12.0) * (1.0 - cloud_cover)
	else:
		luminosity = 0.0
	
	# 2. Temperatura Ambiente Tamb(t) - Oscilação de 24h com inércia térmica
	var T_med = 22.5
	var Delta_T = 5.5
	ambient_temperature = T_med + Delta_T * sin((2.0 * PI * (t_hora - 9.0)) / 24.0) + climate_delta
	
	# 3. Umidade Relativa U(t) - Oposição de fase à temperatura
	var U_med = 0.65
	var Delta_U = 0.20
	relative_humidity = clamp(U_med - Delta_U * sin((2.0 * PI * (t_hora - 9.0)) / 24.0) + rain_humidity, 0.05, 1.00)
