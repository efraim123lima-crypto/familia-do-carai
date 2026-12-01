# =====================================================================
# ChefeSombra.gd  —  A Sombra Anciã, chefe das noites de lua cheia (Módulo 11)
# ---------------------------------------------------------------------
# "extends" com o caminho do sombra.gd = HERANÇA: a chefe já sabe tudo
# que uma Sombra comum sabe (perseguir, morder, respeitar a Área Segura
# e as fogueiras, levar golpes...). Aqui só acrescentamos o que é novo:
#
#   - Onda Sombria: um anel vermelho cresce no chão por 1,2 s (é o AVISO!)
#     e depois explode, ferindo quem ainda estiver dentro. Saia do anel!
#   - Fúria: com metade da vida fica mais rápida, morde mais forte,
#     solta ondas com mais frequência e invoca 2 Sombras comuns.
#   - É pesada: empurrões e Raízes Prendedoras fazem metade do efeito.
#   - Ao ser derrotada: recompensa + Bênção da Lua (dons podem evoluir).
# =====================================================================
extends "res://scripts/inimigos/sombra.gd"

const CENA_SOMBRA := preload("res://cenas/inimigos/sombra.tscn")

@export var intervalo_onda: float = 8.0
@export var raio_onda: float = 5.0
@export var dano_onda: float = 15.0
## Recompensa ao ser derrotada
@export var premio_cristais: int = 6
@export var premio_pedras: int = 4
## Chance (0 a 1) de cada dom da família subir um nível de raridade.
@export var chance_bencao: float = 0.3

var em_furia := false
var _relogio_onda := 4.0
var _carga_onda := -1.0          # -1 = não está carregando; >= 0 = segundos carregando
var _anel: MeshInstance3D        # aviso vermelho da Onda Sombria

# ---------- Visual: o Cervo Sombrio (modelo com esqueleto) ----------
const MODELO := "res://assets/modelos/chefes/cervo_sombrio.glb"
## Altura do chefe no jogo (m).
@export var altura_modelo: float = 3.4
var _passada: PassadaChefe = null
var _malhas: Array[MeshInstance3D] = []
var _mat_piscar := StandardMaterial3D.new()
var _mat_furia := StandardMaterial3D.new()


func _ready() -> void:
	cor_normal = Color(0.1, 0.02, 0.12)   # mais escura que uma Sombra comum
	usar_modelo = false                   # a chefe usa o Cervo Sombrio (abaixo), não a Cabeça Chorona
	super._ready()   # roda o _ready da Sombra comum primeiro
	add_to_group("chefe")
	_alerta.position.y = 3.8
	vida.mudou.connect(_on_vida_mudou)
	_montar_modelo()

	# Aura roxa (dá para ver de longe à noite)
	var aura := OmniLight3D.new()
	aura.light_color = Color(0.6, 0.2, 0.9)
	aura.light_energy = 2.0
	aura.omni_range = 9.0
	aura.position.y = 2.0
	add_child(aura)

	# Anel de aviso da Onda Sombria (escondido até ela começar a carregar)
	var disco := CylinderMesh.new()
	disco.top_radius = raio_onda
	disco.bottom_radius = raio_onda
	disco.height = 0.03
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.1, 0.2, 0.35)
	_anel = MeshInstance3D.new()
	_anel.mesh = disco
	_anel.material_override = mat
	_anel.position.y = 0.05
	_anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_anel.visible = false
	add_child(_anel)

	FamiliaManager.avisar("A LUA CHEIA despertou a Sombra Anciã na Área Perigosa!")
	print("[Chefe] A Sombra Anciã despertou!")
	SomManager.tocar("rugido", 2.0)   # sem posição: o rugido se ouve no mapa todo


## Troca as formas simples pelo modelo do Cervo Sombrio.
func _montar_modelo() -> void:
	var cena: PackedScene = load(MODELO) if ResourceLoader.exists(MODELO) else null
	if cena == null:
		return   # sem o modelo: fica a cápsula antiga
	for no in visual.get_children():
		if no is MeshInstance3D:
			(no as MeshInstance3D).visible = false
	var modelo := cena.instantiate() as Node3D
	modelo.name = "Cervo"
	visual.add_child(modelo)
	# O modelo tem ~5,8 m (chifres) e anda curvado; a frente já é -Z.
	# Os dedos dos pés ficam em y = -4,55 e o meio do corpo em z = 2,3.
	var s := altura_modelo / 5.8
	modelo.scale = Vector3.ONE * s
	modelo.position = Vector3(-0.09, 4.55, -2.3) * s
	var player := modelo.find_children("*", "AnimationPlayer", true, false)
	if not player.is_empty():
		var ap := player[0] as AnimationPlayer
		var nome: String = ap.get_animation_list()[0]
		ap.get_animation(nome).loop_mode = Animation.LOOP_LINEAR
		ap.play(nome)
	var esq := modelo.find_children("*", "Skeleton3D", true, false)
	if not esq.is_empty():
		_passada = PassadaChefe.new()
		_passada.name = "PassadaChefe"
		(esq[0] as Skeleton3D).add_child(_passada)   # roda depois da animação
	for m in modelo.find_children("*", "MeshInstance3D", true, false):
		_malhas.append(m as MeshInstance3D)
	# piscar branco ao levar golpe / avermelhado na fúria (por cima da textura)
	for mat in [_mat_piscar, _mat_furia]:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat_piscar.albedo_color = Color(1, 1, 1, 0.8)
	_mat_furia.albedo_color = Color(0.6, 0.0, 0.05, 0.35)


func _por_cima(mat: Material) -> void:
	for m in _malhas:
		if is_instance_valid(m):
			m.material_overlay = mat


func _tentar_morder() -> void:
	var antes := _recarga
	super._tentar_morder()
	if _recarga > antes and _passada:   # mordeu agora: patada com as garras
		_passada.golpear()


func _process(delta: float) -> void:
	super._process(delta)   # mantém o "!" do Faro Místico e as Raízes funcionando
	if _passada:
		_passada.velocidade = Vector2(velocity.x, velocity.z).length()
		_passada.rugindo = _carga_onda >= 0.0

	if _carga_onda >= 0.0:
		# Carregando: o anel cresce de 20% até 100% em 1,2 segundo
		_carga_onda += delta
		var p := clampf(_carga_onda / 1.2, 0.0, 1.0)
		_anel.scale = Vector3(0.2 + p * 0.8, 1.0, 0.2 + p * 0.8)
		if _carga_onda >= 1.2:
			_soltar_onda()
			_carga_onda = -1.0
			_anel.visible = false
		return

	_relogio_onda -= delta
	if _relogio_onda <= 0.0 and _alvo != null and global_position.distance_to(_alvo.global_position) < raio_onda + 3.0:
		_carga_onda = 0.0
		_anel.visible = true
		SomManager.tocar_em("onda", global_position, 4.0)
		_relogio_onda = intervalo_onda * (0.6 if em_furia else 1.0)


func _soltar_onda() -> void:
	SomManager.tocar_em("explosao", global_position, 6.0)
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro == null or _na_area_segura(membro.global_position):
			continue
		if _distancia_plana(global_position, membro.global_position) < raio_onda:
			var v := membro.get_node_or_null("Vida") as Vida
			if v:
				v.receber_dano(dano_onda)


func _on_vida_mudou(atual: float, maximo: float) -> void:
	if em_furia or atual > maximo * 0.5:
		return
	em_furia = true
	SomManager.tocar("rugido", 4.0)
	velocidade *= 1.4
	dano *= 1.5
	cor_normal = Color(0.35, 0.0, 0.08)   # fica avermelhada
	material_corpo.albedo_color = cor_normal
	_por_cima(_mat_furia)
	FamiliaManager.avisar("A Sombra Anciã entrou em FÚRIA e chamou reforços!")
	for i in 2:
		var s = CENA_SOMBRA.instantiate()   # sem ":=" para poder mexer em global_position
		get_tree().current_scene.add_child(s)
		s.global_position = global_position + Vector3(randf_range(-3, 3), 0.5, randf_range(-3, 3))


# ---------- Ela é pesada: metade do efeito de empurrões e raízes ----------
func receber_ataque(quantidade: float, de_onde: Vector3) -> void:
	super.receber_ataque(quantidade, de_onde)
	_empurrao *= 0.2
	if not _malhas.is_empty():   # pisca branco no modelo
		_por_cima(_mat_piscar)
		get_tree().create_timer(0.1).timeout.connect(func(): _por_cima(_mat_furia if em_furia else null))


func prender(segundos: float) -> void:
	super.prender(segundos * 0.5)


# ---------- Derrota: recompensa + Bênção da Lua ----------
func _morrer() -> void:
	SomManager.tocar("vitoria", 2.0)
	# Módulo 15: derrotar o chefe vale muita Força para os filhotes por perto
	for _i in 4:
		FamiliaManager.inimigo_derrotado.emit(global_position)
	FamiliaManager.adicionar_recurso("cristal", premio_cristais)
	FamiliaManager.adicionar_recurso("pedra", premio_pedras)

	var abencoados: Array[String] = []
	for f in FamiliaManager.filhotes:
		if randf() < chance_bencao and FamiliaManager.evoluir_raridade(f):
			abencoados.append("%s (%s)" % [f.nome, f.get_nome_raridade()])

	var msg := "VITÓRIA! A Sombra Anciã caiu! +%d Cristal Lunar, +%d Pedra." % [premio_cristais, premio_pedras]
	if abencoados.is_empty():
		msg += " A Bênção da Lua não tocou ninguém desta vez."
	else:
		msg += " Bênção da Lua: " + ", ".join(abencoados) + "!"
	FamiliaManager.avisar(msg)
	print("[Chefe] ", msg)
	queue_free()
