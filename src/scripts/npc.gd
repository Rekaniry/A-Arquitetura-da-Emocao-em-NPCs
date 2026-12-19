extends CharacterBody2D

@onready var barra_id = $UI_Bars/ID_Plutchik
@onready var barra_vitality = $UI_Bars/Bar_Vitality
@onready var barra_NA = $UI_Bars/Bar_NA
@onready var barra_DA = $UI_Bars/Bar_DA
@onready var barra_5HT = $UI_Bars/Bar_5HT
@onready var barra_hunger = $UI_Bars/Bar_Hunger
@onready var barra_energy = $UI_Bars/Bar_Energy
@onready var barra_social = $UI_Bars/Bar_Social
@onready var barra_safety = $UI_Bars/Bar_Safety
@onready var barra_vitality_label = $UI_Bars/Bar_Vitality/Label
@onready var barra_NA_label = $UI_Bars/Bar_NA/Label
@onready var barra_DA_label = $UI_Bars/Bar_DA/Label
@onready var barra_5HT_label = $UI_Bars/Bar_5HT/Label
@onready var barra_hunger_label = $UI_Bars/Bar_Hunger/Label
@onready var barra_energy_label = $UI_Bars/Bar_Energy/Label
@onready var barra_social_label = $UI_Bars/Bar_Social/Label
@onready var barra_safety_label = $UI_Bars/Bar_Safety/Label

# --- Dados do DNA injetados pelo spawner no simulation_world.tscn ---
var dna: Dictionary

# --- Homeostase inicial ---
@onready var current_DA: float = GlobalSettings.Beta_DA
@onready var current_5HT: float = GlobalSettings.Beta_5HT
@onready var current_NA: float = GlobalSettings.Beta_NA

# --- Sistema de drives ---
var needs: Dictionary = {
	"hunger": 0.56, # Necessário para atingir 0.7 às 7:00
	"energy": 1.0,
	"social": 0.0,
	"safety": 1.0
}

var hunger_stimulus: bool = false
var energy_stimulus: bool = false
var social_stimulus: bool = false
var safety_stimulus: bool = false
var hunger_fixo_reducao: float = 0.0
var social_fixo_reducao: float = 0.0
var safety_fixo_reducao: float = 0.0

var starvation_timer: float = 0.0
var exhaustion_timer: float = 0.0
const CRITICAL_THRESHOLD = 720.0 # 12 minutos reais | ~15h de simulação

# Vitalidade e morte (Ajustadas para escala 3000x)
var vitality: float = 1.0
var is_dead: bool = false

# Ciclo de sono
var sleep_target_duration: float = 0.0 # Segundos reais que o NPC planeja dormir
var sleep_decline_cooldown: float = 0.0

# Pesos Biológicos Fixos (Ki)
var k_i: Dictionary = {
	"hunger": 0.1,
	"energy": 0.15,
	"social": 0.05,
	"safety": 0.2
}

# --- Impacto no drive ---
# Inicializado com 0.5 (idle)
var drive_weight_DA: float = 0.0
var drive_weight_NA: float = 0.0
var drive_weight_5HT: float = 0.0

var current_dominant_drive: String = ""
var nearby_npcs_count: int = 0

# --- Interruptores das zonas ativas ---
var active_zones: Array = []

# --- Movimentação ---
var target_zone: Area2D = null
var speed: float
var wander_direction: Vector2 = Vector2.ZERO
@onready var _animated_sprite = $AnimatedSprite2D

# --- Memória espacial ---
var visited_sectors: Dictionary = {} # Guarda IDs dos setores conhecidos
var current_exploration_zone_id: int = -1
const GRID_COLS: int = 5
const GRID_ROWS: int = 4

# Dicionário para armazenar o nível de poluição dinâmico de cada setor (Chave: sector_id, Valor: float [0.0, 1.0])
var sector_pollution_levels: Dictionary = {}
var pollution_update_timer: float = 0.0

# Função genérica e update neurotransmitters alphas
var zone_alpha_NA: float = 0.0
var zone_alpha_5HT: float = 0.0
var zone_alpha_DA: float = 0.0
var conflict_alpha_NA: float = 0.0
var conflict_alpha_5HT: float = 0.0
var conflict_alpha_DA: float = 0.0

var expectation_entry_nts: Vector3 = Vector3(0.5, 0.5, 0.5)
var social_entry_nts: Vector3 = Vector3(0.5, 0.5, 0.5)

var fear_freeze_timer: float = 0.0
var exploration_freeze_timer: float = 0.0

func is_in_fear_freeze() -> bool:
	return fear_freeze_timer > 0.0

func is_in_exploration_freeze() -> bool:
	return exploration_freeze_timer > 0.0

func is_in_any_personal_freeze() -> bool:
	return fear_freeze_timer > 0.0 or exploration_freeze_timer > 0.0

# --- Efeito de stimulus zone no NT ---
var current_effect_duration: float = 10.0
var is_recovering: bool = false

# --- Emoção Plutchik ---
var emotion_plutchik: String = ""

# --- Matriz Pairwise ---
var affinities: Dictionary = {} # Armazena o ID do outro NPC e o valor de A_ij [-1, 1]

func _ready():
	add_to_group("npcs")
	
	speed = 75.0 * GlobalSettings.training_speed_multiplier
	
	if GlobalSettings.no_render_training:
		$UI_Bars.visible = false
		if has_node("AnimatedSprite2D"):
			$AnimatedSprite2D.visible = false
	
	_reset_wander_direction()
	
	$DetectionAreaStimulus.area_entered.connect(_on_area_2d_area_entered)
	$DetectionAreaStimulus.area_exited.connect(_on_area_2d_area_exited)
	$DetectionAreaNPCs.body_entered.connect(_on_detection_area_body_entered)
	$DetectionAreaNPCs.body_exited.connect(_on_detection_area_body_exited)
	
	if dna.is_empty():
		_generate_fallback_dna()
	
	# Inicialização rigorosa da Matriz de Afinidade Pairwise (A_ij) baseada em Big Five e Hofstede
	await get_tree().create_timer(0.6).timeout
	var all_nodes = get_tree().get_nodes_in_group("npcs")
	for other in all_nodes:
		if other != self and other.has_method("get"):
			var other_dna = other.get("dna")
			if other_dna and other_dna.has("Mod_Agreeableness"):
				var base_affinity = 0.0
				var trait_distance = 0.0
				var raw_curve = 0.0
				var hostility_bias = 0.0
				
				# C2 e C3 controlam se a afinidade usa homofilia de traços e coletivismo
				if GlobalSettings.enable_SocialAffinity:
					var diff_agr = abs(dna.Mod_Agreeableness - other_dna.Mod_Agreeableness) if GlobalSettings.enable_OCEAN else 0.0
					var diff_neu = abs(dna.Mod_Neuroticism - other_dna.Mod_Neuroticism) if GlobalSettings.enable_OCEAN else 0.0
					var diff_col = abs(dna.Mod_COL - other_dna.Mod_COL) if GlobalSettings.enable_Hofstede else 0.0
					
					trait_distance = (diff_agr * 0.4) + (diff_neu * 0.3) + (diff_col * 0.3)
					
					# Antigo
					# 1. Parábola intermediária: cruza 0.0 em d ≈ 0.495 (meio-termo exato entre 0.565 e 0.420)
					# raw_curve = 0.92 - (0.85 * trait_distance) - (2.05 * (trait_distance ** 2))
					
					# Novo
					# 1. Parábola intermediária: ...
					raw_curve = 0.76 - (0.95 * trait_distance) - (2.10 * (trait_distance ** 2))
					
					# 2. Atrito disposicional suave quando ambos têm baixa Amabilidade
					if GlobalSettings.enable_OCEAN:
						var avg_agr = (dna.Mod_Agreeableness + other_dna.Mod_Agreeableness) * 0.5
						if avg_agr < 0.45:
							hostility_bias = -(0.45 - avg_agr) * 0.65
					
					base_affinity = (raw_curve + hostility_bias) * 0.5
				
				# Trava dinamicamente dentro dos limites da primeira impressão
				affinities[other_dna.id] = clamp(base_affinity, -0.5, 0.5)
				
				# DEBUG: Audita apenas os pares que nasceram com afinidade negativa (sem duplicar A->B e B->A)
				#if affinities[other_dna.id] < 0.0 and dna.id < other_dna.id:
				#	GlobalSettings.log_debug("[PAR NEGATIVO] NPC %d vs NPC %d | Final: %.3f | dist: %.3f | raw_curve: %.3f | host_bias: %.3f | A: (%.2f, %.2f) | N: (%.2f, %.2f) | COL: (%.2f, %.2f)" % [
				#		dna.id, other_dna.id, affinities[other_dna.id], trait_distance, raw_curve, hostility_bias,
				#		dna.Mod_Agreeableness, other_dna.Mod_Agreeableness,
				#		dna.Mod_Neuroticism, other_dna.Mod_Neuroticism,
				#		dna.Mod_COL, other_dna.Mod_COL
				#	])
	# DEBUG: Mostra a matriz de afinidades deste NPC
	# GlobalSettings.log_debug("NPC ", dna.id, " Afinidades iniciais: ", affinities)

func _physics_process(delta: float):
	if Engine.time_scale == 0.0 or is_dead: return
	
	var scaled_delta = delta * GlobalSettings.training_speed_multiplier
	
	if fear_freeze_timer > 0.0:
		fear_freeze_timer = max(0.0, fear_freeze_timer - scaled_delta)
		if fear_freeze_timer <= 0.0 and active_zones.is_empty():
			_reset_modulators()
			is_recovering = true
	
	if exploration_freeze_timer > 0.0:
		exploration_freeze_timer = max(0.0, exploration_freeze_timer - scaled_delta)
		if exploration_freeze_timer <= 0.0 and active_zones.is_empty():
			_reset_modulators()
			is_recovering = true
	
	if sleep_decline_cooldown > 0.0:
		sleep_decline_cooldown = max(0.0, sleep_decline_cooldown - scaled_delta)
	
	if is_nan(global_position.x) or is_inf(global_position.x) or \
	abs(global_position.x) > 3000 or abs(global_position.y) > 3000:
		_rescue_npc()
		return
	
	# Setup da movimentação e do drive
	_update_behavior_and_drive()
	
	# Movimentação
	_move_towards_target()
	
	# Atualização de Sprite e posição de UI
	_update_sprite_animation()
	_adjust_ui_position()
	
	# Atualização da poluição do setor de forma gradual e contínua
	_update_sector_pollution(scaled_delta, _get_current_sector_id())
	
	# Setup dos fatores moduladores
	_update_areas_modulators()
	
	if GlobalSettings.enable_SocialAffinity and active_zones.is_empty():
		var decay_step = GlobalSettings.sens_aff_decay * scaled_delta
		for other_id in affinities.keys():
			affinities[other_id] = move_toward(affinities[other_id], 0.0, decay_step)
	
	# Aplicar os 4 fatores moduladores em Drive
	_update_needs(scaled_delta)
	
	# Aplicar os 20 (15 + 5) fatores moduladores em NTs
	_update_neurotransmitters(scaled_delta)
	
	# Aplica estresse biológico em caso de colapso de needs
	_check_biological_collapse(scaled_delta)
	
	# Gerenciamento de vida e morte
	_update_vitality(scaled_delta)
	
	# Atualização de valores de UI
	_update_ui()
	
	# Roda de emoções de Plutchik
	_update_plutchik_emotion()

# _ready: Inicializar direção aleatoriamente
func _reset_wander_direction():
	wander_direction = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()

# _ready: Caso NPC seja criado sem DNA cria-se um padrão neutro
func _generate_fallback_dna():
	dna = { "Mod_Openness": 0.5, 
			"Mod_Conscientiousness": 0.5, 
			"Mod_Extraversion": 0.5, 
			"Mod_Agreeableness": 0.5, 
			"Mod_Neuroticism": 0.5, 
			"Mod_UAI": 0.5, 
			"Mod_COL": 0.5, 
			"m_sex": 1.0 
	}

# _physics_process: # NPC lançado para o infinito por conta de bug de colisão em time scale muito alto
func _rescue_npc():
	# Reposiciona na mesma área do spawn inicial
	global_position = Vector2(randf_range(100, 1800), randf_range(100, 900))
	
	# Precisa zerar a velocidade para o motor de física não tentar corrigir a posição nova com a força acumulada
	if self is CharacterBody2D: velocity = Vector2.ZERO
	
	GlobalSettings.log_debug("Correção Física: NPC ", name, " resgatado do vazio e reposicionado.")

# _physics_process: Controlar movimentação do NPC de acordo com o drive crítico
# e aplicar os pesos de drive de acordo com esse drive crítico
func _update_behavior_and_drive():
	if is_dead: return
	
	# C1: Se Drives estiver desativado, o NPC fica em idle e não busca zonas por necessidade
	if not GlobalSettings.enable_Drives:
		current_dominant_drive = "idle"
		_apply_drive_weights("idle")
		target_zone = null
		return
	
	var prioritized_drives = _get_prioritized_critical_drives()
	var top_drive = "idle"
	if not prioritized_drives.is_empty(): top_drive = prioritized_drives[0].type
	
	current_dominant_drive = top_drive
	_apply_drive_weights(current_dominant_drive)
	
	# Abandona a zona caso ela tenha sido destruída ou lotado enquanto o NPC caminhava até ela
	if target_zone != null:
		if not is_instance_valid(target_zone) or target_zone.current_occupants.size() >= target_zone.max_occupants:
			target_zone = null
	
	# Se ainda possui um alvo válido a caminho ou já está consumindo/saciando um drive, encerra a busca
	if target_zone != null or _is_any_drive_active(): return
	
	# Se estiver sem alvo (ou se o alvo anterior lotou), busca a melhor zona disponível com vagas livres
	if top_drive != "idle":
		var zones = get_tree().get_nodes_in_group("stimulus_zones")
		for drive in prioritized_drives:
			var best_zone = _find_best_zone_for_drive(zones, drive.type)
			if best_zone:
				target_zone = best_zone
				return

# _update_behavior_and_drive: Pesos diferentes para um mesmo drive
func _apply_drive_weights(dominant_type: String):
	# C1: Se Drives estiver desativado, nenhum peso de drive é injetado
	if not GlobalSettings.enable_Drives or dominant_type == "idle":
		drive_weight_DA = 0.0
		drive_weight_NA = 0.0
		drive_weight_5HT = 0.0
		return
	
	var val = needs[dominant_type]
	var intensity: float = 0.0
	
	# intensity mapeia o quanto o NPC ultrapassou o threshold crítico.
	# Se ele acabou de entrar na zona crítica, intensity = 0 (usa pesos base).
	# Se ele atingiu o limite extremo da necessidade, intensity = 1 (pesos máximos).
	match dominant_type:
		"hunger": intensity = remap(val, 0.7, 1.0, 0.0, 1.0)
		"social": intensity = remap(val, 0.6, 1.0, 0.0, 1.0)
		"energy": intensity = remap(val, dna.sleep_threshold, 0.0, 0.0, 1.0)
		"safety": intensity = remap(val, 0.4, 0.0, 0.0, 1.0)
	
	intensity = clamp(intensity, 0.0, 1.0)
	
	# Tabela 4 do artigo Drive Base:
	# Dominant neurotransmitters associated with each NPC state.
	# 1.0 ou -1.0 representam influência total do drive no canal químico.
	# Valores intermediários (0.1 a 0.5) representam efeitos colaterais biológicos.
	match dominant_type:
		"hunger": # SeekFood -> Foco em Dopamina
			# DA: Sobe de 0.5 até 1.0 (Busca desesperada)
			drive_weight_DA = lerp(0.5, 1.0, intensity) # Prioridade máxima: incentivar o comportamento de busca.
			drive_weight_NA = lerp(0.05, 0.25, intensity) # Noradrenalina baixa: apenas um estado de alerta para encontrar comida.
			drive_weight_5HT = lerp(-0.08, -0.35, intensity) # Serotonina negativa: a fome gera um leve déficit de bem-estar/irritação.
		"safety": # TakeCover -> Foco em Noradrenalina
			# NA: Sobe de 0.5 até 1.0 (Terror/Pânico)
			drive_weight_DA = lerp(-0.3, -0.8, intensity) # Dopamina cai: em perigo, o cérebro inibe o sistema de busca por prazer/recompensa.
			drive_weight_NA = lerp(0.5, 1.0, intensity) # Prioridade máxima: alerta total e resposta ao medo/ameaça.
			drive_weight_5HT = lerp(-0.45, -0.85, intensity) # Serotonina cai: a insegurança é o oposto do bem-estar e da calma.
		"energy": # Sleep -> Privação de Sono / Exaustão Física
			drive_weight_DA = lerp(-0.35, -0.80, intensity) # DA cai: simula a letargia psicomotora e falta de ânimo típica da exaustão extrema.
			drive_weight_NA = lerp(0.10, 0.45, intensity) # NA sobe: estresse biológico por exaustão, taquicardia compensatória e irritabilidade física.
			drive_weight_5HT = lerp(-0.15, -0.50, intensity) # 5HT cai: a privação de sono crônica esgota o bem-estar e compromete a regulação do humor.
		"social": # Socialize -> Privação Social / Solidão
			drive_weight_DA = lerp(0.35, 0.80, intensity) # DA sobe: motivação apetitiva e impulso dopaminérgico para buscar contato e interação.
			drive_weight_NA = lerp(0.10, 0.35, intensity) # NA sobe: a solidão forçada e o isolamento prolongado geram ansiedade e estresse basal.
			drive_weight_5HT = lerp(-0.20, -0.65, intensity) # 5HT cai: a falta de pertencimento corrói a estabilidade emocional e a calma.
			if intensity > 0.90: # Inversão severa se a carência for extrema:
				drive_weight_5HT = -0.80 # Desamparo aprendido e anedonia profunda pelo isolamento total

# _update_behavior_and_drive: Verifica se o NPC está atualmente saciando algo
func _is_any_drive_active() -> bool:
	return hunger_stimulus or energy_stimulus or social_stimulus or safety_stimulus

# _update_behavior_and_drive: Retorna lista de drives críticos ordenados
func _get_prioritized_critical_drives() -> Array:
	var criticals = []
	for need in needs.keys():
		var val = needs[need]
		var is_critical = false
		
		# Inversão para drives que crescem para baixo (Segurança e Energia)
		var hull_need_val = val
		if (need == "safety") or (need == "energy"):
			hull_need_val = 1.0 - val
		
		# Thresholds da Tabela 3
		match need:
			"hunger": is_critical = (val > 0.7)
			"social": is_critical = (val > 0.6)
			"energy": is_critical = (val < dna.sleep_threshold)
			"safety": is_critical = (val < 0.4)
			
		if is_critical:
			# Cálculo de Hull: Drive = Ki + Necessidade
			var drive_val = k_i[need] + hull_need_val
			criticals.append({"type": need, "value": drive_val})
	
	criticals.sort_custom(func(a, b): return a.value > b.value)
	return criticals

# _update_behavior_and_drive: Busca a zona mais próxima que tenha vaga
func _find_best_zone_for_drive(zones_list: Array, drive_type: String) -> Area2D:
	var min_dist = INF
	var selected_zone = null
	
	for zone in zones_list:
		if _zone_matches_specific_drive(zone, drive_type):
			if zone.current_occupants.size() < zone.max_occupants:
				var dist = global_position.distance_to(zone.global_position)
				if dist < min_dist:
					min_dist = dist
					selected_zone = zone
	return selected_zone

# _find_best_zone_for_drive: Se zona chamada corresponde ao que o NPC precisa
func _zone_matches_specific_drive(zone: Area2D, drive_type: String) -> bool:
	if not is_instance_valid(zone): return false
	match drive_type:
		"hunger": return zone.is_food_source
		"energy": return zone.is_rest_zone
		"social": return zone.is_social_hub
		"safety": return zone.is_safe_haven
	return false

# _physics_process: Mover NPC até o target de need mais próximo encontrado
func _move_towards_target():
	if is_in_any_personal_freeze():
		velocity = Vector2.ZERO
		return
	
	var sensor_pos = $DetectionAreaStimulus/CollisionShape2D.global_position
	
	var combined_direction = Vector2.ZERO
	var is_physically_occupied = false
	
	# Se tem alguma área de zona detectada vai tentar se aproximar do centro e
	# se não conseguir estressa o NPC e esquece a área
	for zone in active_zones:
		if not is_instance_valid(zone): continue
		
		if zone.current_occupants.has(self):
			is_physically_occupied = true
			var dist_to_center = sensor_pos.distance_to(zone.global_position)
			
			# Se ainda não está no centro exato, contribui para o vetor de atração
			if dist_to_center > 5: # Margem pequena para evitar trepidação
				combined_direction += sensor_pos.direction_to(zone.global_position)
		else:
			active_zones.erase(zone)
	
	# Se não esqueceu a área então vai se aproximar do centro de forma mais lenta e
	# se encostar em outro NPC para de andar
	if is_physically_occupied:
		if combined_direction.length() > 0.1:
			velocity = combined_direction.normalized() * (speed * 0.5)
			
			# Se colidir com outro NPC no caminho do centro, ele para.
			var collided_1 = move_and_slide()
			if collided_1:
				var collision = get_last_slide_collision()
				if collision.get_collider().is_in_group("npcs"):
					velocity = Vector2.ZERO
		else:
			velocity = Vector2.ZERO
		
		return
	
	if target_zone: # Se não estiver em zonas segue o drive
		if not is_instance_valid(target_zone):
			target_zone = null
			return
		
		var dist = sensor_pos.distance_to(target_zone.global_position)
		
		if dist < 10:
			velocity = Vector2.ZERO
		else: # Encontrou a zona e vai andar até ela
			speed = 75.0 * GlobalSettings.training_speed_multiplier
			velocity = sensor_pos.direction_to(target_zone.global_position) * speed
			
			if velocity.is_finite() and not velocity.is_zero_approx():
				move_and_slide()
				_handle_collision_avoidance()
	else: # Wander
		_check_world_boundaries()
		speed = 75.0 * GlobalSettings.training_speed_multiplier
		velocity = wander_direction * speed
		
		if randf() < 0.004: # Chance de mudar de direção aleatoriamente
			_reset_wander_direction()
		
		if velocity.is_finite() and not velocity.is_zero_approx():
			move_and_slide()
			_handle_collision_avoidance()

# Cálculo integrado da propensão de fuga/conflito baseada em risco relacional + traços disposicionais
func _calculate_conflict_flight_propensity(other_npc: CharacterBody2D) -> float:
	var O   = dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C   = dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5

	# Gatilho Primário: Risco relacional apenas se houver desafeto (A_ij < 0)
	var relational_risk = 0.0
	if other_npc and "dna" in other_npc and affinities.has(other_npc.dna.id):
		var aff = affinities[other_npc.dna.id]
		if aff < 0.0:
			relational_risk = -aff # Ex: se -0.6, o risco gerado é +0.6

	# Filtro Secundário: Score disposicional (Aceleradores somam, Inibidores subtraem)
	var dispositional_score = (N * 0.35) + (UAI * 0.25) - (A * 0.30) - (E * 0.20) - (C * 0.15) - (COL * 0.15) - (O * 0.10)
	
	var final_score = (relational_risk + dispositional_score) * 100.0
	return clamp(final_score, 5.0, 95.0)

# Atualiza a afinidade direcional A_ij deste NPC em relação a other_npc
func update_pairwise_affinity(other_npc: CharacterBody2D, delta_aff: float, context_tag: String = "") -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	if abs(delta_aff) < 0.0001: return
	
	var other_id = other_npc.dna.id
	var old_aff = affinities.get(other_id, 0.0)
	var boundary_damping = 1.0 - ((abs(old_aff) ** 1.35) * 0.88)
	var effective_delta = delta_aff * boundary_damping
	var new_aff = clamp(old_aff + effective_delta, -1.0, 1.0)
	affinities[other_id] = new_aff
	
	GlobalSettings.log_debug("[PAIRWISE %s] NPC %d -> NPC %d | A_ij: %.3f -> %.3f (%+.3f)" % [
		context_tag, dna.id, other_id, old_aff, new_aff, (new_aff - old_aff)
	])

# Modulação Pairwise Assimétrica da Zona 0: NUTRITION (Dunbar, 2017; Fiske, 1992; Ortony et al., 1988)
func apply_nutrition_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, ref_hunger: float = -1.0, share_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var h_val = ref_hunger if ref_hunger >= 0.0 else needs.get("hunger", 0.5)
	var hunger_urgency = clamp((h_val - 0.50) / 0.50, 0.0, 1.0)
	var delta_aff = 0.0
	
	match outcome:
		"SHARED_DIRECT":
			# 1.2 Partilha Direta: comensalidade fortalece vínculo; fome severa gera leve atrito apenas em baixa A/COL
			var prosocial_bonus = ((A - 0.5) * 0.045) + ((COL - 0.5) * 0.040) + ((E - 0.5) * 0.020)
			var scarcity_friction = hunger_urgency * (1.0 - A) * (1.0 - COL) * 0.045
			delta_aff = clamp((0.055 + prosocial_bonus - scarcity_friction) * share_weight, 0.015, 0.110)
			update_pairwise_affinity(other_npc, delta_aff, "1.2 PARTILHA")
			
		"SHARED_RECONCILED":
			# 1.3 -> 1.2 Reconciliação após Freeze: superar impasse inicial eleva confiança, freada por N/UAI
			var repair_mod = ((A - 0.5) * 0.050) + ((COL - 0.5) * 0.045) - ((N - 0.5) * 0.030) - ((UAI - 0.5) * 0.025)
			delta_aff = clamp((0.085 + repair_mod) * share_weight, 0.030, 0.145)
			update_pairwise_affinity(other_npc, delta_aff, "1.2 RECONCILIAÇÃO")
			
		"CONFLICT_LOSER":
			# 1.3 Perdedor expulso da comida: forte obstrução de meta (OCC) modulada por N, UAI, fome e perdão (A)
			var hurt_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (hunger_urgency * 0.30) - (A * 0.30), 0.55, 1.55)
			delta_aff = clamp(-0.095 * hurt_mult, -0.160, -0.045)
			update_pairwise_affinity(other_npc, delta_aff, "1.3 EXPULSO")
			
		"CONFLICT_WINNER":
			# 1.3 Vencedor manteve a comida, mas enfrentou 4s de atrito territorial
			var tension_mult = clamp(0.70 + (N * 0.35) + (UAI * 0.25) - (A * 0.25), 0.50, 1.45)
			delta_aff = clamp(-0.045 * tension_mult, -0.090, -0.020)
			update_pairwise_affinity(other_npc, delta_aff, "1.3 VENCEDOR")
			
		"FLIGHT_ENTRY":
			# 1.4 NPC 2 recuou antes de entrar (unilateral: NPC 1 não sofre alteração)
			var fear_mult = clamp(0.70 + (N * 0.35) + (UAI * 0.25) + (hunger_urgency * 0.25) - (A * 0.20), 0.50, 1.45)
			delta_aff = clamp(-0.065 * fear_mult, -0.120, -0.030)
			update_pairwise_affinity(other_npc, delta_aff, "1.4 FUGA ENTRADA")
			
		"FLIGHT_EXPELLED":
			# 1.4 NPC 1 abandonou a comida com a chegada de NPC 2 (unilateral: NPC 2 não sofre alteração)
			var loss_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (hunger_urgency * 0.35) - (A * 0.25), 0.55, 1.55)
			delta_aff = clamp(-0.085 * loss_mult, -0.150, -0.040)
			update_pairwise_affinity(other_npc, delta_aff, "1.4 FUGA EXPULSÃO")

# Modulação Pairwise Assimétrica da Zona 1: SAFETY_HAVEN (Porges, 2007; Mikulincer & Shaver, 2007)
func apply_safety_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, ref_safety: float = -1.0, co_presence_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var s_val = ref_safety if ref_safety >= 0.0 else needs.get("safety", 1.0)
	var safety_urgency = clamp((0.60 - s_val) / 0.60, 0.0, 1.0)
	var delta_aff = 0.0
	
	match outcome:
		"PEACEFUL_SHELTER":
			# 2.1 Co-presença pacífica no refúgio: A, COL e alívio de insegurança fortalecem confiança; N e UAI freiam
			var trust_gain = 0.060 + ((A - 0.5) * 0.045) + ((COL - 0.5) * 0.040) + ((E - 0.5) * 0.015) + (safety_urgency * 0.025) - ((N - 0.5) * 0.025) - ((UAI - 0.5) * 0.020)
			delta_aff = clamp(trust_gain * co_presence_weight, 0.020, 0.115)
			update_pairwise_affinity(other_npc, delta_aff, "2.1 REFÚGIO PACÍFICO")
			
		"STARING_FORCED_OUT":
			# 2.2 Encaramento: NPC cedeu e perdeu o abrigo seguro (forte queda de confiança)
			var hurt_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (safety_urgency * 0.30) - (A * 0.25), 0.55, 1.55)
			delta_aff = clamp(-0.090 * hurt_mult, -0.155, -0.050)
			update_pairwise_affinity(other_npc, delta_aff, "2.2 EXPULSO REFÚGIO")
			
		"STARING_STAYED":
			# 2.2 Encaramento: NPC permaneceu no refúgio, mas teve a paz perturbada pela intrusão hostil
			var tension_mult = clamp(0.70 + (N * 0.35) + (UAI * 0.25) - (A * 0.25), 0.50, 1.45)
			delta_aff = clamp(-0.045 * tension_mult, -0.095, -0.025)
			update_pairwise_affinity(other_npc, delta_aff, "2.2 INTRUSÃO REFÚGIO")
			
		"STARING_MUTUAL_COLLAPSE":
			# 2.2 Tensão insustentável: ambos abandonaram o refúgio e a zona encerrou
			var collapse_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (safety_urgency * 0.20) - (A * 0.25), 0.55, 1.50)
			delta_aff = clamp(-0.075 * collapse_mult, -0.130, -0.045)
			update_pairwise_affinity(other_npc, delta_aff, "2.2 COLAPSO REFÚGIO")

# Modulação Pairwise Assimétrica da Zona 2: FEAR_ALARM (Schachter, 1959; Rofé, 1984; Taylor et al., 2000; Hatfield et al., 1994)
func apply_fear_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, co_presence_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var current_aff = affinities.get(other_npc.dna.id, 0.0)
	var delta_aff = 0.0
	
	match outcome:
		"FEAR_ENDURED_ALLY":
			# 3.1 Sobreviveram juntos ao alarme com aliado (Schachter, 1959; Taylor et al., 2000)
			var solidarity = 0.050 + ((A - 0.5) * 0.035) + ((COL - 0.5) * 0.035) + ((E - 0.5) * 0.015) + ((N - 0.5) * 0.020) - ((UAI - 0.5) * 0.015)
			delta_aff = clamp(solidarity * co_presence_weight, 0.020, 0.095)
			update_pairwise_affinity(other_npc, delta_aff, "3.1 MEDO COMPARTILHADO (ALIADO)")
			
		"FEAR_ENDURED_RIVAL":
			# 3.1 Presença de rival agravou o medo em +30% durante o alarme (Rofé, 1984; Cacioppo & Hawkley, 2009)
			var threat_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) - (A * 0.25), 0.55, 1.50)
			delta_aff = clamp(-0.055 * threat_mult * co_presence_weight, -0.095, -0.020)
			update_pairwise_affinity(other_npc, delta_aff, "3.1 MEDO AGRAVADO (RIVAL)")
			
		"PANIC_SOURCE":
			# 3.3 Agente sofreu surto de pânico na presença de parceiro (Heinrichs et al., 2003; Lazarus & Folkman, 1984)
			if current_aff >= 0.0:
				var buffer_gain = 0.025 + ((A - 0.5) * 0.025) + ((COL - 0.5) * 0.020) + ((N - 0.5) * 0.015)
				delta_aff = clamp(buffer_gain, 0.010, 0.050)
				update_pairwise_affinity(other_npc, delta_aff, "3.3 SURTO (AMPARADO)")
			else:
				var vuln_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) - (A * 0.20), 0.55, 1.45)
				delta_aff = clamp(-0.035 * vuln_mult, -0.070, -0.015)
				update_pairwise_affinity(other_npc, delta_aff, "3.3 SURTO (VULNERÁVEL)")
				
		"CONTAGION_RECEIVER":
			# 3.3 Observador captou o pânico do outro: A/COL empatizam; N/UAI/baixa A aversam o descontrole (Rofé, 1984)
			var appraisal = ((A - 0.5) * 0.055) + ((COL - 0.5) * 0.035) - ((N - 0.5) * 0.050) - ((UAI - 0.5) * 0.040)
			delta_aff = clamp(appraisal, -0.065, 0.060)
			update_pairwise_affinity(other_npc, delta_aff, "3.3 CONTÁGIO RECEBIDO")

# Modulação Pairwise Assimétrica da Zona 3: EXPLORATION (Boothby et al., 2014; DeYoung, 2013; Hatfield et al., 1994)
func apply_exploration_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, is_novel: bool = true, co_presence_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	
	var O   = dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var current_aff = affinities.get(other_npc.dna.id, 0.0)
	var novelty_mult = 1.0 if is_novel else 0.65
	var delta_aff = 0.0
	
	match outcome:
		"EXPLORATION_COOP_ALLY":
			# 4.1 Co-exploração com aliado: O, E, A e COL amplificam descoberta conjunta; UAI/N freiam
			var bond = 0.050 + ((O - 0.5) * 0.035) + ((E - 0.5) * 0.025) + ((A - 0.5) * 0.025) + ((COL - 0.5) * 0.025) - ((UAI - 0.5) * 0.020) - ((N - 0.5) * 0.015)
			delta_aff = clamp(bond * novelty_mult * co_presence_weight, 0.020, 0.095)
			update_pairwise_affinity(other_npc, delta_aff, "4.1 CO-EXPLORAÇÃO (ALIADO)")
			
		"EXPLORATION_COOP_RIVAL":
			# 4.1 Co-exploração com rival: vigilância mútua reduz entrega exploratória
			var friction_mult = clamp(0.75 + (UAI * 0.35) + (N * 0.30) - (A * 0.25) - (O * 0.15), 0.55, 1.50)
			delta_aff = clamp(-0.045 * friction_mult * co_presence_weight, -0.075, -0.015)
			update_pairwise_affinity(other_npc, delta_aff, "4.1 CO-EXPLORAÇÃO (RIVAL)")
			
		"EUREKA_DISCOVERER":
			# 4.3 Agente vivenciou Eureka/Amazement na presença de parceiro (Boothby et al., 2014)
			if current_aff >= 0.0:
				var share_joy = 0.035 + ((O - 0.5) * 0.025) + ((E - 0.5) * 0.020) + ((A - 0.5) * 0.020) + ((COL - 0.5) * 0.015)
				delta_aff = clamp(share_joy * novelty_mult, 0.020, 0.065)
				update_pairwise_affinity(other_npc, delta_aff, "4.3 EUREKA COMPARTILHADA")
			else:
				var guarded = -0.015 + ((A - 0.5) * 0.025) + ((O - 0.5) * 0.020) - ((UAI - 0.5) * 0.025) - ((N - 0.5) * 0.020)
				delta_aff = clamp(guarded, -0.035, 0.010)
				update_pairwise_affinity(other_npc, delta_aff, "4.3 EUREKA (RIVAL)")
				
		"EUREKA_CONTAGION_RECEIVER":
			# 4.3 Observador absorveu entusiasmo da descoberta alheia (Hatfield et al., 1994)
			if current_aff >= 0.0:
				var vicarious = 0.035 + ((O - 0.5) * 0.030) + ((A - 0.5) * 0.025) + ((COL - 0.5) * 0.020) - ((UAI - 0.5) * 0.015)
				delta_aff = clamp(vicarious * novelty_mult, 0.015, 0.065)
				update_pairwise_affinity(other_npc, delta_aff, "4.3 CONTÁGIO EUREKA")
			else:
				var appraisal = ((O - 0.5) * 0.030) + ((A - 0.5) * 0.025) - ((N - 0.5) * 0.025) - ((UAI - 0.5) * 0.020)
				delta_aff = clamp(appraisal, -0.020, 0.025)
				update_pairwise_affinity(other_npc, delta_aff, "4.3 CONTÁGIO EUREKA (RIVAL)")
				
		"NEOPHOBIC_OVERLOAD_SOURCE":
			# 4.3 Agente sofreu sobrecarga cognitiva diante do desconhecido (Cohen & Wills, 1985)
			if current_aff >= 0.0:
				var support = 0.022 + ((A - 0.5) * 0.020) + ((COL - 0.5) * 0.020) + ((N - 0.5) * 0.015)
				delta_aff = clamp(support, 0.010, 0.045)
				update_pairwise_affinity(other_npc, delta_aff, "4.3 SOBRECARGA (AMPARADO)")
			else:
				var stress_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) - (A * 0.20), 0.55, 1.45)
				delta_aff = clamp(-0.030 * stress_mult, -0.060, -0.015)
				update_pairwise_affinity(other_npc, delta_aff, "4.3 SOBRECARGA (RIVAL)")
				
		"NEOPHOBIC_CONTAGION_RECEIVER":
			# 4.3 Observador captou o sobressalto neofóbico do parceiro
			var reaction = ((A - 0.5) * 0.045) + ((O - 0.5) * 0.025) + ((COL - 0.5) * 0.025) - ((N - 0.5) * 0.045) - ((UAI - 0.5) * 0.040)
			delta_aff = clamp(reaction, -0.055, 0.045)
			update_pairwise_affinity(other_npc, delta_aff, "4.3 CONTÁGIO NEOFÓBICO")

# Modulação Pairwise Assimétrica da Zona 4: DEPRIVATION (Cohen & Wills, 1985; Nolen-Hoeksema et al., 2008; Cacioppo & Hawkley, 2009)
func apply_deprivation_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, co_presence_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var current_aff = affinities.get(other_npc.dna.id, 0.0)
	var delta_aff = 0.0
	
	match outcome:
		"DEPRIVATION_SHARED_ALLY":
			# 5.1 Consolo mútuo e suporte social na escassez (Cohen & Wills, 1985; Triandis, 1995)
			var consolation = 0.050 + ((A - 0.5) * 0.035) + ((COL - 0.5) * 0.035) + ((N - 0.5) * 0.020) + ((E - 0.5) * 0.010) - ((UAI - 0.5) * 0.015)
			delta_aff = clamp(consolation * co_presence_weight, 0.020, 0.095)
			update_pairwise_affinity(other_npc, delta_aff, "5.1 CONSOLO (ALIADO)")
			
		"DEPRIVATION_SHARED_RIVAL":
			# 5.1 Rejeição social e desamparo agravado com desafeto (Cacioppo & Hawkley, 2009)
			var rejection_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (COL * 0.15) - (A * 0.25), 0.55, 1.50)
			delta_aff = clamp(-0.055 * rejection_mult * co_presence_weight, -0.095, -0.020)
			update_pairwise_affinity(other_npc, delta_aff, "5.1 DESAMPARO (RIVAL)")
			
		"RUMINATION_SELF":
			# 5.2 Agente estendeu a zona por ruminação em Grief diante de parceiro (Nolen-Hoeksema et al., 2008)
			if current_aff >= 0.0:
				var patience_gain = 0.028 + ((A - 0.5) * 0.020) + ((COL - 0.5) * 0.020) + ((N - 0.5) * 0.015)
				delta_aff = clamp(patience_gain, 0.015, 0.045)
				update_pairwise_affinity(other_npc, delta_aff, "5.2 RUMINAÇÃO (ACOLHIDO)")
			else:
				var shame_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) - (A * 0.20), 0.55, 1.45)
				delta_aff = clamp(-0.030 * shame_mult, -0.050, -0.015)
				update_pairwise_affinity(other_npc, delta_aff, "5.2 RUMINAÇÃO (REJEITADO)")
				
		"RUMINATION_COMPANION":
			# 5.2 Acompanhante retido na zona pelo luto prolongado do outro: compaixão vs. desgaste (Nolen-Hoeksema et al., 2008)
			var burden_eval = ((A - 0.5) * 0.050) + ((COL - 0.5) * 0.035) - ((N - 0.5) * 0.055) - ((UAI - 0.5) * 0.035)
			delta_aff = clamp(burden_eval, -0.055, 0.040)
			update_pairwise_affinity(other_npc, delta_aff, "5.2 ACOMPANHANTE RUMINAÇÃO")
			
		"COLLAPSE_SOURCE_ALLY":
			# 5.3 Desabamento afetivo amparado por aliado (Heinrichs et al., 2003)
			var support_gain = 0.030 + ((A - 0.5) * 0.025) + ((COL - 0.5) * 0.020) + ((N - 0.5) * 0.015)
			delta_aff = clamp(support_gain, 0.015, 0.050)
			update_pairwise_affinity(other_npc, delta_aff, "5.3 DESABAMENTO (AMPARADO)")
			
		"EMPATHIC_CONTAGION_RECEIVER":
			# 5.3 Aliado absorveu dor empática (Hatfield et al., 1994; Graziano et al., 1996)
			var empathy_eval = 0.020 + ((A - 0.5) * 0.045) + ((COL - 0.5) * 0.030) - ((N - 0.5) * 0.040) - ((UAI - 0.5) * 0.025)
			delta_aff = clamp(empathy_eval, -0.025, 0.055)
			update_pairwise_affinity(other_npc, delta_aff, "5.3 CONTÁGIO EMPÁTICO")
			
		"COLLAPSE_SOURCE_RIVAL":
			# 5.3 Desabamento afetivo diante de rival acentua percepção de rejeição (Slavich & Irwin, 2014)
			var hurt_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (COL * 0.15) - (A * 0.20), 0.55, 1.45)
			delta_aff = clamp(-0.035 * hurt_mult, -0.060, -0.015)
			update_pairwise_affinity(other_npc, delta_aff, "5.3 DESABAMENTO (RIVAL)")
			
		"RIVAL_WITNESSED_COLLAPSE":
			# 5.3 Rival observou o baque do desafeto sem empatia
			var disdain_mult = clamp(0.70 + (N * 0.25) - (A * 0.35), 0.40, 1.35)
			delta_aff = clamp(-0.015 * disdain_mult, -0.030, -0.005)
			update_pairwise_affinity(other_npc, delta_aff, "5.3 DESDÉM (RIVAL)")

# Modulação Pairwise Assimétrica da Zona 5: REPULSION (Rozin et al., 2008; Tybur et al., 2013; Schaller & Park, 2011)
func apply_repulsion_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, local_pollution: float = 0.3, interpersonal_disgust: float = 0.0, co_presence_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C   = dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var O   = dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var current_aff = affinities.get(other_npc.dna.id, 0.0)
	var delta_aff = 0.0
	
	match outcome:
		"REPULSION_ENDURED_HARMONY":
			# 6.1 Suportaram juntos ambiente desagradável sem atrito interpessoal (Cohen & Wills, 1985)
			var camaraderie = 0.040 + ((A - 0.5) * 0.025) + ((COL - 0.5) * 0.025) + ((O - 0.5) * 0.015) - (local_pollution * ((N + UAI) * 0.015))
			delta_aff = clamp(camaraderie * co_presence_weight, 0.015, 0.065)
			update_pairwise_affinity(other_npc, delta_aff, "6.1 REPULSA COMPARTILHADA (HARMONIA)")
			
		"REPULSION_ENDURED_FRICTION":
			# 6.1 Co-presença com incompatibilidade/ranço em ambiente aversivo (Rozin et al., 2008; Montoya & Horton, 2013)
			var friction_mult = clamp(0.75 + (N * 0.30) + (C * 0.25) + (UAI * 0.25) + (interpersonal_disgust * 0.60) - (A * 0.25) - (O * 0.15), 0.55, 1.55)
			delta_aff = clamp(-0.050 * friction_mult * co_presence_weight, -0.085, -0.020)
			update_pairwise_affinity(other_npc, delta_aff, "6.1 RANÇO PROLONGADO")
			
		"DISGUST_INTERPERSONAL_SOURCE":
			# 6.2 Surto de nojo atribuído diretamente ao parceiro (Tybur et al., 2013; Ortony et al., 1988)
			var disgust_mult = clamp(0.75 + (N * 0.35) + (C * 0.25) + (UAI * 0.25) + (interpersonal_disgust * 0.50) - (A * 0.25) - (O * 0.20), 0.55, 1.60)
			delta_aff = clamp(-0.065 * disgust_mult, -0.110, -0.035)
			update_pairwise_affinity(other_npc, delta_aff, "6.2 SURTO RANÇO (FONTE)")
			
		"DISGUST_INTERPERSONAL_TARGET":
			# 6.2 Parceiro percebeu a repulsa/rejeição dirigida a ele (Triandis, 1995)
			var hurt_mult = clamp(0.70 + (N * 0.35) + (UAI * 0.20) + (COL * 0.20) - (A * 0.25), 0.50, 1.50)
			delta_aff = clamp(-0.040 * hurt_mult, -0.065, -0.015)
			update_pairwise_affinity(other_npc, delta_aff, "6.2 SURTO RANÇO (ALVO)")
			
		"DISGUST_TOXIC_SOURCE":
			# 6.2 Surto causado pela poluição do setor na presença de parceiro (Schaller & Park, 2011)
			if current_aff >= 0.0:
				var relief = 0.018 + ((A - 0.5) * 0.015) + ((COL - 0.5) * 0.015) - ((UAI - 0.5) * 0.010)
				delta_aff = clamp(relief, 0.005, 0.030)
				update_pairwise_affinity(other_npc, delta_aff, "6.2 CONTATO TÓXICO (AMPARADO)")
			else:
				var spillover_mult = clamp(0.75 + (N * 0.30) + (UAI * 0.25) - (A * 0.20), 0.55, 1.45)
				delta_aff = clamp(-0.032 * spillover_mult, -0.055, -0.015)
				update_pairwise_affinity(other_npc, delta_aff, "6.2 CONTATO TÓXICO (RIVAL)")
				
		"DISGUST_TOXIC_WITNESS":
			# 6.2 Observador presenciou surto tóxico ambiental do parceiro
			if current_aff >= 0.0:
				var reaction = ((A - 0.5) * 0.030) + ((O - 0.5) * 0.020) - ((N - 0.5) * 0.025) - ((UAI - 0.5) * 0.025)
				delta_aff = clamp(reaction, -0.015, 0.025)
				update_pairwise_affinity(other_npc, delta_aff, "6.2 TESTEMUNHA TÓXICO (ALIADO)")
			else:
				var avoid_mult = clamp(0.70 + (N * 0.30) + (UAI * 0.25) - (A * 0.20), 0.50, 1.40)
				delta_aff = clamp(-0.024 * avoid_mult, -0.040, -0.010)
				update_pairwise_affinity(other_npc, delta_aff, "6.2 TESTEMUNHA TÓXICO (RIVAL)")

# Modulação Pairwise Assimétrica da Zona 6: OBSTACLE (Berkowitz, 1989; Ortony et al., 1988; Carver & Harmon-Jones, 2009)
func apply_obstacle_pairwise_outcome(other_npc: CharacterBody2D, outcome: String, co_presence_weight: float = 1.0) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	
	var C   = dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var delta_aff = 0.0
	
	match outcome:
		"SOLVED_WITH_ALLY":
			# 7.2 Superou o obstáculo com ajuda de aliado: gratidão e cooperação (Thibaut & Kelley, 1959)
			var gratitude = 0.045 + ((A - 0.5) * 0.030) + ((COL - 0.5) * 0.030) + ((C - 0.5) * 0.015) - ((N - 0.5) * 0.015)
			delta_aff = clamp(gratitude, 0.020, 0.085)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 SUPERAÇÃO (AJUDA ALIADO)")
			
		"PARTNER_SOLVED_ALLY":
			# 7.2 Aliado superou primeiro: orgulho vicário vs. leve comparação em alto N (Ortony et al., 1988)
			var vicarious = 0.030 + ((A - 0.5) * 0.035) + ((COL - 0.5) * 0.025) - ((N - 0.5) * 0.030)
			delta_aff = clamp(vicarious, -0.015, 0.065)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 ALIADO SUPEROU")
			
		"SOLVED_DESPITE_RIVAL":
			# 7.2 Superou apesar da zombaria do rival: distanciamento frio
			var vindication = -0.015 + ((A - 0.5) * 0.025) - ((N - 0.5) * 0.020) - ((E - 0.5) * 0.015)
			delta_aff = clamp(vindication, -0.040, 0.010)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 SUPERAÇÃO (APESAR DE RIVAL)")
			
		"PARTNER_SOLVED_RIVAL":
			# 7.2 Rival superou enquanto este ficou preso: ressentimento/inveja (Ortony et al., 1988)
			var envy_mult = clamp(0.75 + (N * 0.35) + (E * 0.25) + (UAI * 0.20) - (A * 0.30), 0.55, 1.55)
			delta_aff = clamp(-0.045 * envy_mult, -0.080, -0.020)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 RIVAL SUPEROU (INVEJA)")
			
		"SOLVED_NEUTRAL", "PARTNER_SOLVED_NEUTRAL":
			var neutral_s = 0.010 + ((A - 0.5) * 0.020) - ((N - 0.5) * 0.015)
			delta_aff = clamp(neutral_s, -0.010, 0.025)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 SUPERAÇÃO (NEUTRO)")
			
		"QUIT_WITH_ALLY":
			# 7.3 Desistiu amparado por aliado (Wrosch et al., 2003; Cohen & Wills, 1985)
			var comfort = 0.022 + ((A - 0.5) * 0.020) + ((COL - 0.5) * 0.020) - ((N - 0.5) * 0.015)
			delta_aff = clamp(comfort, 0.005, 0.045)
			update_pairwise_affinity(other_npc, delta_aff, "7.3 DESISTÊNCIA (APOIADO)")
			
		"PARTNER_QUIT_ALLY":
			# 7.3 Aliado desistiu: empatia (A/COL) vs. decepção com falta de persistência (C - Duckworth et al., 2007)
			var sympathy = 0.010 + ((A - 0.5) * 0.030) + ((COL - 0.5) * 0.020) - ((C - 0.5) * 0.025) - ((N - 0.5) * 0.015)
			delta_aff = clamp(sympathy, -0.020, 0.040)
			update_pairwise_affinity(other_npc, delta_aff, "7.3 ALIADO DESISTIU")
			
		"QUIT_MOCKED_RIVAL":
			# 7.3 Desistência humilhada sob zombaria: raiva deslocada e perda de face (Berkowitz, 1989; Triandis, 1995)
			var shame_mult = clamp(0.75 + (N * 0.35) + (UAI * 0.25) + (COL * 0.20) - (A * 0.25), 0.55, 1.60)
			delta_aff = clamp(-0.060 * shame_mult, -0.105, -0.030)
			update_pairwise_affinity(other_npc, delta_aff, "7.3 DESISTÊNCIA HUMILHADA (RIVAL)")
			
		"PARTNER_QUIT_RIVAL":
			# 7.3 Desdém ao presenciar fracasso do rival (Ortony et al., 1988)
			var contempt_mult = clamp(0.70 + (N * 0.25) + (E * 0.20) - (A * 0.30), 0.45, 1.45)
			delta_aff = clamp(-0.030 * contempt_mult, -0.055, -0.010)
			update_pairwise_affinity(other_npc, delta_aff, "7.3 DESDÉM (RIVAL DESISTIU)")
			
		"QUIT_NEUTRAL", "PARTNER_QUIT_NEUTRAL":
			var neutral_q = ((A - 0.5) * 0.020) - ((N - 0.5) * 0.020)
			delta_aff = clamp(neutral_q, -0.020, 0.015)
			update_pairwise_affinity(other_npc, delta_aff, "7.3 DESISTÊNCIA (NEUTRO)")
			
		"TIMEOUT_ALLY":
			# 7.2 Esforço conjunto até os 30s com aliado (Berkowitz, 1989; Duckworth et al., 2007)
			var solidarity = 0.040 + ((A - 0.5) * 0.030) + ((COL - 0.5) * 0.030) + ((C - 0.5) * 0.015) - ((N - 0.5) * 0.025)
			delta_aff = clamp(solidarity * co_presence_weight, 0.015, 0.075)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 ESFORÇO CONJUNTO (ALIADO)")
			
		"TIMEOUT_RIVAL":
			# 7.2 Frustração acumulada por 30s com zombaria: agressão deslocada e culpa mútua (Berkowitz, 1989)
			var blame_mult = clamp(0.75 + (N * 0.35) + (E * 0.25) + (UAI * 0.20) - (A * 0.30) - (COL * 0.15), 0.55, 1.60)
			delta_aff = clamp(-0.060 * blame_mult * co_presence_weight, -0.105, -0.030)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 CULPA MÚTUA/RAIVA (RIVAL)")
			
		"TIMEOUT_NEUTRAL":
			var neutral_t = ((A - 0.5) * 0.025) - ((N - 0.5) * 0.025)
			delta_aff = clamp(neutral_t * co_presence_weight, -0.020, 0.020)
			update_pairwise_affinity(other_npc, delta_aff, "7.2 FALHA CONJUNTA (NEUTRO)")

# Modulação Pairwise Unilateral da Zona 7: EXPECTATION (Gray & McNaughton, 2000; Ortony et al., 1988; Hofstede et al., 2010)
# Apenas a sentinela atualiza A_ij em relação ao transeunte observado; o transeunte permanece alheio (Delta = 0)
func apply_expectation_pairwise_outcome(other_npc: CharacterBody2D, outcome: String) -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if is_dead or not is_instance_valid(other_npc) or other_npc == self: return
	if not ("dna" in other_npc) or not other_npc.dna.has("id"): return
	
	var O   = dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A   = dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var COL = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	var current_aff = affinities.get(other_npc.dna.id, 0.0)
	var delta_aff = 0.0
	
	match outcome:
		"WATCH_ALLY_RECOGNIZED":
			# 8.2 Sentinela reconheceu aliado no perímetro: alívio e segurança endogrupal (Ortony et al., 1988; Triandis, 1995)
			var relief = 0.022 + ((A - 0.5) * 0.018) + ((COL - 0.5) * 0.018) + ((N - 0.5) * 0.012) - ((UAI - 0.5) * 0.010)
			delta_aff = clamp(relief, 0.010, 0.045)
			update_pairwise_affinity(other_npc, delta_aff, "8.2 VIGIA ALIADO")
			
		"WATCH_INTRUDER_ALERT":
			# 8.2 Sentinela detectou estranho/rival rondando: UAI e N amplificam suspeita diante da ambiguidade (Hofstede et al., 2010)
			var hostility = max(0.0, -current_aff)
			var stranger_appraisal = -0.008 - ((UAI - 0.5) * 0.025) - ((N - 0.5) * 0.020) + ((O - 0.5) * 0.018) + ((A - 0.5) * 0.015)
			var rival_penalty = -hostility * (0.045 + (N * 0.020) + (UAI * 0.015) - (A * 0.015))
			var upper_cap = 0.0 if current_aff < 0.0 else 0.010
			delta_aff = clamp(stranger_appraisal + rival_penalty, -0.055, upper_cap)
			update_pairwise_affinity(other_npc, delta_aff, "8.2 VIGIA INTRUSO")
			
		"WATCH_BRIEF_GLANCE":
			# Observação breve na borda do perímetro (sem atingir limiar de alerta 8.2)
			if current_aff > 0.0:
				var glance_pos = 0.008 + ((A - 0.5) * 0.008) + ((COL - 0.5) * 0.008)
				delta_aff = clamp(glance_pos, 0.003, 0.018)
			else:
				var hostility = max(0.0, -current_aff)
				var glance_neg = -0.003 - ((UAI - 0.5) * 0.010) - ((N - 0.5) * 0.008) + ((O - 0.5) * 0.008) - (hostility * 0.020)
				var upper_cap = 0.0 if current_aff < 0.0 else 0.005
				delta_aff = clamp(glance_neg, -0.020, upper_cap)
			update_pairwise_affinity(other_npc, delta_aff, "8.1 VISLUMBRE PERÍMETRO")

# Aplicação de Step Shock (Salto Fásico Instantâneo)
func apply_step_shock(deltas: Dictionary):
	if is_dead: return
	
	if deltas.has("da"): current_DA = clamp(current_DA + deltas["da"], 0.0, 1.0)
	if deltas.has("h5"): current_5HT = clamp(current_5HT + deltas["h5"], 0.0, 1.0)
	if deltas.has("na"): current_NA = clamp(current_NA + deltas["na"], 0.0, 1.0)
	
	if not active_zones.is_empty():
		var current_zone = active_zones.back()
		if is_instance_valid(current_zone):
			_apply_active_zone_target(current_zone)

# _apply_frustration_penalty: NPC desiste da zone
# stimulus_zone.gd -> _eject_disappointed_npcs: NPC desiste da zone sem frustração
func cancel_target():
	target_zone = null
	_reset_wander_direction()

# _move_towards_target: Verificar até onde pode andar
func _check_world_boundaries():
	var bounds = GlobalSettings.world_boundary
	
	# Se ultrapassar a direita ou esquerda
	if global_position.x < bounds.position.x + 25 or global_position.x > bounds.size.x - 35:
		wander_direction.x *= -1
		_force_inside_bounds()
		
	# Se ultrapassar em cima ou embaixo
	if global_position.y < bounds.position.y + 35 or global_position.y > bounds.size.y - 110:
		wander_direction.y *= -1
		_force_inside_bounds()

# _check_world_boundaries: Garante que não fique preso na borda
func _force_inside_bounds():
	var bounds = GlobalSettings.world_boundary
	global_position.x = clamp(global_position.x, 10, bounds.size.x - 10)
	global_position.y = clamp(global_position.y, 10, bounds.size.y - 10)

# _move_towards_target: Quando 2 NPCs colidem ocorre desvio
func _handle_collision_avoidance():
	var collision = get_last_slide_collision()
	if collision:
		var collider = collision.get_collider()
		
		if collider.is_in_group("npcs"):
			if target_zone: # Indo para uma zona, tenta desviar para o lado
				var avoidance_force = collision.get_normal().rotated(PI/2) * 0.3
				velocity += avoidance_force * speed
			else: # Em wander
				_reset_wander_direction()

# _physics_process: Animação do sprite enquanto anda
func _update_sprite_animation():
	if velocity.length() < 0.1:
		_animated_sprite.stop()
		return
	
	# Calcula o ângulo em radianos e converte para graus
	var angle = rad_to_deg(velocity.angle()) 
	
	# Mapeamento de 360 graus para as 4 animações (fatias de 90°)
	# Direita: -45 a 45 | Baixo: 45 a 135 | Esquerda: 135 a -135 | Cima: -135 a -45
	if angle >= -45 and angle <= 45:
		_animated_sprite.play("walk_right")
	elif angle > 45 and angle <= 135:
		_animated_sprite.play("walk_down")
	elif angle < -45 and angle >= -135:
		_animated_sprite.play("walk_up")
	else:
		_animated_sprite.play("walk_left")

# _physics_process: Ajustar UI_Bars se o NPC estiver muito no topo da tela
func _adjust_ui_position():
	if global_position.y < 300.0: $UI_Bars.position.y = 50.0
	else: $UI_Bars.position.y = -300.0

# Modulação dos 7 fatores alphas
func _calculate_7_factor_alpha_deltas(
	other_npc: CharacterBody2D,
	# C7: Pairwise Hostilidade (NA, 5HT, DA)
	c7_hostility_na: float, c7_hostility_5ht: float, c7_hostility_da: float,
	# C7: Pairwise Aliança (NA, 5HT, DA)
	c7_alliance_na: float, c7_alliance_5ht: float, c7_alliance_da: float,
	# C1: Drive Ativo e Pesos de Urgência (Nome do drive, NA, 5HT, DA)
	c1_drive_name: String, c1_urgency_na: float, c1_urgency_5ht: float, c1_urgency_da: float,
	# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
	c2_n_na: float, c2_n_5ht: float, c2_n_da: float,
	# C2: OCEAN - Amabilidade (NA, 5HT, DA)
	c2_a_na: float, c2_a_5ht: float, c2_a_da: float,
	# C2: OCEAN - Extroversão (NA, 5HT, DA)
	c2_e_na: float, c2_e_5ht: float, c2_e_da: float,
	# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
	c2_c_na: float, c2_c_5ht: float, c2_c_da: float,
	# C2: OCEAN - Abertura (NA, 5HT, DA)
	c2_o_na: float, c2_o_5ht: float, c2_o_da: float,
	# C3: Hofstede - Evitação da Incerteza / UAI (NA, 5HT, DA)
	c3_uai_na: float, c3_uai_5ht: float, c3_uai_da: float,
	# C3: Hofstede - Coletivismo / COL (NA, 5HT, DA)
	c3_col_na: float, c3_col_5ht: float, c3_col_da: float,
	# C4: Clima - Desvio por Calor / D_heat (NA, 5HT, DA)
	c4_heat_na: float, c4_heat_5ht: float, c4_heat_da: float,
	# C4: Clima - Desvio por Frio / D_cold (NA, 5HT, DA)
	c4_cold_na: float, c4_cold_5ht: float, c4_cold_da: float,
	# C4: Clima - Luminosidade / L (NA, 5HT, DA)
	c4_light_na: float, c4_light_5ht: float, c4_light_da: float,
	# C4: Clima - Umidade Relativa / U (NA, 5HT, DA)
	c4_humidity_na: float, c4_humidity_5ht: float, c4_humidity_da: float,
	# C5: Ambiente - Ruído / Aglomeração Local (NA, 5HT, DA)
	c5_noise_na: float, c5_noise_5ht: float, c5_noise_da: float,
	# C5: Ambiente - Ameaça / Insegurança Iminente (NA, 5HT, DA)
	c5_threat_na: float, c5_threat_5ht: float, c5_threat_da: float,
	# C5: Ambiente - Escala de Amplificação por Neuroticismo na Ameaça
	c5_threat_n_scale: float,
	# C5: Ambiente - Poluição do Setor (NA, 5HT, DA)
	c5_pollution_na: float, c5_pollution_5ht: float, c5_pollution_da: float,
	# C6: Sexo Biológico - Habilita aplicação do multiplicador M_Sex sobre o ganho de NA
	c6_apply_sex_na: bool
) -> Dictionary:
	
	# --- C7: AFINIDADE SOCIAL PAIRWISE ---
	var p_na = 0.0; var p_5ht = 0.0; var p_da = 0.0
	if GlobalSettings.enable_SocialAffinity and other_npc and "dna" in other_npc and affinities.has(other_npc.dna.id):
		var aff = affinities[other_npc.dna.id]
		var hostility = max(0.0, -aff)
		var alliance = max(0.0, aff)
		p_na = (hostility * c7_hostility_na) + (alliance * c7_alliance_na)
		p_5ht = (hostility * c7_hostility_5ht) + (alliance * c7_alliance_5ht)
		p_da = (hostility * c7_hostility_da) + (alliance * c7_alliance_da)
	
	# --- C1: DRIVES FISIOLÓGICOS PRIMÁRIOS ---
	var d_na = 0.0; var d_5ht = 0.0; var d_da = 0.0
	if GlobalSettings.enable_Drives and c1_drive_name != "":
		var urgency = 0.0
		match c1_drive_name:
			"hunger":
				urgency = clamp((needs.get("hunger", 0.5) - 0.70) / 0.30, 0.0, 1.0)
			"social":
				urgency = clamp((needs.get("social", 0.0) - 0.60) / 0.40, 0.0, 1.0)
			"energy":
				var st = dna.get("sleep_threshold", 0.3)
				urgency = clamp((st - needs.get("energy", 1.0)) / max(st, 0.01), 0.0, 1.0)
			"safety":
				urgency = clamp((0.40 - needs.get("safety", 1.0)) / 0.40, 0.0, 1.0)
		d_na = urgency * c1_urgency_na
		d_5ht = urgency * c1_urgency_5ht
		d_da = urgency * c1_urgency_da
	
	# --- C2: TRAÇOS DE PERSONALIDADE (OCEAN) ---
	var o_na = 0.0; var o_5ht = 0.0; var o_da = 0.0
	if GlobalSettings.enable_OCEAN:
		var N = dna.get("Mod_Neuroticism", 0.5)
		var A = dna.get("Mod_Agreeableness", 0.5)
		var E = dna.get("Mod_Extraversion", 0.5)
		var C = dna.get("Mod_Conscientiousness", 0.5)
		var O = dna.get("Mod_Openness", 0.5)
		o_na = (N * c2_n_na) + (A * c2_a_na) + (E * c2_e_na) + (C * c2_c_na) + (O * c2_o_na)
		o_5ht = (N * c2_n_5ht) + (A * c2_a_5ht) + (E * c2_e_5ht) + (C * c2_c_5ht) + (O * c2_o_5ht)
		o_da = (N * c2_n_da) + (A * c2_a_da) + (E * c2_e_da) + (C * c2_c_da) + (O * c2_o_da)
	
	# --- C3: DIMENSÕES CULTURAIS DE HOFSTEDE ---
	var cu_na = 0.0; var cu_5ht = 0.0; var cu_da = 0.0
	if GlobalSettings.enable_Hofstede:
		var UAI = dna.get("Mod_UAI", 0.5)
		var COL = dna.get("Mod_COL", 0.5)
		cu_na = (UAI * c3_uai_na) + (COL * c3_col_na)
		cu_5ht = (UAI * c3_uai_5ht) + (COL * c3_col_5ht)
		cu_da = (UAI * c3_uai_da) + (COL * c3_col_da)
	
	# --- C4: MODULAÇÃO CLIMÁTICA E FOTOPERIÓDICA ---
	var cl_na = 0.0; var cl_5ht = 0.0; var cl_da = 0.0
	if GlobalSettings.enable_Climate:
		var D_heat = max(0.0, GlobalSettings.ambient_temperature - 25.0)
		var D_cold = max(0.0, 20.0 - GlobalSettings.ambient_temperature)
		var L = GlobalSettings.luminosity
		var U = GlobalSettings.relative_humidity
		
		var heat_val = min(0.25, 0.025 * D_heat)
		var cold_val = min(0.15, 0.010 * D_cold)
		var humid_val = max(0.0, (U - 0.70) / 0.30)
		
		cl_na = (heat_val * c4_heat_na) + (cold_val * c4_cold_na) + (L * c4_light_na) + (humid_val * c4_humidity_na)
		cl_5ht = (heat_val * c4_heat_5ht) + (cold_val * c4_cold_5ht) + (L * c4_light_5ht) + (humid_val * c4_humidity_5ht)
		cl_da = (heat_val * c4_heat_da) + (cold_val * c4_cold_da) + (L * c4_light_da) + (humid_val * c4_humidity_da)
	
	# --- C5: ESTRESSORES AMBIENTAIS E FÍSICOS ---
	var e_na = 0.0; var e_5ht = 0.0; var e_da = 0.0
	if GlobalSettings.enable_EnvironmentalStress:
		var local_noise = clamp(float(nearby_npcs_count) / 5.0, 0.0, 1.0)
		var sector_id = _get_current_sector_id()
		var local_pollution = sector_pollution_levels.get(sector_id, 0.0)
		var local_threat = 1.0 - needs.safety if needs.safety < 0.4 else 0.0
		var N_trait = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		
		var threat_val = local_threat * (1.0 + (N_trait * c5_threat_n_scale))
		e_na = (local_noise * c5_noise_na) + (threat_val * c5_threat_na) + (local_pollution * c5_pollution_na)
		e_5ht = (local_noise * c5_noise_5ht) + (threat_val * c5_threat_5ht) + (local_pollution * c5_pollution_5ht)
		e_da = (local_noise * c5_noise_da) + (threat_val * c5_threat_da) + (local_pollution * c5_pollution_da)
	
	# --- C6: SEXO BIOLÓGICO (REATIVIDADE ADRENÉRGICA) ---
	var sex_mult = 1.0
	if GlobalSettings.enable_BiologicalSex and c6_apply_sex_na:
		sex_mult = dna.get("m_sex", 1.0)
	
	var total_na = (p_na + d_na + o_na + cu_na + cl_na + e_na) * sex_mult
	var total_5ht = p_5ht + d_5ht + o_5ht + cu_5ht + cl_5ht + e_5ht
	var total_da = p_da + d_da + o_da + cu_da + cl_da + e_da
	
	# Garante que os 7 fatores exerçam modulação estritamente dentro da margem de [-0.15, +0.15]
	var cap = GlobalSettings.sens_alpha_cap
	total_na = clamp(total_na, -cap, cap)
	total_5ht = clamp(total_5ht, -cap, cap)
	total_da = clamp(total_da, -cap, cap)
	
	return {"da": total_da, "h5": total_5ht, "na": total_na}

func apply_nutrition_conflict_pressure(other_npc: CharacterBody2D):
	if is_dead: return
	
	var deltas = _calculate_7_factor_alpha_deltas(
		other_npc,
		# C7: Pairwise Hostilidade (NA, 5HT, DA)
		0.80, -0.60, -0.20,
		# C7: Pairwise Aliança (NA, 5HT, DA)
		-0.30, 0.40, 0.30,
		# C1: Drive Ativo e Pesos de Urgência (Nome do drive, NA, 5HT, DA)
		"hunger", 0.35, -0.30, 0.40,
		# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
		0.40, -0.45, -0.20,
		# C2: OCEAN - Amabilidade (NA, 5HT, DA)
		-0.35, 0.40, 0.15,
		# C2: OCEAN - Extroversão (NA, 5HT, DA)
		0.15, 0.10, 0.35,
		# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
		-0.15, 0.15, -0.10,
		# C2: OCEAN - Abertura (NA, 5HT, DA)
		0.0, 0.0, 0.0,
		# C3: Hofstede - UAI (NA, 5HT, DA)
		0.35, -0.30, -0.15,
		# C3: Hofstede - Coletivismo (NA, 5HT, DA)
		-0.35, 0.30, -0.15,
		# C4: Clima - Calor / D_heat (NA, 5HT, DA)
		1.0, -1.0, -1.0,
		# C4: Clima - Frio / D_cold (NA, 5HT, DA)
		1.0, -1.0, 0.0,
		# C4: Clima - Luminosidade (NA, 5HT, DA)
		-0.15, 0.10, 0.15,
		# C4: Clima - Umidade (NA, 5HT, DA)
		0.10, -1.0, 0.0,
		# C5: Ambiente - Ruído Local / Densidade (NA, 5HT, DA)
		0.20, -0.08, -0.20,
		# C5: Ambiente - Ameaça / Insegurança (NA, 5HT, DA)
		0.30, -0.10, -0.30,
		# C5: Ambiente - Escala de Neuroticismo na Ameaça
		1.0,
		# C5: Ambiente - Poluição do Setor (NA, 5HT, DA)
		0.0, -0.10, -0.15,
		# C6: Sexo Biológico - Multiplicar NA pelo fator M_Sex
		true
	)
	
	conflict_alpha_NA = deltas.na
	conflict_alpha_5HT = deltas.h5
	conflict_alpha_DA = deltas.da

func apply_safety_staring_pressure(other_npc: CharacterBody2D):
	if is_dead: return
	
	# Vetor base de Suspeita / Quebra de Sossego (Cautela: DA baixo, 5HT neutro-baixo, NA elevado)
	var suspicion_base = {"da": 0.25, "h5": 0.45, "na": 0.55}
	
	var deltas = _calculate_7_factor_alpha_deltas(
		other_npc,
		# C7: Pairwise Hostilidade (NA, 5HT, DA) -> Antipatia aumenta alerta e reduz calma
		0.50, -0.45, -0.10,
		# C7: Pairwise Aliança (NA, 5HT, DA)
		-0.20, 0.25, 0.05,
		# C1: Drive de Segurança (insegurança amplifica a dúvida)
		"safety", 0.35, -0.30, -0.10,
		# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
		0.45, -0.40, -0.10,
		# C2: OCEAN - Amabilidade (NA, 5HT, DA)
		-0.25, 0.25, 0.05,
		# C2: OCEAN - Extroversão (NA, 5HT, DA)
		-0.05, 0.05, 0.10,
		# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
		-0.10, 0.10, -0.05,
		# C2: OCEAN - Abertura (NA, 5HT, DA)
		-0.10, 0.10, 0.05,
		# C3: Hofstede - UAI (alta evitação à incerteza gera desconforto com o intruso)
		0.40, -0.35, -0.10,
		# C3: Hofstede - Coletivismo (NA, 5HT, DA)
		-0.15, 0.15, 0.0,
		# C4: Clima (D_heat, D_cold, L, U)
		0.0, 0.0, 0.0,
		0.0, 0.0, 0.0,
		0.0, 0.0, 0.0,
		0.0, 0.0, 0.0,
		# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
		0.15, -0.10, 0.0,
		0.25, -0.20, -0.05,
		1.0,
		0.0, 0.0, 0.0,
		# C6: Sexo Biológico
		true
	)
	
	# Aplica o alvo temporário de encaramento amortecido a partir do estado atual
	_compute_damped_zone_target(suspicion_base, deltas, 1.0)

func trigger_fear_panic_freeze():
	if is_dead: return
	
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C   = dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var O   = dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# Base de 6.0s: N, UAI e Introversão prolongam; C e O encurtam
	var duration_mod = ((N - 0.5) * 3.0) + ((UAI - 0.5) * 2.5) + ((0.5 - E) * 1.5) - ((C - 0.5) * 2.0) - ((O - 0.5) * 1.0)
	fear_freeze_timer = clamp(6.0 + duration_mod, 3.5, 9.5)
	
	GlobalSettings.log_debug("   -> [3.2 PANIC FREEZE] NPC ", dna.id, " paralisado por %.2fs! (Emoção: %s)" % [fear_freeze_timer, emotion_plutchik])

func trigger_exploration_orienting_freeze():
	if is_dead: return
	
	var N   = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E   = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C   = dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var O   = dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# Base 4.5s (Sokolov, 1963; Gray & McNaughton, 2000): UAI, N (hesitação BIS) e O (contemplação) prolongam; C e E encurtam
	var duration_mod = ((UAI - 0.5) * 2.0) + ((N - 0.5) * 1.5) + ((O - 0.5) * 1.0) - ((C - 0.5) * 1.5) - ((E - 0.5) * 1.0)
	exploration_freeze_timer = clamp(4.5 + duration_mod, 2.5, 7.5)
	
	GlobalSettings.log_debug("   -> [4.2 ORIENTING FREEZE] NPC %d imobilizado pela descoberta/sobrecarga por %.2fs! (Emoção: %s)" % [
		dna.id, exploration_freeze_timer, emotion_plutchik
	])

func evaluate_sleep_entry() -> Dictionary:
	var st    = dna.get("sleep_threshold", 0.3)
	var N_val = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C_val = dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E_val = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var COL   = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# 1. ESTADO CRÍTICO: Dorme ciclo noturno completo até restaurar 1.0, mesmo se for dia (Processo S - Borbély, 1982)
	if needs.energy < st:
		var deficit = 1.0 - needs.energy
		var base_full_dur = deficit / 0.0025
		var trait_shift = ((N_val - 0.5) * 25.0) - ((C_val - 0.5) * 20.0)
		var full_dur = clamp(base_full_dur + trait_shift, 300.0, 480.0)
		return {
			"should_sleep": true,
			"duration": full_dur,
			"type": "SONO COMPLETO (Crítico)"
		}
	
	# 2. DESCANSADO (> 0.72), COM FOME (> 0.55), INSEGURO (< 0.55) OU EM COOLDOWN: Ignora o leito
	if sleep_decline_cooldown > 0.0 or needs.energy > 0.72 or needs.hunger > 0.55 or needs.safety < 0.55:
		return {"should_sleep": false, "duration": 0.0, "type": ""}
	
	# 3. SONECA VOLUNTÁRIA / POWER NAP (st <= energy <= 0.72 - Milner & Cote, 2009; Duggan et al., 2014)
	var tiredness = remap(needs.energy, 0.72, st, 0.05, 0.45)
	var h = GlobalSettings.current_hour
	var circadian_bonus = 0.0
	if GlobalSettings.is_night:
		circadian_bonus = 0.20
	elif h >= 12.0 and h < 16.0:
		circadian_bonus = 0.10 # Queda circadiana pós-almoço (siesta)
	
	var trait_mod = ((N_val - 0.5) * 0.12) - ((C_val - 0.5) * 0.18) - ((E_val - 0.5) * 0.10) + ((COL - 0.5) * 0.06)
	var nap_prob = clamp(tiredness + circadian_bonus + trait_mod, 0.04, 0.60)
	
	if randf() < nap_prob:
		var needed_dur = max(18.0, (0.95 - needs.energy) / 0.0025)
		var nap_dur = clamp(randf_range(18.0, 32.0) + ((N_val - 0.5) * 8.0) - ((C_val - 0.5) * 8.0), 15.0, min(35.0, needed_dur))
		return {
			"should_sleep": true,
			"duration": nap_dur,
			"type": "SONECA VOLUNTÁRIA (Prob=%.2f)" % nap_prob
		}
	
	sleep_decline_cooldown = 15.0
	return {"should_sleep": false, "duration": 0.0, "type": ""}

func _wake_up_from_sleep(completed: bool) -> void:
	for zone in active_zones.duplicate():
		if is_instance_valid(zone) and zone.is_rest_zone:
			if completed:
				zone._handle_zone_completion()
				zone.queue_free()
			else:
				zone.current_occupants.erase(self)
				zone.progress_bar.value = 0.0
				zone.progress_bar.visible = false
				GlobalSettings.log_debug("[10.1 DESPERTAR ANTECIPADO] NPC %d acordou por urgência fisiológica! (Hunger=%.2f, Safety=%.2f, Energy=%.2f)" % [
					dna.id, needs.hunger, needs.safety, needs.energy
				])
			active_zones.erase(zone)
	
	sleep_target_duration = 0.0
	sleep_decline_cooldown = 20.0
	if active_zones.is_empty():
		_reset_modulators()
		is_recovering = true
	cancel_target()

# _physics_process: Processa tempo de permanência e estímulos biológicos das zonas ativas
func _update_areas_modulators():
	var max_duration = 0.0
	
	hunger_stimulus = false
	energy_stimulus = false
	social_stimulus = false
	safety_stimulus = false
	
	for zone in active_zones:
		if not is_instance_valid(zone): continue
		
		# Flags de saciação de drives pelas propriedades da zona
		if zone.is_food_source and not zone.is_frozen: hunger_stimulus = true
		if zone.is_rest_zone: energy_stimulus = true
		if zone.is_social_hub and zone.current_occupants.size() >= zone.min_occupants: social_stimulus = true
		if zone.is_safe_haven and not zone.is_frozen: safety_stimulus = true
		
		var effective_dur = min(zone.duration_seconds, 30.0) if zone.is_rest_zone else zone.duration_seconds
		if effective_dur > max_duration:
			max_duration = effective_dur
	
	if active_zones.is_empty():
		is_recovering = true
	else:
		current_effect_duration = max_duration
		is_recovering = false

# Chamado UMA ÚNICA VEZ ao entrar na zona ou resolver o freeze de conflito
func _apply_active_zone_target(zone: Area2D):
	if not is_instance_valid(zone): return
	
	match zone.zone_type:
		0: # NUTRITION
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Identifica parceiro presente (1.2 Partilha) ou ausente (1.1 Solitário)
			var partner: CharacterBody2D = null
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA)
				0.40, -0.30, -0.10,
				# C7: Pairwise Aliança (NA, 5HT, DA)
				-0.30, 0.50, 0.40,
				# C1: Drive de Fome - Saciação
				"hunger", -0.20, 0.40, 0.30,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
				0.20, -0.25, -0.10,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.30, 0.35, 0.20,
				# C2: OCEAN - Extroversão (NA, 5HT, DA)
				0.10, 0.15, 0.30,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
				-0.10, 0.10, -0.05,
				# C2: OCEAN - Abertura (NA, 5HT, DA)
				0.0, 0.0, 0.0,
				# C3: Hofstede - UAI (NA, 5HT, DA)
				0.15, -0.15, -0.05,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA)
				-0.20, 0.35, 0.15,
				# C4: Clima (D_heat, D_cold, L, U)
				0.0, 0.0, 0.0,
				0.0, 0.0, 0.0,
				0.0, 0.0, 0.0,
				0.0, 0.0, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.10, -0.05, -0.10,
				0.15, -0.10, -0.15,
				1.0,
				0.0, 0.0, 0.0,
				# C6: Sexo Biológico (Multiplicador simpático)
				true
			)
			
			# Na partilha (1.2), a amplitude emocional base a partir da homeostase (0.5) é escalada em 75%
			var share_scale = 0.75 if partner != null else 1.0
			_compute_damped_zone_target(emo_base, deltas, share_scale)
		1: # SAFETY_HAVEN (Confiança / Segurança / Paz)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Identifica se há outro ocupante presente no refúgio
			var partner: CharacterBody2D = null
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA)
				0.25, -0.25, 0.05,
				# C7: Pairwise Aliança (NA, 5HT, DA)
				-0.25, 0.35, 0.10,
				# C1: Drive de Segurança - Saciação e Alívio
				"safety", -0.30, 0.35, -0.10,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
				0.30, -0.25, -0.05,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.20, 0.25, 0.05,
				# C2: OCEAN - Extroversão (NA, 5HT, DA)
				-0.05, 0.10, 0.15,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
				-0.15, 0.15, -0.05,
				# C2: OCEAN - Abertura (NA, 5HT, DA)
				0.0, 0.05, 0.05,
				# C3: Hofstede - UAI (NA, 5HT, DA)
				-0.20, 0.20, -0.05,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA)
				-0.15, 0.25, 0.05,
				# C4: Clima (D_heat, D_cold, L, U)
				0.0, 0.0, 0.0,
				0.0, 0.0, 0.0,
				-0.10, 0.10, 0.0,
				0.0, 0.0, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.15, -0.10, 0.0,
				0.20, -0.15, -0.05,
				1.0,
				0.05, -0.10, 0.0,
				# C6: Sexo Biológico (Multiplicador simpático)
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, 1.0)
		2: # FEAR_ALARM (Medo Fóbico / Alarme de Ameaça)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Identifica se há outro ocupante na zona de alarme
			var partner: CharacterBody2D = null
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			# Social Buffering (3.1): amigo suaviza 20% (0.80); inimigo agrava 30% (1.30)
			var fear_scale = 1.0
			if partner != null and "dna" in partner and affinities.has(partner.dna.id):
				var aff = affinities[partner.dna.id]
				if aff > 0.0: fear_scale = 0.80
				elif aff < 0.0: fear_scale = 1.30
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA)
				0.20, -0.35, 0.25,
				# C7: Pairwise Aliança (NA, 5HT, DA)
				-0.15, 0.30, -0.20,
				# C1: Drive Associado (Nenhum na FEAR_ALARM)
				"", 0.0, 0.0, 0.0,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
				0.25, -0.35, 0.30,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.10, 0.15, -0.10,
				# C2: OCEAN - Extroversão (NA, 5HT, DA)
				-0.10, 0.15, -0.05,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
				-0.10, 0.15, -0.10,
				# C2: OCEAN - Abertura (NA, 5HT, DA)
				-0.05, 0.10, -0.05,
				# C3: Hofstede - UAI (NA, 5HT, DA)
				0.25, -0.30, 0.25,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA)
				-0.15, 0.20, -0.10,
				# C4: Clima (D_heat, D_cold, L, U)
				0.10, -0.10, 0.05,
				0.05, -0.05, 0.0,
				-0.15, 0.15, -0.10,
				0.05, -0.05, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.15, -0.15, 0.10,
				0.25, -0.25, 0.20,
				1.0,
				0.05, -0.10, 0.05,
				# C6: Sexo Biológico
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, fear_scale)
			
			GlobalSettings.log_debug("[3.1 FEAR ALVO] NPC %d | Parceiro: %s | Escala: %.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, str(partner.dna.id) if partner else "Nenhum", fear_scale, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		3: # EXPLORATION (Surpresa / Investigação Curiosa / Novidade)
			var emo_base = _get_zone_emotion_vector(zone)
			current_exploration_zone_id = zone.get_instance_id()
			
			# Identifica se há parceiro co-explorando a zona
			var partner: CharacterBody2D = null
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			# Memória Espacial (Ranganath & Rainer, 2003): setor inédito = 1.0; setor já visitado = 0.65 (habituação)
			var sector_id = _get_current_sector_id()
			var is_novel_sector = not visited_sectors.has(sector_id)
			var exploration_scale = 1.0 if is_novel_sector else 0.65
			
			# Co-exploração social: aliado amplia engajamento (+10%); rival inibe (-15%)
			if partner != null and "dna" in partner and affinities.has(partner.dna.id):
				var aff = affinities[partner.dna.id]
				if aff > 0.0: exploration_scale *= 1.10
				elif aff < 0.0: exploration_scale *= 0.85
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA) -> Rival gera alerta tenso e reduz prazer da descoberta
				0.20, -0.25, -0.15,
				# C7: Pairwise Aliança (NA, 5HT, DA) -> Aliado estimula curiosidade compartilhada
				-0.05, 0.25, 0.25,
				# C1: Drive Associado (Nenhum na EXPLORATION)
				"", 0.0, 0.0, 0.0,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA) -> Ansiedade frente ao desconhecido
				0.25, -0.30, -0.20,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.05, 0.10, 0.05,
				# C2: OCEAN - Extroversão (NA, 5HT, DA) -> Busca ativa de estímulo (DeYoung, 2013)
				0.15, 0.20, 0.30,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA) -> Exploração metódica/cautelosa
				-0.10, 0.10, -0.05,
				# C2: OCEAN - Abertura (NA, 5HT, DA) -> Motor primário da curiosidade e fascínio (4.1)
				0.25, 0.40, 0.45,
				# C3: Hofstede - UAI (NA, 5HT, DA) -> Neofobia / intolerância à ambiguidade
				0.30, -0.35, -0.25,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA)
				-0.05, 0.10, 0.05,
				# C4: Clima (D_heat, D_cold, L, U) -> Luminosidade favorece exploração visual
				-0.05, -0.10, -0.10,
				0.05, -0.05, -0.05,
				0.10, 0.15, 0.15,
				0.0, -0.05, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.10, -0.10, -0.05,
				0.20, -0.25, -0.20,
				1.0,
				0.05, -0.15, -0.10,
				# C6: Sexo Biológico
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, exploration_scale)
			
			GlobalSettings.log_debug("[4.1 EXPLORATION ALVO] NPC %d | Setor %d (%s) | Escala: %.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, sector_id, "INÉDITO" if is_novel_sector else "CONHECIDO",
				exploration_scale, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		4: # DEPRIVATION (Tristeza / Carência Ecológica / Desamparo)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Identifica se há outro ocupante presente na zona de privação
			var partner: CharacterBody2D = null
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			# Social Buffering (5.1 - Cohen & Wills, 1985; Cacioppo & Hawkley, 2009):
			# Amigo suaviza o declínio em ~18% (0.82); inimigo agrava o desamparo em 20% (1.20)
			var deprivation_scale = 1.0
			if partner != null and "dna" in partner and affinities.has(partner.dna.id):
				var aff = affinities[partner.dna.id]
				if aff > 0.0: deprivation_scale = 0.82
				elif aff < 0.0: deprivation_scale = 1.20
			
			# Coletivismo amplifica a dor da privação quando isolado, mas potencializa o suporte quando acompanhado (Triandis, 1995)
			var col_5ht_weight = 0.25 if partner != null else -0.25
			var col_da_weight  = 0.20 if partner != null else -0.20
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA) -> Rejeição agrava tristeza e gera tensão
				0.20, -0.35, -0.25,
				# C7: Pairwise Aliança (NA, 5HT, DA) -> Suporte social amortece queda de 5HT e DA
				-0.10, 0.35, 0.25,
				# C1: Drive Associado (Nenhum na DEPRIVATION)
				"", 0.0, 0.0, 0.0,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA) -> Principal catalisador de anedonia e tristeza (Ormel et al., 2013)
				0.15, -0.40, -0.35,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.10, 0.15, 0.10,
				# C2: OCEAN - Extroversão (NA, 5HT, DA) -> Isolamento pesa mais em extrovertidos
				0.05, -0.20, -0.15,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA) -> Regulação emocional / resiliência
				-0.10, 0.20, 0.15,
				# C2: OCEAN - Abertura (NA, 5HT, DA)
				0.0, 0.05, 0.05,
				# C3: Hofstede - UAI (NA, 5HT, DA)
				0.15, -0.20, -0.15,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA)
				-0.05, col_5ht_weight, col_da_weight,
				# C4: Clima (D_heat, D_cold, L, U) -> Baixa luminosidade e frio acentuam melancolia
				0.05, -0.10, -0.05,
				0.05, -0.15, -0.10,
				-0.10, 0.20, 0.15,
				0.05, -0.10, -0.05,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.10, -0.15, -0.10,
				0.15, -0.25, -0.20,
				1.0,
				0.05, -0.15, -0.10,
				# C6: Sexo Biológico
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, deprivation_scale)
			
			GlobalSettings.log_debug("[5.1 DEPRIVATION ALVO] NPC %d | Parceiro: %s | Escala: %.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, str(partner.dna.id) if partner else "Nenhum", deprivation_scale, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		5: # REPULSION (Nojo / Contaminação Ambiental & Repulsa Interpessoal)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Identifica se há outro ocupante presente na zona
			var partner: CharacterBody2D = null
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			# 1. Fator Ambiental: Poluição dinâmica do setor atual (Schaller & Park, 2011)
			var sector_id = _get_current_sector_id()
			var local_pollution = (sector_pollution_levels.get(sector_id, 0.3) if GlobalSettings.enable_EnvironmentalStress else 0.0)
			# Setor limpo (0.0) suaviza para 0.70; setor imundo (1.0) amplifica para 1.25
			var repulsion_scale = lerp(0.70, 1.25, local_pollution)
			
			# 2. Fator Interpessoal ("Ranço" - Rozin et al., 2008; Tybur et al., 2013):
			# Ocorre quando há baixa afinidade ou grande divergência de Amabilidade/Conscienciosidade com o parceiro
			var interpersonal_disgust = 0.0
			if partner != null and "dna" in partner:
				var aff = affinities.get(partner.dna.id, 0.0) if GlobalSettings.enable_SocialAffinity else 0.0
				var diff_a = abs(dna.get("Mod_Agreeableness", 0.5) - partner.dna.get("Mod_Agreeableness", 0.5)) if GlobalSettings.enable_OCEAN else 0.0
				var diff_c = abs(dna.get("Mod_Conscientiousness", 0.5) - partner.dna.get("Mod_Conscientiousness", 0.5)) if GlobalSettings.enable_OCEAN else 0.0
				if (GlobalSettings.enable_SocialAffinity and aff < 0.15) or (GlobalSettings.enable_OCEAN and (diff_a + diff_c) > 0.75):
					interpersonal_disgust = clamp(max(0.0, 0.15 - aff) + ((diff_a + diff_c) * 0.25), 0.0, 0.35)
					repulsion_scale += interpersonal_disgust
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA) -> Antipatia aumenta repulsa e reduz prazer (DA)
				0.25, 0.15, -0.30,
				# C7: Pairwise Aliança (NA, 5HT, DA) -> Aliado distrai e ameniza o desconforto
				-0.15, -0.10, 0.15,
				# C1: Drive Associado (Nenhum na REPULSION)
				"", 0.0, 0.0, 0.0,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA) -> Reatividade visceral ao nojo (Druschel & Sherman, 1999)
				0.25, 0.15, -0.25,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA) -> Tolerância social atenua "ranço"
				-0.15, -0.10, 0.15,
				# C2: OCEAN - Extroversão (NA, 5HT, DA)
				0.0, 0.05, 0.10,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA) -> Rigor com limpeza e normas amplifica nojo
				0.20, 0.15, -0.20,
				# C2: OCEAN - Abertura (NA, 5HT, DA) -> Tolerância ao incomum atenua a repulsa (Druschel & Sherman, 1999)
				-0.15, -0.10, 0.15,
				# C3: Hofstede - UAI (NA, 5HT, DA) -> Vigilância contra contaminação (Schaller & Murray, 2008)
				0.20, 0.15, -0.20,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA) -> Sensibilidade a violações normativas
				0.10, 0.10, -0.10,
				# C4: Clima (D_heat, D_cold, L, U) -> Calor e umidade intensificam odores/decomposição
				0.20, 0.15, -0.15,
				-0.05, -0.05, 0.05,
				0.0, 0.0, 0.0,
				0.20, 0.15, -0.15,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição) -> Poluição do setor pesa fortemente aqui
				0.10, 0.05, -0.10,
				0.10, 0.05, -0.10,
				1.0,
				0.30, 0.25, -0.30,
				# C6: Sexo Biológico
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, repulsion_scale)
			
			GlobalSettings.log_debug("[6.1 REPULSION ALVO] NPC %d | Setor %d (Pol=%.2f) | Ranço=%.2f | Escala=%.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, sector_id, local_pollution, interpersonal_disgust, repulsion_scale, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		6: # OBSTACLE (Raiva / Frustração de Metas / Tentativas Repetidas)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Identifica se há outro ocupante presente na zona de obstáculo
			var partner: CharacterBody2D = null
			var social_role = "Sozinho"
			if zone.current_occupants.size() > 1:
				for occupant in zone.current_occupants:
					if occupant != self and is_instance_valid(occupant):
						partner = occupant
						break
			
			# Amigo ajuda e atenua a raiva (0.82); inimigo ignora/zomba e agrava o tônus (1.22) - Berkowitz (1989)
			var obstacle_scale = 1.0
			if partner != null and "dna" in partner and affinities.has(partner.dna.id):
				var aff = affinities[partner.dna.id]
				if aff > 0.0:
					obstacle_scale = 0.82
					social_role = "Aliado (%d)" % partner.dna.id
				elif aff < 0.0:
					obstacle_scale = 1.22
					social_role = "Zombaria/Rival (%d)" % partner.dna.id
			
			var deltas = _calculate_7_factor_alpha_deltas(
				partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA) -> Zombaria/desprezo dispara NA, derruba 5HT e alimenta obstinação (DA)
				0.30, -0.35, 0.15,
				# C7: Pairwise Aliança (NA, 5HT, DA) -> Cooperação reduz irritação e restaura autocontrole (5HT)
				-0.20, 0.35, 0.10,
				# C1: Drive Associado (Nenhum na OBSTACLE)
				"", 0.0, 0.0, 0.0,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA) -> Baixa tolerância à frustração (Berkowitz, 1989)
				0.30, -0.35, 0.10,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA) -> Moderação de impulsos agressivos
				-0.25, 0.30, -0.10,
				# C2: OCEAN - Extroversão (NA, 5HT, DA) -> Assertividade / confrontação ativa (Carver & Harmon-Jones, 2009)
				0.10, -0.05, 0.25,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA) -> Regulação emocional e foco metódico (Duckworth et al., 2007)
				-0.15, 0.25, 0.15,
				# C2: OCEAN - Abertura (NA, 5HT, DA) -> Busca de rotas alternativas reduz frustração rígida
				-0.10, 0.15, 0.10,
				# C3: Hofstede - UAI (NA, 5HT, DA) -> Intolerância a bloqueios e imprevistos
				0.25, -0.25, 0.05,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA) -> Contenção normativa da raiva aberta
				-0.15, 0.20, -0.05,
				# C4: Clima (D_heat, D_cold, L, U) -> Calor elevado é clássico catalisador de agressividade (Anderson, 2001)
				0.30, -0.25, 0.10,
				0.05, -0.05, 0.0,
				0.0, 0.05, 0.05,
				0.10, -0.10, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição) -> Aglomeração/ruído amplifica irritabilidade
				0.25, -0.20, 0.05,
				0.20, -0.20, 0.05,
				1.0,
				0.10, -0.10, 0.0,
				# C6: Sexo Biológico
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, obstacle_scale)
			
			GlobalSettings.log_debug("[7.1 OBSTACLE ALVO] NPC %d | Contexto: %s | Escala=%.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, social_role, obstacle_scale, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		7: # EXPECTATION (Antecipação / Vigilância Sustentada / Torre de Vigia)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Avalia continuamente todos os NPCs externos detectados no raio ampliado de vigia
			var watched_list: Array = zone.get("watched_bodies") if "watched_bodies" in zone else []
			var rivals_count: int = 0
			var allies_count: int = 0
			var social_tension_sum: float = 0.0
			
			for body in watched_list:
				if body != self and is_instance_valid(body) and "dna" in body:
					var aff = affinities.get(body.dna.id, 0.0)
					if aff < 0.0:
						rivals_count += 1
						# Viés de negatividade (Gray & McNaughton, 2000): antipatia eleva vigilância (+0.12 a +0.27)
						social_tension_sum += 0.12 + (-aff * 0.30)
					elif aff > 0.0:
						allies_count += 1
						# Social buffering contínuo (Cohen & Wills, 1985): aliado atenua tensão (0.0 a -0.15)
						social_tension_sum -= (aff * 0.30)
			
			# Base 0.85 com perímetro vazio; sobe continuamente com rivais e suaviza com aliados
			var watch_scale = clamp(0.85 + social_tension_sum, 0.70, 1.35)
			
			# Passa null no C7 diádico pois a afinidade de todos os agentes do perímetro já foi agregada em watch_scale
			var deltas = _calculate_7_factor_alpha_deltas(
				null,
				# C7: Pairwise Hostilidade / Aliança (zerados aqui; tratados de forma coletiva no perímetro acima)
				0.0, 0.0, 0.0,
				0.0, 0.0, 0.0,
				# C1: Drive Associado (Nenhum na EXPECTATION)
				"", 0.0, 0.0, 0.0,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA) -> Amplifica antecipação ansiosa (Gray & McNaughton, 2000)
				0.30, -0.30, -0.20,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA) -> Menor suspeita interpessoal
				-0.15, 0.15, 0.10,
				# C2: OCEAN - Extroversão (NA, 5HT, DA)
				-0.05, 0.10, 0.15,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA) -> Atenção disciplinada sem pânico (Warm et al., 2008)
				0.10, 0.10, 0.05,
				# C2: OCEAN - Abertura (NA, 5HT, DA) -> Curiosidade investigativa atenua ameaça
				-0.10, 0.10, 0.15,
				# C3: Hofstede - UAI (NA, 5HT, DA) -> Principal modulador cultural de vigilância diante do incerto
				0.35, -0.30, -0.20,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA) -> Proteção vigilante do território/grupo
				0.10, 0.05, -0.05,
				# C4: Clima (D_heat, D_cold, L, U) -> Baixa luminosidade (noite) aumenta tensão de vigia
				0.05, -0.05, -0.05,
				0.10, -0.05, -0.05,
				-0.25, 0.15, 0.10,
				0.05, -0.05, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.15, -0.15, -0.10,
				0.25, -0.20, -0.15,
				1.0,
				0.05, -0.05, -0.05,
				# C6: Sexo Biológico
				true
			)
			
			# Calcula a partir do snapshot de entrada da sentinela para permitir recálculo ao vivo sem acumular
			var shift_da = ((emo_base.da - 0.5) * watch_scale) + deltas.da
			var shift_h5 = ((emo_base.h5 - 0.5) * watch_scale) + deltas.h5
			var shift_na = ((emo_base.na - 0.5) * watch_scale) + deltas.na
			
			var f_da = clamp((1.0 - expectation_entry_nts.x) / 0.5, 0.0, 1.25) if shift_da >= 0.0 else clamp(expectation_entry_nts.x / 0.5, 0.0, 1.25)
			var f_h5 = clamp((1.0 - expectation_entry_nts.y) / 0.5, 0.0, 1.25) if shift_h5 >= 0.0 else clamp(expectation_entry_nts.y / 0.5, 0.0, 1.25)
			var f_na = clamp((1.0 - expectation_entry_nts.z) / 0.5, 0.0, 1.25) if shift_na >= 0.0 else clamp(expectation_entry_nts.z / 0.5, 0.0, 1.25)
			
			zone_alpha_DA = clamp(expectation_entry_nts.x + (shift_da * f_da), 0.0, 1.0)
			zone_alpha_5HT = clamp(expectation_entry_nts.y + (shift_h5 * f_h5), 0.0, 1.0)
			zone_alpha_NA = clamp(expectation_entry_nts.z + (shift_na * f_na), 0.0, 1.0)
			
			GlobalSettings.log_debug("[8.1 EXPECTATION VIGIA] NPC %d | Perímetro: %d riv, %d ali | Escala=%.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, rivals_count, allies_count, watch_scale, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		8: # SOCIAL_NEUTRAL (Hub Pairwise / Dinâmica Social Estocástica)
			var salient_partner: CharacterBody2D = null
			var max_abs_aff: float = -1.0
			var aff_sum: float = 0.0
			var partners_count: int = 0
			
			for occupant in zone.current_occupants:
				if occupant != self and is_instance_valid(occupant) and "dna" in occupant:
					var aff = affinities.get(occupant.dna.id, 0.0)
					aff_sum += aff
					partners_count += 1
					if abs(aff) > max_abs_aff:
						max_abs_aff = abs(aff)
						salient_partner = occupant
			
			var avg_aff = (aff_sum / float(partners_count)) if partners_count > 0 else 0.0
			
			# Vetores suavizados (Dunbar, 2010): modulam o humor sem forçar pétalas extremas
			var emo_base: Dictionary
			var context_tag: String
			if avg_aff > 0.05:
				emo_base = {"da": 0.62, "h5": 0.68, "na": 0.38} # 9.1 Encontro Amigável (Serenity/Acceptance)
				context_tag = "9.1 Amigável"
			elif avg_aff < -0.05:
				emo_base = {"da": 0.40, "h5": 0.35, "na": 0.65} # 9.2 Encontro Tenso (Annoyance/Apprehension)
				context_tag = "9.2 Tenso"
			else:
				emo_base = {"da": 0.50, "h5": 0.50, "na": 0.50} # 9.3 Cruzamento Neutro (Linha de base)
				context_tag = "9.3 Neutro"
			
			# Escala contida [0.60, 1.00] pois o foco da zona é o drive social e a matriz pairwise
			var social_scale = clamp(0.65 + (abs(avg_aff) * 0.60), 0.60, 1.00)
			
			var deltas = _calculate_7_factor_alpha_deltas(
				salient_partner,
				# C7: Pairwise Hostilidade (NA, 5HT, DA)
				0.25, -0.25, -0.15,
				# C7: Pairwise Aliança (NA, 5HT, DA)
				-0.15, 0.25, 0.20,
				# C1: Drive de Socialização - Saciação em grupo
				"social", -0.15, 0.25, 0.20,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA)
				0.20, -0.25, -0.15,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.15, 0.25, 0.15,
				# C2: OCEAN - Extroversão (NA, 5HT, DA) -> Engajamento e prazer social
				-0.05, 0.20, 0.25,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA)
				-0.10, 0.10, 0.05,
				# C2: OCEAN - Abertura (NA, 5HT, DA) -> Receptividade a diferentes perfis
				-0.10, 0.15, 0.15,
				# C3: Hofstede - UAI (NA, 5HT, DA)
				0.20, -0.20, -0.10,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA) -> Harmonia grupal
				-0.15, 0.25, 0.15,
				# C4: Clima (D_heat, D_cold, L, U)
				0.10, -0.10, -0.05,
				0.05, -0.05, 0.0,
				-0.05, 0.10, 0.10,
				0.05, -0.05, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição)
				0.15, -0.15, -0.10,
				0.20, -0.20, -0.15,
				1.0,
				0.05, -0.10, -0.05,
				# C6: Sexo Biológico
				true
			)
			
			# Calcula a partir de social_entry_nts para permitir recálculo ao vivo sem acumular
			var shift_da = ((emo_base.da - 0.5) * social_scale) + deltas.da
			var shift_h5 = ((emo_base.h5 - 0.5) * social_scale) + deltas.h5
			var shift_na = ((emo_base.na - 0.5) * social_scale) + deltas.na
			
			var f_da = clamp((1.0 - social_entry_nts.x) / 0.5, 0.0, 1.25) if shift_da >= 0.0 else clamp(social_entry_nts.x / 0.5, 0.0, 1.25)
			var f_h5 = clamp((1.0 - social_entry_nts.y) / 0.5, 0.0, 1.25) if shift_h5 >= 0.0 else clamp(social_entry_nts.y / 0.5, 0.0, 1.25)
			var f_na = clamp((1.0 - social_entry_nts.z) / 0.5, 0.0, 1.25) if shift_na >= 0.0 else clamp(social_entry_nts.z / 0.5, 0.0, 1.25)
			
			zone_alpha_DA = clamp(social_entry_nts.x + (shift_da * f_da), 0.0, 1.0)
			zone_alpha_5HT = clamp(social_entry_nts.y + (shift_h5 * f_h5), 0.0, 1.0)
			zone_alpha_NA = clamp(social_entry_nts.z + (shift_na * f_na), 0.0, 1.0)
			
			GlobalSettings.log_debug("[9.x SOCIAL ALVO] NPC %d | %s (avg_A=%.2f, Grupo=%d) | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, context_tag, avg_aff, partners_count + 1, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])
		9: # SLEEP_REST (Sono / Repouso Fisiológico / Descompressão Autonômica)
			var emo_base = _get_zone_emotion_vector(zone)
			
			# Sono individual (max_occupants = 1): sem parceiro diádico (Saper et al., 2005)
			var deltas = _calculate_7_factor_alpha_deltas(
				null,
				# C7: Pairwise (zerado em repouso individual)
				0.0, 0.0, 0.0,
				0.0, 0.0, 0.0,
				# C1: Drive de Energia - Profundidade proporcional ao débito de sono (Borbély, 1982)
				"energy", -0.15, 0.20, -0.10,
				# C2: OCEAN - Neuroticismo (NA, 5HT, DA) -> Sono ligeiramente mais leve/reativo
				0.15, -0.15, 0.0,
				# C2: OCEAN - Amabilidade (NA, 5HT, DA)
				-0.05, 0.10, 0.0,
				# C2: OCEAN - Extroversão (NA, 5HT, DA)
				0.0, 0.05, 0.05,
				# C2: OCEAN - Conscienciosidade (NA, 5HT, DA) -> Higiene do sono / descanso reparador
				-0.10, 0.15, -0.05,
				# C2: OCEAN - Abertura (NA, 5HT, DA)
				0.0, 0.05, 0.0,
				# C3: Hofstede - UAI (NA, 5HT, DA)
				0.10, -0.10, 0.0,
				# C3: Hofstede - Coletivismo (NA, 5HT, DA)
				-0.05, 0.10, 0.0,
				# C4: Clima (D_heat, D_cold, L, U) -> Calor extremo, frio e claridade diurna tornam o sono mais superficial
				0.20, -0.20, 0.05,
				0.15, -0.15, 0.0,
				0.15, -0.15, 0.05,
				0.10, -0.10, 0.0,
				# C5: Ambiente (Ruído, Ameaça, Escala N, Poluição) -> Barulho e insegurança prejudicam o repouso
				0.25, -0.25, 0.05,
				0.30, -0.30, 0.05,
				1.0,
				0.10, -0.15, 0.0,
				# C6: Sexo Biológico
				true
			)
			
			_compute_damped_zone_target(emo_base, deltas, 1.0)
			
			GlobalSettings.log_debug("[10.1 SLEEP ALVO] NPC %d | Energia: %.2f | Alvo (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				dna.id, needs.energy, zone_alpha_DA, zone_alpha_5HT, zone_alpha_NA
			])

func _get_zone_emotion_vector(zone: Area2D) -> Dictionary:
	match zone.zone_type:
		0: # NUTRITION (Alegria / Recompensa Consumptiva)
			return {"da": 0.85, "h5": 0.80, "na": 0.20}
		1: # SAFETY_HAVEN (Confiança / Segurança / Paz)
			return {"da": 0.20, "h5": 0.90, "na": 0.10}
		2: # FEAR_ALARM (Medo / Terror)
			return {"da": 0.80, "h5": 0.15, "na": 0.20}
		3: # EXPLORATION (Surpresa / Alerta Investigativo)
			return {"da": 0.85, "h5": 0.85, "na": 0.80}
		4: # DEPRIVATION (Tristeza / Luto / Frustração)
			return {"da": 0.15, "h5": 0.10, "na": 0.20}
		5: # REPULSION (Nojo / Aversão Sensorial)
			return {"da": 0.20, "h5": 0.80, "na": 0.85}
		6: # OBSTACLE (Raiva / Bloqueio de Meta)
			return {"da": 0.85, "h5": 0.15, "na": 0.85}
		7: # EXPECTATION (Antecipação / Vigilância Tensa)
			return {"da": 0.15, "h5": 0.15, "na": 0.90}
		8: # SOCIAL_NEUTRAL (Afiliação / Comunhão Social Moderada)
			return {"da": 0.62, "h5": 0.68, "na": 0.38}
		9: # SLEEP_REST (Sono / Letargia Recuperativa)
			return {"da": 0.20, "h5": 0.70, "na": 0.10}
			
	return {"da": 0.50, "h5": 0.50, "na": 0.50}

func _compute_damped_zone_target(emo_base: Dictionary, deltas: Dictionary, context_scale: float = 1.0) -> void:
	var shift_da = ((emo_base.da - 0.5) * context_scale) + deltas.da
	var shift_h5 = ((emo_base.h5 - 0.5) * context_scale) + deltas.h5
	var shift_na = ((emo_base.na - 0.5) * context_scale) + deltas.na
	
	var factor_da = clamp((1.0 - current_DA) / 0.5, 0.0, 1.25) if shift_da >= 0.0 else clamp(current_DA / 0.5, 0.0, 1.25)
	var factor_h5 = clamp((1.0 - current_5HT) / 0.5, 0.0, 1.25) if shift_h5 >= 0.0 else clamp(current_5HT / 0.5, 0.0, 1.25)
	var factor_na = clamp((1.0 - current_NA) / 0.5, 0.0, 1.25) if shift_na >= 0.0 else clamp(current_NA / 0.5, 0.0, 1.25)
	
	zone_alpha_DA = clamp(current_DA + (shift_da * factor_da), 0.0, 1.0)
	zone_alpha_5HT = clamp(current_5HT + (shift_h5 * factor_h5), 0.0, 1.0)
	zone_alpha_NA = clamp(current_NA + (shift_na * factor_na), 0.0, 1.0)

func _reset_modulators() -> void:
	zone_alpha_DA = 0.0
	zone_alpha_5HT = 0.0
	zone_alpha_NA = 0.0
	
	conflict_alpha_NA = 0.0
	conflict_alpha_5HT = 0.0
	conflict_alpha_DA = 0.0
	
	hunger_stimulus = false
	energy_stimulus = false
	social_stimulus = false
	safety_stimulus = false

# _physics_process: Calcular os needs
func _update_needs(scaled_delta: float):
	if is_dead: return
	
	# Seleciona as taxas corretas dependendo se estamos no modo de treino sem renderização (3000x) ou visual
	var h_decay = GlobalSettings.sens_h_decay
	
	var e_decay = GlobalSettings.sens_e_decay
	var e_recover = 0.0025
	
	var soc_decay = GlobalSettings.sens_soc_decay
	var soc_rec_1 = 0.002
	var soc_rec_2 = 0.001
	
	var safe_decay = GlobalSettings.sens_safe_decay
	var safe_rec = 0.0015
	
	# Ciclo de 20 min (1200s). 
	
	# Chegar ao nível crítico (0.7) 3 vezes em 10 minutos (600s).
	# Sentir fome a cada 200 segundos (~3.3 min) | Taxa: 0.7 / 200s = 0.0035
	if !hunger_stimulus:
		if hunger_fixo_reducao != 0.0: hunger_fixo_reducao = 0.0
		var decay_rate = h_decay * dna.hunger_rate_multiplier
		if energy_stimulus: decay_rate *= 0.85 # Dormindo gasta menos fome
		needs.hunger = clamp(needs.hunger + (scaled_delta * decay_rate), 0.0, 1.0)
	elif hunger_stimulus:
		if hunger_fixo_reducao == 0.0: hunger_fixo_reducao = needs.hunger
		
		# Consulta a eficiência dinâmica da zona de comida (1.0 se sozinho [1.1], 0.5 se partilhando [1.2])
		var nutrition_eff = 1.0
		for zone in active_zones:
			if is_instance_valid(zone) and zone.is_food_source:
				nutrition_eff = zone.get_nutrition_efficiency()
				break
		
		needs.hunger = clamp(needs.hunger - (scaled_delta * (hunger_fixo_reducao / 25.0) * nutrition_eff), 0.0, 1.0)
	
	# ENERGIA:
	# O NPC deve aguentar bem o dia, mas chegar à exaustão se não dormir na noite.
	if !energy_stimulus:
		if sleep_target_duration != 0.0: sleep_target_duration = 0.0
		var night_mult = 2.5 if GlobalSettings.is_night else 1.0
		needs.energy = clamp(needs.energy - (scaled_delta * e_decay * night_mult), 0.0, 1.0)
	elif energy_stimulus:
		# Recuperação constante enquanto a zona existir
		needs.energy = clamp(needs.energy + (scaled_delta * e_recover), 0.0, 1.0)
		
		# Despertar natural ao completar 99% de energia ou despertar biológico por fome/perigo (Saper et al., 2005)
		if needs.energy >= 0.99:
			_wake_up_from_sleep(true)
		elif (needs.hunger >= 0.80 and needs.energy >= max(dna.sleep_threshold, 0.35)) or (needs.safety <= 0.25 and needs.safety < needs.energy + 0.05):
			_wake_up_from_sleep(false)
	
	# SOCIAL:
	if !social_stimulus:
		if social_fixo_reducao != 0.0: social_fixo_reducao = 0.0
		if energy_stimulus: return
		
		var e_trait = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var col_trait = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
		var social_decay = 0.0
		var social_recovery = 0.0
		
		# O "Custo da Solidão" (Privação)
		# Quando o NPC está sozinho, a Extroversão atua como o motor de carência.
		# Quanto mais Extrovertido, mais rápido o drive de necessidade sobe.
		# NPCs Introvertidos são mais resilientes ao isolamento.
		if nearby_npcs_count == 0: social_decay = soc_decay * e_trait
		
		# O "Ganho da Interação" (Saciedade)
		# Quando em grupo, ambos os traços trabalham juntos para reduzir a carência:
		# Coletivismo sacia o drive pelo prazer do pertencimento/harmonia.
		# Extroversão sacia o drive pelo prazer do estímulo/interação ativa.
		if nearby_npcs_count > 0:
			# 4 combinações: 
			# (Ext+ COL+ = Saciedade plena)
			# (Ext+ COL- = Busca estímulo mas sem apego)
			# (Ext- COL+ = Conforto no grupo mas em silêncio)
			# (Ext- COL- = Indiferença social)
			var group_bonus = min(nearby_npcs_count * 0.2, 1.5) # Limita o bônus de multidão
			social_recovery = (soc_rec_1 * col_trait + soc_rec_2 * e_trait) * group_bonus
		
		# Sobe pela carência (decay) e desce pela interação (recovery)
		needs.social = clamp(needs.social + (scaled_delta * (social_decay - social_recovery)), 0.0, 1.0)
	elif social_stimulus:
		if social_fixo_reducao == 0.0: social_fixo_reducao = needs.social
		var group_size = 2
		for zone in active_zones:
			if is_instance_valid(zone) and zone.is_social_hub:
				group_size = max(2, zone.current_occupants.size())
				break
		var density_mult = clamp(0.85 + ((group_size - 2) * 0.12), 0.85, 1.35)
		var e_stim = dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var col_stim = dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
		var profile_mult = clamp(0.75 + (e_stim * 0.25) + (col_stim * 0.25), 0.75, 1.25)
		needs.social = clamp(needs.social - (scaled_delta * (social_fixo_reducao / 50.0) * density_mult * profile_mult), 0.0, 1.0)
	
	# SEGURANÇA:
	# Insegurança cresce lentamente se estiver sozinho.
	if !safety_stimulus:
		if safety_fixo_reducao != 0.0: safety_fixo_reducao = 0.0
		if energy_stimulus: return
		
		var n_trait = dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var uai_trait = dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
		
		if nearby_npcs_count == 0:
			var insecurity_rate = safe_decay * 1.4 * n_trait * (1.0 + uai_trait)
			if GlobalSettings.is_night: insecurity_rate *= 2.0
			needs.safety = clamp(needs.safety - (scaled_delta * insecurity_rate), 0.0, 1.0)
		else:
			var has_nearby_ally = false
			for body in $DetectionAreaNPCs.get_overlapping_bodies():
				if body != self and body.is_in_group("npcs") and "dna" in body:
					var aff_val = affinities.get(body.dna.id, 0.0) if GlobalSettings.enable_SocialAffinity else 0.0
					if aff_val >= 0.0:
						has_nearby_ally = true
						break
			if has_nearby_ally:
				needs.safety = clamp(needs.safety + (scaled_delta * safe_rec * 0.65), 0.0, 1.0)
			else:
				needs.safety = clamp(needs.safety - (scaled_delta * safe_decay * 0.5), 0.0, 1.0)
	elif safety_stimulus:
		if safety_fixo_reducao == 0.0: safety_fixo_reducao = 1.0 - needs.safety
		needs.safety = clamp(needs.safety + (scaled_delta * (safety_fixo_reducao / 45.0)), 0.0, 1.0)

# _update_areas_modulators: Identificar o setor quando NPC entra em zona de exploração
func _get_current_sector_id() -> int:
	# Largura e altura de cada quadrante
	var sector_w = GlobalSettings.screen_width / GRID_COLS
	var sector_h = GlobalSettings.screen_height / GRID_ROWS
	
	# Transforma a posição global em índice de coluna e linha
	var col = int(clamp(global_position.x / sector_w, 0, GRID_COLS - 1))
	var row = int(clamp(global_position.y / sector_h, 0, GRID_ROWS - 1))
	
	# Retorna um ID único para esse setor (ex: de 0 a 19)
	return row * GRID_COLS + col

# Atualiza a poluição do setor de forma gradual e contínua (evitando saltos bruscos)
func _update_sector_pollution(scaled_delta: float, sector_id: int):
	pollution_update_timer += scaled_delta
	if not sector_pollution_levels.has(sector_id):
		# Sorteia um valor inicial base para este setor recém-descoberto
		sector_pollution_levels[sector_id] = randf_range(0.0, 0.6)
	
	# A cada 5 segundos, o setor sofre uma flutuação climática/ambiental suave
	if pollution_update_timer >= 5.0:
		pollution_update_timer = 0.0
		var current_p = sector_pollution_levels[sector_id]
		# Variação pequena (-0.15 a +0.15) garantindo suavidade temporal
		var scaled_delta_p = randf_range(-0.15, 0.15)
		sector_pollution_levels[sector_id] = clamp(current_p + scaled_delta_p, 0.0, 1.0)

# _physics_process: Calcula os NTs aplicando a cinética tripartite homeostática
func _update_neurotransmitters(scaled_delta: float):
	# Se a zona acabou no meio de um freeze, mantém os NTs congelados
	if active_zones.is_empty() and is_in_any_personal_freeze():
		return
	
	var target_NA = 0.5
	var target_DA = 0.5
	var target_5HT = 0.5
	
	var has_started_zone = false
	for z in active_zones:
		if is_instance_valid(z) and z.current_occupants.size() >= z.min_occupants:
			has_started_zone = true
			break
	
	# Se estiver dentro de uma zona ativa já iniciada ou sob freeze/conflito
	if has_started_zone or is_in_any_personal_freeze():
		target_NA = zone_alpha_NA + conflict_alpha_NA
		target_DA = zone_alpha_DA + conflict_alpha_DA
		target_5HT = zone_alpha_5HT + conflict_alpha_5HT
		
		# Aplica os pesos de drive caso existam urgências ativas (exceto durante o sono)
		if GlobalSettings.enable_Drives and not energy_stimulus:
			target_NA += drive_weight_NA
			target_DA += drive_weight_DA
			target_5HT += drive_weight_5HT
	else:
		# Fora de zonas: Recuperação rumo à homeostase basal (Beta)
		var eff_dw_NA = drive_weight_NA if GlobalSettings.enable_Drives else 0.0
		var eff_dw_DA = drive_weight_DA if GlobalSettings.enable_Drives else 0.0
		var eff_dw_5HT = drive_weight_5HT if GlobalSettings.enable_Drives else 0.0
		
		target_NA = GlobalSettings.Beta_NA + (GlobalSettings.Alpha_NA * eff_dw_NA)
		target_DA = GlobalSettings.Beta_DA + (GlobalSettings.Alpha_DA * eff_dw_DA)
		target_5HT = GlobalSettings.Beta_5HT + (GlobalSettings.Alpha_5HT * eff_dw_5HT)
	
	target_NA = clamp(target_NA, 0.0, 1.0)
	target_DA = clamp(target_DA, 0.0, 1.0)
	target_5HT = clamp(target_5HT, 0.0, 1.0)
	
	var dist_NA = max(abs(target_NA - current_NA), 0.001)
	var dist_DA = max(abs(target_DA - current_DA), 0.001)
	var dist_5HT = max(abs(target_5HT - current_5HT), 0.001)
	
	# Fator 2.0 compensa a perda de velocidade da curva exponencial, garantindo chegada ao alvo
	var convergence_factor = 1.1
	var speed_NA = (dist_NA / current_effect_duration) * convergence_factor
	var speed_DA = (dist_DA / current_effect_duration) * convergence_factor
	var speed_5HT = (dist_5HT / current_effect_duration) * convergence_factor
	
	var recovery_active = is_recovering
	
	if recovery_active:
		var base_penalty = 0.25
		if energy_stimulus: base_penalty = 0.6
		var proximity_NA = clamp(abs(current_NA - 0.5) * 5.0, 0.1, 1.0)
		var proximity_DA = clamp(abs(current_DA - 0.5) * 5.0, 0.1, 1.0)
		var proximity_5HT = clamp(abs(current_5HT - 0.5) * 5.0, 0.1, 1.0)
		
		speed_NA *= base_penalty * proximity_NA
		speed_DA *= base_penalty * proximity_DA
		speed_5HT *= base_penalty * proximity_5HT
	
	current_NA = move_toward(current_NA, target_NA, scaled_delta * speed_NA)
	current_DA = move_toward(current_DA, target_DA, scaled_delta * speed_DA)
	current_5HT = move_toward(current_5HT, target_5HT, scaled_delta * speed_5HT)
	
	if recovery_active:
		var total_error = abs(current_NA - 0.5) + abs(current_DA - 0.5) + abs(current_5HT - 0.5)
		if total_error < 0.01 and is_recovering:
			current_effect_duration = 10.0
			is_recovering = false
	
	var euforia_rate = 0.01
	var all_needs_met = (needs.hunger < 0.15 and needs.energy > 0.85 and needs.safety > 0.85)
	if GlobalSettings.enable_Drives and all_needs_met: 
		current_5HT = clamp(current_5HT + (euforia_rate * scaled_delta), 0.0, 1.0)

# _physics_process: # Fome está no máximo ou energia no mínimo por muito tempo entra em colapso
func _check_biological_collapse(scaled_delta: float):
	if needs.hunger >= 1.0: starvation_timer += scaled_delta
	else: starvation_timer = move_toward(starvation_timer, 0.0, scaled_delta * 2)
	
	if needs.energy <= 0.0: exhaustion_timer += scaled_delta
	else: exhaustion_timer = move_toward(exhaustion_timer, 0.0, scaled_delta * 2)
	
	# Impacto no NT
	if starvation_timer > CRITICAL_THRESHOLD or exhaustion_timer > CRITICAL_THRESHOLD: _apply_biological_stress()

# _check_biological_collapse: O NPC fica preso em estados de raiva ou pânico (Plutchik)
func _apply_biological_stress():
	var stress_rate = 0.01
	current_NA = move_toward(current_NA, 1.0, stress_rate) # Sobe o estresse
	current_5HT = move_toward(current_5HT, 0.0, stress_rate) # Zera o bem-estar

# _physics_process: Gerencia a saúde biológica do NPC
func _update_vitality(scaled_delta: float):
	if is_dead: return
	
	var vitality_decay_base: float = 0.0001
	var vitality_recovery_rate: float = 0.00005
	
	# ESCALA DE DANOS COERENTE (Baseada nos Pesos Biológicos Fixos Ki)
	# Multiplica os pesos originais (0.2, 0.15, 0.1, 0.05) por 0.002
	var inc_safety: float = 0.0004  # Peso 0.20 (Maior prioridade = Maior punição à vida)
	var inc_energy: float = 0.0003  # Peso 0.15
	var inc_hunger: float = 0.0002  # Peso 0.10
	var inc_social: float = 0.0001  # Peso 0.05 (Menor prioridade = Dano mais leve)
	
	var total_decay_mult: float = 0.0
	var is_in_critical_state: bool = false
	
	# Verificação dos estados críticos (Mantido seu limiar de 97.5% e 2.5%)
	if needs.safety <= 0.025:
		total_decay_mult += inc_safety
		is_in_critical_state = true
	if needs.energy <= 0.025:
		total_decay_mult += inc_energy
		is_in_critical_state = true
	if needs.hunger >= 0.975:
		total_decay_mult += inc_hunger
		is_in_critical_state = true
	if needs.social >= 0.975:
		total_decay_mult += inc_social
		is_in_critical_state = true
	
	# Aplicação de Dano ou Recuperação
	if is_in_critical_state:
		var damage = (vitality_decay_base + total_decay_mult) * scaled_delta
		vitality = clamp(vitality - damage, 0.0, 1.0)
		
		# Lógica de Agonia / Luta ou Fuga (Aumento de NA quando a vida cai abaixo de 50%)
		if vitality < 0.5:
			var agony_intensity = (0.5 - vitality) / 0.5
			var agony_speed_val = 0.01
			var agony_speed = scaled_delta * agony_speed_val * agony_intensity
			
			current_NA = move_toward(current_NA, 1.0, agony_speed)
	else: 
		# Recuperação: Totalmente fora de perigo
		vitality = clamp(vitality + (vitality_recovery_rate * scaled_delta), 0.0, 1.0)
	
	if vitality <= 0.0: 
		_die()

# _update_vitality: NPC morre
func _die():
	is_dead = true
	velocity = Vector2.ZERO
	target_zone = null
	_animated_sprite.stop()
	modulate = Color(0.2, 0.2, 0.2, 0.8)
	
	# Zera os neurotransmissores e necessidades para o log final ficar limpo
	current_DA = 0.0
	current_5HT = 0.0
	current_NA = 0.0
	for need in needs.keys(): needs[need] = 0.0
	
	current_dominant_drive = "idle"
	_apply_drive_weights(current_dominant_drive)
	
	GlobalSettings.log_debug("NPC ", dna.id, " morreu. Registrando falência no log.")

# _physics_process: Atualizar barras de NTs
func _update_ui():
	barra_id.text = "ID:%d %s\nPlutchik: %s" % [dna.id, current_dominant_drive, emotion_plutchik]
	
	barra_vitality.value = vitality
	barra_vitality_label.text = "VIT: %.3f" % vitality
	
	barra_NA.value = current_NA
	barra_DA.value = current_DA
	barra_5HT.value = current_5HT
	
	barra_NA_label.text = "NA: %.3f" % current_NA
	barra_DA_label.text = "DA: %.3f" % current_DA
	barra_5HT_label.text = "5HT: %.3f" % current_5HT
	
	barra_hunger.value = needs.hunger
	barra_energy.value = needs.energy
	barra_social.value = needs.social
	barra_safety.value = needs.safety
	
	barra_hunger_label.text = "Hunger: %.3f" % needs.hunger
	barra_energy_label.text = "Energy: %.3f" % needs.energy
	barra_social_label.text = "Social: %.3f" % needs.social
	barra_safety_label.text = "Safety: %.3f" % needs.safety

# _physics_process: Tradução para Plutchik’s Wheel of Emotions
func _update_plutchik_emotion() -> void:
	if is_dead:
		emotion_plutchik = "Dead"
		return
	
	var d = current_DA
	var s = current_5HT
	var n = current_NA
	
	var current_state = Vector3(d, s, n)
	var homeostasis_center = Vector3(0.5, 0.5, 0.5)
	
	if current_state.distance_to(homeostasis_center) < 0.16:
		emotion_plutchik = "Homeostasis"
		return
	
	# Vértices do Cubo de Lovheim adaptados para a Roda de Emoções de Plutchik
	var extreme_centers = {
		"Ecstasy": Vector3(1, 1, 0),      # Família Alegria (Amarelo)
		"Admiration": Vector3(0, 1, 0),   # Família Confiança (Verde-Claro)
		"Loathing": Vector3(0, 1, 1),     # Família Nojo (Verde-Escuro)
		"Amazement": Vector3(1, 1, 1),    # Família Surpresa (Azul-Claro)
		"Grief": Vector3(0, 0, 0),        # Família Tristeza (Azul-Escuro)
		"Terror": Vector3(1, 0, 0),       # Família Medo (Roxo)
		"Rage": Vector3(1, 0, 1),         # Família Raiva (Vermelho)
		"Vigilance": Vector3(0, 0, 1)     # Família Antecipação (Laranja)
	}
	
	# Cálculo da menor distância para descobrir a pétala
	var closest_family = ""
	var min_dist = 999.0
	for family in extreme_centers.keys():
		var dist = current_state.distance_to(extreme_centers[family])
		if dist < min_dist:
			min_dist = dist
			closest_family = family
	
	# Cálculo da intensidade para saber a distância da homeostase
	# O raio máximo possível é sqrt(0.5^2 * 3) ≈ 0.866
	# Baixa (0.05 a 0.25): Ocupa cerca de 23% do caminho até o extremo.
	# Média (0.25 a 0.5): Ocupa o "meio de campo" (até 57% do caminho).
	# Alta (> 0.5): Representa o terço final do cubo (os estados realmente intensos).
	var intensity_radius = current_state.distance_to(homeostasis_center)
	
	if intensity_radius > 0.70:
		match closest_family:
			"Ecstasy": emotion_plutchik = "Ecstasy" # Êxtase
			"Admiration": emotion_plutchik = "Admiration" # Admiração
			"Loathing": emotion_plutchik = "Loathing" # Repulsa
			"Amazement": emotion_plutchik = "Amazement" # Espanto
			"Grief": emotion_plutchik = "Grief" # Sofrimento
			"Terror": emotion_plutchik = "Terror" # Pavor
			"Rage": emotion_plutchik = "Rage" # Fúria
			"Vigilance": emotion_plutchik = "Vigilance" # Vigilância
	elif intensity_radius > 0.53:
		match closest_family:
			"Ecstasy": emotion_plutchik = "Joy" # Alegria
			"Admiration": emotion_plutchik = "Trust" # Confiança
			"Loathing": emotion_plutchik = "Disgust" # Nojo
			"Amazement": emotion_plutchik = "Surprise" # Surpresa
			"Grief": emotion_plutchik = "Sadness" # Tristeza
			"Terror": emotion_plutchik = "Fear" # Medo
			"Rage": emotion_plutchik = "Anger" # Raiva
			"Vigilance": emotion_plutchik = "Anticipation" # Antecipação
	else:
		match closest_family:
			"Ecstasy": emotion_plutchik = "Serenity" # Serenidade
			"Admiration": emotion_plutchik = "Acceptance" # Aceitação
			"Loathing": emotion_plutchik = "Boredom" # Tédio
			"Amazement": emotion_plutchik = "Distraction" # Distração
			"Grief": emotion_plutchik = "Pensiveness" # Melancolia
			"Terror": emotion_plutchik = "Apprehension" # Apreensão
			"Rage": emotion_plutchik = "Annoyance" # Chateação
			"Vigilance": emotion_plutchik = "Interest" # Interesse

# Signal: Stimulus Zone
func _on_area_2d_area_entered(area: Area2D):
	if energy_stimulus: return
	
	if area.is_in_group("stimulus_zones"):
		if not active_zones.has(area):
			expectation_entry_nts = Vector3(current_DA, current_5HT, current_NA)
			social_entry_nts = Vector3(current_DA, current_5HT, current_NA)
			var occupied = area.try_occupy(self)
			if occupied:
				active_zones.append(area)
			else:
				# Bate e volta: Rejeitado por estar cheia ou por fuga
				if target_zone == area:
					target_zone = null
				
				# Inverte o vetor de movimento para longe do centro da zona
				var push_away = (global_position - area.global_position).normalized()
				if push_away == Vector2.ZERO:
					push_away = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
				
				wander_direction = push_away
				velocity = wander_direction * speed

# Signal: Stimulus Zone
func _on_area_2d_area_exited(area: Area2D):
	if active_zones.has(area): 
		active_zones.erase(area)
	
	if area.get_instance_id() == current_exploration_zone_id: 
		visited_sectors[_get_current_sector_id()] = true
		current_exploration_zone_id = -1
	
	# Se saiu de todas as zonas, limpa os alvos para permitir retorno à homeostase
	if active_zones.is_empty() and not is_in_any_personal_freeze():
		_reset_modulators()

# Signal: NPC
func _on_detection_area_body_entered(body):
	if body != self and body.is_in_group("npcs"):
		nearby_npcs_count += 1

# Signal: NPC
func _on_detection_area_body_exited(body):
	if body != self and body.is_in_group("npcs"):
		nearby_npcs_count = max(0, nearby_npcs_count - 1)
