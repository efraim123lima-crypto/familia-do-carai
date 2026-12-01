# =====================================================================
# Sombra.gd  —  Criatura hostil da área perigosa
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "sombra.tscn" (CharacterBody3D, grupo "hostil").
# Comportamento:
#   - vaga devagar perto de onde nasceu
#   - se alguém da família (grupo "familia") chegar perto, persegue e morde
#   - NUNCA entra na Área Segura (para na beirada e desiste)
#   - não se afasta mais que "raio_coleira" de onde nasceu
#   - à noite fica 30% mais rápida
# =====================================================================
extends CharacterBody3D

@export var velocidade: float = 2.6
@export var raio_deteccao: float = 9.0
@export var raio_coleira: float = 16.0
@export var dano: float = 8.0
@export var alcance_ataque: float = 1.3
@export var intervalo_ataque: float = 1.0
## Usa o modelo da Cabeça Chorona (a chefe desliga e usa o dela).
@export var usar_modelo: bool = true
## Altura do modelo no jogo (m).
@export var altura_cabeca: float = 0.8

const MODELO_SOMBRA := "res://assets/modelos/inimigos/cabeca_chorona.glb"
# Medidas do .glb (unidades dele): pés em y = -184, centro em x = -14, z = 249,
# ~340 de altura; a frente dele é +Z.
const MODELO_ALTURA := 340.0
const MODELO_CENTRO := Vector3(-14.0, -184.0, 249.0)

var gravidade: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _origem := Vector3.ZERO
var _alvo: Node3D = null
var _recarga := 0.0
var _ponto_vagar := Vector3.ZERO
var _tempo_vagar := 0.0
var _empurrao := Vector3.ZERO     # empurrão ao levar um golpe

@onready var vida: Vida = $Vida
@onready var visual: Node3D = $Visual
var material_corpo := StandardMaterial3D.new()   # cada Sombra tem o seu, para piscar sozinha
var cor_normal := Color(0.18, 0.08, 0.25)         # cor do corpo (a chefe troca por outra)
var _preso := 0.0        # dom Raízes Prendedoras: segundos que ainda fica lenta
var _revelado := 0.0     # dom Faro Místico (adolescente): mostra um "!" através das paredes
var _alerta: Label3D
var _anim: AnimationPlayer = null
var _pivo_modelo: Node3D = null
var _malhas_modelo: Array[MeshInstance3D] = []
var _mat_piscar_cabeca := StandardMaterial3D.new()
var _mat_presa_cabeca := StandardMaterial3D.new()


func _ready() -> void:
	add_to_group("hostil")
	_alerta = Label3D.new()
	_alerta.text = "!"
	_alerta.font_size = 160
	_alerta.outline_size = 16
	_alerta.modulate = Color(1.0, 0.25, 0.25)
	_alerta.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_alerta.no_depth_test = true
	_alerta.position.y = 1.6
	_alerta.visible = false
	add_child(_alerta)
	material_corpo.albedo_color = cor_normal
	($Visual/Corpo as MeshInstance3D).material_override = material_corpo
	_origem = global_position
	_ponto_vagar = _origem
	vida.acabou.connect(_morrer)
	if usar_modelo:
		_montar_modelo()


## Troca a cápsula pelo modelo da Cabeça Chorona (com IDLE e MOVE).
func _montar_modelo() -> void:
	var cena: PackedScene = load(MODELO_SOMBRA) if ResourceLoader.exists(MODELO_SOMBRA) else null
	if cena == null:
		return   # sem o modelo: fica a cápsula com olhos
	for no in visual.get_children():
		if no is MeshInstance3D:
			(no as MeshInstance3D).visible = false
	_pivo_modelo = Node3D.new()
	_pivo_modelo.rotation.y = PI          # a frente do modelo é +Z; a da Sombra é -Z
	visual.add_child(_pivo_modelo)
	var modelo := cena.instantiate() as Node3D
	var esc := altura_cabeca / MODELO_ALTURA
	modelo.scale = Vector3.ONE * esc
	modelo.position = -MODELO_CENTRO * esc
	_pivo_modelo.add_child(modelo)
	var players := modelo.find_children("*", "AnimationPlayer", true, false)
	if not players.is_empty():
		_anim = players[0] as AnimationPlayer
		for nome in ["IDLE", "MOVE"]:
			if _anim.has_animation(nome):
				_anim.get_animation(nome).loop_mode = Animation.LOOP_LINEAR
		_anim.play("IDLE")
		_anim.seek(randf() * 2.0)          # cada Sombra num tempo diferente
	for m in modelo.find_children("*", "MeshInstance3D", true, false):
		_malhas_modelo.append(m as MeshInstance3D)
	for mat in [_mat_piscar_cabeca, _mat_presa_cabeca]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_piscar_cabeca.albedo_color = Color(1, 1, 1, 0.8)
	_mat_presa_cabeca.albedo_color = Color(0.1, 0.5, 0.1, 0.5)


func _por_cima_modelo(mat: Material) -> void:
	for m in _malhas_modelo:
		if is_instance_valid(m):
			m.material_overlay = mat


## Animação do modelo: andando (MOVE, mais rápido quanto mais rápido anda) ou parada (IDLE).
func _animar_modelo() -> void:
	if _anim == null:
		return
	var v := Vector2(velocity.x, velocity.z).length()
	if v > 0.3:
		if _anim.current_animation != "MOVE":
			_anim.play("MOVE", 0.2)
		_anim.speed_scale = clampf(v / 2.0, 0.6, 2.0)
	else:
		if _anim.current_animation != "IDLE":
			_anim.play("IDLE", 0.3)
		_anim.speed_scale = 1.0


## Bote: o modelo pula um pouco para a frente e volta (ao morder).
func _bote() -> void:
	if _pivo_modelo == null:
		return
	var tw := create_tween()
	tw.tween_property(_pivo_modelo, "position", Vector3(0, 0.15, -0.35), 0.1)
	tw.tween_property(_pivo_modelo, "position", Vector3.ZERO, 0.25)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravidade * delta
	_recarga -= delta

	_alvo = _procurar_alvo()
	var vel := velocidade * (1.3 if TimeManager.eh_noite() else 1.0)
	if _preso > 0.0:
		vel *= 0.35   # dom Raízes Prendedoras: fica bem lenta
	var destino := global_position

	if _alvo:
		var distancia := _distancia_plana(global_position, _alvo.global_position)
		if distancia <= alcance_ataque:
			_tentar_morder()          # perto: para e morde
		else:
			destino = _alvo.global_position
	else:
		# Ninguém por perto: vaga devagar
		_tempo_vagar -= delta
		if _tempo_vagar <= 0.0:
			var angulo := randf() * TAU
			_ponto_vagar = _origem + Vector3(cos(angulo), 0, sin(angulo)) * randf() * 5.0
			_tempo_vagar = randf_range(3.0, 6.0)
		destino = _ponto_vagar
		vel *= 0.4

	var direcao := destino - global_position
	direcao.y = 0.0
	direcao = direcao.normalized() if direcao.length() > 0.3 else Vector3.ZERO

	# Regra de ouro: nunca pisar na Área Segura (nem perto de fogueiras)
	if _na_area_segura(global_position):
		# Já está dentro (ex.: construíram uma fogueira do lado dela)? Foge para casa.
		_alvo = null
		direcao = (_origem - global_position) * Vector3(1, 0, 1)
		direcao = direcao.normalized()
	elif direcao != Vector3.ZERO and _na_area_segura(global_position + direcao * 0.8):
		direcao = Vector3.ZERO

	velocity.x = direcao.x * vel + _empurrao.x
	velocity.z = direcao.z * vel + _empurrao.z
	_empurrao = _empurrao.move_toward(Vector3.ZERO, 12.0 * delta)

	var olhar_para := direcao
	if _alvo:
		olhar_para = _alvo.global_position - global_position
	if Vector2(olhar_para.x, olhar_para.z).length() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-olhar_para.x, -olhar_para.z), 8.0 * delta)

	move_and_slide()
	_animar_modelo()


## Chamado pelo dom Faro Místico: mostra o "!" por alguns segundos.
func revelar(segundos: float) -> void:
	_revelado = maxf(_revelado, segundos)


## Chamado pelo dom Raízes Prendedoras: fica lenta por alguns segundos.
func prender(segundos: float) -> void:
	_preso = maxf(_preso, segundos)
	material_corpo.albedo_color = Color(0.2, 0.3, 0.1)   # fica esverdeada enquanto presa
	_por_cima_modelo(_mat_presa_cabeca)


func _process(delta: float) -> void:
	_revelado -= delta
	_alerta.visible = _revelado > 0.0
	if _preso > 0.0:
		_preso -= delta
		if _preso <= 0.0:
			material_corpo.albedo_color = cor_normal   # volta à cor normal
			_por_cima_modelo(null)


## Chamado pelo pai (e pelos dons) ao acertar a criatura.
func receber_ataque(quantidade: float, de_onde: Vector3) -> void:
	vida.receber_dano(quantidade)
	var para_tras := global_position - de_onde
	para_tras.y = 0.0
	_empurrao = para_tras.normalized() * 6.0
	# Pisca em branco
	material_corpo.emission_enabled = true
	material_corpo.emission = Color.WHITE
	var tween := create_tween()   # o tween morre junto com a Sombra, então é seguro
	tween.tween_callback(func(): material_corpo.emission_enabled = false).set_delay(0.1)
	if not _malhas_modelo.is_empty():
		_por_cima_modelo(_mat_piscar_cabeca)
		tween.parallel().tween_callback(func(): _por_cima_modelo(_mat_presa_cabeca if _preso > 0.0 else null)).set_delay(0.1)


# ---------------------------------------------------------------------
# Funções internas
# ---------------------------------------------------------------------

func _procurar_alvo() -> Node3D:
	var melhor: Node3D = null
	var menor_distancia := raio_deteccao
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro == null:
			continue
		var vida_membro := membro.get_node_or_null("Vida") as Vida
		if vida_membro == null or vida_membro.atual <= 0.0:
			continue
		if _na_area_segura(membro.global_position):
			continue   # quem está na área segura está protegido
		if _distancia_plana(membro.global_position, _origem) > raio_coleira:
			continue   # longe demais do território dela
		var d := _distancia_plana(global_position, membro.global_position)
		if d < menor_distancia:
			melhor = membro
			menor_distancia = d
	return melhor


func _tentar_morder() -> void:
	if _recarga > 0.0 or _alvo == null:
		return
	_recarga = intervalo_ataque
	_bote()
	var vida_alvo := _alvo.get_node_or_null("Vida") as Vida
	if vida_alvo:
		vida_alvo.receber_dano(dano)


func _na_area_segura(ponto: Vector3) -> bool:
	# Grupo "protecao" = Área Segura + Fogueiras (Módulo 8)
	for zona in get_tree().get_nodes_in_group("protecao"):
		if zona.call("contem", ponto):   # call() = chama a função contem() do zona.gd / construcao.gd
			return true
	return false


func _distancia_plana(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _morrer() -> void:
	print("[Combate] Uma Sombra foi derrotada!")
	SomManager.tocar_em("sombra_morre", global_position)
	FamiliaManager.inimigo_derrotado.emit(global_position)   # Módulo 15: filhotes perto ganham Força
	queue_free()
