# =====================================================================
# Mae.gd  —  A mãe raposa como NPC (controlada pelo computador)
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "mae.tscn" (um CharacterBody3D, grupo "mae").
# Comportamento:
#   - passeia sozinha em volta do lugar onde começou (a "toca")
#   - quando o pai chega perto, ela para e vira para ele
#   - o pai pode interagir com ela (tecla E) olhando para ela
# Os filhotes continuam seguindo a mãe (eles procuram o grupo "mae").
# =====================================================================
extends CharacterBody3D

# ---------- CONFIGURAÇÕES ----------
@export var velocidade: float = 1.4
## Até que distância da toca ela passeia.
@export var raio_passeio: float = 6.0
## Se o pai chegar mais perto que isso, ela para e olha para ele.
@export var distancia_conversa: float = 3.0

var gravidade: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _toca := Vector3.ZERO
var _alvo := Vector3.ZERO
var _espera := 0.0
var _tempo_andando := 0.0
var _tempo_fala := 0.0
## Tamanho das roupas do guarda-roupa (o AdaptadorModelo muda quando há modelo .glb).
var tamanho_roupa: float = 1.0

@onready var visual: Node3D = $Visual
@onready var placa: Label3D = $Placa
@onready var vida: Vida = $Vida
@onready var partes_com_pelo: Array[MeshInstance3D] = [
	$Visual/Corpo, $Visual/Cabeca, $Visual/OrelhaE, $Visual/OrelhaD, $Visual/Cauda,
]


func _ready() -> void:
	_toca = global_position
	_pintar_pelo()
	_escolher_novo_alvo()
	# Guarda-roupa: veste as roupas atuais e fica atenta a trocas
	Vestimenta.aplicar(self, FamiliaManager.roupas_mae, tamanho_roupa)
	FamiliaManager.roupas_mudaram.connect(_on_roupas_mudaram)
	vida.acabou.connect(_desmaiar)


## Vida chegou a 0: volta para a toca com metade da vida.
func _desmaiar() -> void:
	global_position = _toca + Vector3(0, 0.5, 0)
	vida.curar(vida.maximo * 0.5)
	_falar("Ai... preciso descansar.")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravidade * delta

	var direcao := Vector3.ZERO
	var pai := get_tree().get_first_node_in_group("pai") as Node3D

	if pai and global_position.distance_to(pai.global_position) < distancia_conversa:
		# Pai por perto: fica parada olhando para ele
		_virar_para(pai.global_position - global_position, delta)
	elif _espera > 0.0:
		_espera -= delta
	else:
		var ate_alvo := _alvo - global_position
		ate_alvo.y = 0.0
		_tempo_andando += delta
		# Chegou (ou ficou presa mais de 8 s, ex.: empurrando a caixa)? Descansa e escolhe outro lugar.
		if ate_alvo.length() < 0.3 or _tempo_andando > 8.0:
			_espera = randf_range(2.0, 5.0)
			_escolher_novo_alvo()
		else:
			direcao = ate_alvo.normalized()
			_virar_para(direcao, delta)

	velocity.x = direcao.x * velocidade
	velocity.z = direcao.z * velocidade
	move_and_slide()

	_atualizar_placa(delta)


# ---------------------------------------------------------------------
# Interação com o pai (o pai.gd chama estas duas funções)
# ---------------------------------------------------------------------

func get_texto_interacao() -> String:
	return "Interagir com a mãe"


# --- Guarda-roupa (o pai e a tela do guarda-roupa usam estas duas) ---
func get_roupas() -> Dictionary:
	return FamiliaManager.roupas_mae


func get_nome_vestivel() -> String:
	return "Mãe"


func _on_roupas_mudaram(roupas: Dictionary) -> void:
	if is_same(roupas, FamiliaManager.roupas_mae):   # é a roupa DELA que mudou?
		Vestimenta.aplicar(self, roupas, tamanho_roupa)


func interagir() -> void:
	if GravidezManager.gravida:
		_falar("O filhote nasce em " + GravidezManager.get_tempo_restante_texto())
	elif GravidezManager.engravidar():
		_falar("Vamos aumentar a família!")


# ---------------------------------------------------------------------
# Funções internas
# ---------------------------------------------------------------------

func _escolher_novo_alvo() -> void:
	var angulo := randf() * TAU
	_alvo = _toca + Vector3(cos(angulo), 0.0, sin(angulo)) * randf() * raio_passeio
	_tempo_andando = 0.0


## Gira o boneco suavemente para uma direção (a frente é o -Z).
func _virar_para(direcao: Vector3, delta: float) -> void:
	if Vector2(direcao.x, direcao.z).length() < 0.01:
		return
	var angulo := atan2(-direcao.x, -direcao.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, angulo, 6.0 * delta)


## Mostra uma frase na plaquinha por 3 segundos.
func _falar(frase: String) -> void:
	placa.text = "Mãe\n\"" + frase + "\""
	_tempo_fala = 3.0
	print("[Mãe] ", frase)


func _atualizar_placa(delta: float) -> void:
	if _tempo_fala > 0.0:
		_tempo_fala -= delta
		return
	var texto := "Mãe\n(grávida)" if GravidezManager.gravida else "Mãe"
	if vida.esta_ferido():
		texto += "\nVida " + vida.texto()
	placa.text = texto


## Pinta o pelo com a cor da variação dela (FamiliaManager.variacao_mae).
func _pintar_pelo() -> void:
	var info: Dictionary = Catalogo.VARIACOES.get(FamiliaManager.variacao_mae, {})
	var material := StandardMaterial3D.new()
	material.albedo_color = info.get("cor", Color(0.85, 0.40, 0.15))
	for parte in partes_com_pelo:
		parte.material_override = material
