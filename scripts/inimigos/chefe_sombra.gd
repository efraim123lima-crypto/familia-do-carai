# =====================================================================
# ChefeSombra.gd  —  A Sombra Anciã, chefe das noites de lua cheia
# ---------------------------------------------------------------------
# "extends" com o caminho do sombra.gd = HERANÇA: a chefe já sabe
# perseguir, respeitar a Área Segura e as fogueiras, levar golpes...
# Visual: o Cervo Sombrio (cervo_sombrio.glb) + PassadaChefe.
#
# FASE 1 — Caçadora das Sombras (400 a 201 de vida)
#   - Corte Abissal: avança no alvo e corta (arco violeta, faíscas, empurrão)
#   - Erupção de Espinhos: 3 círculos roxos embaixo da família; após 0,85 s
#     sobem espinhos sombrios (fumaça, terra) — saia do círculo!
#   - Orbes Lunares: a cada 7 s carrega nos chifres e solta 3 esferas que
#     perseguem devagar por 3 s e explodem
# TRANSIÇÃO (200 de vida): invulnerável 1,5 s, ergue os braços, rugido +
#   onda de choque que empurra todos para a borda, tremor, pilar de luz
#   violeta e clarão no mapa.
# FASE 2 — Fúria Lunar (200 a 0)
#   - aura de névoa/chamas violetas, brilho dobrado, +30% velocidade e ataque
#   - a cada 18 s invoca 2 Sombras por portais roxos na borda da arena
#   - Chuva de espinhos: 5 em sequência, em linha até o alvo ou em anel
#   - Rajada Lunar: 5 orbes em leque
# Ela é pesada: empurrões e Raízes fazem menos efeito.
# Ao ser derrotada: recompensa + Bênção da Lua (dons podem evoluir).
# =====================================================================
extends "res://scripts/inimigos/sombra.gd"

const CENA_SOMBRA := preload("res://cenas/inimigos/sombra.tscn")

## Recompensa ao ser derrotada
@export var premio_cristais: int = 6
@export var premio_pedras: int = 4
## Chance (0 a 1) de cada dom da família subir um nível de raridade.
@export var chance_bencao: float = 0.3

@export_group("Golpes")
@export var dano_corte: float = 18.0
@export var dano_espinhos: float = 15.0
@export var dano_orbe: float = 10.0
@export var intervalo_erupcao: float = 9.0
@export var intervalo_orbes: float = 7.0
@export var intervalo_invocacao: float = 18.0
@export var aviso_erupcao: float = 0.85

# ---------- Visual: o Cervo Sombrio (modelo com esqueleto) ----------
const MODELO := "res://assets/modelos/chefes/cervo_sombrio.glb"
## Altura do chefe no jogo (m).
@export var altura_modelo: float = 3.4

## 1 = Caçadora das Sombras, 2 = Fúria Lunar (a HUD mostra).
var fase := 1
var em_furia := false              # = fase 2 (outros scripts usam)
var invulneravel := false
var _travado := 0.0                # segundos parada (preparando um golpe)
var _relogio_erupcao := 4.0
var _relogio_orbes := 5.0
var _relogio_invocacao := 0.0
var _passada: PassadaChefe = null
var _malhas: Array[MeshInstance3D] = []
var _mat_piscar := StandardMaterial3D.new()
var _mat_furia := StandardMaterial3D.new()
var _aura_luz: OmniLight3D
var _aura_furia: Node3D = null
var _cena: Node


func _ready() -> void:
	cor_normal = Color(0.1, 0.02, 0.12)   # mais escura que uma Sombra comum
	usar_modelo = false                   # a chefe usa o Cervo Sombrio, não a Cabeça Chorona
	super._ready()   # roda o _ready da Sombra comum primeiro
	add_to_group("chefe")
	_alerta.position.y = 3.8
	vida.mudou.connect(_on_vida_mudou)
	_montar_modelo()
	_cena = get_tree().current_scene if get_tree().current_scene else get_tree().root

	# Aura roxa (dá para ver de longe à noite)
	_aura_luz = OmniLight3D.new()
	_aura_luz.light_color = Color(0.6, 0.2, 0.9)
	_aura_luz.light_energy = 2.0
	_aura_luz.omni_range = 9.0
	_aura_luz.position.y = 2.0
	add_child(_aura_luz)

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
	_mat_piscar.albedo_color = Color(1.0, 0.85, 1.0, 0.85)   # branco-violeta
	_mat_furia.albedo_color = Color(0.6, 0.0, 0.05, 0.35)


func _por_cima(mat: Material) -> void:
	for m in _malhas:
		if is_instance_valid(m):
			m.material_overlay = mat


# =====================================================================
# Movimento: parada enquanto prepara um golpe
# =====================================================================
func _physics_process(delta: float) -> void:
	if _travado > 0.0 or invulneravel:
		_travado -= delta
		if not is_on_floor():
			velocity.y -= gravidade * delta
		velocity.x = _empurrao.x
		velocity.z = _empurrao.z
		_empurrao = _empurrao.move_toward(Vector3.ZERO, 12.0 * delta)
		if _alvo and is_instance_valid(_alvo):
			var o := _alvo.global_position - global_position
			visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-o.x, -o.z), 6.0 * delta)
		move_and_slide()
		return
	super._physics_process(delta)


func _process(delta: float) -> void:
	super._process(delta)   # mantém o "!" do Faro Místico e as Raízes funcionando
	if _passada:
		_passada.velocidade = Vector2(velocity.x, velocity.z).length()
	if invulneravel:
		return
	_relogio_erupcao -= delta
	_relogio_orbes -= delta
	if fase == 2:
		_relogio_invocacao -= delta
		if _relogio_invocacao <= 0.0:
			_invocar()
	if _travado > 0.0 or _alvo == null:
		return
	if _relogio_orbes <= 0.0:
		_orbes()
	elif _relogio_erupcao <= 0.0:
		_erupcao()


## Ferir quem estiver da família num círculo (fora da Área Segura) e empurrar.
func ferir_area(centro: Vector3, raio: float, quantidade: float, empurrao := 0.0) -> int:
	var feridos := 0
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro == null or _na_area_segura(membro.global_position):
			continue
		if _distancia_plana(centro, membro.global_position) <= raio:
			var v := membro.get_node_or_null("Vida") as Vida
			if v:
				v.receber_dano(quantidade)
				feridos += 1
			if empurrao > 0.0:
				ChefeEfeitos.empurrar(membro, membro.global_position - centro, empurrao)
	return feridos


func _membros_ao_alcance(raio: float) -> Array:
	var lista := []
	for no in get_tree().get_nodes_in_group("familia"):
		var membro := no as Node3D
		if membro == null or _na_area_segura(membro.global_position):
			continue
		var v := membro.get_node_or_null("Vida") as Vida
		if v == null or v.atual <= 0.0:
			continue
		if _distancia_plana(global_position, membro.global_position) <= raio:
			lista.append(membro)
	lista.sort_custom(func(a, b): return _distancia_plana(global_position, a.global_position) < _distancia_plana(global_position, b.global_position))
	return lista


# =====================================================================
# Golpe 1: Corte Abissal (no lugar da mordida)
# =====================================================================
func _tentar_morder() -> void:
	if _recarga > 0.0 or _alvo == null or _travado > 0.0:
		return
	_recarga = intervalo_ataque
	_travado = 0.5
	var alvo := _alvo
	var frente := (alvo.global_position - global_position) * Vector3(1, 0, 1)
	# avanço rápido até perto do alvo
	var destino := global_position + frente.normalized() * maxf(frente.length() - 1.2, 0.0)
	var tw := create_tween()
	tw.tween_property(self, "global_position", Vector3(destino.x, global_position.y, destino.z), 0.15)
	tw.tween_callback(func():
		if _passada:
			_passada.golpear()
		ChefeEfeitos.arco_cortante(_cena, global_position, frente)
		SomManager.tocar_em("explosao", global_position, -4.0)
		# acerta quem estiver na frente (até 2,6 m), com leve empurrão
		for no in get_tree().get_nodes_in_group("familia"):
			var m := no as Node3D
			if m == null or _na_area_segura(m.global_position):
				continue
			var d := (m.global_position - global_position) * Vector3(1, 0, 1)
			if d.length() <= 2.6 and d.normalized().dot(frente.normalized()) > 0.2:
				var v := m.get_node_or_null("Vida") as Vida
				if v:
					v.receber_dano(dano_corte * (1.3 if fase == 2 else 1.0))
				ChefeEfeitos.empurrar(m, d, 1.5))


# =====================================================================
# Golpe 2: Erupção de Espinhos (3 alvos) / Chuva de espinhos (fase 2)
# =====================================================================
func _erupcao() -> void:
	_relogio_erupcao = intervalo_erupcao * (0.7 if fase == 2 else 1.0)
	_travado = 0.9
	if _passada:
		_passada.golpear()
	var atingir := func(ponto: Vector3, raio: float):
		ferir_area(ponto, raio, dano_espinhos, 1.0)
		SomManager.tocar_em("explosao", ponto, -6.0)
	if fase == 1:
		var alvos := _membros_ao_alcance(16.0)
		for i in mini(3, alvos.size()):
			ChefeEfeitos.erupcao(_cena, _no_chao(alvos[i].global_position), 1.4, aviso_erupcao, atingir)
		return
	# Fase 2: 5 espinhos em sequência rápida, em linha até o alvo ou em anel
	var em_linha := randf() < 0.5 and is_instance_valid(_alvo)
	var dir := (_alvo.global_position - global_position) * Vector3(1, 0, 1) if is_instance_valid(_alvo) else Vector3.FORWARD
	dir = dir.normalized()
	for i in 5:
		var ponto: Vector3
		if em_linha:
			ponto = global_position + dir * (2.2 + i * 1.8)
		else:
			var ang := TAU * i / 5.0 + randf() * 0.4
			ponto = global_position + Vector3(cos(ang), 0, sin(ang)) * 3.5
		var atraso := i * 0.18
		get_tree().create_timer(atraso).timeout.connect(func():
			if is_inside_tree():
				ChefeEfeitos.erupcao(_cena, _no_chao(ponto), 1.3, aviso_erupcao * 0.7, atingir))


# =====================================================================
# Golpe 3: Orbes Lunares (3) / Rajada Lunar em leque (5, fase 2)
# =====================================================================
func _orbes() -> void:
	_relogio_orbes = intervalo_orbes * (0.77 if fase == 2 else 1.0)
	_travado = 1.0
	if _passada:
		_passada.rugindo = true
	var chifres := global_position + Vector3(0, altura_modelo * 0.95, 0)
	ChefeEfeitos.rajada(_cena, chifres, 30, [Color(0.6, 0.1, 1.0, 0.0), Color(2.4, 0.8, 3.6, 1.0)],
			2.0, 3.0, 0.0, 0.08, 0.5, true)   # energia juntando nos chifres
	ChefeEfeitos.luz_rapida(_cena, chifres, ChefeEfeitos.VIOLETA, 6.0, 7.0, 0.6)
	SomManager.tocar_em("onda", global_position, 2.0)
	get_tree().create_timer(0.55).timeout.connect(func():
		if not is_inside_tree():
			return
		if _passada:
			_passada.rugindo = false
		var alvos := _membros_ao_alcance(18.0)
		if alvos.is_empty():
			return
		var qtd := 5 if fase == 2 else 3
		var frente: Vector3 = (alvos[0].global_position - global_position) * Vector3(1, 0, 1)
		frente = frente.normalized()
		for i in qtd:
			var ang := lerpf(-0.6, 0.6, float(i) / maxf(qtd - 1, 1))   # leque
			var saida: Vector3 = frente.rotated(Vector3.UP, ang) * 4.0 + Vector3(0, 1.2, 0)
			var alvo: Node3D = alvos[i % alvos.size()]
			ChefeEfeitos.orbe(_cena, chifres, alvo, dano_orbe * (1.3 if fase == 2 else 1.0), self, saida))


# =====================================================================
# Fase 2: invocação de Sombras por portais na borda da arena
# =====================================================================
func _invocar() -> void:
	_relogio_invocacao = intervalo_invocacao
	var zona := get_tree().get_first_node_in_group("zona_perigosa") as Node3D
	var centro := zona.global_position if zona else _origem
	var raio: float = (zona.get("raio") if zona else 8.0) * 0.85
	for i in 2:
		var ang := randf() * TAU
		var ponto := _no_chao(centro + Vector3(cos(ang), 0, sin(ang)) * raio)
		ChefeEfeitos.portal(_cena, ponto)
		get_tree().create_timer(0.8).timeout.connect(func():
			if not is_inside_tree():
				return
			var s = CENA_SOMBRA.instantiate()
			_cena.add_child(s)
			s.global_position = ponto + Vector3(0, 0.5, 0))
	FamiliaManager.avisar("A Sombra Anciã abriu portais e chamou o Bosque Corrompido!")


# =====================================================================
# Transição: Fase 1 -> Fase 2 (ao chegar a 50% da vida)
# =====================================================================
func _on_vida_mudou(atual: float, maximo: float) -> void:
	if fase != 1 or atual > maximo * 0.5 or atual <= 0.0:
		return
	fase = 2
	em_furia = true
	invulneravel = true
	if _passada:
		_passada.rugindo = true          # ergue os braços para a Lua
	SomManager.tocar("rugido", 4.0)
	FamiliaManager.avisar("A Sombra Anciã uivou para a Lua... FÚRIA LUNAR!")
	ChefeEfeitos.pilar(_cena, global_position)
	ChefeEfeitos.flash_mundo(_cena, Color(0.75, 0.55, 1.0), 0.35)
	ChefeEfeitos.tremer_camera(self, 0.3)
	# onda de choque: empurra todo mundo para a borda da arena
	get_tree().create_timer(0.35).timeout.connect(func():
		if not is_inside_tree():
			return
		ChefeEfeitos.onda_choque(_cena, global_position, 14.0)
		ChefeEfeitos.tremer_camera(self, 0.35)
		for no in get_tree().get_nodes_in_group("familia"):
			var m := no as Node3D
			if m and _distancia_plana(global_position, m.global_position) < 14.0:
				var v := m.get_node_or_null("Vida") as Vida
				if v and not _na_area_segura(m.global_position):
					v.receber_dano(8.0)
				ChefeEfeitos.empurrar(m, m.global_position - global_position, 6.0))
	get_tree().create_timer(1.5).timeout.connect(_entrar_furia)


func _entrar_furia() -> void:
	if not is_inside_tree():
		return
	invulneravel = false
	if _passada:
		_passada.rugindo = false
	velocidade *= 1.3
	intervalo_ataque /= 1.3
	cor_normal = Color(0.3, 0.05, 0.45)
	material_corpo.albedo_color = cor_normal
	_aura_luz.light_energy = 4.0                 # brilho dobrado
	_aura_luz.light_color = Color(0.75, 0.3, 1.0)
	_mat_furia.albedo_color = Color(0.55, 0.15, 0.9, 0.3)
	_por_cima(_mat_furia)
	_montar_aura_furia()
	_relogio_invocacao = 0.0                     # invoca logo ao entrar na fase 2
	_relogio_erupcao = 2.0


## Névoa e chamas violetas em volta do corpo (contínuas na fase 2).
func _montar_aura_furia() -> void:
	_aura_furia = Node3D.new()
	add_child(_aura_furia)
	for camada in 2:
		var p := GPUParticles3D.new()
		p.amount = 60 if camada == 0 else 40
		p.lifetime = 1.0 if camada == 0 else 2.2
		p.local_coords = false
		var m := ParticleProcessMaterial.new()
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(0.9, altura_modelo * 0.35, 1.2)
		m.direction = Vector3.UP
		m.spread = 20.0
		m.initial_velocity_min = 0.6 if camada == 0 else 0.2
		m.initial_velocity_max = 1.6 if camada == 0 else 0.6
		m.gravity = Vector3(0, 1.2 if camada == 0 else 0.2, 0)
		m.scale_min = 0.6
		m.scale_max = 1.4
		if camada == 0:   # chamas
			m.color_ramp = ChefeEfeitos.rampa([Color(2.6, 0.9, 4.0, 1.0), Color(1.2, 0.2, 2.0, 0.7), Color(0.3, 0.0, 0.6, 0.0)], [0.0, 0.5, 1.0])
			p.draw_pass_1 = ChefeEfeitos.quad_particula(0.35, true)
		else:             # névoa
			m.color_ramp = ChefeEfeitos.rampa([Color(0.25, 0.1, 0.35, 0.0), Color(0.3, 0.12, 0.45, 0.45), Color(0.2, 0.1, 0.3, 0.0)], [0.0, 0.3, 1.0])
			p.draw_pass_1 = ChefeEfeitos.quad_particula(1.6, false)
		p.process_material = m
		p.position.y = altura_modelo * 0.4
		_aura_furia.add_child(p)


func _no_chao(p: Vector3) -> Vector3:
	var espaco := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 3, 0), p + Vector3(0, -6, 0), 1)
	var ignorar: Array[RID] = []
	for h in get_tree().get_nodes_in_group("hostil"):
		if h is CollisionObject3D:
			ignorar.append((h as CollisionObject3D).get_rid())
	for f in get_tree().get_nodes_in_group("familia"):
		if f is CollisionObject3D:
			ignorar.append((f as CollisionObject3D).get_rid())
	q.exclude = ignorar
	var hit := espaco.intersect_ray(q)
	return Vector3(p.x, hit.position.y if hit else 0.0, p.z)


# ---------- Ela é pesada: empurrões fracos; invulnerável na transição ----------
func receber_ataque(quantidade: float, de_onde: Vector3) -> void:
	if invulneravel:
		return
	super.receber_ataque(quantidade, de_onde)
	_empurrao *= 0.2
	if not _malhas.is_empty():   # flash branco-violeta no modelo
		_por_cima(_mat_piscar)
		get_tree().create_timer(0.08).timeout.connect(func():
			if is_inside_tree():
				_por_cima(_mat_furia if fase == 2 else null))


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
