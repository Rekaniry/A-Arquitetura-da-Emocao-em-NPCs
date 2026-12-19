extends Area2D

# --- Tipagem Oficial das 10 Zonas Definitivas ---
enum ZoneType {
	NUTRITION,      # 1. Alegria (Fome / Partilha / Disputa / Fuga por Personalidade)
	SAFETY_HAVEN,   # 2. Confiança (Segurança / Encaramento por baixa afinidade)
	FEAR_ALARM,     # 3. Medo Fóbico (Alarme / Paralisia / Terror)
	EXPLORATION,    # 4. Surpresa (Novidade / Sobrecarga intrapessoal)
	DEPRIVATION,    # 5. Tristeza (Carência / Suporte social / Ruminação)
	REPULSION,      # 6. Nojo (Contaminação / Contato tóxico)
	OBSTACLE,       # 7. Raiva (Frustração de metas / Sorteios de superação a cada 3s)
	EXPECTATION,    # 8. Antecipação (Patrulha / Súbito aparecimento)
	SOCIAL_NEUTRAL, # 9. Social (Hub Pairwise estocástico)
	SLEEP_REST      # 10. Sono (Recuperação de energia)
}

@export var zone_type: ZoneType = ZoneType.NUTRITION

# Atalhos de compatibilidade para os 4 drives fisiológicos
var is_food_source: bool = false
var is_rest_zone: bool = false
var is_social_hub: bool = false
var is_safe_haven: bool = false

# --- Configurações de Ocupação e Temporalidade ---
@export var max_occupants: int = 2
@export var min_occupants: int = 1
@export var current_occupants: Array = []

@export var duration_seconds: float = 30.0
@export var lifetime_seconds: float = 60.0
var time_active: float = 0.0

var max_wait_time: float = 15.0
var wait_timer: float = 0.0

# Controle Cinético (Freeze & Step Shock)
var is_frozen: bool = false
var freeze_timer: float = 0.0
var freeze_duration: float = 0.0

# Controle de Ruminação Depressiva da Zona de Privação (5.2 - Nolen-Hoeksema et al., 2008)
var deprivation_rumination_timers: Dictionary = {}
var has_extended_deprivation: bool = false

# Controle do Perímetro de Vigia da Zona de Expectativa (8.1 e 8.2)
var watch_area: Area2D = null
var watched_bodies: Array = []
var watch_intruder_timers: Dictionary = {}
var alerted_intruders: Dictionary = {}

# Controle de evolução Pairwise do Hub Social (9.1 a 9.3 - Gottman & Levenson, 1992)
var social_initial_affinities: Dictionary = {}

# Controle de rastreamento Pairwise da Zona de Nutrição (1.2 a 1.4)
var nutrition_entry_hunger: Dictionary = {}
var nutrition_was_reconciled: bool = false
var nutrition_share_start_time: float = -1.0

# Controle de rastreamento Pairwise da Zona de Confiança (2.1 e 2.2)
var safety_entry_levels: Dictionary = {}
var safety_co_presence_start_time: float = -1.0

# Controle de rastreamento Pairwise da Zona de Medo Fóbico (3.1 e 3.3)
var fear_co_presence_start_time: float = -1.0

# Controle de rastreamento Pairwise da Zona de Exploração (4.1 e 4.3)
var exploration_co_presence_start_time: float = -1.0

# Controle de rastreamento Pairwise da Zona de Privação (5.1 a 5.3)
var deprivation_co_presence_start_time: float = -1.0

# Controle de rastreamento Pairwise da Zona de Repulsão (6.1 e 6.2)
var repulsion_co_presence_start_time: float = -1.0

# Controle de rastreamento Pairwise da Zona de Obstáculo (7.2 e 7.3)
var obstacle_co_presence_start_time: float = -1.0

# Temporizadores para os testes probabilísticos de Step Shock
var shock_check_timer: float = 0.0
var shock_check_interval: float = 5.0

@onready var label = $UI_Container/Label
@onready var progress_bar = $UI_Container/ProgressBar
@onready var sprite = $Sprite2D
@onready var collision = $CollisionShape2D

func _ready():
	add_to_group("stimulus_zones")
	_configure_zone_by_type()
	_apply_visual_modulation()
	
	if zone_type == ZoneType.EXPECTATION:
		_setup_expectation_watch_area()
	
	if global_position.y < 150.0:
		label.position.y = 55.0
		progress_bar.position.y = 79.0
	
	progress_bar.max_value = duration_seconds
	progress_bar.value = 0
	progress_bar.visible = false

func _process(delta):
	if Engine.time_scale == 0.0: return
	
	var scaled_delta = delta * GlobalSettings.training_speed_multiplier
	
	if current_occupants.is_empty():
		time_active += scaled_delta
		if time_active >= lifetime_seconds: queue_free()
		return
	
	if is_frozen:
		_handle_freeze_logic(scaled_delta)
		return
	
	if current_occupants.size() < min_occupants: 
		_handle_waiting_logic(scaled_delta)
	else: 
		_handle_consumption_logic(scaled_delta)
		_handle_zone_step_shocks(scaled_delta)
		
		if zone_type == ZoneType.DEPRIVATION:
			_handle_deprivation_rumination(scaled_delta)
	
	_update_transparency(scaled_delta)

# --- Configuração Inicial Baseada nas 10 Zonas ---
func _configure_zone_by_type():
	is_food_source = false
	is_rest_zone = false
	is_social_hub = false
	is_safe_haven = false
	
	match zone_type:
		ZoneType.NUTRITION:
			is_food_source = true
			max_occupants = 2
			duration_seconds = 25.0
			shock_check_interval = 9999.0
		ZoneType.SAFETY_HAVEN:
			is_safe_haven = true
			max_occupants = 2
			duration_seconds = 45.0
			shock_check_interval = 9999.0
		ZoneType.FEAR_ALARM:
			duration_seconds = 15.0
			shock_check_interval = 3.5
		ZoneType.EXPLORATION:
			duration_seconds = 20.0
			shock_check_interval = 4.5
		ZoneType.DEPRIVATION:
			duration_seconds = 30.0
			shock_check_interval = 4.5
		ZoneType.REPULSION:
			duration_seconds = 20.0
			shock_check_interval = 4.5
		ZoneType.OBSTACLE:
			duration_seconds = 30.0
			shock_check_interval = 2.8
		ZoneType.EXPECTATION:
			max_occupants = 1
			duration_seconds = 30.0
			shock_check_interval = 1.0
		ZoneType.SOCIAL_NEUTRAL:
			is_social_hub = true
			min_occupants = 2
			max_occupants = 6
			duration_seconds = 75.0
			shock_check_interval = 1.0
		ZoneType.SLEEP_REST:
			is_rest_zone = true
			max_occupants = 1
			duration_seconds = 400.0
			shock_check_interval = 9999.0

# --- Modulação Visual por Tipo de Zona ---
func _apply_visual_modulation():
	match zone_type:
		ZoneType.NUTRITION: modulate = Color.GOLD
		ZoneType.SAFETY_HAVEN: modulate = Color.DARK_GREEN
		ZoneType.FEAR_ALARM: modulate = Color.DARK_VIOLET
		ZoneType.EXPLORATION: modulate = Color.CYAN
		ZoneType.DEPRIVATION: modulate = Color.ROYAL_BLUE
		ZoneType.REPULSION: modulate = Color.DARK_OLIVE_GREEN
		ZoneType.OBSTACLE: modulate = Color.CRIMSON
		ZoneType.EXPECTATION: modulate = Color.DARK_ORANGE
		ZoneType.SOCIAL_NEUTRAL: modulate = Color.DEEP_SKY_BLUE
		ZoneType.SLEEP_REST: modulate = Color.REBECCA_PURPLE
	
	label.text = ZoneType.keys()[zone_type].capitalize()

func _setup_expectation_watch_area() -> void:
	watch_area = Area2D.new()
	watch_area.name = "WatchPerimeterArea"
	watch_area.collision_layer = 0
	watch_area.collision_mask = collision_mask
	watch_area.monitoring = true
	watch_area.monitorable = false
	
	var watch_shape = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	var base_radius = 50.0
	if collision and collision.shape is CircleShape2D:
		base_radius = collision.shape.radius
	circle.radius = base_radius * 2.8
	watch_shape.shape = circle
	
	watch_area.add_child(watch_shape)
	add_child(watch_area)
	
	watch_area.body_entered.connect(_on_watch_area_body_entered)
	watch_area.body_exited.connect(_on_watch_area_body_exited)

func _on_watch_area_body_entered(body: Node2D) -> void:
	if body.is_in_group("npcs") and not watched_bodies.has(body):
		watched_bodies.append(body)
		watch_intruder_timers[body] = 0.0
		# Atualiza o alvo tônico da sentinela se houver alguém de guarda no núcleo
		if not current_occupants.is_empty():
			var sentinel = current_occupants[0]
			if is_instance_valid(sentinel) and body != sentinel and sentinel.has_method("_apply_active_zone_target"):
				sentinel._apply_active_zone_target(self)

func _on_watch_area_body_exited(body: Node2D) -> void:
	if not current_occupants.is_empty():
		var sentinel = current_occupants[0]
		if is_instance_valid(sentinel) and body != sentinel and body.is_in_group("npcs") and not body.is_dead:
			var dwell = watch_intruder_timers.get(body, 0.0)
			if dwell >= 1.0 and not alerted_intruders.has(body):
				if sentinel.has_method("apply_expectation_pairwise_outcome"):
					sentinel.apply_expectation_pairwise_outcome(body, "WATCH_BRIEF_GLANCE")
	
	if watched_bodies.has(body):
		watched_bodies.erase(body)
	watch_intruder_timers.erase(body)
	alerted_intruders.erase(body)
	if not current_occupants.is_empty():
		var sentinel = current_occupants[0]
		if is_instance_valid(sentinel) and body != sentinel and sentinel.has_method("_apply_active_zone_target"):
			sentinel._apply_active_zone_target(self)

func get_nutrition_efficiency() -> float:
	if zone_type != ZoneType.NUTRITION: return 1.0
	var active_friends = max(0, current_occupants.size() - 1)
	return 1.0 / (1.0 + float(active_friends))

func try_occupy(npc: CharacterBody2D) -> bool:
	if current_occupants.size() < max_occupants:
		if not current_occupants.has(npc):
			# --- REGRA 1.4 DA ZONA DE NUTRIÇÃO (Fuga Bidirecional: Risco A_ij + 7 Fatores) ---
			if zone_type == ZoneType.NUTRITION and not current_occupants.is_empty():
				var existing_npc = current_occupants[0]
				
				# 1. Avaliação do NPC 2 (Quem está tentando entrar)
				var propensity_npc2 = npc._calculate_conflict_flight_propensity(existing_npc)
				if randf() * 100.0 < propensity_npc2:
					GlobalSettings.log_debug("[1.4 FUGA ENTRADA] NPC ", npc.dna.id, " desistiu ao ver NPC ", existing_npc.dna.id, " | Prop: ", propensity_npc2)
					npc.apply_step_shock({"da": 0.2, "h5": -0.5, "na": 0.5})
					if npc.has_method("apply_nutrition_pairwise_outcome"):
						npc.apply_nutrition_pairwise_outcome(existing_npc, "FLIGHT_ENTRY")
					_push_npc_out(npc)
					return false # NPC 2 rejeita a zona e foge
				
				# 2. Avaliação do NPC 1 (Quem já está dentro)
				var propensity_npc1 = existing_npc._calculate_conflict_flight_propensity(npc)
				if randf() * 100.0 < propensity_npc1:
					GlobalSettings.log_debug("[1.4 FUGA EXPULSÃO] NPC ", existing_npc.dna.id, " fugiu da zona com a chegada de NPC ", npc.dna.id, " | Prop: ", propensity_npc1)
					existing_npc.apply_step_shock({"da": 0.2, "h5": -0.5, "na": 0.5})
					if existing_npc.has_method("apply_nutrition_pairwise_outcome"):
						existing_npc.apply_nutrition_pairwise_outcome(npc, "FLIGHT_EXPELLED")
					_push_npc_out(existing_npc)
					nutrition_entry_hunger.erase(existing_npc)
					current_occupants.erase(existing_npc) # NPC 1 foge e desocupa o espaço
			
			# --- Regra da Zona de Nutrição: Conflito com rival já presente (1.3) ---
			var triggered_conflict = false
			if zone_type == ZoneType.NUTRITION and not current_occupants.is_empty():
				var existing_npc = current_occupants[0]
				var aff_val = existing_npc.affinities.get(npc.dna.id, 0.0)
				GlobalSettings.log_debug("[NUTRITION] NPC ", npc.dna.id, " entrou com NPC ", existing_npc.dna.id, " | A_ij = ", aff_val)
				
				if aff_val < 0.0:
					triggered_conflict = true
					is_frozen = true
					freeze_duration = 4.0
					GlobalSettings.log_debug("   -> [1.3 FREEZE] Conflito iniciado por 4s!")
					existing_npc.apply_nutrition_conflict_pressure(npc)
					npc.apply_nutrition_conflict_pressure(existing_npc)
				else:
					GlobalSettings.log_debug("   -> [1.2 DIRETO] Afinidade >= 0, partilha sem conflito.")
			
			# --- Regra da Zona de Confiança (Safety Haven): Encaramento por baixa afinidade (2.2) ---
			if zone_type == ZoneType.SAFETY_HAVEN and not current_occupants.is_empty():
				var existing_npc = current_occupants[0]
				var aff_val = existing_npc.affinities.get(npc.dna.id, 0.0)
				GlobalSettings.log_debug("[SAFETY] NPC ", npc.dna.id, " entrou no refúgio com NPC ", existing_npc.dna.id, " | A_ij = ", aff_val)
				
				if aff_val < 0.0:
					triggered_conflict = true
					is_frozen = true
					freeze_duration = 5.0
					GlobalSettings.log_debug("   -> [2.2 FREEZE] Encaramento iniciado por 5s! Suspeita/vigilância ativa.")
					existing_npc.apply_safety_staring_pressure(npc)
					npc.apply_safety_staring_pressure(existing_npc)
				else:
					GlobalSettings.log_debug("   -> [2.1 DIRETO] Afinidade >= 0, co-presença pacífica no refúgio.")
			
			# --- Regra de Reflexão (FEAR_ALARM e EXPLORATION): Reflete entrada se houver alguém em Freeze ---
			if zone_type == ZoneType.FEAR_ALARM or zone_type == ZoneType.EXPLORATION:
				for occupant in current_occupants:
					if is_instance_valid(occupant) and occupant.has_method("is_in_any_personal_freeze") and occupant.is_in_any_personal_freeze():
						GlobalSettings.log_debug("[%s] Entrada refletida para NPC %d (ocupante em Freeze)." % [ZoneType.keys()[zone_type], npc.dna.id])
						return false
			
			# --- Regra da Zona de Sono (SLEEP_REST): Sono completo se crítico ou avaliação de soneca (10.1) ---
			if zone_type == ZoneType.SLEEP_REST and npc.has_method("evaluate_sleep_entry"):
				var sleep_eval = npc.evaluate_sleep_entry()
				if not sleep_eval.get("should_sleep", false):
					return false
				var planned_dur = sleep_eval.get("duration", 100.0)
				npc.sleep_target_duration = planned_dur
				set_custom_duration(planned_dur)
				GlobalSettings.log_debug("[10.1 SLEEP ENTRADA] NPC %d iniciou %s | Energia: %.2f | Duração: %.1fs (%.1fh sim)" % [
					npc.dna.id, sleep_eval.get("type", "SONO"), npc.needs.energy, planned_dur, planned_dur / 50.0
				])
			
			current_occupants.append(npc)
			
			if zone_type == ZoneType.NUTRITION:
				nutrition_entry_hunger[npc] = npc.needs.get("hunger", 0.5)
				if current_occupants.size() == 2:
					nutrition_share_start_time = progress_bar.value
			
			if zone_type == ZoneType.SAFETY_HAVEN:
				safety_entry_levels[npc] = npc.needs.get("safety", 1.0)
				if current_occupants.size() == 2:
					safety_co_presence_start_time = progress_bar.value
			
			if zone_type == ZoneType.FEAR_ALARM and current_occupants.size() == 2:
				fear_co_presence_start_time = progress_bar.value
			
			if zone_type == ZoneType.EXPLORATION and current_occupants.size() == 2:
				exploration_co_presence_start_time = progress_bar.value
			
			if zone_type == ZoneType.DEPRIVATION and current_occupants.size() == 2:
				deprivation_co_presence_start_time = progress_bar.value
			
			if zone_type == ZoneType.REPULSION and current_occupants.size() == 2:
				repulsion_co_presence_start_time = progress_bar.value
			
			if zone_type == ZoneType.OBSTACLE and current_occupants.size() == 2:
				obstacle_co_presence_start_time = progress_bar.value
			
			if zone_type == ZoneType.SOCIAL_NEUTRAL:
				for other in current_occupants:
					if other != npc and is_instance_valid(other) and "dna" in other:
						var key_ab = "%d->%d" % [npc.dna.id, other.dna.id]
						var key_ba = "%d->%d" % [other.dna.id, npc.dna.id]
						if not social_initial_affinities.has(key_ab):
							social_initial_affinities[key_ab] = npc.affinities.get(other.dna.id, 0.0)
						if not social_initial_affinities.has(key_ba):
							social_initial_affinities[key_ba] = other.affinities.get(npc.dna.id, 0.0)
			
			# Se não houve conflito, aplica imediatamente o alvo normal da zona (1.1 Solitário ou 1.2 Partilha)
			if not triggered_conflict:
				if zone_type == ZoneType.SOCIAL_NEUTRAL:
					# Só inicia a modulação neuroquímica da conversa quando houver pelo menos 2 ocupantes
					if current_occupants.size() >= min_occupants:
						for occ in current_occupants:
							if is_instance_valid(occ) and occ.has_method("_apply_active_zone_target"):
								if current_occupants.size() == min_occupants or occ == npc:
									occ.social_entry_nts = Vector3(occ.current_DA, occ.current_5HT, occ.current_NA)
								occ._apply_active_zone_target(self)
				else:
					if npc.has_method("_apply_active_zone_target"):
						npc._apply_active_zone_target(self)
					
					# Se entrou em partilha (1.2), co-presença fóbica (3.1), co-exploração (4.1), privação (5.1), repulsão (6.1) ou obstáculo (7.1), atualiza o 1º ocupante
					if (zone_type == ZoneType.NUTRITION or zone_type == ZoneType.FEAR_ALARM or zone_type == ZoneType.EXPLORATION or zone_type == ZoneType.DEPRIVATION or zone_type == ZoneType.REPULSION or zone_type == ZoneType.OBSTACLE) and current_occupants.size() == 2:
						var first_npc = current_occupants[0]
						if is_instance_valid(first_npc) and first_npc.has_method("_apply_active_zone_target"):
							first_npc._apply_active_zone_target(self)
			
			return true
	return false

func _handle_waiting_logic(scaled_delta):
	wait_timer += scaled_delta
	progress_bar.visible = false
	if wait_timer >= max_wait_time:
		_eject_disappointed_npcs()

func _eject_disappointed_npcs():
	for npc in current_occupants:
		if is_instance_valid(npc): npc.cancel_target()
	
	deprivation_rumination_timers.clear()
	social_initial_affinities.clear()
	
	nutrition_entry_hunger.clear()
	safety_entry_levels.clear()
	
	current_occupants.clear()
	queue_free()

func _handle_consumption_logic(scaled_delta):
	wait_timer = 0.0
	progress_bar.visible = true
	progress_bar.value += scaled_delta
	if progress_bar.value >= duration_seconds:
		_handle_zone_completion()
		queue_free()

func _handle_freeze_logic(scaled_delta):
	freeze_timer += scaled_delta
	
	if freeze_timer >= freeze_duration:
		is_frozen = false
		freeze_timer = 0.0
		
		if zone_type == ZoneType.NUTRITION and current_occupants.size() == 2:
			_resolve_nutrition_conflict()
		elif zone_type == ZoneType.SAFETY_HAVEN and current_occupants.size() == 2:
			_resolve_safety_staring_conflict()

func _resolve_nutrition_conflict():
	if current_occupants.size() < 2: return
	var npc_a = current_occupants[0]
	var npc_b = current_occupants[1]
	
	var prop_a = npc_a._calculate_conflict_flight_propensity(npc_b) if npc_a.has_method("_calculate_conflict_flight_propensity") else 50.0
	var prop_b = npc_b._calculate_conflict_flight_propensity(npc_a) if npc_b.has_method("_calculate_conflict_flight_propensity") else 50.0
	
	var agr_a = (npc_a.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5) if npc_a.has_method("get") and npc_a.dna else 0.5
	var agr_b = (npc_b.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5) if npc_b.has_method("get") and npc_b.dna else 0.5
	var col_a = (npc_a.dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5) if npc_a.has_method("get") and npc_a.dna else 0.5
	var col_b = (npc_b.dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5) if npc_b.has_method("get") and npc_b.dna else 0.5
	
	# Chance de resolução pacífica (Partilha - 1.2) modulada por Amabilidade e Coletivismo conjuntos
	var peaceful_chance = ((agr_a + agr_b) * 0.3 + (col_a + col_b) * 0.2)
	var roll = randf()
	GlobalSettings.log_debug("[RESOLVE 1.3] NPC ", npc_a.dna.id, " vs NPC ", npc_b.dna.id, " | Chance Paz: ", peaceful_chance, " | Sorteio: ", roll)
	
	# Finaliza o estado de freeze e limpa os deltas residuais de conflito nos dois NPCs
	for n in [npc_a, npc_b]:
		if is_instance_valid(n):
			n.conflict_alpha_NA = 0.0
			n.conflict_alpha_5HT = 0.0
			n.conflict_alpha_DA = 0.0
	
	if roll < peaceful_chance:
		# --- DESFECHO 1.2: PARTILHA PACÍFICA ---
		nutrition_was_reconciled = true
		npc_a.apply_step_shock({"da": 0.1, "h5": 0.2, "na": -0.1})
		npc_b.apply_step_shock({"da": 0.1, "h5": 0.2, "na": -0.1})
		
		# Ambos travam seus alvos de partilha pacífica
		if npc_a.has_method("_apply_active_zone_target"): npc_a._apply_active_zone_target(self)
		if npc_b.has_method("_apply_active_zone_target"): npc_b._apply_active_zone_target(self)
	else:
		# --- DESFECHO 1.1: CONFLITO NEGATIVO / FUGA DE UM DOS RIVAIS ---
		var loser = npc_b if prop_b >= prop_a else npc_a
		var winner = npc_a if loser == npc_b else npc_b
		
		if is_instance_valid(loser) and loser.has_method("apply_nutrition_pairwise_outcome"):
			loser.apply_nutrition_pairwise_outcome(winner, "CONFLICT_LOSER", nutrition_entry_hunger.get(loser, -1.0))
		if is_instance_valid(winner) and winner.has_method("apply_nutrition_pairwise_outcome"):
			winner.apply_nutrition_pairwise_outcome(loser, "CONFLICT_WINNER", nutrition_entry_hunger.get(winner, -1.0))
		
		nutrition_entry_hunger.erase(loser)
		current_occupants.erase(loser)
		loser.apply_step_shock({"da": 0.2, "h5": -0.5, "na": 0.5})
		_push_npc_out(loser)
		
		# O vencedor permanece sozinho na zona e trava seu alvo de Consumo Solitário (1.1)
		if winner.has_method("_apply_active_zone_target"):
			winner._apply_active_zone_target(self)

func _resolve_safety_staring_conflict():
	if current_occupants.size() < 2: return
	var npc_a = current_occupants[0]
	var npc_b = current_occupants[1]
	
	# Propensão de recuo/fuga normalizada [0.05, 0.95] baseada em OCEAN, Hofstede e A_ij
	var w_a = (npc_a._calculate_conflict_flight_propensity(npc_b) if npc_a.has_method("_calculate_conflict_flight_propensity") else 50.0) / 100.0
	var w_b = (npc_b._calculate_conflict_flight_propensity(npc_a) if npc_b.has_method("_calculate_conflict_flight_propensity") else 50.0) / 100.0
	
	var aff = npc_a.affinities.get(npc_b.dna.id, 0.0) if ("affinities" in npc_a and "dna" in npc_b) else 0.0
	var hostility = max(0.0, -aff)
	
	# Chance de colapso mútuo cresce quando ambos têm alta tensão disposicional e antipatia severa
	var prob_both_leave = clamp((w_a * w_b * 0.8) + (hostility * 0.2), 0.10, 0.65)
	var remaining_prob = 1.0 - prob_both_leave
	
	# O restante é dividido proporcionalmente à propensão de recuo de cada indivíduo
	var prob_a_leaves = remaining_prob * (w_a / (w_a + w_b))
	var roll = randf()
	
	GlobalSettings.log_debug("[RESOLVE 2.2] NPC %d (w=%.2f) vs NPC %d (w=%.2f) | P(A sai)=%.2f, P(B sai)=%.2f, P(Ambos)=%.2f | Sorteio=%.2f" % [
		npc_a.dna.id, w_a, npc_b.dna.id, w_b, prob_a_leaves, (remaining_prob - prob_a_leaves), prob_both_leave, roll
	])
	
	if roll < prob_a_leaves:
		# NPC A cede e sai; NPC B permanece no refúgio
		GlobalSettings.log_debug("   -> NPC ", npc_a.dna.id, " saiu do refúgio; NPC ", npc_b.dna.id, " permaneceu.")
		if is_instance_valid(npc_a) and npc_a.has_method("apply_safety_pairwise_outcome"):
			npc_a.apply_safety_pairwise_outcome(npc_b, "STARING_FORCED_OUT", safety_entry_levels.get(npc_a, -1.0))
		if is_instance_valid(npc_b) and npc_b.has_method("apply_safety_pairwise_outcome"):
			npc_b.apply_safety_pairwise_outcome(npc_a, "STARING_STAYED", safety_entry_levels.get(npc_b, -1.0))
		safety_entry_levels.erase(npc_a)
		current_occupants.erase(npc_a)
		_push_npc_out(npc_a)
		if is_instance_valid(npc_b) and npc_b.has_method("_apply_active_zone_target"):
			npc_b._apply_active_zone_target(self)
	elif roll < (prob_a_leaves + (remaining_prob - prob_a_leaves)):
		# NPC B cede e sai; NPC A permanece no refúgio
		GlobalSettings.log_debug("   -> NPC ", npc_b.dna.id, " saiu do refúgio; NPC ", npc_a.dna.id, " permaneceu.")
		if is_instance_valid(npc_b) and npc_b.has_method("apply_safety_pairwise_outcome"):
			npc_b.apply_safety_pairwise_outcome(npc_a, "STARING_FORCED_OUT", safety_entry_levels.get(npc_b, -1.0))
		if is_instance_valid(npc_a) and npc_a.has_method("apply_safety_pairwise_outcome"):
			npc_a.apply_safety_pairwise_outcome(npc_b, "STARING_STAYED", safety_entry_levels.get(npc_a, -1.0))
		safety_entry_levels.erase(npc_b)
		current_occupants.erase(npc_b)
		_push_npc_out(npc_b)
		if is_instance_valid(npc_a) and npc_a.has_method("_apply_active_zone_target"):
			npc_a._apply_active_zone_target(self)
	else:
		# Tensão insustentável: ambos saem e a zona é encerrada
		GlobalSettings.log_debug("   -> Ambos saíram! Zona de Segurança encerrada.")
		if is_instance_valid(npc_a) and npc_a.has_method("apply_safety_pairwise_outcome"):
			npc_a.apply_safety_pairwise_outcome(npc_b, "STARING_MUTUAL_COLLAPSE", safety_entry_levels.get(npc_a, -1.0))
		if is_instance_valid(npc_b) and npc_b.has_method("apply_safety_pairwise_outcome"):
			npc_b.apply_safety_pairwise_outcome(npc_a, "STARING_MUTUAL_COLLAPSE", safety_entry_levels.get(npc_b, -1.0))
		safety_entry_levels.clear()
		current_occupants.clear()
		_push_npc_out(npc_a)
		_push_npc_out(npc_b)
		queue_free()

func _process_fear_alarm_shock_check(npc: CharacterBody2D) -> bool:
	if npc.has_method("is_in_fear_freeze") and npc.is_in_fear_freeze():
		return false
	
	var p_base = 0.06
	var dev = (npc.current_DA - npc.current_5HT) + (npc.current_DA - npc.current_NA)
	var final_prob = clamp(p_base * (1.0 + dev), 0.03, 0.40)
	var roll = randf()
	
	if roll < final_prob:
		var N_val = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var UAI_val = npc.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
		var C_val = npc.dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		
		# Fator de vulnerabilidade individual [0.30, 1.15]
		var vuln = clamp(0.45 + (N_val * 0.45) + (UAI_val * 0.25) - (C_val * 0.25), 0.30, 1.15)
		
		var shock_deltas = {
			"da": 0.42 * vuln,
			"h5": -0.55 * vuln,
			"na": -0.35 * vuln
		}
		npc.apply_step_shock(shock_deltas)
		npc._update_plutchik_emotion()
		
		GlobalSettings.log_debug("[3.3 SURTO] NPC %d (vuln=%.2f, Prob=%.2f) -> Emoção: %s" % [
			npc.dna.id, vuln, final_prob, npc.emotion_plutchik
		])
		
		# Apenas intensidade alta (Terror) dispara a paralisia motora (3.2)
		if npc.emotion_plutchik == "Terror":
			npc.trigger_fear_panic_freeze()
		
		# Contágio emocional (45% de eficácia, também filtrado pela vulnerabilidade de quem observa)
		for other in current_occupants:
			if other != npc and is_instance_valid(other):
				if not (other.has_method("is_in_fear_freeze") and other.is_in_fear_freeze()):
					var other_N = other.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
					var other_vuln = clamp(0.5 + (other_N * 0.5), 0.40, 1.0)
					var contagion_mult = 0.45 * other_vuln
					
					var contagion_deltas = {
						"da": shock_deltas.da * contagion_mult,
						"h5": shock_deltas.h5 * contagion_mult,
						"na": shock_deltas.na * contagion_mult
					}
					other.apply_step_shock(contagion_deltas)
					other._update_plutchik_emotion()
					GlobalSettings.log_debug("   -> [3.3 CONTÁGIO] NPC %d (N=%.2f) -> Emoção: %s" % [
						other.dna.id, other_N, other.emotion_plutchik
					])
					if npc.has_method("apply_fear_pairwise_outcome"):
						npc.apply_fear_pairwise_outcome(other, "PANIC_SOURCE")
					if other.has_method("apply_fear_pairwise_outcome"):
						other.apply_fear_pairwise_outcome(npc, "CONTAGION_RECEIVER")
					if other.emotion_plutchik == "Terror":
						other.trigger_fear_panic_freeze()
		return true
	return false

func _process_exploration_shock_check(npc: CharacterBody2D) -> bool:
	if npc.has_method("is_in_exploration_freeze") and npc.is_in_exploration_freeze():
		return false
	
	var O_val   = npc.dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var E_val   = npc.dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N_val   = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI_val = npc.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# Memória espacial: setores inéditos dobram a chance de sobressalto de descoberta (Ranganath & Rainer, 2003)
	var sector_id = npc._get_current_sector_id() if npc.has_method("_get_current_sector_id") else 0
	var is_novel = not npc.visited_sectors.has(sector_id) if "visited_sectors" in npc else true
	var p_base = 0.12 if is_novel else 0.06
	
	# Plasticidade (DeYoung, 2013) vs. Neofobia/Inibição (Gray & McNaughton, 2000)
	var plasticity = (O_val * 0.65) + (E_val * 0.35)
	var neophobia  = (UAI_val * 0.55) + (N_val * 0.45)
	
	var final_prob = clamp(p_base * (0.75 + plasticity), 0.04, 0.35)
	var roll = randf()
	
	if roll < final_prob:
		var shock_deltas: Dictionary
		var event_label: String
		
		# Bifurcação de Berlyne (1960): Assimilação Maravilhada (Eureka) vs. Sobrecarga Cognitiva
		if plasticity >= (neophobia - 0.15):
			var gain = clamp(0.55 + (O_val * 0.45) - (UAI_val * 0.20), 0.35, 1.0)
			shock_deltas = {
				"da": 0.38 * gain,
				"h5": 0.38 * gain,
				"na": 0.35 * gain
			}
			event_label = "EUREKA/AMAZEMENT"
		else:
			# Perfil altamente avesso à incerteza sofre sobrecarga cognitiva diante do desconhecido
			var overload = clamp(0.50 + (neophobia * 0.50), 0.40, 1.0)
			shock_deltas = {
				"da": -0.25 * overload,
				"h5": -0.30 * overload,
				"na": 0.35 * overload
			}
			event_label = "SOBRECARGA NEOFÓBICA"
		
		npc.apply_step_shock(shock_deltas)
		npc._update_plutchik_emotion()
		if "visited_sectors" in npc:
			npc.visited_sectors[sector_id] = true
		
		GlobalSettings.log_debug("[4.3 %s] NPC %d (O=%.2f, UAI=%.2f, Prob=%.2f) -> Emoção: %s" % [
			event_label, npc.dna.id, O_val, UAI_val, final_prob, npc.emotion_plutchik
		])
		
		# Dispara o Orienting Freeze (4.2) se atingiu Surprise/Amazement ou se travou por Sobrecarga
		if npc.emotion_plutchik == "Surprise" or npc.emotion_plutchik == "Amazement" or event_label == "SOBRECARGA NEOFÓBICA":
			npc.trigger_exploration_orienting_freeze()
		
		# Contágio social da descoberta (40% de eficácia) para co-explorador presente
		for other in current_occupants:
			if other != npc and is_instance_valid(other):
				if not (other.has_method("is_in_exploration_freeze") and other.is_in_exploration_freeze()):
					var other_O = other.dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
					var contagion_mult = 0.40 * clamp(0.5 + (other_O * 0.5), 0.40, 1.0)
					var contagion_deltas = {
						"da": shock_deltas.da * contagion_mult,
						"h5": shock_deltas.h5 * contagion_mult,
						"na": shock_deltas.na * contagion_mult
					}
					other.apply_step_shock(contagion_deltas)
					other._update_plutchik_emotion()
					GlobalSettings.log_debug("   -> [4.3 CONTÁGIO DESCOBERTA] NPC %d (O=%.2f) -> Emoção: %s" % [
						other.dna.id, other_O, other.emotion_plutchik
					])
					if event_label == "EUREKA/AMAZEMENT":
						if npc.has_method("apply_exploration_pairwise_outcome"):
							npc.apply_exploration_pairwise_outcome(other, "EUREKA_DISCOVERER", is_novel)
						if other.has_method("apply_exploration_pairwise_outcome"):
							other.apply_exploration_pairwise_outcome(npc, "EUREKA_CONTAGION_RECEIVER", is_novel)
					else:
						if npc.has_method("apply_exploration_pairwise_outcome"):
							npc.apply_exploration_pairwise_outcome(other, "NEOPHOBIC_OVERLOAD_SOURCE", is_novel)
						if other.has_method("apply_exploration_pairwise_outcome"):
							other.apply_exploration_pairwise_outcome(npc, "NEOPHOBIC_CONTAGION_RECEIVER", is_novel)
					if other.emotion_plutchik == "Amazement":
						other.trigger_exploration_orienting_freeze()
		return true
	return false

func _handle_deprivation_rumination(scaled_delta: float) -> void:
	if has_extended_deprivation: return
	
	for npc in current_occupants:
		if not is_instance_valid(npc): continue
		
		# Verifica se atingiu o patamar profundo de Grief (ou Sadness severa) prematuramente
		if npc.emotion_plutchik == "Grief":
			if not deprivation_rumination_timers.has(npc):
				deprivation_rumination_timers[npc] = 0.0
			deprivation_rumination_timers[npc] += scaled_delta
			
			# Se permanecer 8.0s contínuos em Grief antes da zona acabar, dispara Ruminação (Nolen-Hoeksema et al., 2008)
			if deprivation_rumination_timers[npc] >= 8.0:
				has_extended_deprivation = true
				
				var N_val   = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
				var UAI_val = npc.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
				var E_val   = npc.dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
				var C_val   = npc.dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
				
				# N, UAI e Introversão prolongam a ruminação; Conscienciosidade abrevia (10s a 18s extras)
				var extra_time = clamp(12.0 + ((N_val - 0.5) * 6.0) + ((UAI_val - 0.5) * 4.0) - ((E_val - 0.5) * 3.0) - ((C_val - 0.5) * 4.0), 10.0, 18.0)
				duration_seconds += extra_time
				progress_bar.max_value = duration_seconds
				
				GlobalSettings.log_debug("[5.2 RUMINAÇÃO DEPRESSIVA] NPC %d (N=%.2f, E=%.2f) permaneceu em Grief -> Zona estendida em +%.2fs (Total: %.2fs)" % [
					npc.dna.id, N_val, E_val, extra_time, duration_seconds
				])
				
				if current_occupants.size() == 2:
					for other in current_occupants:
						if other != npc and is_instance_valid(other):
							if npc.has_method("apply_deprivation_pairwise_outcome"):
								npc.apply_deprivation_pairwise_outcome(other, "RUMINATION_SELF")
							if other.has_method("apply_deprivation_pairwise_outcome"):
								other.apply_deprivation_pairwise_outcome(npc, "RUMINATION_COMPANION")
							break
				
				break
		else:
			if deprivation_rumination_timers.has(npc):
				deprivation_rumination_timers[npc] = max(0.0, deprivation_rumination_timers[npc] - scaled_delta * 0.5)

func _process_deprivation_shock_check(npc: CharacterBody2D) -> bool:
	var N_val   = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C_val   = npc.dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var COL_val = npc.dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# Chance base de 3% (Regra 5.3), modulada suavemente por Neuroticismo e carência social (Slavich & Irwin, 2014)
	var social_need = npc.needs.get("social", 0.0) if "needs" in npc else 0.0
	var final_prob = clamp(0.03 * (0.75 + (N_val * 0.6) + (social_need * 0.4)), 0.02, 0.08)
	var roll = randf()
	
	if roll < final_prob:
		# Vulnerabilidade individual ao baque afetivo [0.40, 1.15]
		var vuln = clamp(0.55 + (N_val * 0.45) + (COL_val * 0.15) - (C_val * 0.25), 0.40, 1.15)
		
		# Salto fásico rumo a Grief (0, 0, 0) - Nestler & Carlezon (2006)
		var shock_deltas = {
			"da": -0.45 * vuln,
			"h5": -0.55 * vuln,
			"na": -0.35 * vuln
		}
		npc.apply_step_shock(shock_deltas)
		npc._update_plutchik_emotion()
		
		GlobalSettings.log_debug("[5.3 DESABAMENTO AFETIVO] NPC %d (N=%.2f, Prob=%.2f) -> Emoção: %s (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
			npc.dna.id, N_val, final_prob, npc.emotion_plutchik, npc.current_DA, npc.current_5HT, npc.current_NA
		])
		
		# Contágio empático (35% de eficácia) se houver aliado presente
		for other in current_occupants:
			if other != npc and is_instance_valid(other):
				var aff = npc.affinities.get(other.dna.id, 0.0) if ("affinities" in npc and "dna" in other) else 0.0
				if aff > 0.0:
					var other_A = other.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
					var empathy_mult = 0.35 * clamp(0.6 + (other_A * 0.5), 0.5, 1.1)
					var contagion_deltas = {
						"da": shock_deltas.da * empathy_mult,
						"h5": shock_deltas.h5 * empathy_mult,
						"na": shock_deltas.na * empathy_mult
					}
					other.apply_step_shock(contagion_deltas)
					other._update_plutchik_emotion()
					GlobalSettings.log_debug("   -> [5.3 CONTÁGIO EMPÁTICO] NPC %d (A=%.2f) -> Emoção: %s" % [
						other.dna.id, other_A, other.emotion_plutchik
					])
					if npc.has_method("apply_deprivation_pairwise_outcome"):
						npc.apply_deprivation_pairwise_outcome(other, "COLLAPSE_SOURCE_ALLY")
					if other.has_method("apply_deprivation_pairwise_outcome"):
						other.apply_deprivation_pairwise_outcome(npc, "EMPATHIC_CONTAGION_RECEIVER")
				else:
					if npc.has_method("apply_deprivation_pairwise_outcome"):
						npc.apply_deprivation_pairwise_outcome(other, "COLLAPSE_SOURCE_RIVAL")
					if aff < 0.0 and other.has_method("apply_deprivation_pairwise_outcome"):
						other.apply_deprivation_pairwise_outcome(npc, "RIVAL_WITNESSED_COLLAPSE")
		return true
	return false

func _process_repulsion_shock_check(npc: CharacterBody2D) -> bool:
	var N_val   = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var C_val   = npc.dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var O_val   = npc.dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A_val   = npc.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI_val = npc.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# Poluição dinâmica do setor atual (gatilho físico de contato tóxico)
	var sector_id = npc._get_current_sector_id() if npc.has_method("_get_current_sector_id") else 0
	var local_pollution = (npc.sector_pollution_levels.get(sector_id, 0.3) if "sector_pollution_levels" in npc else 0.3) if GlobalSettings.enable_EnvironmentalStress else 0.0
	
	# Atrito interpessoal ("ranço" por incompatibilidade com parceiro presente)
	var social_friction = 0.0
	var partner_id = -1
	var partner_npc: CharacterBody2D = null
	for other in current_occupants:
		if other != npc and is_instance_valid(other) and "dna" in other:
			partner_npc = other
			partner_id = other.dna.id
			var aff = (npc.affinities.get(other.dna.id, 0.0) if "affinities" in npc else 0.0) if GlobalSettings.enable_SocialAffinity else 0.0
			var diff_a = abs(A_val - other.dna.get("Mod_Agreeableness", 0.5)) if GlobalSettings.enable_OCEAN else 0.0
			var diff_c = abs(C_val - other.dna.get("Mod_Conscientiousness", 0.5)) if GlobalSettings.enable_OCEAN else 0.0
			if (GlobalSettings.enable_SocialAffinity and aff < 0.15) or (GlobalSettings.enable_OCEAN and (diff_a + diff_c) > 0.75):
				social_friction = clamp(max(0.0, 0.15 - aff) + ((diff_a + diff_c) * 0.35), 0.0, 0.65)
			break
	
	# Chance base de 4% (Regra 6.2), amplificada pela poluição do setor, atrito interpessoal e sensibilidade ao nojo
	var sensitivity = clamp(0.65 + (N_val * 0.35) + (C_val * 0.25) + (UAI_val * 0.20) - (O_val * 0.20), 0.45, 1.35)
	var env_and_social_mult = 0.60 + (local_pollution * 0.90) + (social_friction * 0.80)
	var final_prob = clamp(0.04 * sensitivity * env_and_social_mult, 0.02, 0.18)
	var roll = randf()
	
	if roll < final_prob:
		var source_tag = "CONTATO TÓXICO (Pol=%.2f)" % local_pollution
		if social_friction > local_pollution * 0.6 and partner_id != -1:
			source_tag = "RANÇO INTERPESSOAL (vs NPC %d)" % partner_id
		
		# Salto fásico rumo a Loathing (0, 1, 1): -DA, +5HT, +NA
		var shock_deltas = {
			"da": -0.45 * sensitivity,
			"h5": 0.38 * sensitivity,
			"na": 0.45 * sensitivity
		}
		npc.apply_step_shock(shock_deltas)
		npc._update_plutchik_emotion()
		
		GlobalSettings.log_debug("[6.2 SURTO DE NOJO] NPC %d | Gatilho: %s | Prob=%.2f -> Emoção: %s (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
			npc.dna.id, source_tag, final_prob, npc.emotion_plutchik, npc.current_DA, npc.current_5HT, npc.current_NA
		])
		
		if is_instance_valid(partner_npc):
			var is_interpersonal_trigger = (social_friction > local_pollution * 0.6 and partner_id != -1)
			if is_interpersonal_trigger:
				if npc.has_method("apply_repulsion_pairwise_outcome"):
					npc.apply_repulsion_pairwise_outcome(partner_npc, "DISGUST_INTERPERSONAL_SOURCE", local_pollution, social_friction)
				if partner_npc.has_method("apply_repulsion_pairwise_outcome"):
					partner_npc.apply_repulsion_pairwise_outcome(npc, "DISGUST_INTERPERSONAL_TARGET", local_pollution, social_friction)
			else:
				if npc.has_method("apply_repulsion_pairwise_outcome"):
					npc.apply_repulsion_pairwise_outcome(partner_npc, "DISGUST_TOXIC_SOURCE", local_pollution, social_friction)
				if partner_npc.has_method("apply_repulsion_pairwise_outcome"):
					partner_npc.apply_repulsion_pairwise_outcome(npc, "DISGUST_TOXIC_WITNESS", local_pollution, social_friction)
		
		return true
	return false

func _process_obstacle_step_check(npc: CharacterBody2D) -> bool:
	var C_val   = npc.dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var O_val   = npc.dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var N_val   = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var A_val   = npc.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI_val = npc.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	
	# Verifica suporte de aliado (+ajuda) ou zombaria de inimigo (-moral)
	var has_ally = false
	var has_rival = false
	var partner_npc: CharacterBody2D = null
	for other in current_occupants:
		if other != npc and is_instance_valid(other) and "dna" in other:
			partner_npc = other
			var aff = npc.affinities.get(other.dna.id, 0.0) if "affinities" in npc else 0.0
			if aff > 0.0: has_ally = true
			elif aff < 0.0: has_rival = true
			break
	
	# 1. TESTE DE SUPERAÇÃO DO OBSTÁCULO (Base 5%, ampliada por C, O e ajuda de aliado - Duckworth et al., 2007)
	var solve_prob = 0.05 * (0.65 + (C_val * 0.45) + (O_val * 0.35))
	if has_ally: solve_prob += 0.035 # Amigo ajuda a destravar
	solve_prob = clamp(solve_prob, 0.02, 0.16)
	
	if randf() < solve_prob:
		current_occupants.erase(npc)
		npc.active_zones.erase(self)
		if npc.active_zones.is_empty(): npc._reset_modulators()
		
		# Alívio e recompensa de domínio ao superar a barreira
		npc.apply_step_shock({"da": 0.15, "h5": 0.25, "na": -0.25})
		npc._update_plutchik_emotion()
		_push_npc_out(npc)
		
		GlobalSettings.log_debug("[7.2 SUPERAÇÃO] NPC %d superou o obstáculo em %.1fs! (Ally=%s, Prob=%.2f) -> Emoção: %s" % [
			npc.dna.id, progress_bar.value, str(has_ally), solve_prob, npc.emotion_plutchik
		])
		
		if is_instance_valid(partner_npc) and "dna" in partner_npc:
			var aff_np = npc.affinities.get(partner_npc.dna.id, 0.0)
			var aff_pn = partner_npc.affinities.get(npc.dna.id, 0.0)
			if npc.has_method("apply_obstacle_pairwise_outcome"):
				npc.apply_obstacle_pairwise_outcome(partner_npc, "SOLVED_WITH_ALLY" if aff_np > 0.0 else ("SOLVED_DESPITE_RIVAL" if aff_np < 0.0 else "SOLVED_NEUTRAL"))
			if partner_npc.has_method("apply_obstacle_pairwise_outcome"):
				partner_npc.apply_obstacle_pairwise_outcome(npc, "PARTNER_SOLVED_ALLY" if aff_pn > 0.0 else ("PARTNER_SOLVED_RIVAL" if aff_pn < 0.0 else "PARTNER_SOLVED_NEUTRAL"))
		
		return true
	
	# 2. TESTE DE DESISTÊNCIA POR FRUSTRAÇÃO / INSUFICIÊNCIA (7.3 - Wrosch et al., 2003; Seligman, 1975)
	# Só ocorre após pelo menos 3 tentativas frustradas (>= 8.4s)
	if progress_bar.value >= 8.4:
		var grit = (C_val * 0.6) + (O_val * 0.4)
		var quit_prob = 0.035 * (0.60 + ((1.0 - grit) * 0.70) + (N_val * 0.40) + (UAI_val * 0.20) - (A_val * 0.15))
		if has_rival: quit_prob *= 1.35 # Zombaria acelera o abandono humilhado
		elif has_ally: quit_prob *= 0.65 # Amigo incentiva a não desistir
		quit_prob = clamp(quit_prob, 0.01, 0.14)
		
		if randf() < quit_prob:
			current_occupants.erase(npc)
			npc.active_zones.erase(self)
			if npc.active_zones.is_empty(): npc._reset_modulators()
			
			# Shock de Desistência Frustrada: raiva (+NA) + queda de autoeficácia/calma (-5HT) + desengajamento (-DA)
			var quit_mult = clamp(0.75 + (N_val * 0.45), 0.65, 1.25)
			npc.apply_step_shock({
				"na": 0.35 * quit_mult,
				"da": -0.25 * quit_mult,
				"h5": -0.35 * quit_mult
			})
			npc._update_plutchik_emotion()
			_push_npc_out(npc)
			
			GlobalSettings.log_debug("[7.3 DESISTÊNCIA FRUSTRADA] NPC %d abandonou o obstáculo em %.1fs! (Rival=%s, Prob=%.2f) -> Emoção: %s (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
				npc.dna.id, progress_bar.value, str(has_rival), quit_prob, npc.emotion_plutchik,
				npc.current_DA, npc.current_5HT, npc.current_NA
			])
			
			if is_instance_valid(partner_npc) and "dna" in partner_npc:
				var aff_np = npc.affinities.get(partner_npc.dna.id, 0.0)
				var aff_pn = partner_npc.affinities.get(npc.dna.id, 0.0)
				if npc.has_method("apply_obstacle_pairwise_outcome"):
					npc.apply_obstacle_pairwise_outcome(partner_npc, "QUIT_WITH_ALLY" if aff_np > 0.0 else ("QUIT_MOCKED_RIVAL" if aff_np < 0.0 else "QUIT_NEUTRAL"))
				if partner_npc.has_method("apply_obstacle_pairwise_outcome"):
					partner_npc.apply_obstacle_pairwise_outcome(npc, "PARTNER_QUIT_ALLY" if aff_pn > 0.0 else ("PARTNER_QUIT_RIVAL" if aff_pn < 0.0 else "PARTNER_QUIT_NEUTRAL"))
			
			return true
	
	return false

func _process_expectation_watch_check(sentinel: CharacterBody2D) -> bool:
	var N_val   = sentinel.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	var UAI_val = sentinel.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
	var C_val   = sentinel.dna.get("Mod_Conscientiousness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
	
	# Tempo limiar (em scaled_delta, onde NPCs andam a 75 px/s) para caracterizar rondagem/intrusão no perímetro
	# Base 3.0s: sentinelas ansiosos/UAI disparam mais cedo (~2.0s); calmos/conscienciosos aguardam (~4.0s)
	var dwell_threshold = clamp(3.0 - ((N_val - 0.5) * 1.2) - ((UAI_val - 0.5) * 1.0) + ((C_val - 0.5) * 0.8), 1.8, 4.2)
	
	for intruder in watched_bodies:
		if not is_instance_valid(intruder) or intruder == sentinel or intruder.is_dead:
			continue
		
		if not watch_intruder_timers.has(intruder):
			watch_intruder_timers[intruder] = 0.0
		watch_intruder_timers[intruder] += shock_check_interval
		
		if watch_intruder_timers[intruder] >= dwell_threshold and not alerted_intruders.has(intruder):
			alerted_intruders[intruder] = true
			var aff = sentinel.affinities.get(intruder.dna.id, 0.0) if ("affinities" in sentinel and "dna" in intruder) else 0.0
			
			if aff > 0.0:
				# Reconheceu um aliado no perímetro: alívio proporcional à afinidade
				var relief = clamp(0.5 + aff, 0.5, 1.0)
				sentinel.apply_step_shock({"na": -0.15 * relief, "h5": 0.15 * relief, "da": 0.10 * relief})
				sentinel._update_plutchik_emotion()
				GlobalSettings.log_debug("[8.2 RECONHECIMENTO ALIADO] Sentinela %d identificou aliado %d (A_ij=%.2f) após %.1fs -> Emoção: %s" % [
					sentinel.dna.id, intruder.dna.id, aff, watch_intruder_timers[intruder], sentinel.emotion_plutchik
				])
				if sentinel.has_method("apply_expectation_pairwise_outcome"):
					sentinel.apply_expectation_pairwise_outcome(intruder, "WATCH_ALLY_RECOGNIZED")
			else:
				# 8.2 Pontada de Alerta / Vigília escalada continuamente pela hostilidade (-aff)
				var hostility = max(0.0, -aff)
				var alert_mult = clamp(0.75 + (N_val * 0.40) + (UAI_val * 0.30) + (hostility * 0.50), 0.65, 1.40)
				
				sentinel.apply_step_shock({
					"na": 0.35 * alert_mult,
					"da": -0.20 * alert_mult,
					"h5": -0.25 * alert_mult
				})
				sentinel._update_plutchik_emotion()
				GlobalSettings.log_debug("[8.2 ALERTA PERÍMETRO] Sentinela %d detectou intruso %d (A_ij=%.2f) por %.1fs -> Emoção: %s (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
					sentinel.dna.id, intruder.dna.id, aff, watch_intruder_timers[intruder], sentinel.emotion_plutchik,
					sentinel.current_DA, sentinel.current_5HT, sentinel.current_NA
				])
				if sentinel.has_method("apply_expectation_pairwise_outcome"):
					sentinel.apply_expectation_pairwise_outcome(intruder, "WATCH_INTRUDER_ALERT")
	
	# Caso o perímetro esteja vazio, mantém uma chance residual mínima (1.5%) de falso alarme / ruído distante
	if watched_bodies.size() <= 1 and randf() < 0.015:
		var alert_mult = clamp(0.75 + (N_val * 0.40) + (UAI_val * 0.25), 0.65, 1.25)
		sentinel.apply_step_shock({
			"na": 0.30 * alert_mult,
			"da": -0.15 * alert_mult,
			"h5": -0.20 * alert_mult
		})
		sentinel._update_plutchik_emotion()
		GlobalSettings.log_debug("[8.2 FALSO ALARME] Sentinela %d sobressaltado por ruído distante -> Emoção: %s" % [
			sentinel.dna.id, sentinel.emotion_plutchik
		])
		return true
	
	return false

func _process_social_neutral_interactions() -> void:
	if not GlobalSettings.enable_SocialAffinity: return
	if current_occupants.size() < 2: return
	
	for listener in current_occupants:
		if not is_instance_valid(listener) or listener.is_dead or not ("dna" in listener): continue
		
		var A_l   = listener.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var N_l   = listener.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var E_l   = listener.dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var O_l   = listener.dna.get("Mod_Openness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
		var UAI_l = listener.dna.get("Mod_UAI", 0.5) if GlobalSettings.enable_Hofstede else 0.5
		var COL_l = listener.dna.get("Mod_COL", 0.5) if GlobalSettings.enable_Hofstede else 0.5
		
		var valence_shifted = false
		
		for speaker in current_occupants:
			if speaker == listener or not is_instance_valid(speaker) or speaker.is_dead or not ("dna" in speaker):
				continue
			
			var speaker_id = speaker.dna.id
			var old_aff = listener.affinities.get(speaker_id, 0.0)
			
			var E_s = speaker.dna.get("Mod_Extraversion", 0.5) if GlobalSettings.enable_OCEAN else 0.5
			var N_s = speaker.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
			
			# Viés de turno conversacional (Gottman & Levenson, 1992): afinidade prévia + traços pró-sociais vs. irritabilidade
			var p_positive = clamp(
				0.50 + (old_aff * 0.35) + ((A_l - 0.5) * 0.18) + ((COL_l - 0.5) * 0.12) - ((N_s - 0.5) * 0.12),
				0.20, 0.80
			)
			
			var delta_aff = 0.0
			
			# Evento raro de virada conversacional (~4.5% por segundo por par): Gafe vs. Acolhimento
			if randf() < 0.035:
				if randf() < p_positive:
					var bond_mult = clamp(0.65 + (A_l * 0.40) + (E_l * 0.25), 0.55, 1.30)
					delta_aff = randf_range(0.04, 0.08) * bond_mult
					listener.apply_step_shock({"da": 0.04, "h5": 0.05, "na": -0.04})
					GlobalSettings.log_debug("[9.x SINTONIA/ACOLHIMENTO] NPC %d <- NPC %d | A_ij: %.2f -> %.2f (+%.2f)" % [
						listener.dna.id, speaker_id, old_aff, clamp(old_aff + delta_aff, -1.0, 1.0), delta_aff
					])
				else:
					var hurt_mult = clamp(0.65 + (N_l * 0.45) + (UAI_l * 0.25) - (A_l * 0.25), 0.55, 1.35)
					delta_aff = -randf_range(0.04, 0.085) * hurt_mult
					listener.apply_step_shock({"da": -0.04, "h5": -0.05, "na": 0.05})
					GlobalSettings.log_debug("[9.x GAFE/ATRITO] NPC %d <- NPC %d | A_ij: %.2f -> %.2f (%.2f)" % [
						listener.dna.id, speaker_id, old_aff, clamp(old_aff + delta_aff, -1.0, 1.0), delta_aff
					])
			else:
				var step_amp = randf_range(0.004, 0.011) * (0.75 + (E_l * 0.25) + (E_s * 0.25))
				if randf() < p_positive:
					delta_aff = step_amp * (0.75 + (A_l * 0.30) + (COL_l * 0.20))
				else:
					delta_aff = -step_amp * (0.75 + (N_l * 0.35) + (UAI_l * 0.20) - (O_l * 0.15))
			
			var boundary_damping = 1.0 - ((abs(old_aff) ** 1.35) * 0.88)
			var new_aff = clamp(old_aff + (delta_aff * boundary_damping), -1.0, 1.0)
			listener.affinities[speaker_id] = new_aff
			
			# Verifica se cruzou de amigável (>0.05), neutro ou tenso (<-0.05) para atualizar o humor tônico
			var old_cat = 1 if old_aff > 0.05 else (-1 if old_aff < -0.05 else 0)
			var new_cat = 1 if new_aff > 0.05 else (-1 if new_aff < -0.05 else 0)
			if old_cat != new_cat:
				valence_shifted = true
		
		if valence_shifted and listener.has_method("_apply_active_zone_target"):
			listener._apply_active_zone_target(self)

func _push_npc_out(npc: CharacterBody2D):
	if not is_instance_valid(npc): return
	npc.cancel_target()
	var push_away = (npc.global_position - global_position).normalized()
	if push_away == Vector2.ZERO:
		push_away = Vector2(randf_range(-1, 1), randf_range(-1, 1)).normalized()
	npc.wander_direction = push_away
	npc.velocity = push_away * npc.speed

# --- Triggers Probabilísticos, Periódicos e Intrapessoais de Step Shock ---
func _handle_zone_step_shocks(scaled_delta):
	shock_check_timer += scaled_delta
	if shock_check_timer < shock_check_interval: return
	shock_check_timer = 0.0
	
	if zone_type == ZoneType.SOCIAL_NEUTRAL:
		_process_social_neutral_interactions()
		return
	
	for npc in current_occupants:
		if not is_instance_valid(npc): continue
		
		match zone_type:
			ZoneType.FEAR_ALARM:
				if _process_fear_alarm_shock_check(npc):
					break
			ZoneType.EXPLORATION:
				if _process_exploration_shock_check(npc):
					break
			ZoneType.DEPRIVATION:
				if _process_deprivation_shock_check(npc):
					break
			ZoneType.REPULSION:
				if _process_repulsion_shock_check(npc):
					break
			ZoneType.OBSTACLE:
				if _process_obstacle_step_check(npc):
					break
			ZoneType.EXPECTATION:
				if _process_expectation_watch_check(npc):
					break

func _handle_zone_completion():
	if zone_type == ZoneType.NUTRITION:
		# Só atualiza pairwise se ambos concluíram a partilha (1.2); se comeu sozinho (1.1), nada muda
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var shared_dur = max(0.0, progress_bar.value - max(0.0, nutrition_share_start_time))
			var share_weight = clamp(shared_dur / 12.0, 0.35, 1.0)
			var outcome = "SHARED_RECONCILED" if nutrition_was_reconciled else "SHARED_DIRECT"
			
			if is_instance_valid(npc_a) and npc_a.has_method("apply_nutrition_pairwise_outcome"):
				npc_a.apply_nutrition_pairwise_outcome(npc_b, outcome, nutrition_entry_hunger.get(npc_a, -1.0), share_weight)
			if is_instance_valid(npc_b) and npc_b.has_method("apply_nutrition_pairwise_outcome"):
				npc_b.apply_nutrition_pairwise_outcome(npc_a, outcome, nutrition_entry_hunger.get(npc_b, -1.0), share_weight)
	elif zone_type == ZoneType.SAFETY_HAVEN:
		# Só atualiza pairwise se ambos concluíram o repouso pacífico juntos (2.1)
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var co_dur = max(0.0, progress_bar.value - max(0.0, safety_co_presence_start_time))
			var co_weight = clamp(co_dur / 20.0, 0.35, 1.0)
			
			if is_instance_valid(npc_a) and npc_a.has_method("apply_safety_pairwise_outcome"):
				npc_a.apply_safety_pairwise_outcome(npc_b, "PEACEFUL_SHELTER", safety_entry_levels.get(npc_a, -1.0), co_weight)
			if is_instance_valid(npc_b) and npc_b.has_method("apply_safety_pairwise_outcome"):
				npc_b.apply_safety_pairwise_outcome(npc_a, "PEACEFUL_SHELTER", safety_entry_levels.get(npc_b, -1.0), co_weight)
	elif zone_type == ZoneType.FEAR_ALARM:
		# Só atualiza pairwise se ambos suportaram a zona de alarme juntos até o fim (3.1)
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var co_dur = max(0.0, progress_bar.value - max(0.0, fear_co_presence_start_time))
			var co_weight = clamp(co_dur / 8.0, 0.35, 1.0)
			
			if is_instance_valid(npc_a) and is_instance_valid(npc_b) and "dna" in npc_a and "dna" in npc_b:
				var aff_ab = npc_a.affinities.get(npc_b.dna.id, 0.0)
				var aff_ba = npc_b.affinities.get(npc_a.dna.id, 0.0)
				if npc_a.has_method("apply_fear_pairwise_outcome"):
					npc_a.apply_fear_pairwise_outcome(npc_b, "FEAR_ENDURED_ALLY" if aff_ab >= 0.0 else "FEAR_ENDURED_RIVAL", co_weight)
				if npc_b.has_method("apply_fear_pairwise_outcome"):
					npc_b.apply_fear_pairwise_outcome(npc_a, "FEAR_ENDURED_ALLY" if aff_ba >= 0.0 else "FEAR_ENDURED_RIVAL", co_weight)
	elif zone_type == ZoneType.EXPLORATION:
		# Só atualiza pairwise se ambos concluíram a co-exploração juntos (4.1)
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var co_dur = max(0.0, progress_bar.value - max(0.0, exploration_co_presence_start_time))
			var co_weight = clamp(co_dur / 10.0, 0.35, 1.0)
			
			if is_instance_valid(npc_a) and is_instance_valid(npc_b) and "dna" in npc_a and "dna" in npc_b:
				var aff_ab = npc_a.affinities.get(npc_b.dna.id, 0.0)
				var aff_ba = npc_b.affinities.get(npc_a.dna.id, 0.0)
				var sec_a = npc_a._get_current_sector_id() if npc_a.has_method("_get_current_sector_id") else 0
				var sec_b = npc_b._get_current_sector_id() if npc_b.has_method("_get_current_sector_id") else 0
				var novel_a = not npc_a.visited_sectors.has(sec_a) if "visited_sectors" in npc_a else true
				var novel_b = not npc_b.visited_sectors.has(sec_b) if "visited_sectors" in npc_b else true
				
				if npc_a.has_method("apply_exploration_pairwise_outcome"):
					npc_a.apply_exploration_pairwise_outcome(npc_b, "EXPLORATION_COOP_ALLY" if aff_ab >= 0.0 else "EXPLORATION_COOP_RIVAL", novel_a, co_weight)
				if npc_b.has_method("apply_exploration_pairwise_outcome"):
					npc_b.apply_exploration_pairwise_outcome(npc_a, "EXPLORATION_COOP_ALLY" if aff_ba >= 0.0 else "EXPLORATION_COOP_RIVAL", novel_b, co_weight)
	elif zone_type == ZoneType.DEPRIVATION:
		# Só atualiza pairwise se ambos concluíram a exposição à privação juntos (5.1)
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var co_dur = max(0.0, progress_bar.value - max(0.0, deprivation_co_presence_start_time))
			var co_weight = clamp(co_dur / 15.0, 0.35, 1.0)
			
			if is_instance_valid(npc_a) and is_instance_valid(npc_b) and "dna" in npc_a and "dna" in npc_b:
				var aff_ab = npc_a.affinities.get(npc_b.dna.id, 0.0)
				var aff_ba = npc_b.affinities.get(npc_a.dna.id, 0.0)
				if npc_a.has_method("apply_deprivation_pairwise_outcome"):
					npc_a.apply_deprivation_pairwise_outcome(npc_b, "DEPRIVATION_SHARED_ALLY" if aff_ab >= 0.0 else "DEPRIVATION_SHARED_RIVAL", co_weight)
				if npc_b.has_method("apply_deprivation_pairwise_outcome"):
					npc_b.apply_deprivation_pairwise_outcome(npc_a, "DEPRIVATION_SHARED_ALLY" if aff_ba >= 0.0 else "DEPRIVATION_SHARED_RIVAL", co_weight)
	elif zone_type == ZoneType.REPULSION:
		# Só atualiza pairwise se ambos concluíram a exposição juntos (6.1)
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var co_dur = max(0.0, progress_bar.value - max(0.0, repulsion_co_presence_start_time))
			var co_weight = clamp(co_dur / 10.0, 0.35, 1.0)
			
			if is_instance_valid(npc_a) and is_instance_valid(npc_b) and "dna" in npc_a and "dna" in npc_b:
				var sec_a = npc_a._get_current_sector_id() if npc_a.has_method("_get_current_sector_id") else 0
				var pol_a = (npc_a.sector_pollution_levels.get(sec_a, 0.3) if "sector_pollution_levels" in npc_a else 0.3) if GlobalSettings.enable_EnvironmentalStress else 0.0
				
				for pair in [[npc_a, npc_b], [npc_b, npc_a]]:
					var self_npc = pair[0]
					var other_npc = pair[1]
					var aff = self_npc.affinities.get(other_npc.dna.id, 0.0) if GlobalSettings.enable_SocialAffinity else 0.0
					var diff_a = abs(self_npc.dna.get("Mod_Agreeableness", 0.5) - other_npc.dna.get("Mod_Agreeableness", 0.5)) if GlobalSettings.enable_OCEAN else 0.0
					var diff_c = abs(self_npc.dna.get("Mod_Conscientiousness", 0.5) - other_npc.dna.get("Mod_Conscientiousness", 0.5)) if GlobalSettings.enable_OCEAN else 0.0
					
					if (GlobalSettings.enable_SocialAffinity and aff < 0.15) or (GlobalSettings.enable_OCEAN and (diff_a + diff_c) > 0.75):
						var disgust_lvl = clamp(max(0.0, 0.15 - aff) + ((diff_a + diff_c) * 0.25), 0.0, 0.35)
						if self_npc.has_method("apply_repulsion_pairwise_outcome"):
							self_npc.apply_repulsion_pairwise_outcome(other_npc, "REPULSION_ENDURED_FRICTION", pol_a, disgust_lvl, co_weight)
					else:
						if self_npc.has_method("apply_repulsion_pairwise_outcome"):
							self_npc.apply_repulsion_pairwise_outcome(other_npc, "REPULSION_ENDURED_HARMONY", pol_a, 0.0, co_weight)
	elif zone_type == ZoneType.OBSTACLE:
		for npc in current_occupants:
			if is_instance_valid(npc):
				var N_val = npc.dna.get("Mod_Neuroticism", 0.5) if GlobalSettings.enable_OCEAN else 0.5
				var A_val = npc.dna.get("Mod_Agreeableness", 0.5) if GlobalSettings.enable_OCEAN else 0.5
				var anger_mult = clamp(0.75 + (N_val * 0.45) - (A_val * 0.25), 0.60, 1.30)
				
				npc.apply_step_shock({
					"na": 0.30 * anger_mult,
					"da": 0.20 * anger_mult,
					"h5": -0.20 * anger_mult
				})
				npc._update_plutchik_emotion()
				GlobalSettings.log_debug("[7.2 FALHA DE META (30s)] NPC %d esgotou o tempo no obstáculo! -> Emoção: %s (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
					npc.dna.id, npc.emotion_plutchik, npc.current_DA, npc.current_5HT, npc.current_NA
				])
		
		if current_occupants.size() == 2:
			var npc_a = current_occupants[0]
			var npc_b = current_occupants[1]
			var co_dur = max(0.0, progress_bar.value - max(0.0, obstacle_co_presence_start_time))
			var co_weight = clamp(co_dur / 15.0, 0.35, 1.0)
			
			if is_instance_valid(npc_a) and is_instance_valid(npc_b) and "dna" in npc_a and "dna" in npc_b:
				for pair in [[npc_a, npc_b], [npc_b, npc_a]]:
					var self_npc = pair[0]
					var other_npc = pair[1]
					var aff = self_npc.affinities.get(other_npc.dna.id, 0.0)
					var outcome = "TIMEOUT_ALLY" if aff > 0.0 else ("TIMEOUT_RIVAL" if aff < 0.0 else "TIMEOUT_NEUTRAL")
					if self_npc.has_method("apply_obstacle_pairwise_outcome"):
						self_npc.apply_obstacle_pairwise_outcome(other_npc, outcome, co_weight)
	elif zone_type == ZoneType.SOCIAL_NEUTRAL:
		for npc_a in current_occupants:
			if not is_instance_valid(npc_a) or not ("dna" in npc_a): continue
			for npc_b in current_occupants:
				if npc_a == npc_b or not is_instance_valid(npc_b) or not ("dna" in npc_b): continue
				var key = "%d->%d" % [npc_a.dna.id, npc_b.dna.id]
				if social_initial_affinities.has(key):
					var ini_a = social_initial_affinities[key]
					var fin_a = npc_a.affinities.get(npc_b.dna.id, ini_a)
					GlobalSettings.log_debug("[9.x BALANÇO CONVERSA] NPC %d -> NPC %d | Inicial: %.2f -> Final: %.2f (Delta: %+.2f)" % [
						npc_a.dna.id, npc_b.dna.id, ini_a, fin_a, (fin_a - ini_a)
					])
	elif zone_type == ZoneType.SLEEP_REST:
		for npc in current_occupants:
			if is_instance_valid(npc):
				npc._update_plutchik_emotion()
				GlobalSettings.log_debug("[10.1 DESPERTAR] NPC %d acordou! Energia final: %.3f | Emoção: %s (DA=%.2f, 5HT=%.2f, NA=%.2f)" % [
					npc.dna.id, npc.needs.energy, npc.emotion_plutchik, npc.current_DA, npc.current_5HT, npc.current_NA
				])

func set_custom_duration(new_duration: float):
	if zone_type == ZoneType.SLEEP_REST:
		duration_seconds = new_duration
		progress_bar.max_value = duration_seconds

func _update_transparency(_scaled_delta):
	var overlapping_bodies = get_overlapping_bodies()
	var has_npc = false
	for body in overlapping_bodies:
		if body.is_in_group("npcs"):
			has_npc = true
			break
	var target_alpha = 0.3 if has_npc else 1.0
	label.modulate.a = lerp(label.modulate.a, target_alpha, 0.5)
	progress_bar.modulate.a = lerp(progress_bar.modulate.a, target_alpha, 0.5)

func is_drive_zone() -> bool:
	return is_food_source or is_rest_zone or is_social_hub or is_safe_haven
