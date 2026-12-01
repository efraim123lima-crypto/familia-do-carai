# =====================================================================
# Mae.gd  —  A mãe raposa como NPC (controlada pelo computador)
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "mae.tscn" (um CharacterBody3D, grupo "mae").
# Comportamento (Módulo 16: quem decide é o Cerebro — scripts/ia/cerebro.gd):
#   - passeia em volta da toca, chama os pequenos que se afastam,
#     come do estoque quando tem fome e dorme à noite
#   - perigo: "Fiquem atrás de mim!" — cerca o inimigo junto com os jovens
#   - Fogo de Raposa: 3 chamas douradas giram em volta dela e voam nas Sombras
#   - quando o pai chega perto, ela para e vira para ele
#   - o pai pode interagir com ela (tecla E) e chamar a atenção (tecla Q)
# Os filhotes continuam seguindo a mãe (eles procuram o grupo "mae").
# =====================================================================
extends CharacterBody3D

# ---------- CONFIGURAÇÕES ----------
@export var velocidade: float = 1.4
## Até que distância da toca ela passeia.
@export var raio_passeio: float = 6.0
## Se o pai chegar mais perto que isso, ela para e olha para ele.
@export var distancia_conversa: float = 3.0
## Fogo de Raposa da mãe: chamas girando em volta e lançadas nas Sombras.
@export var fogo_quantidade: int = 3
@export var fogo_cor: Color = FogoRaposa.DOURADO
@export var fogo_dano: float = 14.0
@export var fogo_recarga: float = 4.0
@export var fogo_alcance: float = 9.0

var gravidade: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _toca := Vector3.ZERO
var _cerebro: Cerebro = null
var _tempo_preso := 0.0
var _fogos: Array = []          # chamas em órbita (FogoRaposa)
var _recarga_fogo := 2.0

@onready var visual: Node3D = $Visual
@onready var placa: Label3D = $Placa
@onready var vida: Vida = $Vida
@onready var partes_com_pelo: Array[MeshInstance3D] = [
	$Visual/Corpo, $Visual/Cabeca, $Visual/OrelhaE, $Visual/OrelhaD, $Visual/Cauda,
]


func _ready() -> void:
	_toca = global_position
	_pintar_pelo()
	_cerebro = Cerebro.criar(self, null, 2.55)   # balão de fala acima da placa
	vida.acabou.connect(_desmaiar)


## Fogo de Raposa: as chamas giram em volta da cauda/ombros; quando uma
## Sombra chega perto, uma delas voa até ela (e outra nasce na recarga).
func _process(delta: float) -> void:
	_recarga_fogo -= delta
	if _recarga_fogo > 0.0:
		return
	_recarga_fogo = 0.5
	FogoRaposa.manter_orbita(self, _fogos, fogo_quantidade, fogo_cor, 0.75, 1.05, 0.32)
	var alvo := Guardiao.hostil_mais_perto(get_tree(), global_position, fogo_alcance)
	if alvo and not _fogos.is_empty():
		var chama: FogoRaposa = _fogos.pop_back()
		chama.atirar(alvo, fogo_dano * FamiliaManager.mult_dano_magico())   # Totem Espiritual
		_recarga_fogo = fogo_recarga


## Vida chegou a 0: volta para a toca com metade da vida.
func _desmaiar() -> void:
	global_position = _toca + Vector3(0, 0.5, 0)
	vida.curar(vida.maximo * 0.5)
	_falar("Ai... preciso descansar.")


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravidade * delta

	var direcao := Vector3.ZERO
	if _cerebro.parado:
		if _cerebro.olhar != Vector3.INF:
			_virar_para(_cerebro.olhar - global_position, delta)
	else:
		var falta := Vector2(_cerebro.alvo.x - global_position.x, _cerebro.alvo.z - global_position.z).length()
		if falta > 0.3:
			direcao = _cerebro.proximo_ponto() - global_position
			direcao.y = 0.0
			direcao = direcao.normalized()
			_virar_para(direcao, delta)

	var vel := velocidade * _cerebro.mult_vel
	velocity.x = direcao.x * vel
	velocity.z = direcao.z * vel
	move_and_slide()

	# Presa (ex.: empurrando a caixa) por 3 s? Pede outro destino ao cérebro.
	if direcao != Vector3.ZERO and get_real_velocity().length() < vel * 0.2:
		_tempo_preso += delta
		if _tempo_preso > 3.0:
			_tempo_preso = 0.0
			_cerebro.travou()
	else:
		_tempo_preso = 0.0

	_atualizar_placa()


# ---------------------------------------------------------------------
# Interação com o pai (o pai.gd chama estas duas funções)
# ---------------------------------------------------------------------

func get_texto_interacao() -> String:
	return "Interagir com a mãe"


## Tecla Q do pai: responde com carinho, acena e dá um pulinho.
func cumprimentar(pai: Node3D) -> void:
	_cerebro.atender_chamado(pai)
	var fisica := get_node_or_null("FisicaSecundaria")
	if fisica and fisica.get("animacao"):
		fisica.animacao.gesto("acenar")
	if is_on_floor():
		velocity.y = 2.6


func interagir() -> void:
	if GravidezManager.gravida:
		_falar("O filhote nasce em " + GravidezManager.get_tempo_restante_texto())
	elif GravidezManager.engravidar():
		_falar("Vamos aumentar a família!")


# ---------------------------------------------------------------------
# Funções internas
# ---------------------------------------------------------------------

## Gira o boneco suavemente para uma direção (a frente é o -Z).
func _virar_para(direcao: Vector3, delta: float) -> void:
	if Vector2(direcao.x, direcao.z).length() < 0.01:
		return
	var angulo := atan2(-direcao.x, -direcao.z)
	visual.rotation.y = lerp_angle(visual.rotation.y, angulo, 6.0 * delta)


## Mostra uma frase no balão de fala em cima da cabeça.
func _falar(frase: String) -> void:
	_cerebro.balao.falar(frase, 3.0, true)
	print("[Mãe] ", frase)


func _atualizar_placa() -> void:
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
