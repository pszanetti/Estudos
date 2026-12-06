extends "res://Characters/NPC/PlayerDetection.gd"


# ============================================================
# REFERÊNCIAS GLOBAIS
# ============================================================
onready var navigation = Global.navigation
onready var avaliable_destinations = Global.destinations
# ============================================================
# TEMPO OLHANDO PARA O PLAYER (após alinhar)
# ============================================================
export var stare_time = 1.5   # segundos parado encarando o player
var stare_remaining = 0.0

# ============================================================
# MOVIMENTAÇÃO / PATRULHA
# ============================================================
var motion: Vector2
var possible_destinations = []
var path = []
var destination: Vector2

export var nav_stop_threshold = 5
export var walk_speed = 0.5
export var start_offset: int = 0   # Permite escolher no Inspector onde este guarda começa na rota

var current_index: int = 0

# ============================================================
# OLHAR AO REDOR (BUSCA DE 360°)
# ============================================================
export var look_speed_deg = 90.0    # graus por segundo durante a busca
export var look_min_deg = 180.0
export var look_max_deg = 360.0

# ============================================================
# ALINHAMENTO RÁPIDO AO PLAYER
# ============================================================
export var align_speed_deg = 720.0  # graus por segundo ao virar para o player

# ============================================================
# ESTADOS DE OLHAR
# ============================================================
# NONE   = patrulhando normalmente
# ALIGN  = girando rápido para encarar o player
# SEARCH = fazendo a varredura de 360°
enum LookState { NONE, ALIGN, SEARCH }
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
		# Define o ponto de partida na ordem com base no offset do Inspector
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
		_:
			# Estado NONE: patrulha normal
			if path.size() > 0:
				navigate()

# ============================================================
# FASE 1: ALINHAMENTO RÁPIDO AO PLAYER
# ============================================================
func start_align_to_player(player_pos: Vector2) -> void:
	look_state = LookState.ALIGN
	motion = Vector2.ZERO
	path = []

	# Calcula o ângulo do guarda até o player
	var dir = (player_pos - global_position).normalized()
	align_target_angle = dir.angle()

func do_align(delta: float) -> void:
	var step = deg2rad(align_speed_deg) * delta
	var diff = wrapf(align_target_angle - rotation, -PI, PI)

	if abs(diff) <= step:
		# Chegou na direção do player
		rotation = wrapf(align_target_angle, -PI, PI)
		start_search()
	else:
		rotation += sign(diff) * step

# ============================================================
# FASE 2: BUSCA (GIRO DE 360°)
# ============================================================
func start_search() -> void:
	look_state = LookState.SEARCH
	# Sorteia direção e ângulo total da busca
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
	rotation = wrapf(rotation, -PI, PI)  # normaliza para -180°..180°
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
	# Se chegou ao final do caminho atual (chegou no Position2D)
	if path.size() <= 1:
		path = []          # impede o navigate() de rodar enquanto observa
		start_look_at_destination()
	else:
		path.remove(0)

# Olhar padrão ao chegar em um Position2D (não é reação ao player)
func start_look_at_destination() -> void:
	look_state = LookState.SEARCH
	look_dir = 1 if randi() % 2 == 0 else -1
	look_remaining = deg2rad(rand_range(look_min_deg, look_max_deg))

func move() -> void:
	# 1. Calcula o vetor de direção até o próximo ponto do caminho
	var target_direction = (path[0] - global_position).normalized()
	# 2. Descobre qual é o ângulo (em radianos) que o NPC precisa olhar
	var target_angle = target_direction.angle()
	# 3. Interpola suavemente o ângulo atual da rotação para o ângulo de destino
	rotation = lerp_angle(rotation, target_angle, 0.1)

	motion = (destination - position).normalized() * MAX_SPEED * walk_speed
	move_and_slide(motion)

func make_path() -> void:
	if possible_destinations.size() == 0:
		return

	# Tenta encontrar um destino alcançável, evitando recursão infinita
	var attempts = 0
	while attempts < possible_destinations.size():
		var next_destination = possible_destinations[current_index]
		path = navigation.get_simple_path(global_position, next_destination.global_position, false)
		if path.size() > 0:
			return
		current_index = (current_index + 1) % possible_destinations.size()
		attempts += 1

	# Nenhum destino alcançável
	path = []

# ============================================================
# DETECÇÃO DO PLAYER
# ============================================================
func _on_PlayerDetection_body_entered(body: Node) -> void:
	# Só reage se estiver patrulhando normalmente
	if look_state == LookState.NONE:
		start_align_to_player(body.global_position)
