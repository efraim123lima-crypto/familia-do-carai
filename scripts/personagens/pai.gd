# =====================================================================
# Pai.gd  —  O pai raposa jogável, em PRIMEIRA PESSOA
# ---------------------------------------------------------------------
# Vai no nó raiz da cena "pai.tscn" (um CharacterBody3D).
# Em primeira pessoa a câmera fica nos "olhos" do personagem:
#   - mexer o mouse para os lados gira o CORPO inteiro
#   - mexer o mouse para cima/baixo gira só a CABEÇA (a câmera)
#
# Controles:
#   W A S D  -> andar           Shift  -> correr
#   Espaço   -> pular           Mouse  -> olhar
#   E        -> interagir com o que está na mira (ex.: a mãe)
#   Clique esquerdo -> golpe (acerta criaturas na mira)
#   F        -> comer 1 Frutinha do estoque (+15 de vida)
#   B        -> menu de construção (Módulo 8)
#   H        -> num filho ADULTO: chamar um par / pedir um filhote ao casal (Módulo 9)
#   Clique   -> prender o mouse Esc    -> soltar o mouse
# =====================================================================
extends CharacterBody3D

# ---------- CONFIGURAÇÕES ----------
@export var velocidade_andar: float = 4.0
@export var velocidade_correr: float = 7.0
@export var forca_pulo: float = 5.0
@export var aceleracao: float = 10.0
## (Não é mais usada: a sensibilidade agora fica em Opções, no menu.)
@export var sensibilidade_mouse: float = 0.0025
## Combate (Módulo 5)
@export var dano_golpe: float = 10.0
@export var intervalo_golpe: float = 0.45

var gravidade: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var posicao_inicial := Vector3.ZERO
var _recarga_golpe := 0.0
## Segundos desde o último golpe que ACERTOU (o HUD usa para mostrar o "X").
var tempo_desde_acerto := 99.0
var _relogio_passo := 0.0       # Módulo 12: intervalo entre os sons de passo
var _vida_antes := 0.0          # para saber quando a vida caiu (som de dano)

@onready var cabeca: Node3D = $Cabeca          # gira para cima/baixo
@onready var camera: Camera3D = $Cabeca/Camera3D
@onready var mira: RayCast3D = $Cabeca/Mira    # "raio invisível" que sai dos olhos e vê o que está na frente
@onready var vida: Vida = $Vida


func _ready() -> void:
	posicao_inicial = global_position
	_criar_controles()
	mira.add_exception(self)   # o raio não deve detectar o próprio corpo do pai
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	vida.acabou.connect(_desmaiar)
	# Som de dano quando a vida diminui
	_vida_antes = vida.atual
	vida.mudou.connect(_on_vida_mudou_som)


func _on_vida_mudou_som(atual: float, _maximo: float) -> void:
	if atual < _vida_antes:
		SomManager.tocar("dano")
	_vida_antes = atual


func _process(delta: float) -> void:
	_recarga_golpe -= delta
	tempo_desde_acerto += delta


func _physics_process(delta: float) -> void:
	# 1) Gravidade e pulo — Módulo 14: NADAR (com o corpo dentro d'água ele
	#    boia; segurar Espaço sobe; andar na água é mais devagar)
	var na_agua := global_position.y + 0.9 < Terreno.NIVEL_MAR
	if na_agua:
		var subir := 2.6 if Input.is_action_pressed("pular") else 0.7
		velocity.y = lerpf(velocity.y, subir, 4.0 * delta)
	elif not is_on_floor():
		velocity.y -= gravidade * delta
	elif Input.is_action_just_pressed("pular"):
		velocity.y = forca_pulo

	# 2) WASD -> direção relativa para onde o CORPO está virado
	var entrada := Input.get_vector("mover_esquerda", "mover_direita", "mover_frente", "mover_tras")
	var direcao := (global_basis * Vector3(entrada.x, 0.0, entrada.y))
	direcao.y = 0.0
	direcao = direcao.normalized()

	# 3) Andar/correr com aceleração suave
	var vel_max := velocidade_correr if Input.is_action_pressed("correr") else velocidade_andar
	if na_agua:
		vel_max *= 0.55
	velocity.x = lerpf(velocity.x, direcao.x * vel_max, aceleracao * delta)
	velocity.z = lerpf(velocity.z, direcao.z * vel_max, aceleracao * delta)

	move_and_slide()

	# 4) Som de passos (mais rápidos correndo)
	var vel_plana := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and vel_plana > 1.0:
		_relogio_passo -= delta
		if _relogio_passo <= 0.0:
			SomManager.tocar("passo", 2.0)
			_relogio_passo = 0.28 if vel_plana > velocidade_andar + 0.5 else 0.45
	else:
		_relogio_passo = 0.0

	if global_position.y < -20.0:
		global_position = posicao_inicial
		velocity = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Módulo 14: bloco/construção na mão = coloca na grade; senão golpeia
		var blocos = get_tree().get_first_node_in_group("blocos_mundo")
		if not (blocos and blocos.colocar_da_mao()):
			_golpear()

	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
		var blocos = get_tree().get_first_node_in_group("blocos_mundo")
		if blocos:
			blocos.quebrar_mirado()

	elif event.is_action_pressed("ui_cancel"):   # Esc
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sensibilidade := Opcoes.get_sensibilidade()   # Módulo 13: vem das Opções
		rotate_y(-event.relative.x * sensibilidade)                       # corpo: esquerda/direita
		cabeca.rotation.x = clampf(cabeca.rotation.x - event.relative.y * sensibilidade,
			deg_to_rad(-85.0), deg_to_rad(85.0))                          # cabeça: cima/baixo

	elif event.is_action_pressed("interagir"):
		var alvo = _alvo_na_mira()   # sem ":=" de propósito: assim podemos chamar interagir()
		if alvo and alvo.has_method("interagir"):
			alvo.interagir()

	elif event.is_action_pressed("chamar"):   # Módulo 16: chamar a atenção (Q)
		var alvo = _alvo_para_chamar()
		if alvo:
			alvo.cumprimentar(self)

	elif event.is_action_pressed("comer"):
		_comer_frutinha()

	elif event.is_action_pressed("familia"):
		var alvo = _alvo_na_mira()
		if alvo and alvo.has_method("formar_familia") and alvo.get_texto_familia() != "":
			alvo.formar_familia()

	elif event.is_action_pressed("construir"):
		var menu = get_tree().get_first_node_in_group("menu_construcao")   # sem ":=" para poder chamar alternar()
		if menu:
			menu.alternar()

	# Módulo 14: obras na construção que está na mira
	elif event.is_action_pressed("melhorar") or event.is_action_pressed("mover") or event.is_action_pressed("demolir"):
		var alvo = _alvo_na_mira()
		var menu = get_tree().get_first_node_in_group("menu_construcao")
		if alvo and alvo.is_in_group("construcao") and menu:
			if event.is_action_pressed("melhorar"):
				menu.melhorar(alvo)
			elif event.is_action_pressed("mover"):
				menu.mover(alvo)
			else:
				menu.demolir(alvo)


# ---------------------------------------------------------------------
# Combate
# ---------------------------------------------------------------------

## Golpe com o clique esquerdo: acerta o que estiver na mira (até 3 m).
func _golpear() -> void:
	if _recarga_golpe > 0.0:
		return
	_recarga_golpe = intervalo_golpe
	SomManager.tocar("golpe")

	# "Soco" da câmera para frente e de volta (dá sensação de impacto)
	var tween := create_tween()
	tween.tween_property(camera, "position:z", -0.12, 0.06)
	tween.tween_property(camera, "position:z", 0.0, 0.12)

	if not mira.is_colliding():
		return
	var no := mira.get_collider() as Node
	# Módulo 14: com Machado/Picareta, golpear uma árvore/rocha coleta dela
	if no and no.is_in_group("fonte_recurso") and no.has_method("ferramenta_serve"):
		if no.call("ferramenta_serve", Inventario.item_selecionado()):
			no.call("interagir")
			tempo_desde_acerto = 0.0
			return
	while no != null and not no.has_method("receber_ataque"):
		no = no.get_parent()
	if no:
		no.call("receber_ataque", dano_golpe + _bonus_ferramenta(), global_position)
		tempo_desde_acerto = 0.0
		SomManager.tocar("acerto")


## Ferramentas também são armas: Machado +8 de dano, Picareta +5.
func _bonus_ferramenta() -> float:
	match Inventario.item_selecionado():
		"machado":
			return 8.0
		"picareta":
			return 5.0
	return 0.0


## Tecla F: gasta 1 Frutinha do estoque e recupera 15 de vida.
func _comer_frutinha() -> void:
	if not vida.esta_ferido():
		print("[Pai] Não estou com fome agora.")
		return
	if FamiliaManager.gastar_recurso("fruta", 1):
		vida.curar(15.0)
		print("[Pai] Nhac! +15 de vida.")
	else:
		print("[Pai] Não tem frutinha no estoque.")


## Vida chegou a 0: o pai desmaia e acorda na Área Segura com metade da vida.
func _desmaiar() -> void:
	print("[Combate] O pai desmaiou... e acordou na toca.")
	var zona := get_tree().get_first_node_in_group("zona_segura") as Node3D
	global_position = zona.global_position + Vector3(0, 0.5, 2) if zona else posicao_inicial
	velocity = Vector3.ZERO
	vida.curar(vida.maximo * 0.5)


# ---------------------------------------------------------------------
# Interação
# ---------------------------------------------------------------------

## Devolve o personagem/objeto que está na mira (até 3 m), ou null.
## O raio pode bater numa PARTE do personagem (ex.: a AreaClique do filhote),
## então subimos na árvore até achar quem sabe interagir.
func _alvo_na_mira() -> Node:
	if not mira.is_colliding():
		return null
	var no := mira.get_collider() as Node
	while no != null:
		if no.has_method("interagir"):
			return no
		no = no.get_parent()
	return null


## Tecla Q: quem está na mira ou, se ninguém, o da família mais perto (até 3,5 m).
func _alvo_para_chamar() -> Node:
	var alvo = _alvo_na_mira()
	if alvo and alvo.has_method("cumprimentar"):
		return alvo
	var melhor: Node = null
	var menor := 3.5
	for no in get_tree().get_nodes_in_group("familia"):
		if no == self or not no.has_method("cumprimentar"):
			continue
		var d := (no as Node3D).global_position.distance_to(global_position)
		if d < menor:
			menor = d
			melhor = no
	return melhor


## Texto que o HUD mostra embaixo da mira, ex.: "[E] Interagir com a mãe".
func get_texto_interacao() -> String:
	var alvo = _alvo_na_mira()
	if alvo == null:
		return ""
	var partes: Array[String] = []
	if alvo.has_method("get_texto_interacao"):
		partes.append("[E] " + alvo.get_texto_interacao())
	if alvo.has_method("cumprimentar"):
		partes.append("[Q] Chamar")
	if alvo.has_method("get_texto_familia"):
		var texto_familia: String = alvo.get_texto_familia()
		if texto_familia != "":
			partes.append("[H] " + texto_familia)
	var texto := "     ".join(partes)
	var na_mao := Inventario.item_selecionado()
	if alvo.is_in_group("fonte_recurso") and alvo.has_method("ferramenta_serve") and alvo.call("ferramenta_serve", na_mao):
		texto += "     [Clique] usar %s (2x)" % Catalogo.nome_item(na_mao)
	if alvo.has_method("get_texto_obras"):   # construção: melhorar / mover / demolir
		texto += "
" + alvo.get_texto_obras()
	return texto


## Cria as ações de teclado por código (não precisa mexer no Mapa de Entrada).
func _criar_controles() -> void:
	var teclas := {
		"mover_frente": KEY_W,
		"mover_tras": KEY_S,
		"mover_esquerda": KEY_A,
		"mover_direita": KEY_D,
		"correr": KEY_SHIFT,
		"pular": KEY_SPACE,
		"interagir": KEY_E,
		"comer": KEY_F,
		"construir": KEY_B,
		"melhorar": KEY_R,     # Módulo 14
		"mover": KEY_V,
		"demolir": KEY_X,
		"familia": KEY_H,
		"chamar": KEY_Q,       # Módulo 16
	}
	for acao in teclas:
		if InputMap.has_action(acao):
			continue
		InputMap.add_action(acao)
		var tecla := InputEventKey.new()
		tecla.physical_keycode = teclas[acao]   # mesma posição em qualquer teclado (ABNT, US...)
		InputMap.action_add_event(acao, tecla)
