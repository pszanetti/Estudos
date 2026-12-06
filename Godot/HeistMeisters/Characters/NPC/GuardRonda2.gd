extends "res://Characters/NPC/PlayerDetection.gd"


# ============================================================
# REFERÊNCIAS GLOBAIS
# ============================================================
onready var navigation = Global.navigation
onready var avaliable_destinations = Global.destinations

# ============================================================
# MOVIMENTAÇÃO / PATRULHA
# ============================================================
var motion: Vector2
var possible_destinations = []
var path = []
var destination: Vector2

export var nav_stop_threshold = 5
export var walk_speed = 0.5
export var start_offset: int = 0

var current_index: int = 0

# ============================================================
# OLHAR AO REDOR (BUSCA DE 360°)
# ============================================================
export var look_speed_deg = 90.0
export var look_min_deg = 180.0
export var look_max_deg = 360.0

# ============================================================
# ALINHAMENTO RÁPIDO AO PLAYER
# ============================================================
export var align_speed_deg = 720.0

# ============================================================
# TEMPO OLHANDO PARA O PLAYER (após alinhar)
# ============================================================
export var stare_time = 0.9
var stare_remaining = 0.0

# ============================================================
# PERSEGUIÇÃO
# ============================================================
export var chase_speed = 1.0
export var chase_stop_distance = 24.0
export var chase_lose_distance = 400.0
var chase_target: Node2D = null
var chase_path = []
var chase_repath_timer = 0.0
export var chase_repath_interval = 0.25

# ============================================================
# ESTADOS DE OLHAR
# ============================================================
# NONE   = patrulhando normalmente
# ALIGN  = girando rápido para encarar o player
# SEARCH = fazendo a varredura de 360°
# CHASE  = perseguindo o player
enum LookState { NONE, ALIGN, SEARCH, CHASE }
var look_state = LookState.NONE

# Variáveis usadas nas fases de rotação
var align_target_angle = 0.0
var look_dir = 1
var look_remaining = 0.0

# ============================================================
# READY
# ============================================================
func _ready() -> void:
	randomize()
	yield(get_tree(), "physics_frame")
	yield(get_tree(), "physics_frame")
	print(avaliable_destinations)
	possible_destinations = avaliable_destinations.get_children()

	if possible_destinations.size() > 0:
		current_index = start_offset % possible_destinations.size()
	make_path()

# ============================================================
# PROCESS
# ============================================================
func _process(delta: float) -> void:
	match look_state:
		LookState.ALIGN:
			do_align(delta)
		LookState.SEARCH:
			do_look(delta)
		LookState.CHASE:
			do_chase(delta)
		_:
			if path.size() > 0:
				navigate()

# ============================================================
# FASE 1: ALINHAMENTO RÁPIDO AO PLAYER
# ============================================================
func start_align_to_player(player_pos: Vector2) -> void:
	look_state = LookState.ALIGN
	motion = Vector2.ZERO
	path = []
	stare_remaining = 0.0

	var dir = (player_pos - global_position).normalized()
	align_target_angle = dir.angle()

func do_align(delta: float) -> void:
	var step = deg2rad(align_speed_deg) * delta

	# Se já está alinhado, conta o tempo de encarar e depois persegue
	if stare_remaining > 0.0:
		# Continua acompanhando o player enquanto encara
		if is_instance_valid(chase_target):
			var dir = (chase_target.global_position - global_position).normalized()
			align_target_angle = dir.angle()
			var diff2 = wrapf(align_target_angle - rotation, -PI, PI)
			rotation += clamp(diff2, -step, step)
			rotation = wrapf(rotation, -PI, PI)

		stare_remaining -= delta
		if stare_remaining <= 0.0:
			start_chase()
		return

	var diff = wrapf(align_target_angle - rotation, -PI, PI)

	if abs(diff) <= step:
		rotation = wrapf(align_target_angle, -PI, PI)
		stare_remaining = stare_time
	else:
		rotation += sign(diff) * step

# ============================================================
# FASE 2: BUSCA (GIRO DE 360°) — usada ao chegar em destino
# ============================================================
func start_search() -> void:
	look_state = LookState.SEARCH
	look_dir = 1 if randi() % 2 == 0 else -1
	look_remaining = deg2rad(rand_range(look_min_deg, look_max_deg))

func do_look(delta: float) -> void:
	var step = deg2rad(look_speed_deg) * delta
	step = min(step, look_remaining)
	rotation += look_dir * step
	look_remaining -= step
	if look_remaining <= 0.0:
		finish_look()

func finish_look() -> void:
	look_state = LookState.NONE
	rotation = wrapf(rotation, -PI, PI)
	current_index = (current_index + 1) % possible_destinations.size()
	make_path()

# ============================================================
# FASE 3: PERSEGUIÇÃO
# ============================================================
func start_chase() -> void:
	if not is_instance_valid(chase_target):
		# Sem alvo válido, volta a patrulhar
		end_chase()
		return

	look_state = LookState.CHASE
	chase_path = []
	chase_repath_timer = 0.0
	_repath_to_player()

func do_chase(delta: float) -> void:
	# Perdeu o alvo (player saiu da árvore ou muito longe)
	if not is_instance_valid(chase_target):
		end_chase()
		return

	var dist_to_player = global_position.distance_to(chase_target.global_position)
	if dist_to_player > chase_lose_distance:
		end_chase()
		return

	# Perto o suficiente: para e fica encarando
	if dist_to_player <= chase_stop_distance:
		motion = Vector2.ZERO
		var dir = (chase_target.global_position - global_position).normalized()
		var target_angle = dir.angle()
		rotation = lerp_angle(rotation, target_angle, 0.3)
		return

	# Recalcula o caminho periodicamente (o player se move)
	chase_repath_timer -= delta
	if chase_repath_timer <= 0.0:
		_repath_to_player()
		chase_repath_timer = chase_repath_interval

	if chase_path.size() == 0:
		# Sem caminho (player atrás de parede, etc.) — cai para movimento direto
		var dir = (chase_target.global_position - global_position).normalized()
		motion = dir * MAX_SPEED * chase_speed
		move_and_slide(motion)
		rotation = lerp_angle(rotation, dir.angle(), 0.2)
		return

	# Segue o caminho até o player
	var next_point = chase_path[0]
	if global_position.distance_to(next_point) <= nav_stop_threshold:
		chase_path.remove(0)
		if chase_path.size() == 0:
			return

	next_point = chase_path[0]
	var target_direction = (next_point - global_position).normalized()
	rotation = lerp_angle(rotation, target_direction.angle(), 0.15)
	motion = target_direction * MAX_SPEED * chase_speed
	move_and_slide(motion)

func _repath_to_player() -> void:
	if not is_instance_valid(chase_target):
		chase_path = []
		return
	chase_path = navigation.get_simple_path(
		global_position,
		chase_target.global_position,
		false
	)

func end_chase() -> void:
	# Volta a patrulhar a partir do próximo destino
	look_state = LookState.NONE
	chase_target = null
	chase_path = []
	motion = Vector2.ZERO
	current_index = (current_index + 1) % possible_destinations.size()
	make_path()

# ============================================================
# PATRULHA (NAVEGAÇÃO)
# ============================================================
func navigate() -> void:
	var distance_to_destination = global_position.distance_to(path[0])
	destination = path[0]
	if distance_to_destination > nav_stop_threshold:
		move()
	else:
		update_path()

func update_path() -> void:
	if path.size() <= 1:
		path = []
		start_look_at_destination()
	else:
		path.remove(0)

func start_look_at_destination() -> void:
	look_state = LookState.SEARCH
	look_dir = 1 if randi() % 2 == 0 else -1
	look_remaining = deg2rad(rand_range(look_min_deg, look_max_deg))

func move() -> void:
	var target_direction = (path[0] - global_position).normalized()
	var target_angle = target_direction.angle()
	rotation = lerp_angle(rotation, target_angle, 0.1)

	motion = (destination - position).normalized() * MAX_SPEED * walk_speed
	move_and_slide(motion)

func make_path() -> void:
	if possible_destinations.size() == 0:
		return

	var attempts = 0
	while attempts < possible_destinations.size():
		var next_destination = possible_destinations[current_index]
		path = navigation.get_simple_path(global_position, next_destination.global_position, false)
		if path.size() > 0:
			return
		current_index = (current_index + 1) % possible_destinations.size()
		attempts += 1

	path = []

# ============================================================
# DETECÇÃO DO PLAYER
# ============================================================
func _on_PlayerDetection_body_entered(body: Node) -> void:
	# Só inicia a reação se estiver patrulhando normalmente
	if body.collision_layer != 1:
#		print(body.collision_layer)
		return
	if look_state == LookState.NONE:
		chase_target = body
		start_align_to_player(body.global_position)

# [NOVO] Player saiu da área de detecção
func _on_PlayerDetection_body_exited(body: Node) -> void:
	# Só reage se for o player que estávamos perseguindo/encarando
	if body != chase_target:
		return

	# Se estava perseguindo, alinhando ou encarando, cancela e volta a patrulhar
	if look_state == LookState.CHASE or look_state == LookState.ALIGN:
		end_chase()
	# Se estava na varredura de 360°, deixa terminar normalmente
	# (a busca é um comportamento de patrulha, não de reação ao player)
